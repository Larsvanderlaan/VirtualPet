import Foundation

/// One reaction per nearby cursor dart, with cooldowns shared by the desktop's dogs.
struct CursorAmbush {
    enum Reaction { case glance, chase }

    private var previous: (point: CGPoint, time: Double)?
    private var lastDartAt = -Double.infinity
    private var triedDart = false
    private var nextChaseAt = 0.0
    private var nextGlanceAt = 0.0

    mutating func reaction(to pointer: CGPoint?, near dog: CGPoint, at time: Double,
                           canReact: Bool = true, chaseChance: @autoclosure () -> Double,
                           roll: () -> Double = { .random(in: 0..<1) }) -> Reaction? {
        defer { previous = pointer.map { ($0, time) } }
        guard canReact, let pointer, let previous else { return nil }
        let interval = time - previous.time
        guard interval > 0, interval <= 0.12,
              abs(pointer.x - previous.point.x) >= 260 * interval else { return nil }

        if time - lastDartAt >= 0.65 { triedDart = false }
        lastDartAt = time
        guard !triedDart, time >= min(nextChaseAt, nextGlanceAt),
              (30...145).contains(abs(pointer.x - dog.x)), (0...120).contains(pointer.y - dog.y) else { return nil }
        triedDart = true
        let chance = time >= nextChaseAt ? chaseChance() : 0
        let draw = roll()
        if draw < chance {
            nextChaseAt = time + 15 * 60
            nextGlanceAt = time + 60
            return .chase
        }
        guard time >= nextGlanceAt, draw < chance + 0.25 else { return nil }
        nextGlanceAt = time + 60
        return .glance
    }

    struct Round {
        static let bowDuration = 0.64
        let bowEndsAt: Double
        private let endsAt: Double
        private var lastMotion: (point: CGPoint, time: Double)

        init(pointer: CGPoint, at time: Double, duration: Double = .random(in: 3...5)) {
            bowEndsAt = time + Self.bowDuration
            endsAt = bowEndsAt + duration
            lastMotion = (pointer, time)
        }

        mutating func shouldContinue(pointer: CGPoint, dog: CGPoint, at time: Double) -> Bool {
            guard time < endsAt, abs(pointer.x - dog.x) < 230,
                  (0...150).contains(pointer.y - dog.y) else { return false }
            let movement = max(abs(pointer.x - lastMotion.point.x), abs(pointer.y - lastMotion.point.y))
            if movement >= 4 { lastMotion = (pointer, time) }
            return time - lastMotion.time < 0.70
        }

        func pace(distance: CGFloat, at time: Double) -> CGFloat {
            let ramp = max(0, min(1, (time - bowEndsAt) / 0.38, (endsAt - time) / 0.42,
                                  (lastMotion.time + 0.70 - time) / 0.24))
            return min(60 + 165 * CGFloat(ramp * ramp * (3 - 2 * ramp)), max(36, 3.5 * distance))
        }
    }
}
