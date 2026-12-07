import Foundation

struct DogSit {
    static let settle = 0.62
    static let wait = 10.0
    static let eat = 0.84
    static let rise = 0.53

    private var startedAt: Double?
    private var rewardAt: Double?

    mutating func start(at time: Double) {
        if startedAt == nil { startedAt = time }
    }

    func awaitsTreat(at time: Double) -> Bool {
        rewardAt == nil && (startedAt.map { time < $0 + Self.settle + Self.wait } ?? true)
    }

    mutating func giveTreat(at time: Double) -> Bool {
        guard awaitsTreat(at: time) else { return false }
        rewardAt = time
        return true
    }

    struct Frame {
        var seated: CGFloat
        var treatAge: Double? = nil

        var bite: CGFloat {
            guard let treatAge, treatAge > 0.19, treatAge < 0.77 else { return 0 }
            let chewing = (treatAge - 0.19) / 0.58
            return CGFloat(abs(sin(chewing * .pi * 3)) * sin(chewing * .pi))
        }

        var wag: CGFloat {
            guard let treatAge, treatAge > 0.22, treatAge < DogSit.eat else { return 0 }
            let beat = (treatAge - 0.22) / (DogSit.eat - 0.22)
            return CGFloat(sin(beat * .pi * 4) * sin(beat * .pi))
        }
    }

    func frame(at time: Double, reduced: Bool) -> Frame? {
        guard let startedAt else { return Frame(seated: 0) }
        let seatedAt = startedAt + Self.settle
        let eatingAt = rewardAt.map { max($0, seatedAt) }
        let riseAt = eatingAt.map { $0 + Self.eat } ?? seatedAt + Self.wait
        if time >= riseAt + (reduced ? 0 : Self.rise) { return nil }
        let settled = reduced ? 1 : Self.ease((time - startedAt) / Self.settle)
        let rising = Self.ease((time - riseAt) / Self.rise)
        return Frame(seated: CGFloat(settled * (1 - rising)),
                     treatAge: reduced ? nil : eatingAt.map { time - $0 })
    }

    private static func ease(_ fraction: Double) -> Double {
        let t = min(1, max(0, fraction))
        return t * t * (3 - 2 * t)
    }
}
