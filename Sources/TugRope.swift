import AppKit

struct TugStance {
    static let pawLine: CGFloat = 7

    var lean: CGFloat = 0
    var height: CGFloat = 1
    var lift: CGFloat = 0
    var pitch: CGFloat = 0

    func transform(keepingPawsAt line: CGFloat) -> CGAffineTransform {
        let cosine = cos(pitch), sine = sin(pitch)
        let shear = lean * cosine - height * sine
        let stretch = lean * sine + height * cosine
        return CGAffineTransform(a: cosine, b: sine, c: shear, d: stretch,
                                 tx: -shear * line, ty: (1 - stretch) * line)
    }

    mutating func ease(toward goal: TugStance, dt: CGFloat) {
        let blend = 1 - exp(-18 * dt)
        lean += (goal.lean - lean) * blend
        height += (goal.height - height) * blend
        pitch += (goal.pitch - pitch) * blend
        lift = goal.lift
    }
}

struct TugRound {
    struct Dog {
        let muzzle: CGPoint
        let pawLine: CGFloat
        let jumpHeight: CGFloat
    }

    private struct Jump {
        static let duration = 0.46
        let segment: Int
        let startedAt: Double
        let origin: CGFloat
        let travel: CGFloat
    }

    static let playHeight: CGFloat = 112
    private static let step = 1.0 / 120
    private static let gripStretch: CGFloat = 25

    let endsAt: Double
    private let playfulness: Double
    private var elapsed = 0.0
    private var pendingTime = 0.0
    private var mayBiteAt = 0.45
    private var mayJumpAt = 0.45
    private var reachingSince: Double?
    private var watchingSince: Double?
    private var crouchingSince: Double?
    private var jump: Jump?
    private var lastJumpAim: CGPoint?
    private var jumpAttempts = 0
    private var landingUntil = 0.0
    private var overpull = 0.0
    private var previousPointer: CGPoint?
    private var hand = CGPoint.zero
    private var motion = RopeMotion()
    private var gripSegment: Int?
    private var caughtAt = 0.0
    private var contact = CGPoint.zero

    private(set) var x: CGFloat
    private(set) var facing: CGFloat = 1
    private(set) var velocity: CGFloat = 0
    private(set) var stance = TugStance()
    private(set) var resting = false
    private var tension: CGFloat = 0

    var gripping: Bool { gripSegment != nil }
    var bracing: Bool {
        gripping || reachingSince != nil || crouchingSince != nil || watchingSince != nil
            || jump != nil || elapsed < landingUntil
    }
    var airborneStep: Double? {
        jump.map { 0.08 + 0.60 * (elapsed - $0.startedAt) / Jump.duration }
    }

    var points: [CGPoint] { motion.points }

    init(startX: CGFloat, startsAt: Double, playfulness: Double) {
        x = startX
        endsAt = startsAt + 24
        self.playfulness = min(1, max(0, playfulness))
    }

