import AppKit

struct TugStance {
    static let pawLine: CGFloat = 7

    var lean: CGFloat = 0
    var height: CGFloat = 1
    var lift: CGFloat = 0
    var pitch: CGFloat = 0
    var plant: CGFloat = 0
    var jumpPhase: CGFloat?

    func transform(rearPaw: CGPoint) -> CGAffineTransform {
        let cosine = cos(pitch), sine = sin(pitch)
        let shear = lean * cosine - height * sine
        let stretch = lean * sine + height * cosine
        let pivot = CGPoint(x: rearPaw.x * plant, y: Self.pawLine + (rearPaw.y - Self.pawLine) * plant)
        return CGAffineTransform(a: cosine, b: sine, c: shear, d: stretch,
                                 tx: (1 - cosine) * pivot.x - shear * pivot.y,
                                 ty: (1 - stretch) * pivot.y - sine * pivot.x)
    }

    mutating func ease(toward goal: TugStance, dt: CGFloat) {
        let blend = 1 - exp(-18 * dt)
        lean += (goal.lean - lean) * blend
        height += (goal.height - height) * blend
        pitch += (goal.pitch - pitch) * blend
        plant += (goal.plant - plant) * blend
        lift = goal.lift
        jumpPhase = goal.jumpPhase
    }
}

struct TugRound {
    struct Dog {
        let spriteMuzzle: CGPoint
        let rearPaw: CGPoint
        let spriteScale: CGSize
        let artScale: CGFloat
        let jumpHeight: CGFloat

        var muzzle: CGPoint { muzzle(in: TugStance()) }
        var pawLine: CGFloat { TugStance.pawLine * artScale }

        func muzzle(in stance: TugStance) -> CGPoint {
            let point = spriteMuzzle.applying(stance.transform(rearPaw: rearPaw))
            return CGPoint(x: point.x * spriteScale.width,
                           y: pawLine + (point.y - TugStance.pawLine) * spriteScale.height + stance.lift)
        }
    }

    private struct Jump {
        let startedAt: Double
        let origin: CGFloat
        let travel: CGFloat
        let height: CGFloat

        var duration: Double { TugJump.duration * Double(bounded(sqrt(height / 36), 0.78...1.15)) }
    }

    private static let step = 1.0 / 120

    let endsAt: Double
    private(set) var ending = false
    private var releaseAt: Double?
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
    private var gripStrain = 0.0
    private var previousPointer: CGPoint?
    private var previousTip: CGPoint?
    private var hand = CGPoint.zero
    private var motion = RopeMotion()
    private(set) var gripping = false
    private var caughtAt = 0.0
    private var contact = CGPoint.zero

    private(set) var x: CGFloat
    private(set) var facing: CGFloat = 1
    private(set) var velocity: CGFloat = 0
    private(set) var stance = TugStance()
    private(set) var resting = false
    private var tension: CGFloat = 0

    var bracing: Bool {
        gripping || reachingSince != nil || crouchingSince != nil || watchingSince != nil
            || jump != nil || elapsed < landingUntil
    }
    var points: [CGPoint] { motion.points }
    var finished: Bool { releaseAt.map { elapsed - $0 >= 0.22 } ?? false }
    var ropeOpacity: CGFloat { CGFloat(releaseAt.map { max(0, 1 - (elapsed - $0) / 0.22) } ?? 1) }

    mutating func end() { ending = true }

    init(startX: CGFloat, startsAt: Double, playfulness: Double) {
        x = startX
        endsAt = startsAt + 24
        self.playfulness = min(1, max(0, playfulness))
    }

