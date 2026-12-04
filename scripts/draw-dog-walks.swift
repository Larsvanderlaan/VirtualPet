import CoreGraphics
import Foundation
import ImageIO

// Builds the walk cells from the original standing art. The joint lines follow
// each sprite's outline and separate the two limbs where their paws overlap.
private struct LegGroup {
    let top: Int
    let left: Int
    let right: Int
    let upperSeam: CGFloat
    let pawSeam: CGFloat
    let farGround: CGFloat

    init(_ top: Int, _ left: Int, _ right: Int, _ upperSeam: CGFloat, _ pawSeam: CGFloat, _ farGround: CGFloat) {
        self.top = top
        self.left = left
        self.right = right
        self.upperSeam = upperSeam
        self.pawSeam = pawSeam
        self.farGround = farGround
    }

    func seam(at y: CGFloat) -> CGFloat {
        let t = min(1, max(0, (y - CGFloat(top)) / (farGround - CGFloat(top) - 3)))
        return upperSeam + (pawSeam - upperSeam) * t
    }
}

private struct Walk {
    let name: String
    let stride: CGFloat
    let frontLift: CGFloat
    let hindLift: CGFloat
    let hind: LegGroup
    let front: LegGroup

    init(_ name: String, _ stride: CGFloat, _ frontLift: CGFloat, _ hindLift: CGFloat,
         _ hind: LegGroup, _ front: LegGroup) {
        self.name = name
        self.stride = stride
        self.frontLift = frontLift
        self.hindLift = hindLift
        self.hind = hind
        self.front = front
    }
}

private let walks: [Walk] = [
    .init("australian-shepherd",       68,  9, 7, .init(130, 26, 82, 56, 53, 170), .init(135, 95, 148, 121, 127, 174)),
    .init("australian-shepherd-puppy", 54,  7, 6, .init(144, 44, 87, 70, 68, 171), .init(150, 88, 134, 102, 113, 173)),
    .init("borzoi",                   58,  9, 8, .init(124, 32, 82, 58, 50, 175), .init(121, 96, 155, 130, 134, 175)),
    .init("borzoi-puppy",             40,  7, 6, .init(143, 51, 90, 66, 63, 175), .init(137, 94, 140, 112, 120, 175)),
    .init("corgi",                    46,  6, 5, .init(153, 32, 83, 58, 58, 172), .init(154, 96, 153, 123, 130, 175)),
    .init("corgi-puppy",              37,  5, 4, .init(156, 45, 86, 69, 69, 174), .init(156, 93, 138, 114, 116, 175)),
    .init("golden-retriever",         74,  9, 7, .init(128, 26, 94, 61, 59, 168), .init(139, 101, 171, 136, 145, 173)),
    .init("golden-retriever-puppy",   59,  7, 6, .init(149, 43, 95, 71, 71, 171), .init(148, 90, 146, 120, 122, 173)),
    .init("italian-greyhound",        88, 14, 8, .init(133, 33, 79, 52, 55, 173), .init(119, 106, 145, 123, 128, 175)),
    .init("italian-greyhound-puppy",  70, 11, 7, .init(148, 49, 86, 64, 66, 173), .init(130, 96, 135, 113, 119, 175)),
    .init("lab",                     70,  9, 7, .init(136, 28, 90, 59, 60, 172), .init(142, 96, 157, 129, 130, 175)),
    .init("lab-puppy",               56,  7, 6, .init(150, 40, 83, 64, 64, 171), .init(150, 85, 135, 111, 112, 175)),
    .init("mixed",                   60,  8, 6, .init(143, 38, 88, 66, 65, 172), .init(143, 88, 140, 117, 118, 173)),
    .init("mixed-puppy",             48,  7, 5, .init(151, 49, 89, 72, 72, 172), .init(151, 89, 132, 111, 112, 173)),
    .init("pug",                     50,  6, 5, .init(145, 24, 80, 57, 57, 172), .init(144, 82, 142, 110, 115, 175)),
    .init("pug-puppy",               40,  5, 4, .init(157, 49, 86, 71, 73, 172), .init(151, 90, 134, 111, 113, 175)),
    .init("sheepdog",                 66,  8, 6, .init(153, 15, 84, 55, 61, 174), .init(151, 84, 166, 126, 134, 174)),
    .init("sheepdog-puppy",           53,  7, 5, .init(154, 36, 85, 65, 65, 174), .init(151, 85, 148, 118, 126, 174)),
    .init("yorkie",                  38,  6, 5, .init(138, 32, 79, 62, 57, 173), .init(140, 88, 144, 121, 124, 174)),
]

