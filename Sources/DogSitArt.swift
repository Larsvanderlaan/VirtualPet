import CoreGraphics
import Foundation

struct DogSitArt {
    // Trace the chest where the raised foreleg joins the existing seated artwork.
    // Points use right-facing sprite coordinates, with the origin at the top left.
    struct Fit {
        let shoulder: CGPoint
        let chest: CGPoint
        let leg: CGPoint
        let muzzle: CGPoint

        init(_ sx: CGFloat, _ sy: CGFloat, _ cx: CGFloat, _ cy: CGFloat,
             _ lx: CGFloat, _ ly: CGFloat, _ mx: CGFloat, _ my: CGFloat) {
            shoulder = CGPoint(x: sx, y: sy)
            chest = CGPoint(x: cx, y: cy)
            leg = CGPoint(x: lx, y: ly)
            muzzle = CGPoint(x: mx, y: my)
        }
    }

    static func fit(for breed: Breed, puppy: Bool) -> Fit? {
        switch breed {
        case .australianShepherd:
            return puppy ? Fit(124, 130, 120, 140, 114, 152, 127, 108)
                : Fit(136, 105, 132, 119, 119, 144, 141, 74)
        case .blueHeelerMix:
            return puppy ? Fit(125, 109, 122, 126, 115, 146, 127, 96)
                : Fit(124, 105, 122, 122, 115, 138, 132, 89)
        case .borderCollie:
            return puppy ? Fit(125, 131, 124, 145, 117, 154, 129, 120)
                : Fit(132, 111, 130, 126, 123, 147, 135, 91)
        case .borzoi:
            return puppy ? Fit(119, 106, 117, 122, 111, 145, 132, 94)
                : Fit(123, 98, 120, 118, 115, 141, 141, 66)
        case .boxer:
            return puppy ? Fit(118, 118, 114, 131, 110, 146, 133, 98)
                : Fit(135, 60, 123, 96, 111, 129, 123, 62)
        case .corgi:
            return puppy ? Fit(125, 131, 123, 144, 115, 160, 135, 113)
                : Fit(140, 114, 136, 136, 120, 158, 153, 83)
        case .dachshund:
            return puppy ? Fit(122, 129, 121, 144, 117, 154, 134, 110)
                : Fit(129, 119, 128, 132, 119, 154, 143, 96)
        case .goldenRetriever:
            return puppy ? Fit(132, 120, 130, 135, 123, 153, 143, 94)
                : Fit(147, 106, 143, 123, 130, 147, 153, 69)
        case .greatDane:
            return puppy ? Fit(131, 109, 129, 125, 125, 143, 143, 84)
                : Fit(137, 98, 132, 118, 124, 135, 149, 65)
        case .italianGreyhound:
            return puppy ? Fit(114, 124, 110, 138, 108, 154, 125, 113)
                : Fit(116, 102, 114, 119, 107, 138, 131, 74)
        case .lab:
            return puppy ? Fit(129, 121, 127, 136, 121, 150, 137, 109)
                : Fit(142, 98, 139, 116, 132, 140, 150, 70)
        case .mastiff:
            return puppy ? Fit(131, 119, 128, 138, 124, 153, 142, 97)
                : Fit(140, 99, 136, 123, 130, 144, 150, 73)
        case .mixed:
            return puppy ? Fit(125, 115, 123, 132, 116, 150, 139, 99)
                : Fit(136, 103, 133, 122, 124, 146, 151, 76)
        case .pug:
            return puppy ? Fit(125, 120, 122, 135, 119, 149, 135, 103)
                : Fit(131, 101, 128, 123, 125, 142, 143, 75)
        case .sheepdog:
            return puppy ? Fit(137, 108, 134, 131, 127, 150, 150, 94)
                : Fit(147, 99, 146, 124, 139, 148, 163, 74)
        case .yorkie:
            return Fit(140, 105, 127, 122, 119, 149, 151, 99)
        case .cat:
            return nil
        }
    }