    mutating func advance(pointer: CGPoint, floor: CGFloat, visible: CGRect, dogLimits: ClosedRange<CGFloat>,
                          dog: Dog, delta: Double, reducedMotion: Bool) {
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
            update(target: sampled, pointerHeight: pointer.y - floor, floor: floor, dogLimits: dogLimits,
                   ropeLimits: handleLimits, dog: dog, reducedMotion: reducedMotion)
        }
    }

    private mutating func update(target: CGPoint, pointerHeight: CGFloat, floor: CGFloat,
                                 dogLimits: ClosedRange<CGFloat>, ropeLimits: ClosedRange<CGFloat>,
                                 dog: Dog, reducedMotion: Bool) {
        let dt = CGFloat(Self.step)
        let priorHand = hand
        hand = eased(hand, toward: target, rate: 50, dt: dt)
        guard let tip = motion.points.first else { return }

        var goal = TugStance()
        resting = false
        if !gripping && jump == nil {
            let watchHeight: CGFloat = watchingSince == nil ? 25 : 20
            let lookingUp = hand.y > floor + dog.muzzle.y + watchHeight && abs(hand.x - x) < 82
            let side = (lookingUp ? hand.x : tip.x) - x
            if abs(side) > 12 { facing = side < 0 ? -1 : 1 }
            if lookingUp {
                let still = hypot(hand.x - priorHand.x, hand.y - priorHand.y) < 125 * dt
                let aim = CGPoint(x: target.x, y: pointerHeight)
                if let lastJumpAim, hypot(aim.x - lastJumpAim.x, aim.y - lastJumpAim.y) > 18 {
                    jumpAttempts = 0
                }
                let attempts = playfulness > 0.56 ? 3 : 2
                let mayJump = !reducedMotion && still && elapsed >= mayJumpAt
                    && pointerHeight <= Self.playHeight + 10 && jumpAttempts < attempts
                goal = watchRope(floor: floor, dog: dog, mayJump: mayJump)
                if jump != nil {
                    lastJumpAim = aim
                    jumpAttempts += 1
                }
            } else {
                watchingSince = nil
                crouchingSince = nil
                lastJumpAim = nil
                jumpAttempts = 0
                goal = reachForTip(tip, floor: floor, dog: dog, reducedMotion: reducedMotion)
            }
        }

        if let jump {
            let progress = bounded(CGFloat((elapsed - jump.startedAt) / Jump.duration), 0...1)
            let position = bounded(jump.origin + jump.travel * progress * (2 - progress), dogLimits)
            velocity = (position - x) / dt
            x = position
            goal.lift = reducedMotion ? 0 : dog.jumpHeight * 4 * progress * (1 - progress)
            goal.lean = 0.12
            goal.height = 1.12
            goal.pitch = 0.23 * sin(2 * .pi * progress)
            if !gripping && !reducedMotion && elapsed >= mayBiteAt && (0.14...0.82).contains(progress) {
                let aim = motion.points[jump.segment]
                var reach = stance
                reach.lift = goal.lift
                let jaw = mouth(at: floor, dog: dog, stance: reach)
                if hypot(aim.x - jaw.x, aim.y - jaw.y) <= 10 {
                    catchRope(at: jump.segment)
                }
            }
            if progress >= 1 || reducedMotion {
                self.jump = nil
                mayJumpAt = elapsed + 2.45 - 1.05 * playfulness
                landingUntil = elapsed + 0.14
            }
        }

        let jaw = mouth(at: floor, dog: dog, stance: stance)
        if let segment = gripSegment {
            let dx = hand.x - jaw.x, dy = hand.y - jaw.y
            let span = max(1, hypot(dx, dy))
            let reach = RopeMotion.reach(from: segment)
            overpull = span > reach + Self.gripStretch ? overpull + Self.step : max(0, overpull - 2 * Self.step)
            if overpull >= 0.09 || span > reach + 43 || dx * facing < -21 {
                gripSegment = nil
                overpull = 0
                tension = 0
                mayBiteAt = elapsed + 0.55
            } else {
                let taut = reach - 3
                let stretch = max(0, span - taut)
                let tautness = bounded((span - (taut - 17)) / 19, 0...1)
                let outward = ((hand.x - priorHand.x) * dx + (hand.y - priorHand.y) * dy) / (dt * span)
                let yank = bounded(outward * 0.10, 0...34) * tautness
                tension += (stretch + yank - tension) * (1 - exp(-21 * dt))

                let horizontalReach = sqrt(max(0, taut * taut - dy * dy))
                let slack = horizontalReach - dx * facing
                let retreat = min(105, max(0, slack - 4) * 6) * (1 - tautness)
                let drag = min(145, max(0, tension - 5) * 3.1) * abs(dx) / span
                let rhythm = reducedMotion ? 1 : 0.90 + 0.10 * cos(elapsed * 10)
                if jump == nil {
                    move(at: facing * (drag - retreat * rhythm), limits: dogLimits, dt: dt)
                }

                let line = motion.points[min(segment + 3, motion.points.count - 1)]
                let slope = bounded((line.y - jaw.y) / max(15, abs(line.x - jaw.x)), -1...1)
                let load = bounded(tension / 36, 0...1)
                goal.lean = -0.29 * load - min(0.11, retreat * 0.0011)
                goal.height = 1 + 0.25 * slope - 0.09 * load
            }
        }
        if !gripping && jump == nil {
            let gap = tip.x - jaw.x
            let stride = min(330, max(0, abs(gap) - 4) * 8)
            let speed = watchingSince != nil || elapsed < landingUntil ? 0 : gap < 0 ? -stride : stride
            move(at: speed, limits: dogLimits, dt: dt)
        }

        if elapsed < landingUntil { goal.height -= 0.16 * CGFloat((landingUntil - elapsed) / 0.14) }
        stance.ease(toward: reducedMotion ? TugStance() : goal, dt: dt)
        let anchor = gripSegment.map { segment in
            let jaw = mouth(at: floor, dog: dog, stance: stance)
            let t = bounded(CGFloat((elapsed - caughtAt + Self.step) / 0.065), 0...1)
            let point = CGPoint(x: contact.x + (jaw.x - contact.x) * t,
                                y: contact.y + (jaw.y - contact.y) * t)
            return RopeMotion.Anchor(index: segment, point: point)
        }
        let tipLimits = (dogLimits.lowerBound - dog.muzzle.x)...(dogLimits.upperBound + dog.muzzle.x)
        motion.step(anchor: anchor, grip: hand, floor: floor + 4,
                    ceiling: floor + Self.playHeight + 13, ropeLimits: ropeLimits, tipLimits: tipLimits, dt: dt)
    }

    private mutating func reachForTip(_ tip: CGPoint, floor: CGFloat, dog: Dog, reducedMotion: Bool) -> TugStance {
        let jaw = mouth(at: floor, dog: dog, stance: stance)
        let dx = tip.x - jaw.x, dy = tip.y - jaw.y
        let span = hypot(hand.x - jaw.x, hand.y - jaw.y)
        guard elapsed >= mayBiteAt, dx * facing > -12, (hand.x - jaw.x) * facing >= -9,
              span <= RopeMotion.reach, hypot(dx, dy * 0.6) <= 23 else {
            reachingSince = nil
            return TugStance()
        }

        let since = reachingSince ?? elapsed
        reachingSince = since
        let verticalWeight: CGFloat = reducedMotion ? 0.38 : 0.48
        if elapsed - since >= 0.115, hypot(dx, dy * verticalWeight) <= 15 {
            catchRope(at: 0)
            reachingSince = nil
        }
        let muzzleRise = max(14, dog.muzzle.y - dog.pawLine)
        return TugStance(lean: bounded((tip.x - x - facing * dog.muzzle.x) * facing / muzzleRise, -0.13...0.20),
                         height: 1 + bounded((tip.y - floor - dog.muzzle.y) / muzzleRise, -0.34...0.25))
    }

    private mutating func catchRope(at segment: Int) {
        gripSegment = segment
        caughtAt = elapsed
        contact = motion.points[segment]
    }

    private mutating func watchRope(floor: CGFloat, dog: Dog, mayJump: Bool) -> TugStance {
        reachingSince = nil
        let since = watchingSince ?? elapsed
        watchingSince = since
        let jaw = mouth(at: floor, dog: dog, stance: TugStance())
        let aim = mayJump ? motion.jumpTarget(from: jaw, facing: facing, height: dog.jumpHeight) : nil
        if let aim {
            let crouch = crouchingSince ?? elapsed
            crouchingSince = crouch
            let prep = bounded(CGFloat((elapsed - crouch) / 0.24), 0...1)
            if prep >= 1 {
                let jawRise = dog.muzzle.y - dog.pawLine
                let gap = (motion.points[aim].x - jaw.x) * facing + jawRise * 0.06
                let room = bounded((hand.x - jaw.x) * facing - 3, 0...48)
                let travel = facing * bounded(gap * 1.22, -22...room)
                jump = Jump(segment: aim, startedAt: elapsed, origin: x, travel: travel)
                crouchingSince = nil
                watchingSince = nil
            }
            return TugStance(lean: -0.17 * prep, height: 1 - 0.18 * prep)
        }

        crouchingSince = nil
        let waiting = elapsed - since
        resting = waiting >= 0.65
        let interval = 3.7 - 2.15 * playfulness
        let beat = waiting.truncatingRemainder(dividingBy: interval)
        let fidget = playfulness * max(0, sin(.pi * beat / 0.38)) * (beat < 0.38 && waiting > interval ? 1 : 0)
        return TugStance(lean: 0.06 + CGFloat(fidget) * 0.14, height: 1.20 + CGFloat(fidget) * 0.10)
    }

    private mutating func move(at speed: CGFloat, limits: ClosedRange<CGFloat>, dt: CGFloat) {
        velocity += (speed - velocity) * (1 - exp(-16 * dt))
        let proposed = x + velocity * dt
        x = bounded(proposed, limits)
        if x != proposed { velocity = 0 }
    }

    private func mouth(at floor: CGFloat, dog: Dog, stance: TugStance) -> CGPoint {
        let offset = dog.muzzle.applying(stance.transform(keepingPawsAt: dog.pawLine))
        return CGPoint(x: x + facing * offset.x, y: floor + offset.y + stance.lift)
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
    struct Anchor {
        let index: Int
        let point: CGPoint
    }

    private var previous: [CGPoint] = []
    private(set) var points: [CGPoint] = []

    static func reach(from segment: Int) -> CGFloat {
        reach * CGFloat(segmentCount - segment) / CGFloat(segmentCount)
    }

    func jumpTarget(from muzzle: CGPoint, facing: CGFloat, height: CGFloat) -> Int? {
        (4...13).filter { index in
            let point = points[index]
            let forward = (point.x - muzzle.x) * facing
            let rise = point.y - muzzle.y
            return (-15...39).contains(forward) && (16...(height + 5)).contains(rise)
        }.min { lhs, rhs in
            func distance(_ index: Int) -> CGFloat {
                let point = points[index]
                return hypot(point.x - muzzle.x - facing * 10, point.y - muzzle.y - height * 0.82)
            }
            return distance(lhs) < distance(rhs)
        }
    }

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

    mutating func step(anchor: Anchor?, grip: CGPoint, floor: CGFloat, ceiling: CGFloat,
                       ropeLimits: ClosedRange<CGFloat>, tipLimits: ClosedRange<CGFloat>, dt: CGFloat) {
        let last = Self.segmentCount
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
        for index in 0..<last where index != anchor?.index {
            let point = points[index]
            let damping: CGFloat = index < (anchor?.index ?? 0) ? 0.935 : 0.977
            points[index] = CGPoint(x: point.x + (point.x - previous[index].x) * damping,
                                    y: bounded(point.y + (point.y - previous[index].y) * damping - 610 * dt * dt,
                                               floor...ceiling))
            previous[index] = point
        }
        if let anchor {
            previous[anchor.index] = points[anchor.index]
            points[anchor.index] = anchor.point
        }
        points[last] = grip

        // Alternate directions so corrections do not build up at the same end.
        let span = anchor.map { hypot(grip.x - $0.point.x, grip.y - $0.point.y) } ?? 0
        let biteIndex = anchor?.index ?? 0
        let reach = Self.reach(from: biteIndex)
        let length = Self.reach / CGFloat(last)
        let tautLength = max(reach, span) / CGFloat(last - biteIndex)
        for pass in 0..<16 {
            for step in 0..<last {
                let index = pass.isMultiple(of: 2) ? step : last - 1 - step
                let a = points[index], b = points[index + 1]
                let dx = b.x - a.x, dy = b.y - a.y
                let distance = hypot(dx, dy)
                guard distance > 0.001 else { continue }
                let movesA = index != anchor?.index
                let movesB = index + 1 < last && index + 1 != anchor?.index
                let segmentLength = index < biteIndex ? length : tautLength
                let weight = (distance - segmentLength) / distance * (movesA && movesB ? 0.5 : 1)
                if movesA {
                    points[index] = CGPoint(x: a.x + dx * weight, y: bounded(a.y + dy * weight, floor...ceiling))
                }
                if movesB {
                    points[index + 1] = CGPoint(x: b.x - dx * weight, y: bounded(b.y - dy * weight, floor...ceiling))
                }
            }
        }

        if let anchor {
            let straightening = bounded((span - (reach - 10)) / 10, 0...1) * 0.65
            for index in (biteIndex + 1)..<last {
                let fraction = CGFloat(index - biteIndex) / CGFloat(last - biteIndex)
                let goal = CGPoint(x: anchor.point.x + (grip.x - anchor.point.x) * fraction,
                                   y: anchor.point.y + (grip.y - anchor.point.y) * fraction)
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

    func draw(_ points: [CGPoint], in frame: CGRect, heldByDogs: Bool = false, below dog: NSWindow? = nil) {
        guard !points.isEmpty else { return }
        let resized = window.frame != frame
        if resized { window.setFrame(frame, display: false) }
        let localPoints = points.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) }
        canvas.update(localPoints, heldByDogs: heldByDogs)
        if resized { canvas.needsDisplay = true }
        if !window.isVisible {
            if let dog, dog.isVisible { window.order(.below, relativeTo: dog.windowNumber) }
            else { window.orderFrontRegardless() }
        }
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
