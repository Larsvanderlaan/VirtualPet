import AppKit

enum Pose { case idle, run, sleep, eat, spin, shy, play, sniff, carry, stretch }

struct PuppyArt {
    static func draw(in context: CGContext, rect: CGRect, coat: Int, stage: Int, pose: Pose,
                     facing: CGFloat, time: Double, phase: Double, visitor: Bool) {
        let scale = min(rect.width / 120, rect.height / 98)
        let grow: CGFloat = [0.90, 0.98, 1.06][min(2, max(0, stage))]
        let colors: [(UInt32, UInt32, UInt32)] = [
            (0xC7804A, 0x8E4C35, 0xFFE5BD), (0x777184, 0x494354, 0xF2E9EB),
            (0xB7806B, 0x774334, 0xFDE0CB), (0xD6A75B, 0x9F713F, 0xFFF1CB)
        ]
        let palette = colors[min(colors.count - 1, max(0, coat))]
        let outline: UInt32 = 0x3A2929
        let collar: UInt32 = visitor ? 0x8A83EA : 0x5ABC9B
        let step = CGFloat(sin(time * 14))
        let rush = pose == .run || pose == .play
        let sleeping = pose == .sleep
        let stretching = pose == .stretch
        let hop = pose == .play || pose == .spin ? abs(CGFloat(sin(Double.pi * 2 * phase))) * 11 : 0
        let bob = rush ? abs(step) * 3 : CGFloat(sin(time * 3)) * 0.7
        let turn = pose == .spin ? CGFloat(cos(phase * .pi * 4)) : 1
        let direction = turn < 0 ? -facing : facing
        let squash: CGFloat = pose == .spin ? max(0.23, abs(turn)) : 1
        let headDrop: CGFloat = pose == .eat ? 8 + abs(step) * 3 : pose == .sniff || stretching ? 7 : pose == .shy ? 4 : 0

        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.maxY - 11 * scale)
        context.scaleBy(x: scale, y: scale)
        context.addEllipse(in: CGRect(x: -36, y: -3, width: 72, height: 9))
        context.setFillColor(color(0x382B2D, alpha: 0.18))
        context.fillPath()
        if pose == .eat || pose == .sniff {
            if pose == .eat {
                context.saveGState()
                context.scaleBy(x: facing, y: 1)
                context.translateBy(x: 35, y: -1)
                path(context, fill: 0x63A996, stroke: outline) { p in
                    p.move(to: CGPoint(x: -8, y: -1))
                    p.addQuadCurve(to: CGPoint(x: 8, y: -1), control: CGPoint(x: 0, y: -4))
                    p.addLine(to: CGPoint(x: 11, y: -8))
                    p.addLine(to: CGPoint(x: -11, y: -8))
                    p.closeSubpath()
                }
                oval(context, x: -7, y: -10, w: 14, h: 4, fill: 0xF7C683)
                context.restoreGState()
            }
        }
        context.translateBy(x: 0, y: -(hop + bob))
        context.scaleBy(x: direction * squash * grow * (stretching ? 1.12 : 1),
                        y: grow * (sleeping ? 0.67 : stretching ? 0.85 : 1))

        // Tail and far legs.
        context.saveGState()
        context.translateBy(x: -29, y: -25)
        let wag = sleeping ? 0.1 : CGFloat(sin(time * (rush ? 21 : 8))) * (pose == .shy ? 0.13 : 0.38)
        context.rotate(by: wag)
        path(context, fill: palette.0, stroke: outline) { p in
            p.move(to: CGPoint(x: 3, y: 4))
            p.addCurve(to: CGPoint(x: -24, y: -12), control1: CGPoint(x: -7, y: 8), control2: CGPoint(x: -21, y: 2))
            p.addCurve(to: CGPoint(x: -21, y: -20), control1: CGPoint(x: -27, y: -19), control2: CGPoint(x: -25, y: -23))
            p.addQuadCurve(to: CGPoint(x: 4, y: -3), control: CGPoint(x: -13, y: -6))
            p.closeSubpath()
        }
        context.restoreGState()

        for (i, x) in [-26.0, -10, 12, 25].enumerated() {
            let swing: CGFloat = rush ? step * (i.isMultiple(of: 2) ? 6 : -6) : 0
            let lift = rush ? max(0, swing * 0.65) : 0
            let foot = x + swing
            path(context, fill: i.isMultiple(of: 2) ? palette.1 : palette.2, stroke: outline) { p in
                p.move(to: CGPoint(x: x - 6, y: -21))
                p.addLine(to: CGPoint(x: foot - 7, y: -8 - lift))
                p.addQuadCurve(to: CGPoint(x: foot + 6, y: -3 - lift), control: CGPoint(x: foot - 9, y: -1 - lift))
                p.addQuadCurve(to: CGPoint(x: foot + 7, y: -12 - lift), control: CGPoint(x: foot + 11, y: -6 - lift))
                p.addLine(to: CGPoint(x: x + 8, y: -20))
                p.closeSubpath()
            }
        }

        // Body, chest, and collar.
        oval(context, x: -37, y: -41, w: 71, h: 34, fill: palette.0, stroke: outline)
        oval(context, x: -8, y: -32, w: 34, h: 22, fill: palette.2)
        context.saveGState()
        context.translateBy(x: 12, y: -27 + headDrop / 2)
        context.rotate(by: -0.23)
        oval(context, x: -8, y: -11, w: 25, h: 19, fill: collar, stroke: outline)
        oval(context, x: 10, y: 3, w: 7, h: 8, fill: 0xFFE293, stroke: outline)
        context.restoreGState()

        context.saveGState()
        context.translateBy(x: 18 + (pose == .shy ? -5 : 0), y: -46 + headDrop)
        context.rotate(by: pose == .eat ? 0.27 : pose == .shy ? -0.12 : CGFloat(sin(time * 3)) * 0.025)

