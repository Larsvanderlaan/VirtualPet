import Foundation

/// Nearby glances, rare spontaneous chases, and deliberate invitations to play.
struct CursorAmbush {
    enum Reaction: Equatable { case glance, chase(invited: Bool) }

    private var previous: (point: CGPoint, time: Double)?
    private var lastDartAt = -Double.infinity
    private var triedDart = false
    private var nextChaseAt = 0.0
    private var nextInvitationAt = 0.0
    private var nextGlanceAt = 0.0
    private var noticedPointer = false
    private var horizontalSweeps: Sweeps?
    private var verticalSweeps: Sweeps?

    mutating func reaction(to pointer: CGPoint?, near dog: CGPoint, at time: Double,
                           canGlance: Bool, canInvite: Bool, canChase: Bool,
                           chaseChance: @autoclosure () -> Double,
                           roll: () -> Double = { .random(in: 0..<1) }) -> Reaction? {
        defer { previous = canGlance ? pointer.map { ($0, time) } : nil }
        guard let pointer else {
            noticedPointer = false
            resetSweeps()
            return nil
        }
        let horizontal = abs(pointer.x - dog.x)
        let height = pointer.y - dog.y
        // Leave extra room before rearming so small movements at the edge don't repeat the glance.
        if horizontal > 170 || !(-24...175).contains(height) { noticedPointer = false }
        if canInvite, time >= nextInvitationAt, horizontal <= 165, (0...225).contains(height) {
            if horizontalSweeps == nil { horizontalSweeps = Sweeps(extreme: pointer.x) }
            if verticalSweeps == nil { verticalSweeps = Sweeps(extreme: pointer.y) }
            let sideways = horizontalSweeps?.sample(pointer.x, at: time) == true
            let upAndDown = verticalSweeps?.sample(pointer.y, at: time) == true
            if sideways || upAndDown {
                return beginChase(invited: true, at: time)
            }
        } else {
            resetSweeps()
        }
        guard canGlance else { return nil }

        if canChase, (30...145).contains(horizontal), (0...120).contains(height),
           isNewDart(to: pointer, at: time), time >= nextChaseAt, roll() < chaseChance() {
            return beginChase(invited: false, at: time)
        }
        guard !noticedPointer, time >= nextGlanceAt, horizontal <= 145, (-8...145).contains(height) else { return nil }
        nextGlanceAt = time + 8
        noticedPointer = true
        return .glance
    }

    private mutating func beginChase(invited: Bool, at time: Double) -> Reaction {
        nextChaseAt = time + 15 * 60
        nextInvitationAt = time + (invited ? 14 : 30)
        nextGlanceAt = time + 8
        noticedPointer = true
        resetSweeps()
        return .chase(invited: invited)
    }

    private mutating func resetSweeps() {
        horizontalSweeps = nil
        verticalSweeps = nil
    }

    private mutating func isNewDart(to pointer: CGPoint, at time: Double) -> Bool {
        guard let previous else { return false }
        let interval = time - previous.time
        guard interval > 0, interval <= 0.12,
              abs(pointer.x - previous.point.x) >= 260 * interval else { return false }
        if time - lastDartAt >= 0.65 { triedDart = false }
        lastDartAt = time
        guard !triedDart else { return false }
        triedDart = true
        return true
    }

    private struct Sweeps {
        var extreme: CGFloat
        var direction: CGFloat = 0
        var lastReversalAt = -Double.infinity

        mutating func sample(_ position: CGFloat, at time: Double) -> Bool {
            let travel = position - extreme
            if travel * direction > 0 {
                extreme = position
                return false
            }
            guard abs(travel) >= 38 else { return false }
            extreme = position
            let reversed = direction != 0
            direction = travel > 0 ? 1 : -1
            guard reversed else { return false }
            let repeated = time - lastReversalAt <= 0.75
            lastReversalAt = time
            return repeated
        }
    }

    struct Round {
        enum Action: Equatable { case bow, watch, stalk, chase, pounce, finish }

        static let bowDuration = 0.64
        static let pounceDuration = 0.46
        private let bowEndsAt: Double
        private var endsAt: Double
        private let firstPauseUntil: Double
        private let invited: Bool
        private var lastMotion: (point: CGPoint, time: Double)
        private var lastRetreatAt = -Double.infinity
        private var pounced = false

        init(pointer: CGPoint, at time: Double, invited: Bool = false, duration: Double? = nil) {
            self.invited = invited
            bowEndsAt = time + Self.bowDuration
            endsAt = bowEndsAt + (duration ?? .random(in: invited ? 4...6 : 3...5))
            firstPauseUntil = invited ? bowEndsAt + 0.55 : time
            lastMotion = (pointer, time)
        }

        mutating func end(at time: Double) { endsAt = time }

        mutating func action(for pointer: CGPoint?, near dog: CGPoint, reach: CGSize, at time: Double) -> Action {
            guard let pointer, shouldContinue(pointer: pointer, dog: dog, at: time) else { return .finish }
            guard time >= bowEndsAt else { return .bow }
            guard invited else { return .chase }

            let distance = abs(pointer.x - dog.x)
            let height = pointer.y - dog.y
            if height > reach.height + 30 { return .watch }
            if !pounced, distance <= reach.width, height <= reach.height, time - lastMotion.time >= 0.16 {
                pounced = true
                return .pounce
            }
            if distance >= reach.width + 34, time - lastRetreatAt < 0.30 { return .chase }
            return distance > reach.width * 0.74 ? .stalk : .watch
        }

        private mutating func shouldContinue(pointer: CGPoint, dog: CGPoint, at time: Double) -> Bool {
            let height = pointer.y - dog.y
            guard time < endsAt, abs(pointer.x - dog.x) < 230,
                  height >= 0, height <= (invited ? 245 : 150) else { return false }
            let sideways = abs(pointer.x - lastMotion.point.x)
            if sideways >= 4, abs(pointer.x - dog.x) > abs(lastMotion.point.x - dog.x) { lastRetreatAt = time }
            if max(sideways, abs(pointer.y - lastMotion.point.y)) >= 4 { lastMotion = (pointer, time) }
            return time < max(firstPauseUntil, lastMotion.time + 0.70)
        }

        func pace(distance: CGFloat, at time: Double) -> CGFloat {
            let ramp = max(0, min(1, (time - bowEndsAt) / 0.38, (endsAt - time) / 0.42,
                                  (max(firstPauseUntil, lastMotion.time + 0.70) - time) / 0.24))
            return min(60 + 165 * CGFloat(ramp * ramp * (3 - 2 * ramp)), max(36, 3.5 * distance))
        }
    }
}
