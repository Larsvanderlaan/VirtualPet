import CoreGraphics
import Foundation

struct DogTailChase {
    // A glance, a planted turn, then two braking beats before standing still.
    let curl: CGFloat
    let yaw: CGFloat
    let stride: Double
    let stepping: CGFloat
    let offset: CGPoint
    let radius: CGFloat
    private let turnWidthSquared: CGFloat

    private struct Style {
        let radius: CGFloat
        let bend: CGFloat
        let duration: Double
        let strides: Double

        init(_ radius: CGFloat, _ bend: CGFloat, _ duration: Double, _ strides: Double) {
            self.radius = radius
            self.bend = bend
            self.duration = duration
            self.strides = strides
        }
    }

    private static func style(for breed: Breed) -> Style {
        switch breed {
        case .yorkie: return Style(10, 0.89, 2.25, 2.15)
        case .pug: return Style(9, 0.78, 2.45, 2)
        case .corgi: return Style(13, 0.78, 2.55, 2.25)
        case .dachshund: return Style(17, 0.75, 2.85, 2.6)
        case .italianGreyhound: return Style(13, 1.16, 2.28, 1.9)
        case .australianShepherd: return Style(13, 1.05, 2.33, 2)
        case .borderCollie: return Style(15, 0.62, 2.35, 2.0)
        case .blueHeelerMix: return Style(13, 1.08, 2.39, 2.1)
        case .boxer: return Style(14, 0.92, 2.45, 2)
        case .mixed: return Style(13, 0.98, 2.48, 2)
        case .goldenRetriever: return Style(16, 1.02, 2.62, 1.9)
        case .lab: return Style(16, 1.02, 2.66, 1.9)
        case .sheepdog: return Style(16, 0.96, 2.74, 2)
        case .mastiff: return Style(18, 0.86, 3.06, 1.85)
        case .greatDane: return Style(21, 1.20, 2.91, 1.75)
        case .borzoi: return Style(20, 1.11, 2.78, 1.84)
        case .cat: return Style(0, 0, 0, 0)
        }
    }

    static func duration(for breed: Breed, stage: Int) -> Double {
        style(for: breed).duration * (stage <= 0 ? 0.92 : 1)
    }

    // Chance conditional on the existing surprise timer. Even a very playful
    // puppy spends most of its idle surprises doing something else.
    static func chance(breed: Breed, stage: Int, playful: Double) -> Double {
        let youth = stage <= 0 ? 0.10 : stage == 1 ? 0.04 : 0
        return min(0.48, (0.06 + 0.23 * playful + youth) * breed.temperament.chasing)
    }

    init(breed: Breed, phase: Double) {
        let style = Self.style(for: breed)
        let turn = Self.ease((phase - 0.22) / 0.63)
        let angle = CGFloat(turn * 2 * .pi)
        yaw = cos(angle)
        radius = style.radius
        // Keep the Collie's ruff and long head readable at the side of the turn.
        turnWidthSquared = breed == .borderCollie ? 0.16 : 0.075
        curl = style.bend * Self.envelope(phase, start: 0.01, peak: 0.20, release: 0.76, end: 1)
        stepping = Self.envelope(phase, start: 0.16, peak: 0.31, release: 0.77, end: 0.94)
        stride = turn * style.strides
        // The feet follow a small ellipse on the floor. Fractional vertical
        // movement here is depth on the desktop, independent of paw lift.
        offset = CGPoint(x: sin(angle) * radius, y: (1 - yaw) * -radius * 0.16)
    }

    var width: CGFloat { sqrt(turnWidthSquared + (1 - turnWidthSquared) * yaw * yaw) }
    var nearSide: CGFloat { CGFloat(Self.ease(Double((yaw + 0.15) / 0.30))) }

    private static func ease(_ value: Double) -> Double {
        let t = max(0, min(1, value))
        return t * t * (3 - 2 * t)
    }

    private static func envelope(_ phase: Double, start: Double, peak: Double,
                                 release: Double, end: Double) -> CGFloat {
        CGFloat(ease((phase - start) / (peak - start)) * ease((end - phase) / (end - release)))
    }
}

extension DogTailChase {
    /// Curl the neck toward the inside of the turn using the illustrated
    /// muzzle as a landmark. Leave the legs and rear silhouette in the gait's
    /// coordinates so the shoulders can turn without dragging the paw line.
    func sprite(standing: CGImage, walking: CGImage?, muzzle: CGPoint) -> CGImage? {
        let size = standing.width
        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        func bitmap() -> CGContext? {
            CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let source = bitmap(), let output = bitmap(),
              let pixels = source.data?.assumingMemoryBound(to: UInt8.self),
              let result = output.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let walkBlend = CGFloat(Self.ease(Double((stepping - 0.45) / 0.55)))
        if let walking, walkBlend > 0 {
            source.setAlpha(1 - walkBlend)
            source.draw(standing, in: rect)
            source.setBlendMode(.plusLighter)
            source.setAlpha(walkBlend)
            source.draw(walking, in: rect)
        } else {
            source.draw(standing, in: rect)
        }

        let chest = min(Double(size - 24), Double(muzzle.y) + 29)
        let shoulder = Double(muzzle.x) - 57
        let reach = Double(curl)
        // At the narrowest angle the muzzle tucks in toward the shoulder.
        let inward = Self.ease(Double(1 - abs(yaw) / 0.55))
        let sweep = 25 + 10 * inward
        let shoulders = (0..<size).map { Self.ease((Double($0) - shoulder) / 39) }
        result.update(from: pixels, count: size * size * 4)
        for y in 0..<Int(chest.rounded(.up)) {
            let head = Self.ease((chest - Double(y)) / 37) * reach
            for x in 0..<size where shoulders[x] > 0 {
                let bend = head * shoulders[x]
                let srcX = Double(x) + sweep * bend
                let srcY = Double(y) - (5 + 0.12 * max(0, Double(x) - shoulder)) * bend
                let out = (y * size + x) * 4
                guard srcX >= 0, srcY >= 0, srcX < Double(size - 1), srcY < Double(size - 1) else {
                    for channel in 0..<4 { result[out + channel] = 0 }
                    continue
                }
                let left = Int(srcX)
                let top = Int(srcY)
                let horizontal = srcX - Double(left)
                let vertical = srcY - Double(top)
                let first = (top * size + left) * 4
                let second = first + size * 4
                for channel in 0..<4 {
                    let i = first + channel
                    let j = second + channel
                    let upper = Double(pixels[i]) * (1 - horizontal) + Double(pixels[i + 4]) * horizontal
                    let lower = Double(pixels[j]) * (1 - horizontal) + Double(pixels[j + 4]) * horizontal
                    result[out + channel] = UInt8(clamping: Int((upper * (1 - vertical) + lower * vertical).rounded()))
                }
            }
        }
        return output.makeImage()
    }
}
