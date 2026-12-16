import AppKit
import ImageIO
import UniformTypeIdentifiers
import CoreText

@main
struct BedtimeTests {
    @MainActor static func main() throws {
        try testMotion()
        testSit()
        try testFriendsProfile()
        if CommandLine.arguments.dropFirst().first == "--headless" {
            if CommandLine.arguments.count > 2 {
                try renderPreviews(at: URL(fileURLWithPath: CommandLine.arguments[2]))
            }
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let base = ProcessInfo.processInfo.systemUptime
        testSitWindow(at: base)
        var count = 0
        for breed in Breed.allCases where breed != .cat {
            let dog = DogWindow(reduceMotion: { false })
            dog.canvas.breed = breed
            for stage in 0...2 {
                dog.canvas.stage = stage
                for style in BedStyle.allCases {
                    dog.x = NSScreen.main?.visibleFrame.midX ?? 500
                    dog.canvas.bedDecoration = BedDecoration(style: style)
                    dog.goToBed(at: dog.x, for: 10, now: base, alreadyTuckedIn: true)
                    let bedX = dog.x
                    dog.draw(floor: 3, now: base + 9, delta: 1 / 30)
                    precondition(dog.isResting && dog.canvas.pose == .sleep)
                    dog.draw(floor: 3, now: base + 10.01, delta: 1 / 30)
                    precondition(dog.isResting && dog.isLeavingBed, "Missing wake for \(breed)/\(stage)/\(style)")
                    precondition(dog.x == bedX, "Dog jumped out of bed immediately")
                    for frame in 1...180 {
                        dog.draw(floor: 3, now: base + 10.01 + Double(frame) / 30, delta: 1 / 30)
                        if let motion = dog.canvas.rest {
                            precondition([motion.width, motion.height, motion.angle, motion.rise, motion.shift].allSatisfy(\.isFinite))
                        }
                    }
                    precondition(!dog.isResting && dog.target == nil && dog.canvas.pose == .idle,
                                 "Wake did not finish: \(breed)/\(stage)/\(style)")
                    dog.hideApproachBed()
                    count += 1
                }
            }
            dog.window.orderOut(nil)
        }
        // Exercise real commands during rest, rather than only testing a predicate.
        let reduced = DogWindow(reduceMotion: { true })
        reduced.goToBed(at: 500, for: 10, now: base, alreadyTuckedIn: true)
        reduced.draw(floor: 3, now: base + 10.01, delta: 1 / 30)
        precondition(!reduced.isResting && !reduced.isLeavingBed && reduced.canvas.pose == .idle,
                     "Reduce Motion should wake immediately")
        precondition(reduced.x == 500 && reduced.target == nil)
        reduced.window.orderOut(nil)

        let desktop = Desktop(home: DogWindow(reduceMotion: { false }))
        var pet = Pet()
        pet.needsBreedChoice = false
        pet.quiet = false
        desktop.update(with: pet)
        desktop.home.window.orderOut(nil)
        var gamesStarted = 0
        desktop.onSoloPlay = { if $0 != nil { gamesStarted += 1 } }
        var offeredToy: DogToy?
        desktop.onDeskToy = { offeredToy = $0 }
        desktop.home.goToBed(at: desktop.home.x, for: 90,
                             now: ProcessInfo.processInfo.systemUptime, alreadyTuckedIn: true)
        let until = desktop.home.until
        desktop.aimPlay(.ball, at: 0.8)
        desktop.throwBall(at: 0.8)
        desktop.aimPlay(.treat, at: 0.8)
        desktop.hideTreat(at: 0.8)
        desktop.chaseCursor()
        desktop.playTug()
        desktop.walkDog()
        desktop.offerToy(.tennisBall)
        precondition(offeredToy == nil, "Toys should wait until the dog is awake")
        desktop.giveBone()
        desktop.cue(.spin, learned: true)
        desktop.react(.play, "play")
        precondition(gamesStarted == 0 && desktop.home.rest != nil && desktop.home.until == until)
        precondition(desktop.home.target == nil && !desktop.home.isLeavingBed)
        desktop.wakeFromNap()
        let wokeAt = ProcessInfo.processInfo.systemUptime
        precondition(desktop.home.isLeavingBed)
        desktop.playTug()
        desktop.walkDog()
        precondition(gamesStarted == 0)
        // Repeated requests must not restart or interrupt the exit.
        for _ in 0..<5 { desktop.wakeFromNap() }
        desktop.home.draw(floor: 3, now: wokeAt + 8, delta: 1 / 30)
        precondition(desktop.home.target != nil)
        for frame in 1...120 {
            desktop.home.draw(floor: 3, now: wokeAt + 8 + Double(frame) / 30, delta: 1 / 30)
        }
        precondition(!desktop.home.isResting && desktop.home.target == nil)
        desktop.walkDog()
        precondition(gamesStarted == 1, "A walk should be available again when waking is complete")
        desktop.endSoloPlay()
        desktop.aimPlay(.treat, at: 0.7)
        desktop.hideTreat(at: 0.7)
        precondition(gamesStarted == 2, "A hidden-treat game should be available when the dog is awake")
        desktop.endSoloPlay()
        desktop.offerToy(.tennisBall)
        precondition(offeredToy == .tennisBall)
        desktop.putToyAway()
        precondition(offeredToy == nil)
        desktop.home.hideApproachBed()
        pet.quiet = true
        pet.hideBedtimePet = true
        desktop.update(with: pet)
        print("Bedtime regressions passed: \(count) breed/stage/bed departures, Reduce Motion, and protected play entry points.")
        if CommandLine.arguments.count > 1 {
            try renderPreviews(at: URL(fileURLWithPath: CommandLine.arguments[1]))
        }
    }

    @MainActor static func testMotion() throws {
        var count = 0
        for breed in Breed.allCases where breed != .cat {
            for stage in 0...2 {
                precondition(DogSprites.forPet(breed, stage: stage) != nil, "Missing sprites: \(breed)/\(stage)")
                for pose in DogSleepPose.allCases {
                    let rest = DogRest(pose: pose)
                    for frame in 0...90 {
                        let age = rest.wakeDuration * Double(frame) / 90
                        let motion = rest.wakingMotion(at: age, breed: breed, reduced: false)
                        precondition([motion.width, motion.height, motion.angle, motion.rise, motion.shift, motion.blend].allSatisfy(\.isFinite))
                        precondition(motion.width > 0 && motion.height > 0 && (0...1).contains(motion.blend))
                    }
                    let beforeStretch = rest.wakingMotion(at: 0.99999, breed: breed, reduced: false)
                    let afterStretch = rest.wakingMotion(at: 1.00001, breed: breed, reduced: false)
                    precondition(abs(beforeStretch.rise - afterStretch.rise) < 0.01,
                                 "Paws jumped during the wake-to-stretch transition")
                    let last = rest.wakingMotion(at: rest.wakeDuration, breed: breed, reduced: false)
                    precondition(last.frame == .idle && abs(last.rise + 9) < 0.001 && last.height == 1)
                    let reduced = rest.wakingMotion(at: 0, breed: breed, reduced: true)
                    precondition(reduced.frame == .idle && reduced.rise == -9)
                    count += 1
                }
            }
        }
        print("Wake motion checks passed: \(count) breed/stage/pose combinations.")
    }

    static func testSit() {
        let start = 20.0
        let seatedAt = start + DogSit.settle
        let timesOutAt = seatedAt + DogSit.wait
        var sit = DogSit()
        sit.start(at: start)
        precondition(sit.frame(at: start, reduced: false)?.seated == 0)
        precondition(sit.frame(at: start, reduced: true)?.seated == 1)
        precondition(sit.frame(at: seatedAt + 1, reduced: false)?.seated == 1)
        precondition(sit.awaitsTreat(at: timesOutAt - 0.01))
        precondition(!sit.giveTreat(at: timesOutAt), "An expired sit must not give practice credit")
        precondition((sit.frame(at: timesOutAt + 0.2, reduced: false)?.seated ?? 0) > 0)
        precondition(sit.frame(at: timesOutAt + DogSit.rise + 0.01, reduced: false) == nil)

        sit = DogSit()
        precondition(sit.giveTreat(at: start))
        precondition(!sit.giveTreat(at: start + 0.1), "A sit must accept only one treat")
        sit.start(at: start + 2)
        let landsAt = seatedAt + 2
        let rewardFrame = sit.frame(at: landsAt + 0.36, reduced: false)
        precondition(rewardFrame?.seated == 1 && (rewardFrame?.bite ?? 0) > 0)
        precondition(sit.frame(at: landsAt + DogSit.eat + DogSit.rise + 0.01, reduced: false) == nil)

        var dog = Pet()
        precondition(dog.availableTricks.first == .sit)
        for _ in 0..<4 { dog.reward(.sit) }
        precondition(dog.progress(.sit) == 3 && dog.mastered(.sit))
        for breed in Breed.allCases where breed != .cat {
            for stage in 0...2 {
                guard let sprites = DogSprites.forPet(breed, stage: stage) else {
                    preconditionFailure("Missing sprites for \(breed)/\(stage)")
                }
                for frame in [DogSit.Frame(seated: 0.5), DogSit.Frame(seated: 1),
                              DogSit.Frame(seated: 1, treatAge: 0.36)] {
                    let image = sprites.sittingArt(frame)
                    precondition(image.flatMap(DogSprites.Silhouette.init) != nil,
                                 "Missing sit art for \(breed)/\(stage)")
                }
            }
        }
        print("Sit timing, one-treat reward, saved practice, and artwork checks passed.")
    }

    static func testFriendsProfile() throws {
        var dog = Pet()
        dog.practice = Dictionary(uniqueKeysWithValues: Trick.allCases.map { ($0.rawValue, 3) })
        dog.collectedTricks = Set(Trick.collectible.map(\.rawValue))
        let practice = dog.practice
        let details = DogDetails(pet: dog)
        precondition(details.tricks == ["come", "spin", "bow", "high-five", "roll-over"],
                     "Local cues must not break profile validation on existing relays")
        let payload = try JSONSerialization.data(withJSONObject: details.values)
        let sent = try JSONDecoder().decode(DogDetails.self, from: payload)
        precondition(sent == details)
        let saved = try JSONDecoder().decode(Pet.self, from: JSONEncoder().encode(dog))
        precondition(saved.practice == practice && saved.mastered(.sit) && saved.mastered(.tailChase),
                     "Filtering the shared profile must preserve local training")
        print("Friends profile compatibility and Sit training preservation checks passed.")
    }

    @MainActor static func testSitWindow(at start: Double) {
        let dog = DogWindow(reduceMotion: { false })
        var waitsEnded = 0
        dog.onSitWaitEnded = { waitsEnded += 1 }
        dog.beginSit(at: start)
        dog.draw(floor: 12, now: start, delta: 1 / 30, airborne: true)
        precondition(dog.canvas.sit == nil, "A dog must land before starting to sit")
        dog.draw(floor: 3, now: start + 1, delta: 1 / 30)
        let reward = start + 2
        precondition(dog.rewardSit(at: reward))
        dog.cancelSitWait(at: reward)
        dog.draw(floor: 3, now: reward + 0.36, delta: 1 / 30)
        precondition(dog.canvas.sit?.seated == 1 && (dog.canvas.sit?.bite ?? 0) > 0)
        precondition(waitsEnded == 1)
        dog.draw(floor: 3, now: reward + DogSit.eat + DogSit.rise + 1, delta: 1 / 30)
        precondition(dog.pose == .idle)
        dog.beginSit(at: reward + 3)
        dog.move(to: 450, speed: 100)
        precondition(dog.pose == .idle && dog.target == 450 && waitsEnded == 2)
        dog.window.orderOut(nil)
    }

    @MainActor static func renderPreviews(at directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let breeds = Breed.allCases.filter { $0 != .cat }
        for (page, group) in [Array(breeds.prefix(7)), Array(breeds.dropFirst(7))].enumerated() {
            let width = 7 * 160, height = group.count * 150
            let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                              bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(CGColor(gray: 1, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: width, height: height))
            c.translateBy(x: 0, y: CGFloat(height)); c.scaleBy(x: 1, y: -1)
            for (row, breed) in group.enumerated() {
                let rest = DogRest(pose: DogSleepPose.preview(for: breed, stage: 2))
                for (column, age) in [0.0, 0.35, 0.75, 1.15, 1.7, rest.wakeDuration - 0.1, rest.wakeDuration].enumerated() {
                    c.saveGState()
                    c.translateBy(x: CGFloat(column * 160), y: CGFloat(row * 150))
                    PuppyArt.draw(in: c, rect: CGRect(x: 8, y: 8, width: 144, height: 112), coat: 0,
                                  stage: 2, pose: .sleep, facing: 1, time: age + 10, phase: 0,
                                  visitor: false, breed: breed, inBed: true,
                                  rest: rest.wakingMotion(at: age, breed: breed, reduced: false))
                    c.scaleBy(x: 1, y: -1); c.textPosition = CGPoint(x: 4, y: -142)
                    let text = NSAttributedString(string: "\(breed.rawValue) · \(String(format: "%.1fs", age))",
                        attributes: [NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 10, nil)])
                    CTLineDraw(CTLineCreateWithAttributedString(text), c)
                    c.restoreGState()
                }
            }
            let target = directory.appendingPathComponent("wake-\(page + 1).png")
            let writer = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(writer, c.makeImage()!, nil)
            precondition(CGImageDestinationFinalize(writer))
        }
    }
}
