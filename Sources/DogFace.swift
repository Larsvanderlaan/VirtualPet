import CoreGraphics
import Foundation

enum DogExpression: Int {
    case neutral, happy, excited, panting, curious, sleepy, yawn, shy, lonely, chewing, startled
}

struct DogFace {
    private struct Feature {
        let x: CGFloat
        let y: CGFloat
        let width: CGFloat
        let height: CGFloat

        init(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }
    }

    private let mouth: Feature
    private let eyes: [Feature]
    let diningMuzzle: CGPoint
    var standingMouth: CGPoint { CGPoint(x: mouth.x, y: mouth.y) }

    // Landmarks in the right-facing standing and head-down atlas cells.
    init?(breed: Breed, puppy: Bool) {
        switch (breed, puppy) {
        case (.mixed, true):
            self.init(Feature(124, 118, 12, 8), [Feature(108, 101, 10, 12), Feature(130, 95, 7, 10)], 126, 174)
        case (.mixed, false):
            self.init(Feature(137, 98, 13, 9), [Feature(120, 77, 11, 14), Feature(144, 72, 8, 11)], 136, 166)
        case (.yorkie, _):
            self.init(Feature(131, 97, 12, 8), [Feature(111, 81, 7, 8), Feature(137, 75, 6, 7)], 148, 171)
        case (.goldenRetriever, true):
            self.init(Feature(139, 106, 12, 8), [Feature(122, 87, 10, 12), Feature(144, 82, 7, 9)], 132, 170)
        case (.goldenRetriever, false):
            self.init(Feature(158, 75, 13, 9), [Feature(142, 53, 11, 13), Feature(164, 46, 8, 10)], 146, 167)
        case (.italianGreyhound, true):
            self.init(Feature(130, 94, 10, 6), [Feature(123, 80, 8, 9), Feature(138, 75, 4, 7)], 152, 173)
        case (.italianGreyhound, false):
            self.init(Feature(151, 64, 10, 6), [Feature(138, 47, 9, 11), Feature(151, 42, 5, 8)], 159, 173)
        case (.lab, true):
            self.init(Feature(134, 109, 13, 9), [Feature(115, 88, 10, 11), Feature(137, 82, 7, 9)], 125, 171)
        case (.lab, false):
            self.init(Feature(153, 81, 14, 9), [Feature(134, 54, 11, 14), Feature(154, 48, 8, 10)], 146, 165)
        case (.australianShepherd, true):
            self.init(Feature(129, 113, 11, 8), [Feature(112, 98, 9, 11), Feature(133, 90, 7, 9)], 127, 167)
        case (.australianShepherd, false):
            self.init(Feature(144, 91, 14, 9), [Feature(126, 68, 11, 13), Feature(149, 63, 8, 10)], 147, 167)
        case (.sheepdog, true):
            self.init(Feature(140, 110, 11, 8), [Feature(126, 89, 7, 10), Feature(142, 83, 6, 8)], 128, 171)
        case (.sheepdog, false):
            self.init(Feature(156, 80, 14, 9), [Feature(139, 56, 7, 11), Feature(156, 50, 6, 8)], 141, 168)
        case (.corgi, true):
            self.init(Feature(126, 132, 12, 8), [Feature(113, 117, 9, 12), Feature(133, 112, 6, 9)], 142, 171)
        case (.corgi, false):
            self.init(Feature(145, 113, 13, 9), [Feature(130, 93, 11, 12), Feature(150, 88, 6, 9)], 150, 171)
        case (.pug, true):
            self.init(Feature(121, 124, 12, 8), [Feature(103, 107, 12, 13), Feature(130, 100, 11, 12)], 116, 169)
        case (.pug, false):
            self.init(Feature(141, 103, 13, 9), [Feature(118, 82, 14, 15), Feature(148, 75, 10, 13)], 129, 171)
        case (.boxer, true):
            self.init(Feature(150, 104, 8, 7), [Feature(136, 87, 8, 7)], 147, 172)
        case (.boxer, false):
            self.init(Feature(158, 65, 9, 7), [Feature(144, 48, 8, 7)], 155, 172)
        case (.dachshund, true):
            self.init(Feature(155, 128, 9, 6), [Feature(137, 115, 8, 7)], 151, 172)
        case (.dachshund, false):
            self.init(Feature(166, 119, 10, 7), [Feature(147, 104, 8, 8)], 160, 171)
        case (.mastiff, true):
            self.init(Feature(152, 95, 10, 7), [Feature(138, 76, 8, 8)], 158, 169)
        case (.mastiff, false):
            self.init(Feature(166, 76, 11, 8), [Feature(149, 53, 9, 9)], 175, 168)
        case (.greatDane, true):
            self.init(Feature(153, 75, 9, 6), [Feature(135, 58, 7, 7)], 147, 169)
        case (.greatDane, false):
            self.init(Feature(165, 48, 10, 7), [Feature(145, 25, 7, 7)], 164, 168)
        case (.blueHeelerMix, _), (.borzoi, _), (.borderCollie, _), (.cat, _):
            return nil
        }
    }

