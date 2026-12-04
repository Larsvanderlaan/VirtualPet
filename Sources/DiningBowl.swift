import AppKit

enum DishContents {
    case kibble, water

    static let mealDuration = 5.0
    private static let bites = [0.45, 0.88, 1.31, 1.74, 2.76, 3.19, 3.62, 4.05]

    static func mealMotion(at elapsed: Double) -> DiningMotion {
        let contacts = bites
        let lowered = [0.25...1.94, 2.57...4.23]
        let headDown = lowered.contains { $0.contains(elapsed) }
        let last = contacts.last { $0 <= elapsed }
        let next = contacts.first { $0 > elapsed }
        let since = last.map { elapsed - $0 } ?? .infinity
        let lead = next.map { $0 - elapsed } ?? .infinity
        let contact = max(0, 1 - min(lead, since) / 0.15)
        let chewing = (0...0.72).contains(since)
            ? 0.64 * abs(sin(since * 22)) * (1 - since / 0.86) : 0
        let edge = lowered.map { min(abs($0.lowerBound - elapsed), abs($0.upperBound - elapsed)) }.min() ?? 0
        return DiningMotion(headDown: headDown, jaw: CGFloat(headDown ? contact : chewing),
                            dip: CGFloat(headDown ? 0 : max(0, 1 - edge / 0.22)),
                            remaining: contacts.count { $0 > elapsed },
                            contactAge: since)
    }
}

struct DiningMotion {
    let headDown: Bool
    let jaw: CGFloat
    let dip: CGFloat
    let remaining: Int
    let contactAge: Double
}

@MainActor
final class DiningBowl {
    private let canvas = DishCanvas(frame: CGRect(x: 0, y: 0, width: 34, height: 29))
    private let window = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 34, height: 29),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

    init() {
        window.contentView = canvas
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hidesOnDeactivate = false
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
    }

    func show(_ contents: DishContents, at x: CGFloat, floor: CGFloat, facing: CGFloat, scale: CGFloat) {
        canvas.contents = contents
        canvas.facing = facing
        window.setContentSize(CGSize(width: 34 * scale, height: 29 * scale))
        canvas.bowlScale = scale
        update(contactAge: .infinity, remaining: DishContents.mealMotion(at: 0).remaining, jaw: 0)
        window.setFrameOrigin(CGPoint(x: x - 17 * scale, y: floor + (contents == .water ? 0 : 3)))
        window.orderFrontRegardless()
    }

    func update(_ motion: DiningMotion) {
        update(contactAge: motion.contactAge, remaining: motion.remaining, jaw: motion.jaw)
    }

    func update(contactAge: Double, remaining: Int, jaw: CGFloat) {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        canvas.remaining = remaining
        canvas.contactAge = reduced ? .infinity : contactAge
        canvas.nudge = reduced ? 0 : jaw
        canvas.needsDisplay = true
    }

    func clear() { window.orderOut(nil) }
}

private final class DishCanvas: NSView {
    var contents: DishContents = .kibble
    var remaining = 8
    var contactAge = Double.infinity
    var facing: CGFloat = 1
    var nudge: CGFloat = 0
    var bowlScale: CGFloat = 1

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: bowlScale, y: bowlScale)
        context.translateBy(x: 0.65 * nudge * facing, y: -0.45 * nudge)
        let lip = NSBezierPath(ovalIn: CGRect(x: 2.5, y: 8, width: 29, height: 9))
        let base = NSBezierPath()
        base.move(to: CGPoint(x: 3, y: 12))
        base.line(to: CGPoint(x: 8, y: 3))
        base.curve(to: CGPoint(x: 26, y: 3), controlPoint1: CGPoint(x: 12, y: 0.6),
                   controlPoint2: CGPoint(x: 22, y: 0.6))
        base.line(to: CGPoint(x: 31, y: 12))
        base.close()
        let outline = NSColor(srgbRed: 0.31, green: 0.23, blue: 0.17, alpha: 1)
        let body = contents == .water ? NSColor(srgbRed: 0.51, green: 0.70, blue: 0.77, alpha: 1)
            : NSColor(srgbRed: 0.46, green: 0.63, blue: 0.48, alpha: 1)
        body.setFill()
        outline.setStroke()
        base.lineWidth = 1.4
        base.fill()
        base.stroke()
        let inside = contents == .water ? NSColor(srgbRed: 0.71, green: 0.87, blue: 0.91, alpha: 1)
            : NSColor(srgbRed: 0.94, green: 0.82, blue: 0.62, alpha: 1)
        inside.setFill()
        lip.lineWidth = 1.4
        lip.fill()
        lip.stroke()
        if contents == .kibble {
            let bits: [(CGFloat, CGFloat)] = [(9, 11), (20, 13), (14, 13), (24, 11), (16, 10),
                                             (12, 10), (20, 10), (10, 13)]
            NSColor(srgbRed: 0.55, green: 0.32, blue: 0.18, alpha: 1).setFill()
            for (x, y) in bits.prefix(remaining) {
                NSBezierPath(roundedRect: CGRect(x: x, y: y, width: 3.5, height: 2.5),
                             xRadius: 0.9, yRadius: 0.9).fill()
            }
            if (0...0.24).contains(contactAge) {
                let progress = contactAge / 0.24
                let hop = CGFloat(sin(progress * .pi))
                NSColor(srgbRed: 0.62, green: 0.38, blue: 0.19, alpha: (1 - progress) * 0.92).setFill()
                NSBezierPath(ovalIn: CGRect(x: 16 - facing * (3 + 5 * progress), y: 13 + 9 * hop,
                                            width: 2.7, height: 2.0)).fill()
                NSBezierPath(ovalIn: CGRect(x: 19 + facing * 5 * progress, y: 13 + 5 * hop,
                                            width: 1.8, height: 1.4)).fill()
            }
        } else if (0...0.35).contains(contactAge) {
            let ripple = contactAge / 0.35
            let width = 4 + 16 * ripple
            let crest = NSBezierPath(ovalIn: CGRect(x: 17 - width / 2, y: WaterBowlLayout.surface - width / 9,
                                                     width: width, height: width * 2 / 9))
            NSColor(srgbRed: 0.34, green: 0.62, blue: 0.71, alpha: (1 - ripple) * 0.8).setStroke()
            crest.lineWidth = 1.1
            crest.stroke()
        }
    }
}
