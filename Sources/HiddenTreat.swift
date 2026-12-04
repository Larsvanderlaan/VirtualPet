import AppKit

struct HiddenTreatTrail {
    enum Phase { case landing, firstSniff, finalSniff, reveal, chew }

    let spot: CGFloat
    let firstStop: CGFloat
    let facing: CGFloat
    var phase = Phase.landing

    init(spot: CGFloat, from dog: CGFloat, within limits: ClosedRange<CGFloat>) {
        self.spot = spot
        let left = max(limits.lowerBound, spot - 112)
        let right = min(limits.upperBound, spot + 112)
        let preferLeft = dog < spot
        let preferred = preferLeft ? left : right
        let other = preferLeft ? right : left
        let useOther = abs(other - spot) > abs(preferred - spot) && abs(preferred - spot) < 72
            || abs(other - spot) >= 72 && abs(preferred - dog) < 28
        firstStop = useOther ? other : preferred
        facing = firstStop <= spot ? 1 : -1
    }
}

/// The player sees a position marker while hiding the treat. The treat itself appears at discovery.
@MainActor
final class HiddenTreatMarker {
    private let frame = NSRect(x: 0, y: 0, width: 28, height: 23)
    private lazy var canvas = TreatCanvas(frame: frame)
    private lazy var panel: NSPanel = {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.contentView = canvas
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .ignoresCycle]
        return panel
    }()

    func show(at x: CGFloat, floor: CGFloat, preview: Bool) {
        canvas.preview = preview
        canvas.needsDisplay = true
        panel.setFrameOrigin(CGPoint(x: x - frame.midX, y: floor + 3))
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func clear() { if panel.isVisible { panel.orderOut(nil) } }
}

private final class TreatCanvas: NSView {
    var preview = false

    override func draw(_ dirtyRect: NSRect) {
        let outline = NSColor(srgbRed: 0.41, green: 0.25, blue: 0.15, alpha: 1)
        if preview {
            let mark = NSBezierPath()
            mark.move(to: CGPoint(x: 8, y: 16))
            mark.line(to: CGPoint(x: bounds.midX, y: 5))
            mark.line(to: CGPoint(x: 20, y: 16))
            mark.lineWidth = 2.5
            mark.lineCapStyle = .round
            mark.lineJoinStyle = .round
            NSColor(srgbRed: 0.24, green: 0.47, blue: 0.30, alpha: 0.88).setStroke()
            mark.stroke()
        } else {
            let cookie = NSBezierPath(roundedRect: CGRect(x: 7, y: 3, width: 14, height: 8), xRadius: 3, yRadius: 3)
            NSColor(srgbRed: 0.78, green: 0.52, blue: 0.29, alpha: 1).setFill()
            cookie.fill()
            outline.setStroke()
            cookie.lineWidth = 1.2
            cookie.stroke()
            outline.setFill()
            for point in [CGPoint(x: 10, y: 5), CGPoint(x: 14, y: 8), CGPoint(x: 17, y: 5)] {
                NSBezierPath(ovalIn: CGRect(origin: point, size: CGSize(width: 1.3, height: 1.3))).fill()
            }
        }
    }
}
