import AppKit
import ImageIO
import UniformTypeIdentifiers

@main
enum WalkAudit {
    static let visible = CGRect(x: 0, y: 0, width: 1100, height: 800)
    static let limits: ClosedRange<CGFloat> = 60...1040
    static let personality = Temperament(social: 0.6, curious: 0.7, playful: 0.6)

    static func make(_ breed: Breed = .yorkie, stage: Int = 2, seed: UInt64 = 3,
                     x: CGFloat = 300, grass: CGFloat = 650) -> LeashWalk {
        LeashWalk(x: x, facing: 1, grassX: grass, pointer: CGPoint(x: 350, y: 120),
                  at: 0, breed: breed, stage: stage, temperament: personality, seed: seed)
    }

    @MainActor static func main() throws {
        setbuf(stdout, nil)
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        print("Checking walk movement and activity timing...")
        try checkMotion()
        checkAttachmentAfterLanding()
        try checkStops()
        try checkBlueHeeler()
        for stage in 0...2 {
            print("Rendering all breeds at age stage \(stage)...")
            try renderSheet(stage: stage, to: output)
        }
        try renderAnimation(to: output)
        try renderGuidedWalk(to: output)
        print("PASS: all \(Breed.allCases.filter { $0 != .cat }.count) breeds × 3 ages; motion, bounds, reversals, pauses, stops, cleanup, ending, probabilities, 30/60/120 Hz.")
    }

    static func checkAttachmentAfterLanding() {
        let pointer = CGPoint(x: 488, y: 120)
        var walk = LeashWalk(x: 300, facing: 1, grassX: 450, pointer: pointer, at: 100,
                             breed: .yorkie, stage: 2, temperament: personality, waitingForGround: true)
        walk.advance(pointer: pointer, visible: visible, limits: limits, at: 101.2)
        precondition(walk.opacity == 0)
        if case .attaching = walk.stage {} else { preconditionFailure("Leash must begin attaching after landing.") }
        walk.advance(pointer: pointer, visible: visible, limits: limits, at: 101.45)
        precondition((0.45...0.55).contains(walk.opacity))
    }

    static func checkMotion() throws {
        for breed in Breed.allCases where breed != .cat {
            for age in 0...2 {
                var walk = make(breed, stage: age)
                var previous = walk.x
                var oldVelocity: CGFloat = 0
                for i in 1...600 {
                    let t = Double(i) / 60
                    let pointer = CGPoint(x: t < 4 ? 900 : 100, y: t < 6 ? 200 : 780)
                    walk.advance(pointer: pointer, visible: visible, limits: limits, at: t)
                    precondition(abs(walk.x - previous) <= walk.pace / 60 + 0.01, "teleport: \(breed)")
                    precondition(abs(walk.velocity - oldVelocity) <= 150.0 / 60 + 0.01, "acceleration: \(breed)")
                    precondition(limits.contains(walk.x))
                    previous = walk.x; oldVelocity = walk.velocity
                }
                let heightStart = walk.x
                for i in 601...840 {
                    walk.advance(pointer: CGPoint(x: walk.x, y: 790), visible: visible, limits: limits, at: Double(i) / 60)
                }
                precondition(abs(walk.x - heightStart) < 30, "moving cursor upward should not pull dog")
                for i in 841...1080 {
                    walk.advance(pointer: CGPoint(x: -800, y: 500), visible: visible, limits: limits, at: Double(i) / 60)
                }
                precondition(abs(walk.velocity) < 0.01, "off-display pointer must pause")
                walk.end()
                for i in 1081...1160 { walk.advance(pointer: .zero, visible: visible, limits: limits, at: Double(i) / 60) }
                precondition(walk.finished)
            }
        }
        var positions: [CGFloat] = []
        for hz in [30, 60, 120] {
            var walk = make(grass: 100)
            for i in 1...(hz * 7) {
                walk.advance(pointer: CGPoint(x: 950, y: 400), visible: visible, limits: limits, at: Double(i) / Double(hz))
            }
            positions.append(walk.x)
        }
        precondition((positions.max()! - positions.min()!) < 3, "frame-rate dependent motion")
        var offset = make(x: -700, grass: -400)
        let negative = CGRect(x: -1100, y: -300, width: 1100, height: 800)
        for i in 1...600 {
            offset.advance(pointer: CGPoint(x: -100, y: 200), visible: negative, limits: -1040 ... -60, at: Double(i) / 60)
            precondition((-1040 ... -60).contains(offset.x))
        }
    }