    static func seated(from raisedPaw: CGImage, fit: Fit) -> CGImage? {
        guard let context = bitmap(for: raisedPaw) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: raisedPaw.width, height: raisedPaw.height)
        let edge = CGMutablePath()
        let shoulder = fit.shoulder
        let leg = fit.leg
        edge.move(to: CGPoint(x: rect.maxX, y: shoulder.y - 5))
        edge.addQuadCurve(to: shoulder, control: CGPoint(x: shoulder.x + 4, y: shoulder.y - 5))
        edge.addCurve(to: leg,
                      control1: CGPoint(x: fit.chest.x + 3, y: fit.chest.y - 8),
                      control2: CGPoint(x: fit.chest.x - 2, y: fit.chest.y + 6))
        edge.addQuadCurve(to: CGPoint(x: rect.maxX, y: leg.y + 5),
                          control: CGPoint(x: leg.x + 8, y: leg.y + 5))
        let mask = CGMutablePath()
        mask.addPath(edge)
        for point in [CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: 0, y: rect.maxY),
                      .zero, CGPoint(x: rect.maxX, y: 0)] {
            mask.addLine(to: point)
        }
        mask.closeSubpath()

        func flip() {
            context.translateBy(x: 0, y: rect.height)
            context.scaleBy(x: 1, y: -1)
        }
        flip()
        context.addPath(mask)
        context.clip()
        flip()
        context.draw(raisedPaw, in: rect)
        flip()
        context.setBlendMode(.sourceAtop)
        context.setStrokeColor(red: 0.19, green: 0.13, blue: 0.11, alpha: 0.48)
        context.setLineWidth(2.6)
        context.addPath(edge)
        context.strokePath()
        keepConnectedSilhouette(in: context)
        return context.makeImage()
    }

    private static func keepConnectedSilhouette(in context: CGContext) {
        guard let pixels = context.data?.assumingMemoryBound(to: UInt32.self) else { return }
        let width = context.width
        let count = width * context.height
        var visited = Array(repeating: false, count: count)
        var largest: [Int] = []
        for start in 0..<count where !visited[start] && pixels[start] >> 24 > 0 {
            var component = [start]
            visited[start] = true
            var cursor = 0
            while cursor < component.count {
                let current = component[cursor]
                cursor += 1
                for next in [current - width, current + width, current - 1, current + 1] {
                    guard (0..<count).contains(next), abs(next % width - current % width) <= 1,
                          !visited[next], pixels[next] >> 24 > 0 else { continue }
                    visited[next] = true
                    component.append(next)
                }
            }
            if component.count > largest.count { swap(&component, &largest) }
        }
        for index in largest { visited[index] = false }
        for index in 0..<count where visited[index] { pixels[index] = 0 }
    }

    struct PoseLandmarks {
        let forepaw: CGPoint
        let muzzle: CGPoint
        let haunch: CGPoint

        init?(image: CGImage, muzzle: CGPoint, seated: Bool) {
            guard let silhouette = DogSprites.Silhouette(image) else { return nil }
            let bounds = silhouette.bounds
            let floor = bounds.maxY
            let right = stride(from: Int(bounds.maxX) - 1, through: Int(bounds.midX), by: -1)
                .first { silhouette.contains(CGPoint(x: CGFloat($0), y: floor - 4)) } ?? Int(bounds.midX)
            forepaw = CGPoint(x: CGFloat(right - 4), y: floor)
            self.muzzle = muzzle
            let hipRow = floor - bounds.height * (seated ? 0.22 : 0.47)
            let left = (Int(bounds.minX)...Int(bounds.midX))
                .first { silhouette.contains(CGPoint(x: CGFloat($0), y: hipRow)) } ?? Int(bounds.minX)
            haunch = CGPoint(x: CGFloat(left) + bounds.width * 0.13, y: hipRow)
        }

        private init(forepaw: CGPoint, muzzle: CGPoint, haunch: CGPoint) {
            self.forepaw = forepaw
            self.muzzle = muzzle
            self.haunch = haunch
        }

        func interpolated(toward other: Self, amount: CGFloat) -> Self {
            func between(_ first: CGPoint, _ last: CGPoint) -> CGPoint {
                CGPoint(x: first.x + (last.x - first.x) * amount,
                        y: first.y + (last.y - first.y) * amount)
            }
            return Self(forepaw: between(forepaw, other.forepaw),
                        muzzle: between(muzzle, other.muzzle),
                        haunch: between(haunch, other.haunch))
        }

        func sourcePoint(for point: CGPoint, in source: Self, head: CGFloat,
                         front: CGFloat, hip: CGFloat) -> CGPoint {
            let footX = source.forepaw.x - forepaw.x
            let footY = source.forepaw.y - forepaw.y
            let frontX = footX * (1 - head) + (source.muzzle.x - muzzle.x) * head
            let frontY = footY * (1 - head) + (source.muzzle.y - muzzle.y) * head
            let rearX = (source.haunch.x - haunch.x) * (0.55 + 0.45 * hip)
            let rearY = footY * (1 - hip) + (source.haunch.y - haunch.y) * hip
            return CGPoint(x: point.x + rearX * (1 - front) + frontX * front,
                           y: point.y + rearY * (1 - front) + frontY * front)
        }
    }

    static func transition(standing: CGImage, seated: CGImage, amount: CGFloat,
                           from first: PoseLandmarks, to last: PoseLandmarks) -> CGImage? {
        guard let stand = bitmap(for: standing), let sit = bitmap(for: seated), let result = bitmap(for: seated),
              let standPixels = stand.data?.assumingMemoryBound(to: UInt8.self),
              let sitPixels = sit.data?.assumingMemoryBound(to: UInt8.self),
              let pixels = result.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let width = seated.width
        let height = seated.height
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        stand.draw(standing, in: rect)
        sit.draw(seated, in: rect)

        // Move the hips, front paw and muzzle through shared positions before blending
        // the two drawings. This keeps the front support and silhouette from doubling.
        let guide = first.interpolated(toward: last, amount: amount)
        let mix = ease((amount - 0.28) / 0.44)
        let columnWeights = (0..<width).map { x in
            ease((CGFloat(x) - guide.haunch.x) / max(8, guide.forepaw.x - guide.haunch.x))
        }
        for y in 0..<height {
            let head = ease((guide.forepaw.y - CGFloat(y)) / max(8, guide.forepaw.y - guide.muzzle.y))
            let hip = ease((guide.forepaw.y - CGFloat(y)) / max(8, guide.forepaw.y - guide.haunch.y))
            for x in 0..<width {
                let point = CGPoint(x: x, y: y)
                let front = max(columnWeights[x], head * 0.6)
                let a = guide.sourcePoint(for: point, in: first, head: head, front: front, hip: hip)
                let b = guide.sourcePoint(for: point, in: last, head: head, front: front, hip: hip)
                let index = (y * width + x) * 4
                for component in 0..<4 {
                    let opening = sample(standPixels, at: a, component: component, width: width, height: height)
                    let closing = sample(sitPixels, at: b, component: component, width: width, height: height)
                    pixels[index + component] = UInt8(clamping: Int((opening * (1 - mix) + closing * mix).rounded()))
                }
            }
        }
        return result.makeImage()
    }

    private static func sample(_ pixels: UnsafePointer<UInt8>, at point: CGPoint, component: Int,
                               width: Int, height: Int) -> CGFloat {
        guard point.x >= 0, point.y >= 0, point.x < CGFloat(width - 1), point.y < CGFloat(height - 1) else { return 0 }
        let x = Int(point.x)
        let y = Int(point.y)
        let index = (y * width + x) * 4 + component
        let nextRow = index + width * 4
        let fx = point.x - CGFloat(x)
        let fy = point.y - CGFloat(y)
        let upper = CGFloat(pixels[index]) * (1 - fx) + CGFloat(pixels[index + 4]) * fx
        let lower = CGFloat(pixels[nextRow]) * (1 - fx) + CGFloat(pixels[nextRow + 4]) * fx
        return upper * (1 - fy) + lower * fy
    }

    private static func ease(_ progress: CGFloat) -> CGFloat {
        let t = min(1, max(0, progress))
        return t * t * (3 - 2 * t)
    }

    static func wag(_ image: CGImage, amount: CGFloat, forepaw: CGPoint) -> CGImage? {
        guard let context = bitmap(for: image), let data = context.data else { return nil }
        let width = image.width
        let height = image.height
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let original = Data(bytes: data, count: context.bytesPerRow * height)
        let output = data.assumingMemoryBound(to: UInt32.self)
        let root = min(width, max(1, Int(forepaw.x) - 47))
        original.withUnsafeBytes { buffer in
            let source = buffer.bindMemory(to: UInt32.self)
            for x in 0..<root {
                let distance = CGFloat(root - x) / CGFloat(root)
                let lift = Int((amount * 10 * distance * distance).rounded())
                guard lift != 0 else { continue }
                for y in (height / 2)..<height {
                    let sample = y + lift
                    output[y * width + x] = (0..<height).contains(sample) ? source[sample * width + x] : 0
                }
            }
        }
        return context.makeImage()
    }

    static func drawTreat(in context: CGContext, at muzzle: CGPoint, age: Double) {
        guard (0..<0.20).contains(age) else { return }
        let approach = CGFloat(1 - age / 0.20)
        let x = muzzle.x / 2 - 48 + 10 * approach
        let y = 96 - muzzle.y / 2 + 7 * approach
        let treat = CGRect(x: x - 2.2, y: y - 1.3, width: 4.4, height: 2.6)
        context.saveGState()
        context.setFillColor(red: 0.82, green: 0.61, blue: 0.34, alpha: 1)
        context.fillEllipse(in: treat)
        context.setStrokeColor(red: 0.43, green: 0.27, blue: 0.16, alpha: 1)
        context.setLineWidth(0.55)
        context.strokeEllipse(in: treat)
        context.restoreGState()
    }

    private static func bitmap(for image: CGImage) -> CGContext? {
        CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                  bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}
