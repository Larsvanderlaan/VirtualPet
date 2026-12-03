import AppKit

struct TugRound {
    static let playHeight: CGFloat = 112
    private static let step = 1.0 / 120
    private static let gripStretch: CGFloat = 18

    let endsAt: Double
    private var elapsed = 0.0
    private var pendingTime = 0.0
    private var mayBiteAt = 0.45
    private var previousPointer: CGPoint?
    private var hand = CGPoint.zero
    private var motion = RopeMotion()

    private(set) var x: CGFloat
    private(set) var facing: CGFloat = 1
    private(set) var gripping = false
    private(set) var velocity: CGFloat = 0
    private(set) var brace: CGFloat = 0
    private(set) var tension: CGFloat = 0

    var points: [CGPoint] { motion.points }

    init(startX: CGFloat, startsAt: Double) {
        x = startX
        endsAt = startsAt + 24
    }

    mutating func advance(pointer: CGPoint, floor: CGFloat, visible: CGRect, dogLimits: ClosedRange<CGFloat>,
                          muzzle: CGPoint, delta: Double, reducedMotion: Bool) {
        let inset = min(8, visible.width / 2)
        let handleLimits = (visible.minX + inset)...(visible.maxX - inset)
        let target = CGPoint(x: bounded(pointer.x, handleLimits),
                             y: bounded(pointer.y, (floor + 6)...(floor + Self.playHeight)))
        if motion.points.isEmpty {
            let roomToRight = handleLimits.upperBound - x
            let roomToLeft = x - handleLimits.lowerBound
            let preferRight = target.x >= x
            facing = (preferRight ? roomToRight >= 75 || roomToRight >= roomToLeft
                                  : roomToLeft < 75 && roomToRight > roomToLeft) ? 1 : -1
            let tip = CGPoint(x: bounded(x + facing * 75, handleLimits), y: floor + 13)
            hand = target
            motion.seed(tip: RopeMotion.limited(tip, from: target), grip: target, floor: floor)
        }

        let frameTime = min(0.075, max(0, delta))
        let previous = previousPointer ?? target
        previousPointer = target
        pendingTime += frameTime
        while pendingTime >= Self.step {
            pendingTime -= Self.step
            elapsed += Self.step
            let progress = CGFloat(max(0, 1 - pendingTime / frameTime))
            let sampled = CGPoint(x: previous.x + (target.x - previous.x) * progress,
                                  y: previous.y + (target.y - previous.y) * progress)
            update(target: sampled, floor: floor, dogLimits: dogLimits, ropeLimits: handleLimits,
                   muzzle: muzzle, reducedMotion: reducedMotion)
        }
    }

    private mutating func update(target: CGPoint, floor: CGFloat, dogLimits: ClosedRange<CGFloat>,
                                 ropeLimits: ClosedRange<CGFloat>, muzzle: CGPoint, reducedMotion: Bool) {
        let dt = CGFloat(Self.step)
        let priorHand = hand
        hand = eased(hand, toward: target, rate: 50, dt: dt)
        guard let tip = motion.points.first else { return }

        let side = tip.x - x
        if !gripping && abs(side) > 16 { facing = side < 0 ? -1 : 1 }
        let jaw = mouth(at: floor, offset: muzzle)
        let dx = hand.x - jaw.x, dy = hand.y - jaw.y
        let span = max(1, hypot(dx, dy))
        let canHold = span <= RopeMotion.reach + Self.gripStretch && dx * facing >= -9
        if gripping && !canHold {
            gripping = false
            tension = 0
            mayBiteAt = elapsed + 0.55
        } else if !gripping && canHold && elapsed >= mayBiteAt
                    && hypot(tip.x - jaw.x, (tip.y - jaw.y) * 0.48) <= 15 {
            gripping = true
        }

        let speed: CGFloat
        var effort: CGFloat = 0
        if gripping {
            let taut = RopeMotion.reach - 3
            let stretch = max(0, span - taut)
            let tautness = bounded((span - (taut - 17)) / 19, 0...1)
            let outward = ((hand.x - priorHand.x) * dx + (hand.y - priorHand.y) * dy) / (dt * span)
            let yank = bounded(outward * 0.10, 0...34) * tautness
            tension += (stretch + yank - tension) * (1 - exp(-21 * dt))

            let horizontalReach = sqrt(max(0, taut * taut - dy * dy))
            let slack = horizontalReach - dx * facing
            let retreat = min(105, max(0, slack - 4) * 6) * (1 - tautness)
            let drag = min(145, max(0, tension - 5) * 3.1) * abs(dx) / span
            let rhythm: CGFloat = reducedMotion ? 1 : 0.90 + 0.10 * cos(elapsed * 10)
            speed = facing * (drag - retreat * rhythm)
            effort = reducedMotion ? 0 : min(4.4, retreat * 0.027 + tension * 0.038)
        } else {
            let gap = tip.x - jaw.x
            let stride = min(330, max(0, abs(gap) - 4) * 8)
            speed = gap < 0 ? -stride : stride
        }

        velocity += (speed - velocity) * (1 - exp(-16 * dt))
        let proposed = x + velocity * dt
        x = bounded(proposed, dogLimits)
        if x != proposed { velocity = 0 }
        brace += (effort - brace) * (1 - exp(-15 * dt))

        let anchor = gripping ? mouth(at: floor, offset: muzzle) : nil
        let tipLimits = (dogLimits.lowerBound - muzzle.x)...(dogLimits.upperBound + muzzle.x)
        motion.step(anchor: anchor, grip: hand, floor: floor + 4,
                    ceiling: floor + Self.playHeight + 13, ropeLimits: ropeLimits, tipLimits: tipLimits, dt: dt)
    }

