import AppKit

struct RopeMotion {
    static let reach: CGFloat = 145
    private static let segmentCount = 16
    private var previous: [CGPoint] = []
    private(set) var points: [CGPoint] = []

    mutating func advance(anchor: CGPoint, pointer: CGPoint, floor: CGFloat, delta: Double) {
        let radius = Self.reach
        var target = CGPoint(x: pointer.x, y: max(floor, pointer.y))
        let dx = target.x - anchor.x, dy = target.y - anchor.y
        let distance = hypot(dx, dy)
        if distance > radius {
            target = CGPoint(x: anchor.x + dx * radius / distance, y: anchor.y + dy * radius / distance)
        }
        if points.isEmpty {
            points = (0...Self.segmentCount).map { node in
                let t = CGFloat(node) / CGFloat(Self.segmentCount)
                return CGPoint(x: anchor.x + t * (target.x - anchor.x),
                               y: max(floor, anchor.y + t * (target.y - anchor.y) - sin(t * .pi) * 12))
            }
            previous = points
        }
        let elapsed = min(0.05, max(0, delta))
        guard elapsed > 0 else { return }
        let steps = Int(ceil(elapsed * 120))
        let dt = CGFloat(elapsed) / CGFloat(steps)
        let length = (radius + 6) / CGFloat(Self.segmentCount)
        for _ in 0..<steps {
            let last = Self.segmentCount
            let grip = points[last]
            let tension = hypot(grip.x - anchor.x, grip.y - anchor.y) / radius
            let ease = 1 - exp(-(tension > 0.82 ? 10 : 19) * dt)
            var handle = CGPoint(x: grip.x + ease * (target.x - grip.x), y: grip.y + ease * (target.y - grip.y))
            let hdx = handle.x - anchor.x, hdy = handle.y - anchor.y
            let span = hypot(hdx, hdy)
            if span > radius {
                handle = CGPoint(x: anchor.x + hdx * radius / span, y: anchor.y + hdy * radius / span)
            }
            for i in 1..<last {
                let current = points[i]
                points[i] = CGPoint(x: current.x + (current.x - previous[i].x) * 0.985,
                                    y: max(floor, current.y + (current.y - previous[i].y) * 0.985 - 620 * dt * dt))
                previous[i] = current
            }
            points[0] = anchor
            points[last] = handle
            // Pin both ends and solve each pair several times so the slack can swing.
            for _ in 0..<7 {
                for i in 0..<last {
                    let a = points[i], b = points[i + 1]
                    let x = b.x - a.x, y = b.y - a.y
                    let gap = hypot(x, y)
                    guard gap > 0.001 else { continue }
                    let correction = (gap - length) / gap
                    if i > 0 {
                        let weight = i == last - 1 ? 1.0 : 0.5
                        points[i] = CGPoint(x: a.x + weight * x * correction,
                                            y: max(floor, a.y + weight * y * correction))
                    }
                    if i < last - 1 {
                        let weight = i == 0 ? 1.0 : 0.5
                        points[i + 1] = CGPoint(x: b.x - weight * x * correction,
                                                y: max(floor, b.y - weight * y * correction))
                    }
                }
            }
        }
    }
}

@MainActor
final class TugRope {
    private let canvas = RopeCanvas()
    private let window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
    private var motion = RopeMotion()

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

    var grip: CGPoint? { motion.points.last }

    func update(anchor: CGPoint, pointer: CGPoint, floor: CGFloat, delta: Double) {
        motion.advance(anchor: anchor, pointer: pointer, floor: floor, delta: delta)
        let bounds = motion.points.reduce(CGRect.null) { $0.union(CGRect(x: $1.x, y: $1.y, width: 1, height: 1)) }
            .insetBy(dx: -12, dy: -12).integral
        window.setFrame(bounds, display: false)
        canvas.points = motion.points.map { CGPoint(x: $0.x - bounds.minX, y: $0.y - bounds.minY) }
        canvas.needsDisplay = true
        if !window.isVisible { window.orderFrontRegardless() }
    }

    func clear() {
        window.orderOut(nil)
        motion = RopeMotion()
    }
}

private final class RopeCanvas: NSView {
    var points: [CGPoint] = []

    override func draw(_ dirtyRect: NSRect) {
        guard let mouth = points.first, let grip = points.last else { return }
        let rope = NSBezierPath()
        rope.move(to: mouth)
        for point in points.dropFirst() { rope.line(to: point) }
        rope.lineJoinStyle = .round
        rope.lineCapStyle = .round
        let edge = NSColor(srgbRed: 0.30, green: 0.23, blue: 0.17, alpha: 1)
        edge.setStroke()
        rope.lineWidth = 5
        rope.stroke()
        NSColor(srgbRed: 0.90, green: 0.70, blue: 0.43, alpha: 1).setStroke()
        rope.lineWidth = 2.8
        rope.stroke()
        let knot = NSBezierPath(ovalIn: CGRect(x: mouth.x - 3, y: mouth.y - 3, width: 6, height: 6))
        edge.setFill()
        knot.fill()
        let handle = NSBezierPath(ovalIn: CGRect(x: grip.x - 7, y: grip.y - 7, width: 14, height: 14))
        NSColor(srgbRed: 0.40, green: 0.65, blue: 0.49, alpha: 1).setFill()
        handle.fill()
        edge.setStroke()
        handle.lineWidth = 1.5
        handle.stroke()
    }
}
