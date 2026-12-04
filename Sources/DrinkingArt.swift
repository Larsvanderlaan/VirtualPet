import CoreGraphics
import Foundation

struct DrinkingMotion {
    let lowering: CGFloat
    let tongue: CGFloat
    let contactAge: Double

    init(elapsed: Double, breed: Breed, reduced: Bool = false) {
        let beat = Self.lapInterval(for: breed)
        let first = 0.54
        let firstEnd = first + 5 * beat
        let second = firstEnd + 0.55
        let finish = second + 4 * beat
        if reduced {
            lowering = (first..<finish).contains(elapsed) ? 1 : 0
            tongue = 0
            contactAge = .infinity
            return
        }

        let start = Self.ease(elapsed / 0.50)
        let finishLift = Self.ease((Self.duration(for: breed) - elapsed) / 0.49)
        let swallow = min(Self.ease((elapsed - firstEnd) / 0.22), Self.ease((second - elapsed) / 0.23))
        lowering = CGFloat(min(start, finishLift) - 0.23 * swallow)

        let boutStart = elapsed >= second ? second : first
        let count = elapsed >= second ? 4 : 5
        let progress = (elapsed - boutStart) / beat
        let part = progress - floor(progress)
        let lap = min(Self.ease((part - 0.04) / 0.36), Self.ease((0.91 - part) / 0.37))
        tongue = (0..<Double(count)).contains(progress) ? CGFloat(lap) : 0
        // The tongue reaches the surface at 40 percent of each lap and stays there briefly.
        let contact = floor(progress - 0.40)
        if contact >= 0 {
            contactAge = elapsed - (boutStart + (min(contact, Double(count - 1)) + 0.40) * beat)
        } else if elapsed >= second {
            contactAge = elapsed - (first + 4.40 * beat)
        } else {
            contactAge = .infinity
        }
    }

    static func duration(for breed: Breed) -> Double { 1.62 + 9 * lapInterval(for: breed) }

    private static func lapInterval(for breed: Breed) -> Double {
        switch breed {
        case .yorkie, .corgi, .dachshund: return 0.23
        case .pug, .boxer: return 0.25
        case .mastiff, .greatDane, .sheepdog: return 0.29
        default: return 0.26
        }
    }

    private static func ease(_ value: Double) -> Double {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }
}

struct DiningBowlLayout {
    static let surface: CGFloat = 11.5
    let scale: CGFloat
    let forward: CGFloat
    let mouthRow: CGFloat
    let tongueLength: CGFloat

    init(muzzle: CGPoint, contents: DishContents, artScale: CGFloat, growth: CGFloat, heightGrowth: CGFloat) {
        scale = min(1.18, max(0.66, 0.88 * growth * artScale))
        let mouthGap = (contents == .water ? 3.7 : 2.8) * scale
        let raisedHeight = Self.surface * scale + mouthGap
        // Match drawDog's floor inset, standing offset, and row-178 paw anchor.
        mouthRow = 2 * (89 - (raisedHeight / artScale - 7) / heightGrowth)
        forward = (muzzle.x / 2 - 48) * growth * artScale + (contents == .water ? 2.5 : 1.5) * scale
        tongueLength = mouthGap / (heightGrowth * artScale)
    }
}

enum DrinkingArt {
    // The mouth is lower and slightly behind the nose in the head-down art.
    static func muzzle(for breed: Breed, puppy: Bool) -> CGPoint {
        let location: (Int, Int)
        switch breed {
        case .mixed: location = puppy ? (157, 174) : (175, 174)
        case .yorkie: location = (148, 173)
        case .goldenRetriever: location = puppy ? (162, 174) : (175, 172)
        case .italianGreyhound: location = puppy ? (151, 173) : (159, 175)
        case .lab: location = puppy ? (151, 174) : (177, 175)
        case .australianShepherd: location = puppy ? (142, 175) : (157, 174)
        case .sheepdog: location = puppy ? (157, 174) : (169, 174)
        case .corgi: location = puppy ? (145, 174) : (168, 175)
        case .pug: location = puppy ? (146, 175) : (170, 175)
        case .boxer: location = puppy ? (149, 175) : (157, 175)
        case .dachshund: location = puppy ? (148, 174) : (162, 174)
        case .mastiff: location = puppy ? (158, 174) : (177, 175)
        case .greatDane: location = puppy ? (167, 174) : (177, 173)
        case .blueHeelerMix, .borzoi, .borderCollie, .cat: location = (0, 0)
        }
        return CGPoint(x: location.0, y: location.1)
    }

