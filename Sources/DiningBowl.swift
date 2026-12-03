import AppKit

enum DishContents {
    case kibble, water

    var duration: Double { self == .kibble ? 4.6 : 2.8 }

    func isLookingUp(at elapsed: Double) -> Bool {
        switch self {
        case .kibble: return (1.45...2.16).contains(elapsed)
        case .water: return (1.18...1.43).contains(elapsed)
        }
    }

    func remaining(at elapsed: Double) -> Int {
        guard self == .kibble else { return 0 }
        let eatingTime = elapsed - max(0, min(elapsed - 1.45, 0.71))
        return max(0, 8 - Int(max(0, eatingTime) / 0.46))
    }
}

@MainActor
final class DiningBowl {
    private let canvas = DishCanvas(frame: CGRect(x: 0, y: 0, width: 34, height: 19))
    private let window = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 34, height: 19),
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

    func show(_ contents: DishContents, at x: CGFloat, floor: CGFloat) {
        canvas.contents = contents
        update(elapsed: 0, drinking: false)
        window.setFrameOrigin(CGPoint(x: x - canvas.bounds.midX, y: floor + 3))
        window.orderFrontRegardless()
    }

    func update(elapsed: Double, drinking: Bool) {
        canvas.remaining = canvas.contents.remaining(at: elapsed)
        canvas.ripple = drinking ? (elapsed * 2.8).truncatingRemainder(dividingBy: 1) : nil
        canvas.needsDisplay = true
    }

    func clear() { window.orderOut(nil) }
}

private final class DishCanvas: NSView {
    var contents: DishContents = .kibble
    var remaining = 8
    var ripple: Double?

    override func draw(_ dirtyRect: NSRect) {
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
        } else if let ripple {
            let width = 4 + 16 * ripple
            let crest = NSBezierPath(ovalIn: CGRect(x: 17 - width / 2, y: 11.5 - width / 9,
                                                     width: width, height: width * 2 / 9))
            NSColor(srgbRed: 0.34, green: 0.62, blue: 0.71, alpha: (1 - ripple) * 0.8).setStroke()
            crest.lineWidth = 1.1
            crest.stroke()
        }
    }
}