    private func mouth(at floor: CGFloat, offset: CGPoint) -> CGPoint {
        CGPoint(x: x + facing * (offset.x - brace), y: floor + offset.y)
    }

    static func drawingBounds(in visible: CGRect, floor: CGFloat) -> CGRect {
        CGRect(x: visible.minX, y: floor, width: visible.width, height: Self.playHeight + 29).integral
    }
}

private func bounded(_ value: CGFloat, _ range: ClosedRange<CGFloat>) -> CGFloat {
    min(range.upperBound, max(range.lowerBound, value))
}

private func eased(_ value: CGPoint, toward goal: CGPoint, rate: CGFloat, dt: CGFloat) -> CGPoint {
    let blend = 1 - exp(-rate * dt)
    return CGPoint(x: value.x + (goal.x - value.x) * blend, y: value.y + (goal.y - value.y) * blend)
}

private struct RopeMotion {
    static let reach: CGFloat = 145
    private static let segmentCount = 18
    private var previous: [CGPoint] = []
    private(set) var points: [CGPoint] = []

    static func limited(_ grip: CGPoint, from anchor: CGPoint) -> CGPoint {
        let dx = grip.x - anchor.x, dy = grip.y - anchor.y
        let distance = hypot(dx, dy)
        guard distance > reach else { return grip }
        return CGPoint(x: anchor.x + dx * reach / distance, y: anchor.y + dy * reach / distance)
    }

    mutating func seed(tip: CGPoint, grip: CGPoint, floor: CGFloat) {
        points = (0...Self.segmentCount).map { index in
            let t = CGFloat(index) / CGFloat(Self.segmentCount)
            return CGPoint(x: tip.x + (grip.x - tip.x) * t,
                           y: max(floor + 4, tip.y + (grip.y - tip.y) * t - sin(t * .pi) * 18))
        }
        previous = points
    }

