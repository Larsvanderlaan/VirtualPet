import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

@main
struct ToyAudit {
    private static let breeds = Breed.allCases.filter { $0 != .cat }
    private static let reach = ToyGesture(dip: 1)

    @MainActor static func main() throws {
        try checkPreferences()
        let canvas = PuppyCanvas(frame: CGRect(x: 0, y: 0, width: 144,
                                                height: PuppyCanvas.artHeight + PuppyCanvas.headroom))
        checkContacts(on: canvas)
        checkWiggle()
        checkDragInteraction()
        if CommandLine.arguments.count == 2 {
            let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
            try renderPreviews(to: directory, canvas: canvas)
        }
    }

    private static func checkPreferences() throws {
        var pet = Pet()
        pet.chosenBreed = Breed.lab.rawValue
        pet.startingTraits = Temperament(social: 0.5, curious: 0.5, playful: 0.72)
        precondition(pet.favoriteToy == .tennisBall)
        pet.chosenBreed = Breed.mixed.rawValue
        pet.startingTraits = Temperament(social: 0.76, curious: 0.31, playful: 0.70)
        precondition(pet.favoriteToy == .rope)
        pet.chosenBreed = Breed.dachshund.rawValue
        pet.startingTraits = Temperament(social: 0.27, curious: 0.72, playful: 0.29)
        precondition(pet.favoriteToy == .plush)
        let saved = try JSONEncoder().encode(pet)
        let loaded = try JSONDecoder().decode(Pet.self, from: saved)
        precondition(loaded.favoriteToy == .plush)

        var favorite = ToyInterest(offeredAt: 0)
        var other = favorite
        precondition(!favorite.investigate(at: 1, affinity: 0.9, roll: 0))
        precondition(favorite.isNewOffer)
        precondition(favorite.investigate(at: 2, affinity: 0.9, roll: 0.88))
        precondition(!other.investigate(at: 2, affinity: 0.2, roll: 0.88, jitter: 0.5))
        precondition(!other.isNewOffer && (20...30).contains(other.nextCheck - 2))
        precondition(favorite.nextCheck > other.nextCheck)
        favorite.deferUntil(at: 5, affinity: 0.9, jitter: 0.5)
        other.deferUntil(at: 5, affinity: 0.2, jitter: 0.5)
        precondition(favorite.nextCheck < other.nextCheck)
        let second = favorite.nextCheck
        precondition(favorite.investigate(at: second, affinity: 0.9, roll: 0.65))
        let third = favorite.nextCheck
        precondition(!favorite.investigate(at: third, affinity: 0.9, roll: 0.65))
        print("Toy favorites survive saving and repeated solo play reduces interest.")
    }

    @MainActor private static func checkContacts(on canvas: PuppyCanvas) {
        var count = 0
        for breed in breeds {
            canvas.breed = breed
            for stage in 0...2 {
                canvas.stage = stage
                for look in DogLook.allCases {
                    canvas.dogLook = look
                    guard let layout = PuppyArt.toyMouthLayout(for: canvas) else {
                        preconditionFailure("Missing sprite for \(breed.name) at growth stage \(stage) with \(look.rawValue) look")
                    }
                    for toy in DogToy.allCases {
                        let grip = layout.desktopGrip(for: toy, gesture: reach)
                        let standing = layout.desktopGrip(for: toy, gesture: ToyGesture(held: true))
                        precondition(abs(grip.y - layout.contactHeight(for: toy)) < 0.5)
                        precondition(grip.x.isFinite && standing.y >= grip.y)
                        count += 1
                    }
                }
            }
        }
        print("Checked toy pickup geometry for \(count) breed, age, look, and toy combinations.")
    }

