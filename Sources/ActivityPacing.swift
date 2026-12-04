import Foundation

/// Ambient decisions wait for the whole activity, including travel and recovery poses.
struct ActivityPacing {
    enum Activity { case walk, habit, attention, surprise, chase, nap, water, play, interaction }

    private(set) var active: Activity?
    private(set) var nextActivityAt = 0.0

    mutating func begin(_ activity: Activity) { active = activity }

    mutating func reset(at time: Double) {
        active = nil
        nextActivityAt = time + 12
    }

    func canStart(at time: Double, busy: Bool) -> Bool {
        !busy && active == nil && time >= nextActivityAt
    }

    @discardableResult
    mutating func update(at time: Double, busy: Bool, activity: Double,
                         unit: Double = .random(in: 0...1)) -> Activity? {
        guard let finished = active, !busy else { return nil }
        active = nil
        let range: ClosedRange<Double>
        switch finished {
        case .nap: range = 22...40
        case .play, .chase: range = 18...32
        case .habit, .attention, .surprise: range = 15...28
        case .water, .interaction: range = 12...24
        case .walk: range = 12...26
        }
        let delay = range.lowerBound + (range.upperBound - range.lowerBound) * min(1, max(0, unit))
        nextActivityAt = time + max(10, delay / min(1.3, max(0.7, activity)))
        return finished
    }

    static func napDuration(activity: Double, unit: Double = .random(in: 0...1)) -> Double {
        min(100, max(35, (45 + 35 * min(1, max(0, unit))) / max(0.7, activity)))
    }

    static func dogNapChance(activity: Double, hunger: Double) -> Double {
        let hungerIncrease = 0.12 * min(1, max(0, (hunger - 0.62) / 0.38))
        return 0.23 / max(0.7, activity) + hungerIncrease
    }
}