    static func lowering(_ standing: CGImage, from start: CGPoint, to lowered: CGImage, from end: CGPoint,
                         mouthRow: CGFloat, mouthX: CGFloat? = nil, amount: CGFloat,
                         plantsPaws: Bool = false) -> CGImage? {
        let size = DogSprites.tile
        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        let color = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        func buffer() -> CGContext? {
            CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 4 * size,
                      space: color, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let canvas = buffer(), let original = buffer(), let dipped = buffer(),
              let target = canvas.data?.assumingMemoryBound(to: UInt8.self),
              let up = original.data?.assumingMemoryBound(to: UInt8.self),
              let down = dipped.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        original.draw(standing, in: bounds)
        dipped.draw(lowered, in: bounds)
        let mouth = CGPoint(x: start.x + ((mouthX ?? end.x) - start.x) * amount,
                            y: start.y + (mouthRow - start.y) * amount)
        // Align the two heads as they change poses. The warp tapers toward the shoulders.
        func weight(at x: Int) -> CGFloat {
            let t = min(1, max(0, (CGFloat(x) - mouth.x + 58) / 42))
            return t * t * (3 - 2 * t)
        }
        // Interpolate the outlines before coloring them. Cross-fading alpha draws
        // both sets of paws and ears when two poses have different silhouettes.
        let morphing = amount < 1
        let uprightOutline = morphing ? outline(of: up, size: size) : []
        let dippedOutline = morphing ? outline(of: down, size: size) : []
        for x in 0..<size {
            let blend = weight(at: x)
            let behindMuzzle = min(1, max(0, (mouth.x - CGFloat(x) - 22) / 23))
            let plant = plantsPaws ? 2.4 * amount * (1 - amount) * behindMuzzle : 0
            let upX = CGFloat(x) - blend * (mouth.x - start.x)
            let downX = CGFloat(x) - blend * (mouth.x - end.x)
            let upShift = blend * (mouth.y - start.y)
            let downShift = blend * (mouth.y - end.y)
            let abovePaws = CGFloat(x) < mouth.x - 20
            for y in 0..<size {
                let row = CGFloat(y)
                let from = Samples(x: upX, y: sourceRow(row, at: start.y, shift: upShift, plantPaws: abovePaws),
                                   size: size)
                let to = Samples(x: downX, y: sourceRow(row, at: end.y, shift: downShift, plantPaws: abovePaws),
                                 size: size)
                let offset = (y * size + x) * 4
                if !morphing {
                    for channel in 0..<4 {
                        target[offset + channel] = UInt8(to?.pixel(down, channel: channel) ?? 0)
                    }
                    continue
                }
                // Hold the paws near their starting positions during the transition.
                let nearPaws = min(1, max(0, (row - 164) / 12))
                let poseMix = amount * (1 - plant * nearPaws)
                let upDistance = from?.distance(uprightOutline) ?? -Float(size)
                let downDistance = to?.distance(dippedOutline) ?? -Float(size)
                let edge = CGFloat(upDistance) * (1 - poseMix) + CGFloat(downDistance) * poseMix
                let opacity = min(1, max(0, (1 + edge) / 2))
                guard opacity > 0 else { continue }
                let upAlpha = (from?.pixel(up, channel: 3) ?? 0) * (1 - poseMix)
                let downAlpha = (to?.pixel(down, channel: 3) ?? 0) * poseMix
                let combined = upAlpha + downAlpha
                guard combined > 0 else { continue }
                let correction = 255 * opacity / combined
                for channel in 0..<3 {
                    let value = (from?.pixel(up, channel: channel) ?? 0) * (1 - poseMix)
                        + (to?.pixel(down, channel: channel) ?? 0) * poseMix
                    target[offset + channel] = UInt8(min(255, (value * correction).rounded()))
                }
                target[offset + 3] = UInt8((255 * opacity).rounded())
            }
        }
        return canvas.makeImage()
    }

    private static func sourceRow(_ row: CGFloat, at muzzle: CGFloat, shift: CGFloat, plantPaws: Bool) -> CGFloat {
        let pawLine: CGFloat = 178
        let movedMuzzle = muzzle + shift
        guard plantPaws, row > movedMuzzle, muzzle < pawLine, movedMuzzle < pawLine - 1 else { return row - shift }
        return muzzle + (row - movedMuzzle) * (pawLine - muzzle) / (pawLine - movedMuzzle)
    }

    private struct Samples {
        let top: Int
        let stride: Int
        let across: CGFloat
        let down: CGFloat

        init?(x: CGFloat, y: CGFloat, size: Int) {
            guard x >= 0, x < CGFloat(size - 1), y >= 0, y < CGFloat(size - 1) else { return nil }
            top = Int(y) * size + Int(x)
            stride = size
            across = x - CGFloat(Int(x))
            down = y - CGFloat(Int(y))
        }

        func pixel(_ bytes: UnsafePointer<UInt8>, channel: Int) -> CGFloat {
            let index = top * 4 + channel
            let bottom = index + stride * 4
            return interpolate(CGFloat(bytes[index]), CGFloat(bytes[index + 4]),
                               CGFloat(bytes[bottom]), CGFloat(bytes[bottom + 4]))
        }

        func distance(_ field: [Float]) -> Float {
            Float(interpolate(CGFloat(field[top]), CGFloat(field[top + 1]),
                              CGFloat(field[top + stride]), CGFloat(field[top + stride + 1])))
        }

        private func interpolate(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
            (a * (1 - across) + b * across) * (1 - down) + (c * (1 - across) + d * across) * down
        }
    }

    private static func outline(of bytes: UnsafePointer<UInt8>, size: Int) -> [Float] {
        let stride = size + 2
        let maximum = Float(size * 2)
        var inside = Array(repeating: maximum, count: stride * stride)
        var outside = Array(repeating: Float(0), count: stride * stride)
        for y in 0..<size {
            for x in 0..<size where bytes[(y * size + x) * 4 + 3] >= 128 {
                let i = (y + 1) * stride + x + 1
                inside[i] = 0
                outside[i] = maximum
            }
        }
        func scan(_ field: inout [Float], from first: Int, through last: Int, step: Int) {
            let previousRow = stride * step
            for y in Swift.stride(from: first, through: last, by: step) {
                for x in Swift.stride(from: first, through: last, by: step) {
                    let i = y * stride + x
                    field[i] = min(field[i], field[i - step] + 1, field[i - previousRow] + 1,
                                   field[i - previousRow - 1] + 1.414, field[i - previousRow + 1] + 1.414)
                }
            }
        }
        scan(&inside, from: 1, through: size, step: 1)
        scan(&inside, from: size, through: 1, step: -1)
        scan(&outside, from: 1, through: size, step: 1)
        scan(&outside, from: size, through: 1, step: -1)
        var result = [Float]()
        result.reserveCapacity(size * size)
        for y in 1...size {
            for x in 1...size {
                let i = y * stride + x
                let edge = outside[i] - inside[i]
                result.append(edge > 0 ? edge - 0.5 : edge + 0.5)
            }
        }
        return result
    }

    static func drawTongue(in context: CGContext, breed: Breed, at root: CGPoint,
                           length: CGFloat, amount: CGFloat) {
        guard amount > 0.08 else { return }
        let shortMuzzle = breed == .pug || breed == .boxer || breed == .mastiff
        let width: CGFloat = shortMuzzle ? 2.1 : breed == .italianGreyhound || breed == .yorkie ? 1.25 : 1.65
        let reach = length * amount
        let forward = min(3.4, length * 0.70) * amount
        let tip = CGPoint(x: root.x + forward, y: root.y - reach)
        let tongue = CGMutablePath()
        tongue.move(to: CGPoint(x: root.x - width, y: root.y + 1.1))
        tongue.addQuadCurve(to: CGPoint(x: tip.x - 0.5, y: tip.y),
                            control: CGPoint(x: root.x - width * 0.6, y: tip.y - 0.1))
        tongue.addQuadCurve(to: CGPoint(x: tip.x + width * 0.65, y: tip.y + 0.7),
                            control: CGPoint(x: tip.x + 0.8, y: tip.y - 0.2))
        tongue.addQuadCurve(to: CGPoint(x: root.x + width * 0.25, y: root.y + 1.1),
                            control: CGPoint(x: tip.x + width * 0.6, y: root.y - reach * 0.28))
        tongue.closeSubpath()
        context.addPath(tongue)
        context.setFillColor(CGColor(red: 0.77, green: 0.43, blue: 0.46, alpha: 1))
        context.setStrokeColor(CGColor(red: 0.35, green: 0.19, blue: 0.18, alpha: 1))
        context.setLineWidth(0.44)
        context.setLineJoin(.round)
        context.drawPath(using: .fillStroke)
    }
}