    private static func checkWiggle() {
        let dog = CGPoint(x: 120, y: 10)
        var wiggle = ToyWiggle()
        let near = CGPoint(x: 190, y: 30)
        let farther = CGPoint(x: 215, y: 32)
        let lifted = CGPoint(x: 210, y: 95)

        precondition(wiggle.update(to: near, near: dog, at: 1, ready: true, reduced: false) == .perk)
        precondition(wiggle.update(to: farther, near: dog, at: 1.18, ready: false, reduced: false) == nil)
        precondition(wiggle.update(to: near, near: dog, at: 1.45, ready: true, reduced: false) == .follow)
        precondition(wiggle.canFollow(near, near: dog, at: 1.55))
        precondition(!wiggle.canFollow(lifted, near: dog, at: 1.55))
        precondition(!wiggle.canFollow(near, near: dog, at: 2))
        precondition(wiggle.update(to: farther, near: dog, at: 2.1, ready: true, reduced: false) == nil)

        wiggle = ToyWiggle()
        precondition(wiggle.update(to: lifted, near: dog, at: 3, ready: true, reduced: false) == .perk)
        precondition(wiggle.update(to: CGPoint(x: 205, y: 94), near: dog, at: 3.4,
                                  ready: true, reduced: false) == nil)
        precondition(wiggle.update(to: near, near: dog, at: 4, ready: true, reduced: true) == nil)
        precondition(wiggle.update(to: farther, near: dog, at: 4.4, ready: true, reduced: true) == nil)
        print("Checked one ear perk and one short follow per gesture, with lift, pause, and Reduce Motion handling.")
    }

