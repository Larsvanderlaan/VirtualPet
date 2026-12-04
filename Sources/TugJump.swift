import CoreGraphics
import Foundation

struct TugJump {
    static let duration = 0.56
    static let pushEnd: CGFloat = 0.20
    let phase: CGFloat

    var flight: CGFloat { max(0, (phase - Self.pushEnd) / (1 - Self.pushEnd)) }

    func stance(jumpHeight: CGFloat) -> TugStance {
        // The same rear contact point supports the crouch and the extension.
        // Body travel and lift start only after the dog has pushed off.
        let extensionAmount = Self.ease(phase / Self.pushEnd)
        let rise = extensionAmount * (1 - Self.ease(flight / 0.64))
        let recovery = Self.ease((flight - 0.43) / 0.57)
        return TugStance(lean: -0.17 * (1 - extensionAmount) + 0.13 * rise,
                         height: 0.82 + 0.18 * extensionAmount + 0.10 * rise,
                         lift: jumpHeight * 4 * flight * (1 - flight),
                         pitch: 0.36 * rise - 0.12 * sin(.pi * recovery),
                         plant: 1 - Self.ease(flight / 0.64),
                         jumpPhase: phase)
    }

    // Contact points in the right-facing 192-pixel bow sprites, before growth scaling.
    static func rearPaw(for breed: Breed, stage: Int) -> CGPoint {
        let puppy = stage <= 0
        let pixel: CGPoint
        if let paw = DogRedraw.landmarks(for: breed, stage: stage)?.bowRearPaw?.value {
            return CGPoint(x: paw.x / 2 - 48, y: 96 - paw.y / 2)
        }
        switch breed {
        case .mixed: pixel = puppy ? CGPoint(x: 45, y: 175) : CGPoint(x: 32, y: 174)
        case .yorkie: pixel = CGPoint(x: 37, y: 173)
        case .goldenRetriever: pixel = puppy ? CGPoint(x: 49, y: 173) : CGPoint(x: 40, y: 171)
        case .italianGreyhound: pixel = puppy ? CGPoint(x: 60, y: 175) : CGPoint(x: 42, y: 174)
        case .lab: pixel = puppy ? CGPoint(x: 52, y: 176) : CGPoint(x: 34, y: 175)
        case .australianShepherd, .blueHeelerMix, .borderCollie: pixel = puppy ? CGPoint(x: 52, y: 174) : CGPoint(x: 30, y: 172)
        case .sheepdog: pixel = puppy ? CGPoint(x: 38, y: 176) : CGPoint(x: 27, y: 175)
        case .corgi: pixel = puppy ? CGPoint(x: 45, y: 173) : CGPoint(x: 26, y: 171)
        case .pug: pixel = puppy ? CGPoint(x: 44, y: 175) : CGPoint(x: 20, y: 174)
        case .boxer: pixel = puppy ? CGPoint(x: 38, y: 173) : CGPoint(x: 34, y: 173)
        case .dachshund: pixel = puppy ? CGPoint(x: 51, y: 174) : CGPoint(x: 41, y: 174)
        case .mastiff: pixel = puppy ? CGPoint(x: 42, y: 175) : CGPoint(x: 30, y: 174)
        case .greatDane: pixel = puppy ? CGPoint(x: 32, y: 174) : CGPoint(x: 22, y: 173)
        case .borzoi: pixel = puppy ? CGPoint(x: 47, y: 176) : CGPoint(x: 33, y: 176)
        case .cat: return CGPoint(x: 0, y: TugStance.pawLine)
        }
        return CGPoint(x: pixel.x / 2 - 48, y: 96 - pixel.y / 2)
    }

    private static func ease(_ value: CGFloat) -> CGFloat {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }

    func sprite(bow: CGImage, gait: DogGait, rearPaw: CGPoint, muzzle: CGPoint) -> CGImage? {
        let push = Self.ease(phase / Self.pushEnd) * (1 - Self.ease(flight / 0.44))
        let trail = Self.ease(flight / 0.18) * (1 - Self.ease(flight / 0.62))
        let tuck = Self.ease((flight - 0.15) / 0.43) * (1 - Self.ease((flight - 0.64) / 0.36))
        let reachToLand = Self.ease((flight - 0.58) / 0.28) * (1 - Self.ease((flight - 0.89) / 0.11))
        let foreShift = CGFloat(gait.reach) * (0.62 * push - 0.92 * tuck + 0.52 * reachToLand)
        let foreLift = CGFloat(gait.lift) * (0.52 * push + 1.24 * tuck)
        let rearShift = CGFloat(gait.reach) * (-0.92 * trail + 0.63 * tuck)
        let rearLift = CGFloat(gait.lift) * (0.25 * trail + 1.05 * tuck)

        let size = bow.width
        let rect = CGRect(x: 0, y: 0, width: size, height: bow.height)
        func bitmap() -> CGContext? {
            CGContext(data: nil, width: size, height: bow.height, bitsPerComponent: 8, bytesPerRow: size * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let source = bitmap(), let output = bitmap(),
              let pixels = source.data?.assumingMemoryBound(to: UInt8.self),
              let result = output.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        source.draw(bow, in: rect)
        result.update(from: pixels, count: size * bow.height * 4)

        let heel = (rearPaw.x + 48) * 2
        let rearRoot = CGFloat(192) - rearPaw.y * 2 - min(30, CGFloat(gait.legDepth) * 0.62)
        let frontRoot = max(134, muzzle.y + 11)
        let frontAmount = (0..<size).map { Self.ease((CGFloat($0) - heel - 28) / 30) }
        // Only the lower legs deform. Keep the illustrated jaw and the rope anchor registered.
        for y in Int(min(rearRoot, frontRoot))..<bow.height {
            let rearBend = Self.ease((CGFloat(y) - rearRoot) / (192 - rearPaw.y * 2 - rearRoot))
            let frontBend = Self.ease((CGFloat(y) - frontRoot) / max(9, 176 - frontRoot))
            for x in 0..<size {
                let front = frontAmount[x] * frontBend
                let rear = (1 - frontAmount[x]) * rearBend
                guard front + rear > 0 else { continue }
                let fromX = CGFloat(x) - foreShift * front - rearShift * rear
                let fromY = CGFloat(y) + foreLift * front + rearLift * rear
                let dest = (y * size + x) * 4
                guard fromX >= 0, fromY >= 0, fromX < CGFloat(size - 1), fromY < CGFloat(bow.height - 1) else {
                    for channel in 0..<4 { result[dest + channel] = 0 }
                    continue
                }
                let left = Int(fromX), top = Int(fromY)
                let dx = fromX - CGFloat(left), dy = fromY - CGFloat(top)
                let first = (top * size + left) * 4
                let second = first + size * 4
                for channel in 0..<4 {
                    let i = first + channel, j = second + channel
                    let upper = CGFloat(pixels[i]) * (1 - dx) + CGFloat(pixels[i + 4]) * dx
                    let lower = CGFloat(pixels[j]) * (1 - dx) + CGFloat(pixels[j + 4]) * dx
                    result[dest + channel] = UInt8(clamping: Int((upper * (1 - dy) + lower * dy).rounded()))
                }
            }
        }
        return output.makeImage()
    }
}
