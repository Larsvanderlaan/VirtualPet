import CoreGraphics
import Foundation

struct DogHouse {
    static let entryDuration = 1.72
    static let leaveDuration = 0.93
    static let peekDuration = 1.25

    enum Motion {
        case entering(elapsed: Double, offset: CGFloat)
        case settled(elapsed: Double, peek: Double? = nil)
        case leaving(elapsed: Double)
    }

    let width: CGFloat
    let height: CGFloat
    let approach: CGFloat

    init(breed: Breed, stage: Int) {
        let standing = DogSprites.forPet(breed, stage: stage)?.silhouette(for: .idle)?.bounds
            ?? CGRect(x: 27, y: 43, width: 138, height: 137)
        let growth = PuppyArt.spriteGrowth(for: breed, stage: stage)
        width = max(83, min(126, standing.width * growth / 2 + 31))
        let heightGrowth = PuppyArt.spriteHeightGrowth(for: breed, stage: stage)
        height = max(62, min(80, standing.height * heightGrowth / 2 + 5))
        let widestSide = max(96 - standing.minX, standing.maxX - 96) * growth / 2
        approach = max(12, min(27, 66 - widestSide))
    }

    var doorBounds: CGRect {
        CGRect(x: -width * 0.30, y: -height * 0.58, width: width * 0.60, height: height * 0.58 + 3)
    }

    var door: CGPath {
        let bounds = doorBounds
        let arch = bounds.minY + min(17, bounds.height * 0.36)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: bounds.minX, y: bounds.maxY))
        path.addLine(to: CGPoint(x: bounds.minX, y: arch))
        path.addQuadCurve(to: CGPoint(x: 0, y: bounds.minY),
                          control: CGPoint(x: bounds.minX, y: bounds.minY))
        path.addQuadCurve(to: CGPoint(x: bounds.maxX, y: arch),
                          control: CGPoint(x: bounds.maxX, y: bounds.minY))
        path.addLine(to: CGPoint(x: bounds.maxX, y: bounds.maxY))
        path.closeSubpath()
        return path
    }

    func draw(_ c: CGContext, color: DecorColor) {
        let palette = color.fabric
        let half = width / 2
        let eave = -height * 0.70
        let wood: UInt32 = 0xA87359
        let dark: UInt32 = 0x543B34

        c.setFillColor(Self.color(0xB6BDB1))
        c.fillEllipse(in: CGRect(x: -half - 3, y: -1, width: width + 6, height: 10))

        let facade = Self.polygon([CGPoint(x: -half + 5, y: 4), CGPoint(x: -half + 5, y: eave + 3),
                                   CGPoint(x: 0, y: -height + 5), CGPoint(x: half - 5, y: eave + 3),
                                   CGPoint(x: half - 5, y: 4)])
        Self.paint(c, facade, fill: 0xD6A77C, stroke: dark)
        c.saveGState()
        c.addPath(facade)
        c.clip()
        for offset in [0.14, 0.30, 0.46, 0.62] {
            let y = -height * offset
            Self.line(c, [CGPoint(x: -half + 6, y: y), CGPoint(x: half - 6, y: y)],
                      color: wood, width: 0.95)
        }
        c.restoreGState()

        let roof = Self.polygon([CGPoint(x: -half - 1, y: eave + 3), CGPoint(x: 0, y: -height),
                                 CGPoint(x: half + 1, y: eave + 3), CGPoint(x: half - 1, y: eave + 10),
                                 CGPoint(x: 0, y: -height + 8), CGPoint(x: -half + 1, y: eave + 10)])
        Self.paint(c, roof, fill: palette.mid, stroke: palette.trim)
        Self.line(c, [CGPoint(x: -half + 5, y: eave + 4), CGPoint(x: 0, y: -height + 3),
                      CGPoint(x: half - 5, y: eave + 4)], color: palette.light, width: 1.25)

        Self.paint(c, door, fill: 0x665047, stroke: dark, width: 2.6)
        c.saveGState()
        c.addPath(door)
        c.clip()
        let depth = doorBounds.insetBy(dx: 4.5, dy: 3)
        Self.paint(c, CGPath(roundedRect: depth.offsetBy(dx: 0, dy: 2), cornerWidth: 12, cornerHeight: 12,
                            transform: nil), fill: 0x443531)
        c.restoreGState()
        let plaque = CGRect(x: -7, y: -height * 0.72, width: 14, height: 6.5)
        Self.paint(c, CGPath(roundedRect: plaque, cornerWidth: 3, cornerHeight: 3, transform: nil),
                   fill: 0xF6DCAD, stroke: wood, width: 0.9)
        Self.line(c, [CGPoint(x: -2.4, y: plaque.midY), CGPoint(x: 2.4, y: plaque.midY)], color: wood, width: 1.1)
    }

    func threshold(_ c: CGContext, color: DecorColor) {
        let palette = color.fabric
        let mat = CGRect(x: doorBounds.minX - 1, y: 1, width: doorBounds.width + 2, height: 5.2)
        Self.paint(c, CGPath(roundedRect: mat, cornerWidth: 2.4, cornerHeight: 2.4, transform: nil),
                   fill: palette.shade, stroke: palette.trim, width: 1.15)
        Self.line(c, [CGPoint(x: mat.minX + 4, y: mat.minY + 1.0), CGPoint(x: mat.maxX - 4, y: mat.minY + 1.0)],
                  color: palette.light, width: 0.85)
    }

    static func smooth(_ value: Double) -> CGFloat {
        let t = min(1, max(0, value))
        return CGFloat(t * t * (3 - 2 * t))
    }

    private static func color(_ rgb: UInt32) -> CGColor {
        CGColor(red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    private static func polygon(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    private static func paint(_ c: CGContext, _ path: CGPath, fill: UInt32, stroke: UInt32? = nil,
                              width: CGFloat = 1.8) {
        c.addPath(path)
        c.setFillColor(color(fill))
        c.setLineWidth(width)
        c.setLineJoin(.round)
        if let stroke { c.setStrokeColor(color(stroke)) }
        c.drawPath(using: stroke == nil ? .fill : .fillStroke)
    }

    private static func line(_ c: CGContext, _ points: [CGPoint], color rgb: UInt32, width: CGFloat) {
        c.addLines(between: points)
        c.setStrokeColor(color(rgb))
        c.setLineWidth(width)
        c.setLineCap(.round)
        c.strokePath()
    }
}