    mutating func step(anchor: CGPoint?, grip: CGPoint, floor: CGFloat, ceiling: CGFloat,
                       ropeLimits: ClosedRange<CGFloat>, tipLimits: ClosedRange<CGFloat>, dt: CGFloat) {
        let last = Self.segmentCount
        let firstFree = anchor == nil ? 0 : 1
        if anchor == nil {
            let dx = grip.x - points[last].x, dy = grip.y - points[last].y
            let distance = hypot(dx, dy)
            if distance > Self.reach / 2 {
                // Carry a free rope through a cursor jump without turning the jump into spring velocity.
                let share = 1 - Self.reach / (2 * distance)
                for index in 0..<last {
                    points[index].x += dx * share
                    previous[index].x += dx * share
                    let y = bounded(points[index].y + dy * share, floor...ceiling)
                    previous[index].y += y - points[index].y
                    points[index].y = y
                }
            }
        }
        for index in firstFree..<last {
            let point = points[index]
            points[index] = CGPoint(x: point.x + (point.x - previous[index].x) * 0.977,
                                    y: bounded(point.y + (point.y - previous[index].y) * 0.977 - 610 * dt * dt,
                                               floor...ceiling))
            previous[index] = point
        }
        if let anchor {
            previous[0] = points[0]
            points[0] = anchor
        }
        points[last] = grip

        // Alternate directions so corrections do not build up at the same end.
        let span = anchor.map { hypot(grip.x - $0.x, grip.y - $0.y) } ?? 0
        let length = max(Self.reach, span) / CGFloat(last)
        for pass in 0..<16 {
            for step in 0..<last {
                let index = pass.isMultiple(of: 2) ? step : last - 1 - step
                let a = points[index], b = points[index + 1]
                let dx = b.x - a.x, dy = b.y - a.y
                let distance = hypot(dx, dy)
                guard distance > 0.001 else { continue }
                let movesA = index >= firstFree
                let movesB = index + 1 < last
                let weight = (distance - length) / distance * (movesA && movesB ? 0.5 : 1)
                if movesA {
                    points[index] = CGPoint(x: a.x + dx * weight, y: bounded(a.y + dy * weight, floor...ceiling))
                }
                if movesB {
                    points[index + 1] = CGPoint(x: b.x - dx * weight, y: bounded(b.y - dy * weight, floor...ceiling))
                }
            }
        }

        if let anchor {
            let straightening = bounded((span - (Self.reach - 10)) / 10, 0...1) * 0.65
            for index in 1..<last {
                let fraction = CGFloat(index) / CGFloat(last)
                let goal = CGPoint(x: anchor.x + (grip.x - anchor.x) * fraction,
                                   y: anchor.y + (grip.y - anchor.y) * fraction)
                let before = points[index]
                points[index].x += (goal.x - before.x) * straightening
                points[index].y += (goal.y - before.y) * straightening
                previous[index].x += points[index].x - before.x
                previous[index].y += points[index].y - before.y
            }
        } else {
            let tip = points[0]
            let limit = Self.limited(tip, from: points[last])
            // Keep the free end on the screen where the dog can grab it, even at the edge.
            let tipX = bounded(limit.x, tipLimits)
            // A fast cursor move can stretch the line before the short constraints converge.
            // Share the correction along the line and keep its existing velocity.
            for index in 0..<last {
                let share = CGFloat(last - index) / CGFloat(last)
                let x = bounded(points[index].x + (tipX - tip.x) * share, ropeLimits)
                let y = bounded(points[index].y + (limit.y - tip.y) * share, floor...ceiling)
                previous[index].x += x - points[index].x
                previous[index].y += y - points[index].y
                points[index] = CGPoint(x: x, y: y)
            }
            if tipX != limit.x { previous[0].x = points[0].x }
        }
    }
}

@MainActor
final class TugRope {
    private let canvas = RopeCanvas()
    private let window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)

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

    func draw(_ points: [CGPoint], in frame: CGRect, heldByDogs: Bool = false) {
        guard !points.isEmpty else { return }
        let resized = window.frame != frame
        if resized { window.setFrame(frame, display: false) }
        let localPoints = points.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) }
        canvas.update(localPoints, heldByDogs: heldByDogs)
        if resized { canvas.needsDisplay = true }
        if !window.isVisible { window.orderFrontRegardless() }
    }

    func clear() {
        window.orderOut(nil)
        canvas.update([], heldByDogs: false)
    }
}

private final class RopeCanvas: NSView {
    private var points: [CGPoint] = []
    private var heldByDogs = false
    private var ropeBounds = CGRect.null

    func update(_ points: [CGPoint], heldByDogs: Bool) {
        let bounds = points.reduce(CGRect.null) { bounds, point in
            bounds.union(CGRect(x: point.x - 9, y: point.y - 9, width: 18, height: 18))
        }
        let changed = ropeBounds.union(bounds)
        self.points = points
        self.heldByDogs = heldByDogs
        ropeBounds = bounds
        if !changed.isNull { setNeedsDisplay(changed) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let mouth = points.first, let grip = points.last else { return }
        let rope = NSBezierPath()
        rope.move(to: mouth)
        var from = mouth
        for i in 1..<(points.count - 1) {
            let turn = points[i], next = points[i + 1]
            let end = CGPoint(x: (turn.x + next.x) / 2, y: (turn.y + next.y) / 2)
            let control1 = CGPoint(x: (from.x + 2 * turn.x) / 3, y: (from.y + 2 * turn.y) / 3)
            let control2 = CGPoint(x: (end.x + 2 * turn.x) / 3, y: (end.y + 2 * turn.y) / 3)
            rope.curve(to: end, controlPoint1: control1, controlPoint2: control2)
            from = end
        }
        rope.line(to: grip)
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
        if heldByDogs {
            NSBezierPath(ovalIn: CGRect(x: grip.x - 3, y: grip.y - 3, width: 6, height: 6)).fill()
            return
        }
        let handle = NSBezierPath(ovalIn: CGRect(x: grip.x - 7, y: grip.y - 7, width: 14, height: 14))
        NSColor(srgbRed: 0.40, green: 0.65, blue: 0.49, alpha: 1).setFill()
        handle.fill()
        edge.setStroke()
        handle.lineWidth = 1.5
        handle.stroke()
    }
}
