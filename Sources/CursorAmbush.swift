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
    private var wiggle: Wiggle?

    mutating func reaction(to pointer: CGPoint?, near dog: CGPoint, at time: Double,
                           canGlance: Bool, canInvite: Bool, canChase: Bool,
                           chaseChance: @autoclosure () -> Double,
                           roll: () -> Double = { .random(in: 0..<1) }) -> Reaction? {
        defer { previous = canGlance ? pointer.map { ($0, time) } : nil }
        guard let pointer else {
            noticedPointer = false
            wiggle = nil
            return nil
        }
        let horizontal = abs(pointer.x - dog.x)
        let height = pointer.y - dog.y
        // Leave extra room before rearming so small movements at the edge don't repeat the glance.
        if horizontal > 170 || !(-24...175).contains(height) { noticedPointer = false }
        if canInvite, time >= nextInvitationAt, horizontal <= 145, (0...145).contains(height) {
            if wiggle == nil { wiggle = Wiggle(x: pointer.x) }
            if wiggle?.sample(pointer.x, at: time) == true {
                return beginChase(invited: true, at: time)
            }
        } else {
            wiggle = nil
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
        nextInvitationAt = time + 30
        nextGlanceAt = time + 8
        noticedPointer = true
        wiggle = nil
        return .chase(invited: invited)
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

    private struct Wiggle {
        var x: CGFloat
        var direction: CGFloat = 0
        var lastReversalAt = -Double.infinity

        mutating func sample(_ pointerX: CGFloat, at time: Double) -> Bool {
            let travel = pointerX - x
            if travel * direction > 0 {
                x = pointerX
                return false
            }
            guard abs(travel) >= 45 else { return false }
            x = pointerX
            let reversed = direction != 0
            direction = travel > 0 ? 1 : -1
            guard reversed else { return false }
            let repeated = time - lastReversalAt <= 0.75
            lastReversalAt = time
            return repeated
        }
    }

    struct Round {
        static let bowDuration = 0.64
        let bowEndsAt: Double
        private let endsAt: Double
        private let firstPauseUntil: Double
        private var lastMotion: (point: CGPoint, time: Double)

        init(pointer: CGPoint, at time: Double, invited: Bool = false, duration: Double = .random(in: 3...5)) {
            bowEndsAt = time + Self.bowDuration
            endsAt = bowEndsAt + duration
            firstPauseUntil = invited ? bowEndsAt + 0.55 : time
            lastMotion = (pointer, time)
        }

        mutating func shouldContinue(pointer: CGPoint, dog: CGPoint, at time: Double) -> Bool {
            guard time < endsAt, abs(pointer.x - dog.x) < 230,
                  (0...150).contains(pointer.y - dog.y) else { return false }
            let movement = max(abs(pointer.x - lastMotion.point.x), abs(pointer.y - lastMotion.point.y))
            if movement >= 4 { lastMotion = (pointer, time) }
            return time < max(firstPauseUntil, lastMotion.time + 0.70)
        }

        func pace(distance: CGFloat, at time: Double) -> CGFloat {
            let ramp = max(0, min(1, (time - bowEndsAt) / 0.38, (endsAt - time) / 0.42,
                                  (max(firstPauseUntil, lastMotion.time + 0.70) - time) / 0.24))
            return min(60 + 165 * CGFloat(ramp * ramp * (3 - 2 * ramp)), max(36, 3.5 * distance))
        }
    }
}
