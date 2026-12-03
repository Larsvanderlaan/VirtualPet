import CoreGraphics
import Foundation
import ImageIO

struct DogSprites {
    enum Frame: Int {
        case idle, runReach, runGather, carry, stretch, bow, paw, sleep, sniff, roll
        case wagDown, wagHalfDown, wagCenter, wagHalfUp, wagUp
        case blinkStarting, blinkClosed, earFlick, mouthOpen
        case bowRest

        static let wag: [Self] = [.wagDown, .wagHalfDown, .wagCenter, .wagHalfUp, .wagUp]
    }

    static let tile = 192
    private let frames: [CGImage]
    private let name: String
    private let face: DogFace

    private static let expressiveFrames: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 16 * 1024 * 1024
        return cache
    }()

    private static let atlases: [String: Self] = {
        let sprites = Breed.allCases.filter { $0 != .cat }.flatMap { breed -> [Self] in
            let stages = breed == .yorkie ? [false] : [false, true]
            return stages.compactMap { Self(breed, puppy: $0) }
        }
        return Dictionary(uniqueKeysWithValues: sprites.map { ($0.name, $0) })
    }()

    private init?(_ breed: Breed, puppy: Bool) {
        let name = breed.rawValue + (puppy ? "-puppy" : "")
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "PetSprites"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil),
              atlas.width == 5 * Self.tile, atlas.height == 4 * Self.tile,
              let face = DogFace(breed: breed, puppy: puppy) else { return nil }
        self.name = name
        self.face = face
        let sourceFrames = (0...Frame.mouthOpen.rawValue).compactMap { index in
            atlas.cropping(to: CGRect(x: index % 5 * Self.tile, y: index / 5 * Self.tile,
                                      width: Self.tile, height: Self.tile))
        }
        guard sourceFrames.count == Frame.mouthOpen.rawValue + 1 else { return nil }
        let bow = sourceFrames[Frame.bow.rawValue]
        frames = sourceFrames + [DogFace.restingBow(bow) ?? bow]
    }

    static func forPet(_ breed: Breed, stage: Int) -> Self? {
        if stage <= 0, let puppy = atlases[breed.rawValue + "-puppy"] { return puppy }
        return atlases[breed.rawValue]
    }

    subscript(_ frame: Frame) -> CGImage { frames[frame.rawValue] }

    struct SleepArt {
        let pose: DogSleepPose
        let image: CGImage
        let silhouette: Silhouette?
    }

    private static let resting = atlases.mapValues { sprites -> [DogSleepPose: SleepArt] in
        guard let url = Bundle.main.url(forResource: sprites.name + "-rest", withExtension: "png", subdirectory: "PetSprites"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil),
              atlas.width == Self.tile * DogSleepPose.allCases.count, atlas.height == Self.tile else { return [:] }
        var poses: [DogSleepPose: SleepArt] = [:]
        for pose in DogSleepPose.allCases where pose != .looseCurl {
            let rect = CGRect(x: pose.rawValue * Self.tile, y: 0, width: Self.tile, height: Self.tile)
            if let image = atlas.cropping(to: rect), let silhouette = Silhouette(image) {
                poses[pose] = SleepArt(pose: pose, image: image, silhouette: silhouette)
            }
        }
        return poses
    }

    func sleepArt(_ pose: DogSleepPose) -> SleepArt? { Self.resting[name]?[pose] }

    var diningMuzzle: CGPoint { face.diningMuzzle }

    func art(for frame: Frame, pose: Pose, time: Double, bite: CGFloat) -> CGImage {
        let expression: DogExpression
        let opened: Bool
        switch pose {
        case .idle, .shy:
            expression = .neutral
            opened = false
        case .happy where name.hasPrefix(Breed.italianGreyhound.rawValue):
            guard frame != .blinkStarting && frame != .blinkClosed else { return self[frame] }
            expression = .happy
            opened = false
        case .pant:
            expression = .panting
            opened = time != 1 && sin(time * 9) > 0
        case .lonely:
            expression = .lonely
            opened = false
        case .sneeze where frame == .earFlick:
            expression = .startled
            opened = false
        case .eat, .chew:
            expression = .chewing
            opened = bite > 0.44
            if pose == .eat && !opened { return self[frame] }
        default:
            return self[frame]
        }
        let key = "\(name):\(frame.rawValue):\(expression.rawValue):\(opened)" as NSString
        if let image = Self.expressiveFrames.object(forKey: key) { return image }
        guard let image = face.draw(self[frame], expression: expression,
                                    headDown: pose == .eat, opened: opened) else { return self[frame] }
        Self.expressiveFrames.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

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
        case .idle, .shy, .happy: return idle(at: time, visitor: visitor)
        case .pant, .lonely, .chew: return .idle
        case .spin: return .idle
        case .run, .play, .carryRun, .boneRun, .tailChase:
            return sin(time * 22) >= 0 ? .runReach : .runGather
        case .walk:
            let step = Int(time * 12) % 4
            return [.idle, .runReach, .idle, .runGather][step]
        case .carry: return .carry
        case .stretch: return acting ? .stretch : .idle
        case .bow: return acting ? .bow : .idle
        case .tug, .mealDip: return .bow
        case .chewBone: return .bowRest
        case .sneeze:
            if (0.24...0.42).contains(phase) { return .mouthOpen }
            if (0.43...0.56).contains(phase) { return .bow }
            if (0.57...0.73).contains(phase) { return .earFlick }
            return .idle
        case .bark: return time != 1 && barkPulse(at: phase) > 0.17 ? .mouthOpen : .idle
        case .petting: return sin(time * 4) > 0.25 ? .blinkStarting : .blinkClosed
        case .bellyRub: return .roll
        case .paw: return acting ? .paw : .idle
        case .sleep, .loaf: return .sleep
        case .eat, .sniff: return .sniff
        case .roll: return acting ? .roll : .idle
        case .pounce: return .runReach
        }
    }

    static func barkPulse(at phase: Double) -> CGFloat {
        guard (0.07...0.45).contains(phase) else { return 0 }
        return CGFloat(sin(.pi * (phase - 0.07) / 0.38))
    }

    static func runningBallCenter(for breed: Breed, stage: Int, frame: Frame) -> CGPoint {
        // Ball centers in the right-facing 192-point sprites, measured from each mouth.
        let puppy = stage <= 0
        let centers: (reach: (CGFloat, CGFloat), gather: (CGFloat, CGFloat))
        switch breed {
        case .mixed: centers = puppy ? ((129, 139), (125, 136)) : ((140, 128), (133, 121))
        case .yorkie: centers = ((151, 115), (141, 108))
        case .goldenRetriever: centers = puppy ? ((137, 126), (135, 121)) : ((151, 107), (156, 104))
        case .italianGreyhound: centers = puppy ? ((151, 131), (146, 127)) : ((158, 111), (157, 102))
        case .lab: centers = puppy ? ((137, 129), (132, 127)) : ((153, 116), (144, 110))
        case .australianShepherd: centers = puppy ? ((137, 137), (126, 129)) : ((154, 120), (138, 115))
        case .sheepdog: centers = puppy ? ((140, 134), (135, 127)) : ((152, 112), (146, 107))
        case .corgi: centers = puppy ? ((135, 148), (124, 144)) : ((148, 139), (143, 135))
        case .pug: centers = puppy ? ((133, 142), (128, 138)) : ((146, 131), (136, 130))
        case .cat: return .zero
        }
        let (x, y) = frame == .runReach ? centers.reach : centers.gather
        return CGPoint(x: x / 2 - 48, y: 96 - y / 2)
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
        return .idle
    }
}
