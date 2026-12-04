import AppKit

enum DishContents {
    case kibble, water
}

struct MealMotion {
    static let duration = 5.0
    private static let bites = [0.52, 0.94, 1.40, 1.84, 2.84, 3.24, 3.72, 4.16]
    static var initialPortions: Int { bites.count }

    let lowering: CGFloat
    let jaw: CGFloat
    let remaining: Int

    init(elapsed: Double, reduced: Bool = false) {
        let first = min(Self.ease((elapsed - 0.04) / 0.38), Self.ease((2.25 - elapsed) / 0.36))
        let second = min(Self.ease((elapsed - 2.38) / 0.40), Self.ease((4.67 - elapsed) / 0.43))
        let reach = max(first, second)
        lowering = reduced ? (reach > 0.5 ? 1 : 0) : CGFloat(reach)
        let eaten = Self.bites.prefix { $0 <= elapsed }
        remaining = Self.bites.count - eaten.count

        guard !reduced else {
            jaw = 0
            return
        }
        let before = Self.bites.dropFirst(eaten.count).first.map { $0 - elapsed } ?? 1
        let after = eaten.last.map { elapsed - $0 } ?? 1
        // At contact the jaw closes and a portion leaves the bowl. Two smaller
        // chewing movements follow while the paws stay planted.
        let pickup = Self.ease((0.16 - before) / 0.10) * Self.ease(before / 0.055)
        let chewWindow = Self.ease((after - 0.045) / 0.07) * Self.ease((0.38 - after) / 0.10)
        let chewing = 0.58 * chewWindow * pow(sin((after - 0.045) * 27), 2)
        jaw = CGFloat(max(pickup, chewing))
    }

    private static func ease(_ value: Double) -> Double {
        let t = min(1, max(0, value))
        return t * t * (3 - 2 * t)
    }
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

    func show(_ contents: DishContents, at x: CGFloat, floor: CGFloat, scale: CGFloat) {
        canvas.contents = contents
        window.setContentSize(CGSize(width: 34 * scale, height: 29 * scale))
        canvas.bowlScale = scale
        update(contactAge: .infinity, remaining: contents == .kibble ? MealMotion.initialPortions : 0)
        window.setFrameOrigin(CGPoint(x: x - 17 * scale, y: floor))
        window.orderFrontRegardless()
    }

    func update(contactAge: Double = .infinity, remaining: Int = 0) {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        canvas.remaining = remaining
        canvas.contactAge = reduced ? .infinity : contactAge
        canvas.needsDisplay = true
    }

    func clear() { window.orderOut(nil) }
}

private final class DishCanvas: NSView {
    var contents: DishContents = .kibble
    var remaining = MealMotion.initialPortions
    var contactAge = Double.infinity
    var bowlScale: CGFloat = 1

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: bowlScale, y: bowlScale)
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
            let bits: [(CGFloat, CGFloat)] = [(13.5, 10.2), (18.0, 10.4), (11.1, 11.7), (20.0, 11.9),
                                             (15.8, 12.8), (13.6, 13.0), (17.9, 12.1), (15.8, 10.9)]
            NSColor(srgbRed: 0.55, green: 0.32, blue: 0.18, alpha: 1).setFill()
            for (x, y) in bits.prefix(remaining) {
                NSBezierPath(roundedRect: CGRect(x: x, y: y, width: 3.5, height: 2.5),
                             xRadius: 0.9, yRadius: 0.9).fill()
            }
        } else if (0...0.35).contains(contactAge) {
            let ripple = contactAge / 0.35
            let width = 4 + 16 * ripple
            let crest = NSBezierPath(ovalIn: CGRect(x: 17 - width / 2, y: DiningBowlLayout.surface - width / 9,
                                                     width: width, height: width * 2 / 9))
            NSColor(srgbRed: 0.34, green: 0.62, blue: 0.71, alpha: (1 - ripple) * 0.8).setStroke()
            crest.lineWidth = 1.1
            crest.stroke()
        }
    }
}
