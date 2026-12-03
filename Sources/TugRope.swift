import AppKit

struct TugRound {
    static let playHeight: CGFloat = 112
    private static let step = 1.0 / 120

    let endsAt: Double
    private let center: CGFloat
    private var elapsed = 0.0
    private var pendingTime = 0.0
    private var mayBiteAt = 0.45
    private var overpull = 0.0
    private var takesSlack = false
    private var mouthConnection: CGPoint?
    private var hand = CGPoint.zero
    private var motion = RopeMotion()

    private(set) var x: CGFloat
    private(set) var facing: CGFloat = 1
    private(set) var gripping = false
    private(set) var velocity: CGFloat = 0
    private(set) var brace: CGFloat = 0

    var points: [CGPoint] { motion.points }

    init(center: CGFloat, startsAt: Double) {
        self.center = center
        x = center
        endsAt = startsAt + 24
    }

    mutating func advance(pointer: CGPoint, floor: CGFloat, limits: ClosedRange<CGFloat>,
                          muzzle: CGPoint, delta: Double, reducedMotion: Bool) {
        let middle = bounded(center, limits)
        let playable = max(limits.lowerBound, middle - 240)...min(limits.upperBound, middle + 240)
        let target = CGPoint(x: bounded(pointer.x, playable),
                             y: bounded(pointer.y, (floor + 6)...(floor + Self.playHeight)))
        if motion.points.isEmpty {
            let roomToRight = playable.upperBound - x
            let roomToLeft = x - playable.lowerBound
            let preferRight = target.x >= x
            facing = (preferRight ? roomToRight >= 75 || roomToRight >= roomToLeft
                                  : roomToLeft < 75 && roomToRight > roomToLeft) ? 1 : -1
            let tip = CGPoint(x: bounded(x + facing * 75, playable), y: floor + 13)
            hand = target
            motion.seed(tip: tip, grip: RopeMotion.limited(target, from: tip), floor: floor)
        }

        pendingTime += min(0.075, max(0, delta))
        while pendingTime >= Self.step {
            pendingTime -= Self.step
            elapsed += Self.step
            update(target: target, floor: floor, limits: playable, muzzle: muzzle, reducedMotion: reducedMotion)
        }
    }

    private mutating func update(target: CGPoint, floor: CGFloat, limits: ClosedRange<CGFloat>,
                                 muzzle: CGPoint, reducedMotion: Bool) {
        let dt = CGFloat(Self.step)
        hand = eased(hand, toward: target, rate: 17, dt: dt)
        guard let tip = motion.points.first, let grip = motion.points.last else { return }

        if !gripping {
            let side = tip.x - x
            if abs(side) > 16 { facing = side.sign == .minus ? -1 : 1 }
            let jaw = mouth(at: floor, offset: muzzle)
            if elapsed >= mayBiteAt && hypot(tip.x - jaw.x, (tip.y - jaw.y) * 0.67) <= 18 {
                gripping = true
                takesSlack = true
                mouthConnection = tip
            }
        }

        var speed: CGFloat
        var handle = hand
        var effort: CGFloat = 0
        if gripping {
            let jaw = mouth(at: floor, offset: muzzle)
            // A dog keeps its footing and facing while its teeth are on the rope.
            if (handle.x - jaw.x) * facing < 7 { handle.x = jaw.x + facing * 7 }
            let span = hypot(grip.x - jaw.x, grip.y - jaw.y)
            let handDistance = hypot(handle.x - jaw.x, handle.y - jaw.y)
            let load = max(0, handDistance - RopeMotion.reach)
            if span < RopeMotion.reach - 11 { takesSlack = true }
            if span >= RopeMotion.reach - 2 { takesSlack = false }

            let taut = RopeMotion.reach - 1.5
            let heightDifference = grip.y - jaw.y
            let horizontalReach = sqrt(max(0, taut * taut - heightDifference * heightDifference))
            let slack = horizontalReach - (grip.x - jaw.x) * facing
            let retreat = takesSlack && load < 4 ? min(110, max(0, slack) * 11) : 0
            let drag = min(49, max(0, load - 5) * 1.9) * abs(handle.x - jaw.x) / max(1, handDistance)
            let pullRhythm: CGFloat = reducedMotion ? 1 : 0.82 + 0.18 * cos(elapsed * 12)
            speed = facing * (drag - retreat * pullRhythm)
            effort = reducedMotion ? 0 : min(3.3, retreat * 0.032 + load * 0.045) * pullRhythm

            // Reaching a taut rope from slack is a successful pull. Release only
            // when the player keeps asking for more reach than the dog can hold.
            overpull = load > 32 ? overpull + Self.step : max(0, overpull - 3 * Self.step)
            if overpull >= 0.75 {
                gripping = false
                takesSlack = false
                mouthConnection = nil
                overpull = 0
                mayBiteAt = elapsed + 0.85
                speed = 0
                effort = 0
                handle = hand
            }
        } else {
            let gap = tip.x - x - muzzle.x * facing
            speed = abs(gap) <= 4 ? 0 : bounded(gap * 11, -173...173)
        }

        velocity += (speed - velocity) * (1 - exp(-16 * dt))
        let proposed = x + velocity * dt
        x = bounded(proposed, limits)
        if x != proposed { velocity = 0 }
        brace += (effort - brace) * (1 - exp(-15 * dt))

        if let connection = mouthConnection {
            mouthConnection = eased(connection, toward: mouth(at: floor, offset: muzzle), rate: 28, dt: dt)
        }
        motion.step(anchor: mouthConnection, grip: handle, floor: floor + 4,
                    ceiling: floor + Self.playHeight + 13, dt: dt)
    }

    private func mouth(at floor: CGFloat, offset: CGPoint) -> CGPoint {
        CGPoint(x: x + facing * (offset.x - brace), y: floor + offset.y)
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

    mutating func step(anchor: CGPoint?, grip: CGPoint, floor: CGFloat, ceiling: CGFloat, dt: CGFloat) {
        let last = Self.segmentCount
        let firstFree = anchor == nil ? 0 : 1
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
        points[last] = anchor.map { Self.limited(grip, from: $0) } ?? grip

        // Alternate directions so corrections do not build up at the same end.
        let length = Self.reach / CGFloat(last)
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

        if anchor == nil {
            let tip = points[0]
            let limit = Self.limited(tip, from: points[last])
            // A fast cursor move can stretch the line before the short constraints converge.
            // Share the correction along the line and keep its existing velocity.
            for index in 0..<last {
                let share = CGFloat(last - index) / CGFloat(last)
                let dx = (limit.x - tip.x) * share, dy = (limit.y - tip.y) * share
                let y = bounded(points[index].y + dy, floor...ceiling)
                previous[index].x += dx
                previous[index].y += y - points[index].y
                points[index].x += dx
                points[index].y = y
            }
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

    func draw(_ points: [CGPoint], in frame: CGRect) {
        guard !points.isEmpty else { return }
        if window.frame != frame { window.setFrame(frame, display: false) }
        canvas.points = points.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) }
        canvas.needsDisplay = true
        if !window.isVisible { window.orderFrontRegardless() }
    }

    func clear() {
        window.orderOut(nil)
        canvas.points = []
    }
}

private final class RopeCanvas: NSView {
    var points: [CGPoint] = []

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
        let handle = NSBezierPath(ovalIn: CGRect(x: grip.x - 7, y: grip.y - 7, width: 14, height: 14))
        NSColor(srgbRed: 0.40, green: 0.65, blue: 0.49, alpha: 1).setFill()
        handle.fill()
        edge.setStroke()
        handle.lineWidth = 1.5
        handle.stroke()
    }
}