    @MainActor private static func checkDragInteraction() {
        let app = NSApplication.shared
        let playground = CGRect(x: 0, y: 0, width: 1024, height: 768)
        let floor = playground.minY + 3
        let toy = ToyWindow()
        var releases: [ToyRelease] = []
        let start = playground.midX
        toy.offer(.tennisBall, at: start, floor: floor, scale: 1, playground: playground,
                  onRelease: { releases.append($0) })
        guard let panel = app.windows.first(where: { $0 is NSPanel && $0.isVisible }) else {
            preconditionFailure("The desktop toy panel did not open")
        }
        func send(_ type: NSEvent.EventType, to point: CGPoint, at time: Double) {
            let event = NSEvent.mouseEvent(with: type, location: panel.convertPoint(fromScreen: point),
                                           modifierFlags: [], timestamp: time, windowNumber: panel.windowNumber,
                                           context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            panel.sendEvent(event)
        }
        func center() -> CGPoint { CGPoint(x: panel.frame.midX, y: panel.frame.midY) }

        let origin = center()
        send(.leftMouseDown, to: origin, at: 1)
        precondition(toy.isBeingDragged)
        send(.leftMouseUp, to: origin, at: 1.2)
        precondition(toy.isParked && center() == origin && releases.isEmpty)

        let farther = CGPoint(x: start + 90, y: origin.y + 38)
        send(.leftMouseDown, to: origin, at: 2)
        send(.leftMouseDragged, to: farther, at: 2.3)
        precondition(hypot(center().x - farther.x, center().y - farther.y) <= 1)
        precondition(toy.heldPosition == farther)
        send(.leftMouseUp, to: farther, at: 2.5)
        precondition(toy.stepDrop(at: 4, floor: floor, reduced: false))
        precondition(toy.isParked && releases.count == 1 && !releases[0].isFlick && toy.x == farther.x)

        let coalesced = CGPoint(x: start + 35, y: origin.y)
        send(.leftMouseDown, to: center(), at: 5)
        send(.leftMouseUp, to: coalesced, at: 5.5)
        precondition(toy.stepDrop(at: 7, floor: floor, reduced: false))
        precondition(toy.isParked && releases.count == 2 && abs(releases[1].point.x - coalesced.x) <= 1)

        toy.park(at: playground.minX + 60, floor: floor)
        let edge = center()
        send(.leftMouseDown, to: edge, at: 8)
        send(.leftMouseDragged, to: CGPoint(x: edge.x - 24, y: edge.y), at: 8.2)
        send(.leftMouseUp, to: CGPoint(x: edge.x - 24, y: edge.y), at: 8.3)
        precondition(toy.stepDrop(at: 10, floor: floor, reduced: false))
        precondition(toy.isParked && abs(center().x - edge.x) <= 1 && releases.count == 3 && !releases[2].isFlick)

        toy.park(at: start, floor: floor)
        send(.leftMouseDown, to: center(), at: 11)
        let flick = CGPoint(x: start + 85, y: origin.y)
        send(.leftMouseDragged, to: flick, at: 11.09)
        send(.leftMouseUp, to: flick, at: 11.12)
        precondition(releases.count == 4 && releases[3].isFlick && releases[3].landingX > flick.x)
        precondition(!toy.isParked && !toy.stepDrop(at: 11.7, floor: floor, reduced: false))
        precondition(center().x > flick.x && center().x < releases[3].landingX)
        precondition(toy.stepDrop(at: 12, floor: floor, reduced: false) && toy.isParked)

        toy.clear()
        precondition(!panel.isVisible)
        print("Checked toy clicks, drags outside the panel, coalesced releases, screen edges, and explicit removal.")
    }

    @MainActor private static func renderPreviews(to directory: URL, canvas: PuppyCanvas) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let groups = [Array(breeds.prefix(7)), Array(breeds.dropFirst(7))]
        let phases: [(label: String, pose: Pose, gesture: ToyGesture)] = [
            ("Reach", .idle, ToyGesture(dip: 0.6)),
            ("Grip", .idle, ToyGesture(dip: 1, held: true)),
            ("Lift", .idle, ToyGesture(dip: 0.5, held: true)),
            ("Shake", .idle, ToyGesture(shake: -8, held: true)),
            ("Carry", .walk, ToyGesture(held: true)),
            ("Wag", .excited, ToyGesture(held: true))
        ]
        let tileWidth = 148
        let tileHeight = 128
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let background = CGColor(red: 0.94, green: 0.95, blue: 0.93, alpha: 1)
        let font = CTFontCreateWithName("Helvetica" as CFString, 10, nil)
        canvas.dogLook = .classic

        for (page, group) in groups.enumerated() {
            let width = phases.count * tileWidth
            let height = group.count * tileHeight
            let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: colorSpace,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(background)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            for (row, breed) in group.enumerated() {
                let stage = row % 3
                let toy = DogToy.allCases[row % DogToy.allCases.count]
                canvas.breed = breed
                canvas.stage = stage
                let layout = PuppyArt.toyMouthLayout(for: canvas)!
                for (column, phase) in phases.enumerated() {
                    context.saveGState()
                    context.translateBy(x: CGFloat(column * tileWidth + 2), y: CGFloat(row * tileHeight))
                    let facing: CGFloat = phase.pose == .walk ? -1 : 1
                    PuppyArt.draw(in: context, rect: canvas.artBounds, coat: 0, stage: stage, pose: phase.pose,
                                  facing: facing, time: 7.6, phase: 0.38, visitor: false, breed: breed,
                                  walkStep: 0.32, playToy: toy, toyGesture: phase.gesture)
                    context.scaleBy(x: 1, y: -1)
                    if !phase.gesture.held {
                        let contact = layout.desktopGrip(for: toy, gesture: reach)
                        let point = CGPoint(x: canvas.artBounds.midX + contact.x, y: -canvas.artBounds.maxY + contact.y)
                        toy.draw(in: context, at: point, scale: layout.scale)
                    }
                    context.textPosition = CGPoint(x: 4, y: -21)
                    let title = column == 0 ? "\(breed.name) · \(phase.label)" : phase.label
                    let text = NSAttributedString(string: title, attributes: [
                        NSAttributedString.Key(kCTFontAttributeName as String): font,
                    ])
                    CTLineDraw(CTLineCreateWithAttributedString(text), context)
                    context.restoreGState()
                }
            }
            let target = directory.appendingPathComponent("toy-preview-\(page + 1).png")
            let writer = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil)!
            CGImageDestinationAddImage(writer, context.makeImage()!, nil)
            precondition(CGImageDestinationFinalize(writer))
        }
    }
}