        // The wide forehead, floppy ear, and muzzle form the silhouette.
        oval(context, x: -22, y: -28, w: 47, h: 44, fill: palette.0, stroke: outline)
        path(context, fill: palette.1, stroke: outline) { p in
            p.move(to: CGPoint(x: -10, y: -22))
            p.addCurve(to: CGPoint(x: -15, y: 8), control1: CGPoint(x: -26, y: -30), control2: CGPoint(x: -33, y: 4))
            p.addCurve(to: CGPoint(x: -8, y: -15), control1: CGPoint(x: -4, y: 10), control2: CGPoint(x: -13, y: -7))
            p.addQuadCurve(to: CGPoint(x: -10, y: -22), control: CGPoint(x: -3, y: -21))
            p.closeSubpath()
        }
        path(context, fill: palette.2) { p in
            p.move(to: CGPoint(x: 12, y: -25))
            p.addQuadCurve(to: CGPoint(x: 3, y: 1), control: CGPoint(x: 4, y: -17))
            p.addCurve(to: CGPoint(x: 23, y: 2), control1: CGPoint(x: 8, y: 12), control2: CGPoint(x: 20, y: 11))
            p.addQuadCurve(to: CGPoint(x: 12, y: -25), control: CGPoint(x: 13, y: -10))
            p.closeSubpath()
        }
        oval(context, x: 6, y: -2, w: 29, h: 18, fill: palette.2, stroke: outline)
        if sleeping || time.truncatingRemainder(dividingBy: 4.7) > 4.55 {
            path(context, stroke: outline) { p in
                p.move(to: CGPoint(x: 5, y: -7))
                p.addQuadCurve(to: CGPoint(x: 13, y: -7), control: CGPoint(x: 9, y: -3))
            }
        } else {
            oval(context, x: 5, y: -14, w: 7, h: 10, fill: outline)
            oval(context, x: 6, y: -13, w: 3, h: 3, fill: 0xFFFBEB)
        }
        oval(context, x: 0, y: -1, w: 8, h: 5, fill: 0xE7977B)
        oval(context, x: 26, y: -4, w: 11, h: 8, fill: outline)
        oval(context, x: 28, y: -3, w: 4, h: 2, fill: 0xAC8580)
        path(context, stroke: outline, line: 1.65) { p in
            p.move(to: CGPoint(x: 28, y: 5))
            p.addQuadCurve(to: CGPoint(x: 20, y: 9), control: CGPoint(x: 24, y: 12))
        }
        if pose == .play || pose == .eat {
            oval(context, x: 22, y: 9, w: 6, h: 6, fill: 0xEA8D94, stroke: outline)
        }
        if pose == .carry {
            oval(context, x: 26, y: 8, w: 14, h: 13, fill: 0xBBDA5A, stroke: outline)
            path(context, stroke: 0xFFFAEC, line: 1.4) { p in
                p.move(to: CGPoint(x: 29, y: 10))
                p.addQuadCurve(to: CGPoint(x: 37, y: 18), control: CGPoint(x: 35, y: 12))
            }
        }
        context.restoreGState()
        context.restoreGState()
    }

    private static func color(_ rgb: UInt32, alpha: CGFloat = 1) -> CGColor {
        CGColor(red: CGFloat((rgb >> 16) & 255) / 255,
                green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }

    private static func oval(_ c: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                             fill: UInt32, stroke: UInt32? = nil) {
        path(c, fill: fill, stroke: stroke) { $0.addEllipse(in: CGRect(x: x, y: y, width: w, height: h)) }
    }

    private static func path(_ c: CGContext, fill: UInt32? = nil, stroke: UInt32? = nil,
                             line: CGFloat = 2.4, _ make: (CGMutablePath) -> Void) {
        let path = CGMutablePath()
        make(path)
        c.addPath(path)
        c.setLineWidth(line)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        if let fill { c.setFillColor(color(fill)) }
        if let stroke { c.setStrokeColor(color(stroke)) }
        c.drawPath(using: fill == nil ? .stroke : stroke == nil ? .fill : .fillStroke)
    }
}

final class PuppyCanvas: NSView {
    override var isFlipped: Bool { true }
    var coat = 0
    var stage = 0
    var pose = Pose.idle
    var facing: CGFloat = 1
    var time = 1.0
    var phase = 0.0
    var visitor = false
    var caption = ""
    var click: (() -> Void)?
    var contextClick: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { click?() }
    override func rightMouseDown(with event: NSEvent) { contextClick?() }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        PuppyArt.draw(in: context, rect: bounds, coat: coat, stage: stage, pose: pose,
                      facing: facing, time: time, phase: phase, visitor: visitor)
        let label = caption.isEmpty ? (pose == .sleep ? "z z" : pose == .shy ? "…" : "") : caption
        guard !label.isEmpty else { return }
        let paper = NSColor(srgbRed: 1, green: 0.98, blue: 0.93, alpha: 0.98)
        let ink = NSColor(srgbRed: 0.24, green: 0.17, blue: 0.17, alpha: 1)
        let text = NSAttributedString(string: label, attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: ink
        ])
        let size = text.boundingRect(with: NSSize(width: 124, height: 24), options: [.usesLineFragmentOrigin]).size
        let pill = CGRect(x: bounds.midX - size.width / 2 - 6, y: 4, width: size.width + 12, height: 17)
        paper.setFill()
        NSBezierPath(roundedRect: pill, xRadius: 7, yRadius: 7).fill()
        text.draw(in: CGRect(x: pill.minX + 6, y: pill.minY + 2.5, width: size.width + 1, height: 13))
    }
}