    mutating func advance(pointer: CGPoint, floor: CGFloat, visible: CGRect, dogLimits: ClosedRange<CGFloat>,
                          dog: Dog, delta: Double, reducedMotion: Bool) {
        let inset = min(8, visible.width / 2)
        let handleLimits = (visible.minX + inset)...(visible.maxX - inset)
        let ceiling = max(floor + 6, visible.maxY - 8)
        let target = CGPoint(x: bounded(pointer.x, handleLimits),
                             y: bounded(pointer.y, (floor + 6)...ceiling))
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
            update(target: sampled, floor: floor, ceiling: ceiling, dogLimits: dogLimits,
                   ropeLimits: handleLimits, dog: dog, reducedMotion: reducedMotion)
        }
    }

    private mutating func update(target: CGPoint, floor: CGFloat, ceiling: CGFloat,
                                 dogLimits: ClosedRange<CGFloat>, ropeLimits: ClosedRange<CGFloat>,
                                 dog: Dog, reducedMotion: Bool) {
        let dt = CGFloat(Self.step)
        let priorHand = hand
        hand = eased(hand, toward: target, rate: 50, dt: dt)
        guard let tip = motion.points.first else { return }

        let oldTip = previousTip ?? tip
        previousTip = tip
        var goal = TugStance()
        resting = false
        if ending && jump == nil && elapsed >= landingUntil {
            if releaseAt == nil { releaseAt = elapsed }
            gripping = false
            reachingSince = nil
            watchingSince = nil
            crouchingSince = nil
        }
        if !ending && !gripping && jump == nil {
            let side = tip.x - x
            if abs(side) > 12 { facing = side < 0 ? -1 : 1 }
            let jaw = mouth(at: floor, dog: dog, stance: TugStance())
            let rise = tip.y - jaw.y
            let gap = tip.x - jaw.x
            // Use the knot's height, with hysteresis as it swings near reach.
            let groundReach: CGFloat = watchingSince == nil ? 12 : 9
            if rise > groundReach && abs(gap) <= 23 {
                let still = hypot(tip.x - oldTip.x, tip.y - oldTip.y) < 125 * dt
                if let lastJumpAim, hypot(tip.x - lastJumpAim.x, tip.y - lastJumpAim.y) > 18 {
                    jumpAttempts = 0
                    self.lastJumpAim = nil
                }
                let attempts = playfulness > 0.56 ? 3 : 2
                let mayJump = !reducedMotion && still && elapsed >= max(mayJumpAt, mayBiteAt, landingUntil)
                    && rise <= dog.jumpHeight + 4 && jumpAttempts < attempts
                goal = watchRope(tip: tip, jaw: jaw, dog: dog, mayJump: mayJump)
                if jump != nil {
                    lastJumpAim = tip
                    jumpAttempts += 1
                }
            } else {
                watchingSince = nil
                crouchingSince = nil
                if rise <= groundReach {
                    lastJumpAim = nil
                    jumpAttempts = 0
                    goal = reachForTip(tip, floor: floor, dog: dog, reducedMotion: reducedMotion)
                } else {
                    reachingSince = nil
                }
            }
        }

        if let jump {
            let motion = TugJump(phase: bounded(CGFloat((elapsed - jump.startedAt) / jump.duration), 0...1))
            let flight = motion.flight
            let position = bounded(jump.origin + jump.travel * flight * (2 - flight), dogLimits)
            velocity = (position - x) / dt
            x = position
            goal = motion.stance(jumpHeight: jump.height)
            if !ending && !gripping && !reducedMotion && elapsed >= mayBiteAt && (0.07...0.87).contains(flight) {
                var reach = stance
                reach.ease(toward: goal, dt: dt)
                let jaw = mouth(at: floor, dog: dog, stance: reach)
                if hypot(tip.x - jaw.x, tip.y - jaw.y) <= 11 {
                    catchRope(at: tip)
                }
            }
            if motion.phase >= 1 || reducedMotion {
                self.jump = nil
                mayJumpAt = elapsed + 2.45 - 1.05 * playfulness
                landingUntil = elapsed + 0.18
            }
        }

        let jaw = mouth(at: floor, dog: dog, stance: stance)
        if gripping {
            let dx = hand.x - jaw.x, dy = hand.y - jaw.y
            let span = max(1, hypot(dx, dy))
            let reach = RopeMotion.reach
            let taut = reach - 3
            let stretch = max(0, span - taut)
            let tautness = bounded((span - (taut - 17)) / 19, 0...1)
            let outward = ((hand.x - priorHand.x) * dx + (hand.y - priorHand.y) * dy) / (dt * span)
            let yank = bounded(outward * 0.10, 0...26) * tautness
            tension += (stretch + yank - tension) * (1 - exp(-21 * dt))

            let hold = 0.22 + 0.10 * playfulness
            let pullingBehind = bounded((-dx * facing - 21) / 24, 0...1) * tautness
            let effort = bounded((tension - 17) / 18 + pullingBehind * 0.65, 0...1.75)
            if span > taut, effort > 0 { gripStrain += Self.step * Double(effort) }
            else { gripStrain = max(0, gripStrain - 1.5 * Self.step) }

            // Limit extreme stretching when the pointer jumps far across the desktop.
            if gripStrain >= hold || span > reach + 115 {
                gripping = false
                gripStrain = 0
                tension = 0
                mayBiteAt = elapsed + 0.55
            } else {
                let slip = CGFloat(gripStrain / hold)
                let horizontalReach = sqrt(max(0, taut * taut - dy * dy))
                let slack = horizontalReach - dx * facing
                let retreat = min(105, max(0, slack - 4) * 6) * (1 - tautness)
                let drag = min(150, max(0, tension - 13) * 2.6) * dx / span * (0.5 + 0.5 * slip)
                let rhythm = reducedMotion ? 1 : 0.90 + 0.10 * cos(elapsed * 10)
                if jump == nil {
                    move(at: drag - facing * retreat * rhythm, limits: dogLimits, dt: dt)
                }

                let line = motion.points[3]
                let slope = bounded((line.y - jaw.y) / max(15, abs(line.x - jaw.x)), -1...1)
                let load = bounded(tension / 36, 0...1)
                if goal.jumpPhase == nil {
                    goal.lean = -0.29 * load - min(0.11, retreat * 0.0011)
                    goal.height = 1 + 0.25 * slope - 0.09 * load - 0.07 * slip
                }
            }
        }
        if !gripping && jump == nil {
            let approach = watchingSince == nil ? jaw : mouth(at: floor, dog: dog, stance: TugStance())
            let gap = tip.x - approach.x
            let stride = min(330, max(0, abs(gap) - 4) * 8)
            let holdingStill = ending || crouchingSince != nil || elapsed < landingUntil
            let speed = holdingStill ? 0 : gap < 0 ? -stride : stride
            move(at: speed, limits: dogLimits, dt: dt)
        }

        if elapsed < landingUntil {
            let recovery = CGFloat(1 - (landingUntil - elapsed) / 0.18)
            goal.height -= 0.18 * sin(.pi * recovery)
        }
        stance.ease(toward: reducedMotion ? TugStance() : goal, dt: dt)
        var anchor: CGPoint?
        if gripping {
            let jaw = mouth(at: floor, dog: dog, stance: stance)
            let t = bounded(CGFloat((elapsed - caughtAt + Self.step) / 0.065), 0...1)
            anchor = CGPoint(x: contact.x + (jaw.x - contact.x) * t,
                             y: contact.y + (jaw.y - contact.y) * t)
        }
        let tipLimits = (dogLimits.lowerBound - dog.muzzle.x)...(dogLimits.upperBound + dog.muzzle.x)
        motion.step(anchor: anchor, grip: hand, floor: floor + 4,
                    ceiling: ceiling, ropeLimits: ropeLimits, tipLimits: tipLimits, dt: dt)
    }

    private mutating func reachForTip(_ tip: CGPoint, floor: CGFloat, dog: Dog, reducedMotion: Bool) -> TugStance {
        let jaw = mouth(at: floor, dog: dog, stance: stance)
        let dx = tip.x - jaw.x, dy = tip.y - jaw.y
        guard elapsed >= mayBiteAt, dx * facing > -12, hypot(dx, dy * 0.48) <= 25 else {
            reachingSince = nil
            return TugStance()
        }

        let since = reachingSince ?? elapsed
        reachingSince = since
        let verticalWeight: CGFloat = reducedMotion ? 0.26 : 0.62
        if elapsed - since >= 0.06, hypot(dx, dy * verticalWeight) <= 13 {
            catchRope(at: tip)
            reachingSince = nil
        }
        let muzzleRise = max(14, dog.muzzle.y - dog.pawLine)
        let neutral = mouth(at: floor, dog: dog, stance: TugStance())
        let rise = tip.y - neutral.y
        let lowering = bounded(rise / muzzleRise, -1...0)
        return TugStance(lean: bounded((tip.x - neutral.x) * facing / muzzleRise, -0.13...0.20),
                         height: 1 + bounded(rise / muzzleRise, -0.38...0.30),
                         pitch: 0.24 * lowering)
    }

    private mutating func catchRope(at tip: CGPoint) {
        gripping = true
        caughtAt = elapsed
        contact = tip
    }

    private mutating func watchRope(tip: CGPoint, jaw: CGPoint, dog: Dog, mayJump: Bool) -> TugStance {
        reachingSince = nil
        let since = watchingSince ?? elapsed
        watchingSince = since
        if mayJump {
            let crouch = crouchingSince ?? elapsed
            crouchingSince = crouch
            let prep = bounded(CGFloat((elapsed - crouch) / 0.24), 0...1)
            if prep >= 1 {
                let jawRise = dog.muzzle.y - dog.pawLine
                let gap = tip.x - jaw.x - facing * jawRise * 0.12
                let travel = bounded(gap / 0.75, -35...35)
                let height = bounded(tip.y - jaw.y + 2, min(17, dog.jumpHeight)...dog.jumpHeight)
                jump = Jump(startedAt: elapsed, origin: x, travel: travel, height: height)
                crouchingSince = nil
                watchingSince = nil
            }
            return TugStance(lean: -0.17 * prep, height: 1 - 0.18 * prep, plant: prep)
        }

        crouchingSince = nil
        let waiting = elapsed - since
        resting = waiting >= 0.65 && abs(tip.x - jaw.x) <= 8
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
        let offset = dog.muzzle(in: stance)
        return CGPoint(x: x + facing * offset.x, y: floor + offset.y)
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
        for index in (anchor == nil ? 0 : 1)..<last {
            let point = points[index]
            let damping: CGFloat = 0.977
            points[index] = CGPoint(x: point.x + (point.x - previous[index].x) * damping,
                                    y: bounded(point.y + (point.y - previous[index].y) * damping - 610 * dt * dt,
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
        let segmentLength = max(Self.reach, span) / CGFloat(last)
        for pass in 0..<16 {
            for step in 0..<last {
                let index = pass.isMultiple(of: 2) ? step : last - 1 - step
                let a = points[index], b = points[index + 1]
                let dx = b.x - a.x, dy = b.y - a.y
                let distance = hypot(dx, dy)
                guard distance > 0.001 else { continue }
                let movesA = index > 0 || anchor == nil
                let movesB = index + 1 < last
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

    func draw(_ points: [CGPoint], in frame: CGRect, heldByDogs: Bool = false, below dog: NSWindow? = nil,
              opacity: CGFloat = 1) {
        guard !points.isEmpty else { return }
        window.alphaValue = opacity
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