private let tile = 192
private let frameCount = 24
private let colorSpace = CGColorSpaceCreateDeviceRGB()

private func bitmap(_ width: Int, _ height: Int) -> CGContext {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
              space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

private func smooth(_ value: CGFloat) -> CGFloat {
    value * value * (3 - 2 * value)
}

private func paw(at cycle: CGFloat, contact: CGFloat, stride: CGFloat, lift: CGFloat) -> CGPoint {
    let phase = cycle - floor(cycle)
    if phase <= contact {
        return CGPoint(x: (contact / 2 - phase) * stride, y: 0)
    }
    let swing = (phase - contact) / (1 - contact)
    return CGPoint(x: (smooth(swing) - 0.5) * contact * stride,
                   y: lift * pow(sin(.pi * swing), 1.35))
}

private func borzoiFarForeleg(puppy: Bool) -> CGContext {
    let layer = bitmap(tile, tile)
    layer.translateBy(x: puppy ? 118 : 133, y: 192 - 174)
    layer.scaleBy(x: puppy ? 0.84 : 1, y: puppy ? -0.72 : -1)
    let leg = CGMutablePath()
    leg.move(to: CGPoint(x: -8, y: -54))
    leg.addQuadCurve(to: CGPoint(x: 2, y: -49), control: CGPoint(x: 1, y: -57))
    leg.addCurve(to: CGPoint(x: 0, y: -8),
                 control1: CGPoint(x: 6, y: -33), control2: CGPoint(x: -2, y: -15))
    leg.addQuadCurve(to: CGPoint(x: 8, y: 0), control: CGPoint(x: 7, y: -5))
    leg.addQuadCurve(to: CGPoint(x: -4, y: 0.7), control: CGPoint(x: 6, y: 2.4))
    leg.addCurve(to: CGPoint(x: -8, y: -54),
                 control1: CGPoint(x: -8, y: -18), control2: CGPoint(x: -5, y: -39))
    leg.closeSubpath()
    layer.addPath(leg)
    layer.setLineJoin(.round)
    layer.setLineWidth(1)
    layer.setFillColor(CGColor(red: 0.78, green: 0.66, blue: 0.51, alpha: 1))
    layer.setStrokeColor(CGColor(red: 0.38, green: 0.29, blue: 0.22, alpha: 1))
    layer.drawPath(using: .fillStroke)
    return layer
}

private func walkFrame(_ standing: CGImage, walk: Walk, cycle: CGFloat) -> CGImage {
    let base = bitmap(tile, tile)
    let bounds = CGRect(x: 0, y: 0, width: tile, height: tile)
    if walk.name == "australian-shepherd-puppy" {
        // The standing pose hides the far foreleg above its toes. Draw the
        // portion revealed when that leg swings out from behind the chest.
        base.saveGState()
        base.translateBy(x: 0, y: CGFloat(tile))
        base.scaleBy(x: 1, y: -1)
        let leg = CGMutablePath()
        leg.move(to: CGPoint(x: 110, y: 152))
        leg.addQuadCurve(to: CGPoint(x: 124, y: 171), control: CGPoint(x: 112, y: 163))
        base.setLineCap(.round)
        base.setStrokeColor(CGColor(red: 0.46, green: 0.34, blue: 0.27, alpha: 1))
        base.setLineWidth(9)
        base.addPath(leg)
        base.strokePath()
        base.setStrokeColor(CGColor(red: 0.89, green: 0.77, blue: 0.65, alpha: 1))
        base.setLineWidth(6.5)
        base.addPath(leg)
        base.strokePath()
        base.restoreGState()
    }
    base.draw(standing, in: bounds)
    let pixels = base.data!.assumingMemoryBound(to: UInt8.self)
    let frame = bitmap(tile, tile)
    frame.draw(base.makeImage()!, in: bounds)
    let output = frame.data!.assumingMemoryBound(to: UInt8.self)
    // The Borzoi’s near leg covers most of the far leg in the standing art.
    let separateForeleg = walk.name == "borzoi" || walk.name == "borzoi-puppy"
    let farForeleg = separateForeleg ? borzoiFarForeleg(puppy: walk.name == "borzoi-puppy") : nil

    for legs in [walk.hind, walk.front] {
        for y in (legs.top + 1)..<tile {
            let start = (y * tile + legs.left) * 4
            output.advanced(by: start).update(repeating: 0, count: (legs.right - legs.left) * 4)
        }
    }

    // A hind paw lands first, then its forepaw. The other side repeats half a cycle later.
    // Draw the farther limbs first so that the near legs can pass in front of them.
    for far in [true, false] {
        for front in [false, true] {
            let legs = front ? walk.front : walk.hind
            let customForeleg = separateForeleg && front
            let source = (customForeleg && far ? farForeleg?.data?.assumingMemoryBound(to: UInt8.self) : nil) ?? pixels
            let lift = front ? walk.frontLift : walk.hindLift
            let lag: CGFloat = (front ? 0.25 : 0) + (far ? 0.50 : 0)
            let offset = paw(at: cycle - lag, contact: front ? 0.68 : 0.64, stride: walk.stride, lift: lift)
            let ground: CGFloat = far ? legs.farGround : 177
            let depth = ground - CGFloat(legs.top)

            for y in (legs.top + 1)..<tile {
                var sourceY = CGFloat(y)
                for _ in 0..<3 {
                    let flex = min(1, max(0, (sourceY - CGFloat(legs.top)) / depth))
                    sourceY = CGFloat(y) + offset.y * flex * flex
                }
                let bend = min(1, max(0, (sourceY - CGFloat(legs.top)) / depth))
                let reach = offset.x * pow(bend, 1.5) - 0.32 * offset.y * sin(.pi * bend)
                // Keep a small overlap above the paws where the far limb joins the body.
                let overlap = far ? 5 * sin(.pi * bend) : 0
                let seam = legs.seam(at: sourceY) - overlap
                let left = far && !customForeleg ? seam : CGFloat(legs.left)
                let right = far || customForeleg ? CGFloat(legs.right) : seam
                for x in max(0, Int(floor(left + reach)))..<min(tile, Int(ceil(right + reach))) {
                    let sourceX = CGFloat(x) - reach
                    let x0 = Int(floor(sourceX)), y0 = Int(floor(sourceY))
                    let dx = sourceX - CGFloat(x0), dy = sourceY - CGFloat(y0)
                    let weights = [(1 - dx) * (1 - dy), dx * (1 - dy), (1 - dx) * dy, dx * dy]
                    var color = SIMD4<Double>(repeating: 0)
                    for (i, weight) in weights.enumerated() {
                        let sx = x0 + i % 2, sy = y0 + i / 2
                        guard (legs.top + 1..<tile).contains(sy), (legs.left..<legs.right).contains(sx) else { continue }
                        let inFarLeg = CGFloat(sx) >= legs.seam(at: CGFloat(sy)) - overlap
                        guard customForeleg || inFarLeg == far else { continue }
                        let index = (sy * tile + sx) * 4
                        color += SIMD4(Double(source[index]), Double(source[index + 1]),
                                       Double(source[index + 2]), Double(source[index + 3])) * weight
                    }
                    let index = (y * tile + x) * 4
                    let keep = 1 - color[3] / 255
                    for channel in 0..<4 {
                        output[index + channel] = UInt8(clamping: Int((color[channel] + keep * Double(output[index + channel])).rounded()))
                    }
                }
            }
        }
    }
    return frame.makeImage()!
}

private let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
private let breeds = Set(CommandLine.arguments.dropFirst(2))
for walk in walks where breeds.isEmpty || breeds.contains(walk.name) {
    let url = directory.appendingPathComponent(walk.name + ".png")
    let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
    let standing = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        .cropping(to: CGRect(x: 0, y: 0, width: tile, height: tile))!
    let columns = 4, rows = frameCount / columns
    let sheet = bitmap(columns * tile, rows * tile)
    for index in 0..<frameCount {
        let image = walkFrame(standing, walk: walk, cycle: CGFloat(index) / CGFloat(frameCount))
        let cell = CGRect(x: (index % columns) * tile, y: (rows - 1 - index / columns) * tile, width: tile, height: tile)
        sheet.draw(image, in: cell)
    }
    let output = directory.appendingPathComponent(walk.name + "-walk.png")
    let writer = CGImageDestinationCreateWithURL(output as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(writer, sheet.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(writer))
}
