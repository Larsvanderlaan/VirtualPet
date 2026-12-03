import CoreGraphics
import Foundation
import ImageIO

enum BedStyle: String, CaseIterable, Identifiable {
    case classic, cloud, donut, saucer, house

    var id: String { rawValue }
    var label: String {
        switch self {
        case .classic: return "Classic"
        case .cloud: return "Cloud"
        case .donut: return "Sprinkle Donut"
        case .saucer: return "Flying Saucer"
        case .house: return "Doghouse"
        }
    }
}

enum DecorColor: String, CaseIterable, Identifiable {
    case sage, rose, lilac, blue

    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var fabric: (light: UInt32, mid: UInt32, shade: UInt32, trim: UInt32) {
        switch self {
        case .sage: return (0xDBE5C8, 0xADC5A4, 0x87A891, 0x42594D)
        case .rose: return (0xF7D7D0, 0xDFA49E, 0xC98182, 0x824B58)
        case .lilac: return (0xEBDEF4, 0xC5AED8, 0xA58ABC, 0x66537A)
        case .blue: return (0xD3E9F0, 0xA5CAD9, 0x7CA8BD, 0x426777)
        }
    }

    func tint(_ rgb: UInt32) -> UInt32 {
        guard self != .sage else { return rgb }
        let r = Int((rgb >> 16) & 255), g = Int((rgb >> 8) & 255), b = Int(rgb & 255)
        // Color the sage fabric and keep the outlines, warm pastry, and accents.
        let weight = min(1.0, max(0, Double(g - max(r, b) - 3) / 8))
        guard weight > 0 else { return rgb }
        let base = self.fabric.mid
        let reference = Self.sage.fabric.mid
        let colors = [r, g, b].enumerated().map { index, value in
            let shift = (2 - index) * 8
            let difference = Int((base >> shift) & 255) - Int((reference >> shift) & 255)
            return UInt32(min(255, max(0, value + Int((Double(difference) * weight).rounded()))))
        }
        return (colors[0] << 16) | (colors[1] << 8) | colors[2]
    }
}

struct BedDecoration {
    var style: BedStyle = .classic
    var color: DecorColor = .sage
}

struct DogWardrobe {
    var sweater = false
    var hat = false
    var color: DecorColor = .rose
}

enum BedSprites {
    private static let sheets: [BedStyle: [DecorColor: CGImage]] = {
        Dictionary(uniqueKeysWithValues: BedStyle.allCases.compactMap { style in
            guard style != .classic,
                  let url = Bundle.main.url(forResource: style.rawValue, withExtension: "png", subdirectory: "Beds"),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let art = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            let palettes = DecorColor.allCases.map { ($0, palette($0, on: art) ?? art) }
            return (style, Dictionary(uniqueKeysWithValues: palettes))
        })
    }()

    static func draw(_ decoration: BedDecoration, front: Bool, in c: CGContext) -> Bool {
        guard let image = sheets[decoration.style]?[decoration.color] else { return false }
        let width: CGFloat = 114
        let height = min(48, width * CGFloat(image.height) / CGFloat(image.width))
        let ground: CGFloat = 7
        let rect = CGRect(x: -width / 2, y: ground - height, width: width, height: height)
        c.saveGState()
        if front {
            // The lower lip covers the paws where the pet rests against the bolster.
            c.clip(to: CGRect(x: rect.minX, y: -4, width: rect.width, height: 11))
        }
        c.translateBy(x: 0, y: rect.maxY)
        c.scaleBy(x: 1, y: -1)
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: rect.minX, y: 0, width: rect.width, height: rect.height))
        c.restoreGState()
        return true
    }

    private static func palette(_ color: DecorColor, on image: CGImage) -> CGImage? {
        guard color != .sage,
              let c = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        for i in stride(from: 0, to: c.bytesPerRow * c.height, by: 4) {
            let alpha = UInt32(pixels[i + 3])
            guard alpha > 0 else { continue }
            let r = UInt32(pixels[i]) * 255 / alpha
            let g = UInt32(pixels[i + 1]) * 255 / alpha
            let b = UInt32(pixels[i + 2]) * 255 / alpha
            let rgb = color.tint((r << 16) | (g << 8) | b)
            pixels[i] = UInt8(((rgb >> 16) & 255) * alpha / 255)
            pixels[i + 1] = UInt8(((rgb >> 8) & 255) * alpha / 255)
            pixels[i + 2] = UInt8((rgb & 255) * alpha / 255)
        }
        return c.makeImage()
    }
}
