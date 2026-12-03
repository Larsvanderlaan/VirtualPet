import CoreGraphics
import Foundation
import ImageIO

struct DogSprites {
    enum Frame: Int {
        case idle, runReach, runGather, carry, stretch, bow, paw, sleep, sniff, roll
        case wagDown, wagHalfDown, wagCenter, wagHalfUp, wagUp
        case blinkStarting, blinkClosed, earFlick, mouthOpen

        static let wag: [Self] = [.wagDown, .wagHalfDown, .wagCenter, .wagHalfUp, .wagUp]
    }

    static let tile = 192
    private let frames: [CGImage]

    private static let atlases: [String: Self] = {
        let names = Breed.allCases.filter { $0 != .cat }.flatMap { breed in
            breed == .yorkie ? [breed.rawValue] : [breed.rawValue, breed.rawValue + "-puppy"]
        }
        return Dictionary(uniqueKeysWithValues: names.compactMap { name in
            Self(name).map { (name, $0) }
        })
    }()

    private init?(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "PetSprites"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil),
              atlas.width == 5 * Self.tile, atlas.height == 4 * Self.tile else { return nil }
        frames = (0...Frame.mouthOpen.rawValue).compactMap { index in
            atlas.cropping(to: CGRect(x: index % 5 * Self.tile, y: index / 5 * Self.tile,
                                      width: Self.tile, height: Self.tile))
        }
        guard frames.count == Frame.mouthOpen.rawValue + 1 else { return nil }
    }

    static func forPet(_ breed: Breed, stage: Int) -> Self? {
        if stage <= 0, let puppy = atlases[breed.rawValue + "-puppy"] { return puppy }
        return atlases[breed.rawValue]
    }

    subscript(_ frame: Frame) -> CGImage { frames[frame.rawValue] }

    static func frame(for pose: Pose, time: Double, phase: Double, visitor: Bool) -> Frame {
        let acting = (0.16...0.86).contains(phase)
        switch pose {
        case .idle, .shy: return idle(at: time, visitor: visitor)
        case .spin: return .idle
        case .run, .play: return sin(time * 22) >= 0 ? .runReach : .runGather
        case .carry: return .carry
        case .stretch: return acting ? .stretch : .idle
        case .bow: return acting ? .bow : .idle
        case .tug: return .bow
        case .petting: return sin(time * 4) > 0.25 ? .blinkStarting : .blinkClosed
        case .bellyRub: return .roll
        case .paw: return acting ? .paw : .idle
        case .sleep, .loaf: return .sleep
        case .eat, .sniff: return .sniff
        case .roll: return acting ? .roll : .idle
        case .pounce: return .runReach
        }
    }

    private static func idle(at time: Double, visitor: Bool) -> Frame {
        // The desktop clock uses a fixed time for Reduce Motion.
        guard time != 1 else { return .idle }
        let moment = (time + (visitor ? 2.7 : 0)).truncatingRemainder(dividingBy: 8.4)
        let blink = min(abs(moment - 1.23), abs(moment - 5.51))
        if blink < 0.050 { return .blinkClosed }
        if blink < 0.105 { return .blinkStarting }
        if (2.0...3.85).contains(moment) {
            let progress = (moment - 2.0) / 1.85
            let wag = sin(progress * .pi * 6) * sin(progress * .pi)
            return Frame.wag[Int((2 + 2 * wag).rounded())]
        }
        if (6.02...6.16).contains(moment) { return .earFlick }
        if (6.8...7.35).contains(moment) { return .mouthOpen }
        return .idle
    }
}
