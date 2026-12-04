import CoreGraphics

struct DogGrowthArt {
    private let darkening: Double
    private let softening: Double

    static func heightRatio(for breed: Breed, stage: Int) -> CGFloat {
        if stage <= 0 { return breed == .yorkie ? 0.93 : 1 }
        guard stage == 1 else { return 1 }
        switch breed {
        case .boxer, .borzoi, .greatDane, .italianGreyhound, .mastiff: return 1.08
        case .australianShepherd, .blueHeelerMix, .goldenRetriever, .lab, .mixed, .pug: return 1.06
        case .borderCollie: return 1.045
        case .corgi, .dachshund, .sheepdog: return 1.035
        case .yorkie: return 1.025
        case .cat: return 1
        }
    }

    init?(breed: Breed, stage: Int) {
        guard stage < 2 else { return nil }
        let puppy = stage <= 0
        switch breed {
        case .yorkie:
            darkening = puppy ? 0.46 : 0.19
            softening = puppy ? 0.48 : 0.22
        case .sheepdog:
            darkening = puppy ? 0.42 : 0.19
            softening = puppy ? 0.38 : 0.20
        case .borderCollie:
            darkening = 0
            softening = puppy ? 0.28 : 0.13
        case .blueHeelerMix, .borzoi:
            darkening = 0
            softening = puppy ? 0.20 : 0.10
        case .australianShepherd, .corgi, .goldenRetriever, .mixed:
            darkening = 0
            softening = puppy ? 0.32 : 0.17
        default:
            return nil
        }
    }

    func apply(to image: CGImage) -> CGImage {
        let width = image.width
        let height = image.height
        let stride = width * 4
        guard width > 2, height > 2,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: stride, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let base = Array(UnsafeBufferPointer(start: pixels, count: stride * height))

        for row in 1..<(height - 1) {
            for col in 1..<(width - 1) {
                let index = row * stride + col * 4
                let alpha = Double(base[index + 3])
                guard alpha > 32 else { continue }
                let red = Double(base[index])
                let green = Double(base[index + 1])
                let blue = Double(base[index + 2])
                let value = max(red, green, blue) / alpha
                let chroma = value - min(red, green, blue) / alpha
                // Darken the cool saddle and crown without tinting white markings,
                // gold points, mouth art, or the green ball in legacy carry frames.
                let coolFur = Self.ramp(value, from: 0.15, to: 0.26)
                    * (1 - Self.ramp(value, from: 0.70, to: 0.87))
                    * (1 - Self.ramp(chroma, from: 0.13, to: 0.27))
                    * (1 - Self.ramp((green - red) / alpha, from: 0.015, to: 0.06))
                let shade = 1 - darkening * coolFur
                // Reduce only the small differences between adjacent opaque fur
                // colors, leaving the silhouette, markings, eyes, and linework sharp.
                for channel in 0..<3 {
                    let offset = index + channel
                    let original = Double(base[offset])
                    let average = (Double(base[offset - 4]) + Double(base[offset + 4])
                                   + Double(base[offset - stride]) + Double(base[offset + stride])) / 4
                    let blend = softening * Self.ramp(alpha, from: 237, to: 255)
                        * (1 - Self.ramp(abs(average - original), from: 6, to: 15))
                    let color = (original + blend * (average - original)) * shade
                    pixels[offset] = UInt8(max(0, min(alpha, color.rounded())))
                }
            }
        }
        return context.makeImage() ?? image
    }

    private static func ramp(_ value: Double, from low: Double, to high: Double) -> Double {
        let progress = max(0, min(1, (value - low) / (high - low)))
        return progress * progress * (3 - 2 * progress)
    }
}
