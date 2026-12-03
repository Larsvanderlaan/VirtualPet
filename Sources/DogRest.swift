import CoreGraphics
import Foundation

enum DogSleepPose: Int, CaseIterable {
    case looseCurl, tightCurl, side, chinOnPaws, bellyUp, sploot

    static func weights(for breed: Breed) -> [(pose: Self, weight: Int)] {
        switch breed {
        case .yorkie: return [(.tightCurl, 46), (.side, 30), (.chinOnPaws, 18), (.bellyUp, 6)]
        case .mixed: return [(.looseCurl, 32), (.side, 40), (.chinOnPaws, 28)]
        case .corgi: return [(.sploot, 48), (.looseCurl, 42), (.bellyUp, 10)]
        case .pug: return [(.looseCurl, 38), (.chinOnPaws, 52), (.bellyUp, 10)]
        case .lab: return [(.side, 48), (.chinOnPaws, 32), (.looseCurl, 20)]
        case .goldenRetriever: return [(.side, 54), (.looseCurl, 39), (.bellyUp, 7)]
        case .sheepdog: return [(.side, 42), (.chinOnPaws, 34), (.looseCurl, 24)]
        case .australianShepherd: return [(.chinOnPaws, 43), (.side, 32), (.looseCurl, 25)]
        case .italianGreyhound: return [(.tightCurl, 55), (.side, 37), (.looseCurl, 8)]
        case .cat: return [(.looseCurl, 100)]
        }
    }

    static func choose(for breed: Breed, stage: Int) -> Self {
        let sprites = DogSprites.forPet(breed, stage: stage)
        let options = weights(for: breed).filter { $0.pose == .looseCurl || sprites?.sleepArt($0.pose) != nil }
        let total = options.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return .looseCurl }
        var ticket = Int.random(in: 0..<total)
        for option in options {
            ticket -= option.weight
            if ticket < 0 { return option.pose }
        }
        return .looseCurl
    }
}

struct DogRest {
    let pose: DogSleepPose
    let breathPeriod = Double.random(in: 2.7...3.7)

    var settleDuration: Double {
        switch pose {
        case .looseCurl, .tightCurl: return 1.65
        case .bellyUp: return 1.85
        case .side, .chinOnPaws, .sploot: return 1.35
        }
    }

    struct Motion {
        var frame = DogSprites.Frame.sleep
        var sleepPose: DogSleepPose?
        var width: CGFloat = 1
        var height: CGFloat = 1
        var angle: CGFloat = 0
        var rise: CGFloat = 0
        var shift: CGFloat = 0
    }

    func motion(at elapsed: Double, breed: Breed, reduced: Bool) -> Motion {
        if reduced { return Motion(sleepPose: pose) }
        let progress = min(1, max(0, elapsed / settleDuration))
        if progress < 0.23 {
            let dip = smooth(progress / 0.23)
            return Motion(frame: .sniff, height: 1 - 0.10 * dip, rise: -8 + 10 * dip, shift: -2 * dip)
        }
        if progress < 0.55 {
            let lowering = smooth((progress - 0.23) / 0.32)
            if pose == .looseCurl || pose == .tightCurl {
                let turn = sin(.pi * lowering)
                let frame: DogSprites.Frame = lowering < 0.45 ? .sniff : .sleep
                let height = lowering < 0.45 ? 0.90 - 0.33 * lowering : 1.05 - 0.08 * lowering
                return Motion(frame: frame, width: 1 - 0.20 * turn, height: height,
                              angle: 0.08 * turn, rise: 2 * (1 - lowering), shift: -3 * turn)
            }
            return Motion(frame: .bowRest, width: 1 - 0.05 * lowering, height: 0.89 - 0.30 * lowering,
                          angle: 0.05 * lowering, rise: 3 * (1 - lowering))
        }
        if pose == .bellyUp && progress < 0.73 {
            let roll = smooth((progress - 0.55) / 0.18)
            return Motion(frame: .roll, width: 0.90 + 0.10 * roll, height: 0.79 + 0.10 * roll,
                          angle: -0.30 + 0.26 * roll, rise: 2 * sin(.pi * roll), shift: -3 * (1 - roll))
        }

        let landing = pose == .bellyUp ? 0.73 : 0.55
        let settle = 1 - smooth((progress - landing) / (1 - landing))
        let sleepTime = max(0, elapsed - settleDuration)
        let breath = CGFloat(1 - cos(sleepTime * 2 * .pi / breathPeriod)) / 2
        let depth: CGFloat = breed == .pug ? 0.026 : pose == .bellyUp ? 0.022 : 0.016
        return Motion(sleepPose: pose, width: 1 + 0.015 * settle + 0.004 * breath,
                      height: 1 - 0.045 * settle + depth * breath,
                      angle: (pose == .bellyUp ? -0.06 : 0.045) * settle,
                      rise: (pose == .bellyUp ? 0.5 : 1.7) * settle)
    }

    private func smooth(_ value: Double) -> CGFloat {
        let t = CGFloat(min(1, max(0, value)))
        return t * t * (3 - 2 * t)
    }
}