    static func checkStops() throws {
        var bathrooms = 0, digs = 0, digStops = 0, allStops = 0
        for seed in 1...250 {
            var walk = make(.dachshund, seed: UInt64(seed), grass: 300)
            var sawFirst = false, sawDig = false, sawBathroom = false
            var lastStop = -1.0
            for i in 1...5400 {
                let t = Double(i) / 30
                walk.advance(pointer: CGPoint(x: 310, y: 150), visible: visible, limits: limits, at: t)
                if case .stopping(let kind) = walk.stage {
                    if walk.stopStarted != lastStop {
                        allStops += 1
                        if kind == .dig { digStops += 1 }
                        lastStop = walk.stopStarted
                    }
                    if !sawFirst { precondition(kind == .sniff); sawFirst = true }
                    if kind == .dig { sawDig = true }
                    if kind == .bathroom { sawBathroom = true }
                    precondition(walk.velocity == 0 && abs(walk.x - 300) < 0.01)
                }
                if walk.wasteX != nil { walk.cleanUp(); precondition(walk.wasteX == nil) }
            }
            bathrooms += sawBathroom ? 1 : 0
            digs += sawDig ? 1 : 0
        }
        precondition((3...30).contains(bathrooms), "bathroom frequency: \(bathrooms)/250")
        precondition(digs < 245 && digs > 30 && digStops * 4 < allStops, "dig stops: \(digStops)/\(allStops)")
        print("Sampled 250 three-minute dachshund walks: \(bathrooms) bathroom walks, \(digs) with digging; \(digStops) digs among \(allStops) grass stops.")
        var walk = make(grass: 300)
        for i in 1...75 { walk.advance(pointer: CGPoint(x: 310, y: 120), visible: visible, limits: limits, at: Double(i) / 30) }
        guard case .stopping(.sniff) = walk.stage else { preconditionFailure("first grass stop") }
        walk.end()
        let end = walk.stopStarted + walk.stopDuration
        walk.advance(pointer: CGPoint(x: 1000, y: 700), visible: visible, limits: limits, at: 2.6)
        precondition(walk.motion != nil && !walk.finished, "End walk must finish current stop")
        for i in 80...250 { walk.advance(pointer: CGPoint(x: 310, y: 120), visible: visible, limits: limits, at: Double(i) / 30) }
        precondition(walk.finished && end <= 8)
        let reduced = GrassMotion(kind: .dig, elapsed: 1, duration: 3.7, reduced: true)
        precondition(reduced.scrape == 0)
    }

    static func checkBlueHeeler() throws {
        let breed = Breed.blueHeelerMix
        var pet = Pet()
        pet.chosenBreed = breed.rawValue
        let restored = try JSONDecoder().decode(Pet.self, from: JSONEncoder().encode(pet))
        precondition(restored.breed == breed)
        precondition(DogDetails(pet: restored).breed == breed.rawValue)
        precondition(DogDetails(pet: restored, supportsBlueHeelerMix: false).breed == Breed.mixed.rawValue)
        for stage in 0...2 {
            for look in DogLook.allCases {
                guard let dog = DogSprites.forPet(breed, stage: stage, look: look) else {
                    preconditionFailure("Missing Blue Heeler Mix sprites")
                }
                precondition(dog.silhouette(for: .idle)?.contains(dog.standingMouth) == true)
                precondition(dog.silhouette(for: .sniff)?.contains(dog.drinkingMuzzle) == true)
                precondition(dog.drawsCarriedBall && dog.carriedBallCenter != nil)
                precondition(DogSleepPose.weights(for: breed).allSatisfy { dog.sleepArt($0.pose) != nil })
                let points = (0..<24).map { Double($0) / 24 }
                precondition(points.allSatisfy { dog.walkingArt(cycle: $0) != nil })
                precondition(points.allSatisfy { dog.runningArt(at: $0) != nil })
                precondition((0..<breed.curlFrameCount).allSatisfy { dog.curlArt(step: $0) != nil })
                precondition(dog.tugArt(.bow, cycle: 0.3, fixedHeadFrom: dog.standingMouth.x) != nil)
                let yawn = dog.art(for: .idle, pose: .yawn, time: 1, bite: 0, phase: 0.5)
                precondition(DogSprites.Silhouette(yawn)?.bounds.maxY == dog.silhouette(for: .idle)?.bounds.maxY)
            }
        }
        print("Checked Blue Heeler Mix artwork, mouth anchors, and relay compatibility across ages and looks.")
    }

