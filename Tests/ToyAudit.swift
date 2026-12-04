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