    private init(_ mouth: Feature, _ eyes: [Feature], _ muzzleX: CGFloat, _ muzzleY: CGFloat) {
        self.mouth = mouth
        self.eyes = eyes
        diningMuzzle = CGPoint(x: muzzleX, y: muzzleY)
    }

    init(landmarks: DogRedraw.Landmarks, puppy: Bool) {
        let mouth = landmarks.idle.value
        let muzzle = landmarks.sniff.value
        let eyes = landmarks.eyes?.map { eye in
            Feature(eye.value.x, eye.value.y, puppy ? 6 : 8, puppy ? 5 : 6)
        } ?? []
        self.init(Feature(mouth.x, mouth.y, puppy ? 9 : 11, puppy ? 6 : 8), eyes, muzzle.x, muzzle.y)
    }

    // Let the hindquarters settle while the planted paws and the muzzle stay in place.
    static func restingBow(_ image: CGImage) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let width = image.width, height = image.height
        let parameters = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: width * 4, space: space, bitmapInfo: parameters),
              let pixels = canvas.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let original = Data(bytes: pixels, count: canvas.bytesPerRow * height)
        let baseline = 178.0
        original.withUnsafeBytes { bytes in
            let source = bytes.bindMemory(to: UInt8.self)
            for x in 0..<104 {
                let t = min(1, max(0, Double(106 - x) / 82))
                let scale = 1 - 0.49 * t * t * (3 - 2 * t)
                for y in 0..<178 {
                    let sample = baseline + (Double(y) - baseline) / scale
                    copyPixel(x: x, y: y, sampleY: sample, stride: canvas.bytesPerRow,
                              height: height, source: source, target: pixels)
                }
            }
        }
        return canvas.makeImage()
    }

    func draw(_ image: CGImage, expression: DogExpression, jawStep: Int, headDown: Bool = false,
              blinking: Bool = false) -> CGImage? {
        let size = image.width
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let alpha = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let canvas = CGContext(data: nil, width: size, height: image.height, bitsPerComponent: 8,
                                     bytesPerRow: size * 4, space: space, bitmapInfo: alpha),
              let pixels = canvas.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: size, height: image.height))
        let original = Data(bytes: pixels, count: canvas.bytesPerRow * canvas.height)
        original.withUnsafeBytes { bytes in
            let source = bytes.bindMemory(to: UInt8.self)
            if headDown {
                let chin = Feature(diningMuzzle.x - 7, diningMuzzle.y + 1, 10, 9)
                reshape(chin, in: canvas, source: source, target: pixels, power: 1.28, lift: -1.5)
                return
            }
            let power = expression == .chewing && jawStep > 0 ? 0.65 : 0.31
            let subdued = expression == .shy || expression == .lonely || expression == .sleepy
            reshape(mouth, in: canvas, source: source, target: pixels, power: power, lift: subdued ? -0.8 : 0.7)

            if [.neutral, .happy, .excited, .panting, .sleepy, .shy, .yawn].contains(expression) {
                hidePaintedTongue(in: canvas, pixels: pixels)
            }
            let eyelid: (power: CGFloat, lift: CGFloat)
            switch expression {
            case .happy: eyelid = (0.72, 0.25)
            case .excited: eyelid = (1.09, -0.45)
            case .curious: eyelid = (1.24, -0.85)
            case .sleepy: eyelid = (0.41, 1.5)
            case .yawn:
                let closing = min(1, CGFloat(jawStep) / 6)
                eyelid = (1 - 0.90 * closing, 0.60 * closing)
            case .shy: eyelid = (0.83, 1.5)
            case .lonely: eyelid = (0.69, 1.6)
            case .startled: eyelid = (1.32, -0.35)
            default: return
            }
            if !blinking {
                for eye in eyes {
                    reshape(eye, in: canvas, source: source, target: pixels, power: eyelid.power, lift: eyelid.lift)
                }
            }
        }
        if jawStep > 0 && [.happy, .excited, .panting, .yawn].contains(expression) {
            drawJaw(in: canvas, pixels: pixels, expression: expression, amount: CGFloat(jawStep) / 8)
        }
        return canvas.makeImage()
    }

    func openGreyhoundJaw(in resting: CGImage) -> CGImage? {
        guard let canvas = CGContext(data: nil, width: resting.width, height: resting.height, bitsPerComponent: 8,
                                     bytesPerRow: resting.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        canvas.draw(resting, in: CGRect(x: 0, y: 0, width: resting.width, height: resting.height))
        canvas.translateBy(x: mouth.x - mouth.width * 0.78, y: CGFloat(resting.height) - mouth.y + 1.5)
        canvas.scaleBy(x: mouth.width / 10, y: mouth.height / 6)

        // The lower jaw hinges below the narrow muzzle while the nose and eyes stay still.
        let jaw = CGMutablePath()
        jaw.move(to: CGPoint(x: 0, y: 0))
        jaw.addQuadCurve(to: CGPoint(x: 20, y: 1.7), control: CGPoint(x: 12, y: 1.1))
        jaw.addCurve(to: CGPoint(x: 9, y: -10.5), control1: CGPoint(x: 18, y: -6), control2: CGPoint(x: 15, y: -11))
        jaw.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: 3.4, y: -9.5))
        jaw.closeSubpath()
        canvas.addPath(jaw)
        canvas.setLineWidth(1.4)
        canvas.setLineJoin(.round)
        canvas.setFillColor(CGColor(red: 0.86, green: 0.77, blue: 0.68, alpha: 1))
        canvas.setStrokeColor(CGColor(red: 0.30, green: 0.21, blue: 0.17, alpha: 1))
        canvas.drawPath(using: .fillStroke)

        let opening = CGMutablePath()
        opening.move(to: CGPoint(x: 2.1, y: -0.7))
        opening.addQuadCurve(to: CGPoint(x: 18, y: 0.4), control: CGPoint(x: 11, y: -0.2))
        opening.addQuadCurve(to: CGPoint(x: 10, y: -8.4), control: CGPoint(x: 15.5, y: -8.5))
        opening.addQuadCurve(to: CGPoint(x: 2.1, y: -0.7), control: CGPoint(x: 5.5, y: -8))
        opening.closeSubpath()
        canvas.addPath(opening)
        canvas.setFillColor(CGColor(red: 0.26, green: 0.15, blue: 0.16, alpha: 1))
        canvas.fillPath()
        canvas.setFillColor(CGColor(red: 0.72, green: 0.41, blue: 0.41, alpha: 1))
        canvas.fillEllipse(in: CGRect(x: 7, y: -7.6, width: 6, height: 3.0))
        return canvas.makeImage()
    }

    func chewing(_ image: CGImage, at muzzle: CGPoint, amount: CGFloat) -> CGImage? {
        let color = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let canvas = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                     bytesPerRow: image.width * 4, space: color,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = canvas.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let original = Data(bytes: pixels, count: canvas.bytesPerRow * canvas.height)
        let chin = Feature(muzzle.x - 2, muzzle.y + 1, mouth.width * 0.8, mouth.height * 0.9)
        original.withUnsafeBytes { bytes in
            reshape(chin, in: canvas, source: bytes.bindMemory(to: UInt8.self), target: pixels,
                    power: 1 + 0.36 * amount, lift: -2.45 * amount)
        }
        return canvas.makeImage()
    }

    func barking(_ resting: CGImage, toward open: CGImage, amount: CGFloat) -> CGImage? {
        guard let canvas = CGContext(data: nil, width: resting.width, height: resting.height, bitsPerComponent: 8,
                                     bytesPerRow: resting.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let bounds = CGRect(x: mouth.x - mouth.width * 1.2, y: mouth.y - mouth.height * 0.7,
                            width: mouth.width * 2.4, height: mouth.height * 3.1).integral
            .intersection(CGRect(x: 0, y: 0, width: resting.width, height: resting.height))
        guard let patch = open.cropping(to: bounds) else { return nil }
        canvas.draw(resting, in: CGRect(x: 0, y: 0, width: resting.width, height: resting.height))
        canvas.setAlpha(amount)
        canvas.draw(patch, in: CGRect(x: bounds.minX, y: CGFloat(resting.height) - bounds.maxY,
                                       width: bounds.width, height: bounds.height))
        return canvas.makeImage()
    }

    func addingBlink(from blink: CGImage, to image: CGImage) -> CGImage? {
        guard let canvas = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                     bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        for eye in eyes {
            let bounds = CGRect(x: eye.x - eye.width, y: eye.y - eye.height,
                                width: eye.width * 2, height: eye.height * 2).integral
            if let patch = blink.cropping(to: bounds) {
                canvas.draw(patch, in: CGRect(x: bounds.minX, y: CGFloat(image.height) - bounds.maxY,
                                               width: bounds.width, height: bounds.height))
            }
        }
        return canvas.makeImage()
    }

    private func reshape(_ feature: Feature, in canvas: CGContext, source: UnsafeBufferPointer<UInt8>,
                         target: UnsafeMutablePointer<UInt8>, power: CGFloat, lift: CGFloat) {
        let stride = canvas.bytesPerRow
        let ys = max(0, Int(feature.y - feature.height))..<min(canvas.height, Int(feature.y + feature.height + 1))
        let xs = max(0, Int(feature.x - feature.width))..<min(canvas.width, Int(feature.x + feature.width + 1))
        for x in xs {
            let u = (CGFloat(x) - feature.x) / feature.width
            let blend = max(0, 1 - u * u)
            let exponent = 1 + (power - 1) * blend
            for y in ys {
                let v = (CGFloat(y) - feature.y) / feature.height
                let feather = max(0, 1 - u * u - v * v)
                guard feather > 0 else { continue }
                let warped = pow(abs(v), exponent) * (v < 0 ? -1 : 1)
                let sample = feature.y + (v + (warped - v) * feather) * feature.height + lift * feather
                Self.copyPixel(x: x, y: y, sampleY: sample, stride: stride, height: canvas.height,
                               source: source, target: target)
            }
        }
    }

    private static func copyPixel(x: Int, y: Int, sampleY: CGFloat, stride: Int, height: Int,
                                  source: UnsafeBufferPointer<UInt8>, target: UnsafeMutablePointer<UInt8>) {
        let top = max(0, min(height - 2, Int(sampleY.rounded(.down))))
        let amount = min(1, max(0, sampleY - CGFloat(top)))
        let a = top * stride + x * 4
        let b = a + stride
        let result = y * stride + x * 4
        for channel in 0..<4 {
            target[result + channel] = UInt8((CGFloat(source[a + channel]) * (1 - amount)
                                             + CGFloat(source[b + channel]) * amount).rounded())
        }
    }

    // A few standing sprites have a tongue painted in. Only recolor those
    // lip pixels before drawing the independently animated mouth.
    private func hidePaintedTongue(in canvas: CGContext, pixels: UnsafeMutablePointer<UInt8>) {
        let left = max(0, Int(mouth.x - mouth.width))
        let right = min(canvas.width, Int(mouth.x + mouth.width + 1))
        let top = max(0, Int(mouth.y - mouth.height * 0.55))
        let bottom = min(canvas.height, Int(mouth.y + mouth.height * 1.4))
        for y in top..<bottom {
            for x in left..<right {
                let index = y * canvas.bytesPerRow + x * 4
                let red = Int(pixels[index]), green = Int(pixels[index + 1]), blue = Int(pixels[index + 2])
                guard red > 100, red - green > 27, blue + 7 >= green else { continue }
                let alpha = Double(pixels[index + 3])
                pixels[index] = UInt8(alpha * 0.27)
                pixels[index + 1] = UInt8(alpha * 0.16)
                pixels[index + 2] = UInt8(alpha * 0.13)
            }
        }
    }

    private func drawJaw(in canvas: CGContext, pixels: UnsafePointer<UInt8>, expression: DogExpression,
                         amount: CGFloat) {
        let yawn = expression == .yawn
        let depth = mouth.height * (yawn ? 1.24 : expression == .happy ? 0.74 : 0.96) * amount
        let width = mouth.width
        let x = mouth.x
        let y = CGFloat(canvas.height) - mouth.y
        let hinge = CGPoint(x: x - width * 0.8, y: y + mouth.height * 0.19)
        let lip = CGPoint(x: x + width * 0.63, y: y + mouth.height * 0.04)
        let lower = CGPoint(x: x + width * 0.10, y: y - depth)

        // Sample the breed's own chin color so the lower jaw keeps its markings.
        let sampleX = Int(x - width * 0.35)
        let sampleY = Int(mouth.y + mouth.height * 0.67)
        let sample = sampleY * canvas.bytesPerRow + sampleX * 4
        let scale = CGFloat(max(1, pixels[sample + 3]))
        let chin = CGColor(red: CGFloat(pixels[sample]) / scale, green: CGFloat(pixels[sample + 1]) / scale,
                           blue: CGFloat(pixels[sample + 2]) / scale, alpha: 1)

        let lipLine = CGColor(red: 0.26, green: 0.16, blue: 0.14, alpha: 1)
        canvas.setStrokeColor(lipLine)
        canvas.setLineWidth(1.15)
        canvas.setLineJoin(.round)
        canvas.move(to: hinge)
        canvas.addQuadCurve(to: lip, control: CGPoint(x: x, y: y + depth * 0.32))
        canvas.addQuadCurve(to: CGPoint(x: lower.x, y: lower.y - depth * 0.33),
                            control: CGPoint(x: lip.x, y: lower.y - depth * 0.24))
        canvas.addQuadCurve(to: hinge, control: CGPoint(x: hinge.x + width * 0.19, y: lower.y - depth * 0.14))
        canvas.closePath()
        canvas.setFillColor(chin)
        canvas.drawPath(using: .fillStroke)

        canvas.move(to: hinge)
        canvas.addQuadCurve(to: lip, control: CGPoint(x: x, y: y + depth * 0.32))
        canvas.addQuadCurve(to: lower, control: CGPoint(x: lip.x - width * 0.05, y: lower.y))
        canvas.addQuadCurve(to: hinge, control: CGPoint(x: hinge.x + width * 0.35, y: lower.y + depth * 0.07))
        canvas.closePath()
        canvas.setFillColor(CGColor(red: 0.23, green: 0.12, blue: 0.12, alpha: 1))
        canvas.fillPath()

        let tongueWidth = width * (yawn ? 0.70 : 0.55) * min(1, amount * 2)
        let tongueDepth = depth * (expression == .panting || expression == .excited ? 0.83 : 0.63)
        let tongueX = lower.x - tongueWidth * 0.66
        canvas.setFillColor(CGColor(red: 0.86, green: 0.47, blue: 0.44, alpha: 1))
        canvas.fillEllipse(in: CGRect(x: tongueX, y: lower.y - depth * 0.06,
                                      width: tongueWidth, height: tongueDepth))
    }
}