    @MainActor static func renderSheet(stage: Int, to output: URL) throws {
        let breeds = Breed.allCases.filter { $0 != .cat }
        let width = 980, height = breeds.count * 132 + 50
        let c = bitmap(width: width, height: height)
        c.setFillColor(NSColor(srgbRed: 0.97, green: 0.96, blue: 0.92, alpha: 1).cgColor)
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        for (j, title) in ["Loose leash / walk", "Lowered head / sniff", "Alternating paws / dig", "Bathroom crouch"].enumerated() {
            label(title, at: CGPoint(x: 130 + j * 210, y: height - 25))
        }
        for (i, breed) in breeds.enumerated() {
            let floor = CGFloat(height - 165 - i * 132)
            label(breed.name, at: CGPoint(x: 8, y: floor + 64))
            for j in 0..<4 {
                let center = CGFloat(215 + j * 210)
                let motion: GrassMotion? = j == 0 ? nil : GrassMotion(kind: j == 1 ? .sniff : j == 2 ? .dig : .bathroom,
                                                                    elapsed: 1.38, duration: 4.6, reduced: false)
                c.saveGState(); c.translateBy(x: center - 109, y: floor - 1)
                WalkGrassCanvas.paint(in: c, motion: motion, pawX: 126, facing: 1, waste: j == 3 ? CGPoint(x: 78, y: 13) : nil)
                c.restoreGState()
                renderDog(c, breed: breed, stage: stage, center: center, floor: floor, motion: motion,
                          walking: j == 0, cycle: 0.38, facing: 1, wardrobe: DogWardrobe())
                guard let sprites = DogSprites.forPet(breed, stage: stage) else { preconditionFailure("missing \(breed)") }
                let p = WalkDogArt.collar(mouth: sprites.standingMouth, lowered: sprites.drinkingMuzzle, amount: motion?.lowering ?? 0)
                let anchor = CGPoint(x: center + ((p.x - 7) / 2 - 48) * PuppyArt.spriteGrowth(for: breed, stage: stage),
                                     y: floor + 7 + (89 - (p.y - 8) / 2) * PuppyArt.spriteHeightGrowth(for: breed, stage: stage))
                WalkLeashCanvas.paint(in: c, anchor: anchor, hand: CGPoint(x: center - 68, y: floor + 103), opacity: 1)
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try write(c.makeImage()!, to: output.appendingPathComponent("walk-age-\(stage).png"))
    }

    @MainActor static func renderAnimation(to output: URL) throws {
        let breeds: [Breed] = [.yorkie, .italianGreyhound, .dachshund, .greatDane]
        let file = output.appendingPathComponent("leash-walk-motion.gif")
        let frames = 120
        let writer = CGImageDestinationCreateWithURL(file as CFURL, UTType.gif.identifier as CFString, frames, nil)!
        CGImageDestinationSetProperties(writer, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for f in 0..<frames {
            let t = Double(f) / 15
            let c = bitmap(width: 940, height: 430)
            c.setFillColor(NSColor(srgbRed: 0.97, green: 0.96, blue: 0.92, alpha: 1).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: 940, height: 430))
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
            for (j, breed) in breeds.enumerated() {
                let center = CGFloat(110 + j * 235)
                label(breed.name, at: CGPoint(x: Int(center - 65), y: 400))
                for row in 0..<3 {
                    let floor = CGFloat(275 - row * 123)
                    let kind: LeashWalk.Stop = row == 0 ? .sniff : row == 1 ? .dig : .bathroom
                    let motion = GrassMotion(kind: kind, elapsed: t.truncatingRemainder(dividingBy: 5), duration: 5, reduced: false)
                    c.saveGState(); c.translateBy(x: center - 109, y: floor - 1)
                    WalkGrassCanvas.paint(in: c, motion: motion, pawX: 126, facing: j % 2 == 0 ? 1 : -1,
                                          waste: kind == .bathroom && motion.elapsed > 2.5 ? CGPoint(x: 78, y: 13) : nil)
                    c.restoreGState()
                    renderDog(c, breed: breed, stage: 2, center: center, floor: floor, motion: motion,
                              walking: false, cycle: t, facing: j % 2 == 0 ? 1 : -1, wardrobe: DogWardrobe())
                }
            }
            NSGraphicsContext.restoreGraphicsState()
            if [0, 6, 18, 20, 21, 40, 65, 74].contains(f) {
                try write(c.makeImage()!, to: output.appendingPathComponent("motion-\(f).png"))
            }
            CGImageDestinationAddImage(writer, c.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.0 / 15]] as CFDictionary)
        }
        precondition(CGImageDestinationFinalize(writer))
    }

