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
    private let name: String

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
        self.name = name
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

    struct Silhouette {
        let bounds: CGRect
        let mask: CGImage
        private let alpha: Data

        init?(_ image: CGImage) {
            let width = image.width, height = image.height
            guard let rgba = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                       bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let pixels = rgba.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            rgba.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            var alpha = Data(count: width * height)
            var left = width, right = -1, top = height, bottom = -1
            alpha.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
                for y in 0..<height {
                    for x in 0..<width {
                        let opacity = pixels[(y * width + x) * 4 + 3]
                        buffer[y * width + x] = opacity
                        if opacity > 150 {
                            left = min(left, x)
                            right = max(right, x)
                            top = min(top, y)
                            bottom = max(bottom, y)
                        }
                    }
                }
            }
            var fabricMask = alpha
            fabricMask.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
                for i in 0..<(width * height) {
                    let opacity = Int(buffer[i])
                    guard opacity > 0 else { continue }
                    let offset = i * 4
                    let luma = (3 * Int(pixels[offset]) + 6 * Int(pixels[offset + 1]) + Int(pixels[offset + 2]))
                        * 255 / (10 * opacity)
                    // The darkest original outline survives the tint along the dog's back.
                    let ink = min(1, max(0, Double(luma - 56) / 31))
                    buffer[i] = UInt8((Double(opacity) * ink).rounded())
                }
            }
            guard right > left, bottom > top,
                  let provider = CGDataProvider(data: fabricMask as CFData),
                  let mask = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                                     bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                     bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                                     provider: provider, decode: nil, shouldInterpolate: false,
                                     intent: .defaultIntent) else { return nil }
            bounds = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
            self.mask = mask
            self.alpha = alpha
        }

        func contains(_ point: CGPoint) -> Bool {
            let x = Int(point.x.rounded()), y = Int(point.y.rounded())
            guard (0..<mask.width).contains(x), (0..<mask.height).contains(y) else { return false }
            return alpha[y * mask.width + x] > 155
        }
    }

    private static let silhouettes = atlases.mapValues { $0.frames.map(Silhouette.init) }

    func silhouette(for frame: Frame) -> Silhouette? { Self.silhouettes[name]?[frame.rawValue] ?? nil }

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