    @MainActor static func renderGuidedWalk(to output: URL) throws {
        let breeds: [Breed] = [.yorkie, .italianGreyhound, .dachshund, .greatDane]
        var walks = breeds.map { make($0, seed: 5, x: 150, grass: 330) }
        let writer = CGImageDestinationCreateWithURL(output.appendingPathComponent("guided-walk.gif") as CFURL,
                                                     UTType.gif.identifier as CFString, 270, nil)!
        CGImageDestinationSetProperties(writer, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for tick in 1...1080 {
            let t = Double(tick) / 60
            let pointer = CGPoint(x: t < 11 ? 410 : 110, y: 110)
            for i in walks.indices {
                if tick == 990 { walks[i].end() }
                walks[i].advance(pointer: pointer, visible: visible, limits: 60...460, at: t)
            }
            guard tick % 4 == 0 else { continue }
            let frame = tick / 4 - 1
            let c = bitmap(width: 540, height: 630)
            c.setFillColor(NSColor(srgbRed: 0.97, green: 0.96, blue: 0.92, alpha: 1).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: 540, height: 630))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
            for (i, breed) in breeds.enumerated() {
                let walk = walks[i]
                let floor = CGFloat(455 - i * 140)
                label(breed.name, at: CGPoint(x: 12, y: floor + 116))
                c.saveGState(); c.translateBy(x: walk.grassX - 109, y: floor - 1)
                WalkGrassCanvas.paint(in: c, motion: walk.motion,
                                      pawX: walk.x - walk.grassX + 109 + walk.facing * 17,
                                      facing: walk.facing, waste: nil, opacity: walk.opacity)
                c.restoreGState()
                renderDog(c, breed: breed, stage: 2, center: walk.x, floor: floor, motion: walk.motion,
                          walking: abs(walk.velocity) > 1, cycle: walk.cycle, facing: walk.facing,
                          wardrobe: DogWardrobe(), leashOpacity: walk.opacity)
                let sprites = DogSprites.forPet(breed, stage: 2)!
                let p = WalkDogArt.collar(mouth: sprites.standingMouth, lowered: sprites.drinkingMuzzle,
                                         amount: walk.motion?.lowering ?? 0)
                let anchor = CGPoint(x: walk.x + walk.facing * ((p.x - 7) / 2 - 48) * PuppyArt.spriteGrowth(for: breed, stage: 2),
                                     y: floor + 7 + (89 - (p.y - 8) / 2) * PuppyArt.spriteHeightGrowth(for: breed, stage: 2))
                WalkLeashCanvas.paint(in: c, anchor: anchor,
                                      hand: CGPoint(x: walk.hand.x, y: floor + walk.hand.y), opacity: walk.opacity)
            }
            NSGraphicsContext.restoreGraphicsState()
            if [4, 45, 90, 150, 168, 195, 240, 269].contains(frame) {
                try write(c.makeImage()!, to: output.appendingPathComponent("guided-\(frame).png"))
            }
            CGImageDestinationAddImage(writer, c.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.0 / 15]] as CFDictionary)
        }
        precondition(CGImageDestinationFinalize(writer))
    }

    static func renderDog(_ c: CGContext, breed: Breed, stage: Int, center: CGFloat, floor: CGFloat,
                          motion: GrassMotion?, walking: Bool, cycle: Double, facing: CGFloat, wardrobe: DogWardrobe, leashOpacity: CGFloat = 1) {
        c.saveGState()
        c.translateBy(x: center - 72, y: floor + 128); c.scaleBy(x: 1, y: -1)
        PuppyArt.draw(in: c, rect: CGRect(x: 0, y: 30, width: 144, height: 98), coat: 0, stage: stage,
                      pose: walking ? .walk : .idle, facing: facing, time: 2.7, phase: 0.5, visitor: false,
                      breed: breed, wardrobe: wardrobe, walkStep: cycle, leashOpacity: leashOpacity, grassMotion: motion)
        c.restoreGState()
    }
    static func bitmap(width: Int, height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
    static func label(_ text: String, at p: CGPoint) {
        (text as NSString).draw(at: p, withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium),
                                                       .foregroundColor: NSColor.darkGray])
    }
    static func write(_ image: CGImage, to url: URL) throws {
        let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(d, image, nil); precondition(CGImageDestinationFinalize(d))
    }
}
