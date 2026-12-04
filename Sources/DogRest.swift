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
        case .boxer: return [(.side, 43), (.chinOnPaws, 29), (.tightCurl, 16), (.bellyUp, 12)]
        case .dachshund: return [(.tightCurl, 66), (.chinOnPaws, 22), (.side, 12)]
        case .mastiff: return [(.chinOnPaws, 72), (.side, 28)]
        case .greatDane: return [(.side, 61), (.chinOnPaws, 39)]
        case .borzoi: return [(.side, 46), (.tightCurl, 31), (.chinOnPaws, 19), (.bellyUp, 4)]
        case .lab: return [(.side, 48), (.chinOnPaws, 32), (.looseCurl, 20)]
        case .goldenRetriever: return [(.side, 54), (.looseCurl, 39), (.bellyUp, 7)]
        case .sheepdog: return [(.side, 42), (.chinOnPaws, 34), (.looseCurl, 24)]
        case .australianShepherd: return [(.chinOnPaws, 43), (.side, 32), (.looseCurl, 25)]
        case .borderCollie: return [(.chinOnPaws, 47), (.side, 30), (.tightCurl, 19), (.bellyUp, 4)]
        case .blueHeelerMix: return [(.chinOnPaws, 41), (.side, 32), (.tightCurl, 23), (.bellyUp, 4)]
        case .italianGreyhound: return [(.tightCurl, 55), (.side, 37), (.looseCurl, 8)]
        case .cat: return [(.looseCurl, 100)]
        }
    }

    private static func available(for breed: Breed, stage: Int) -> [(pose: Self, weight: Int)] {
        let hasAtlas = DogSprites.forPet(breed, stage: stage)?.hasSleepAtlas == true
        return weights(for: breed).filter { $0.pose == .looseCurl || hasAtlas }
    }

    static func preview(for breed: Breed, stage: Int) -> Self {
        available(for: breed, stage: stage).max { $0.weight < $1.weight }?.pose ?? .looseCurl
    }

    static func choose(for breed: Breed, stage: Int) -> Self {
        let options = available(for: breed, stage: stage)
        let total = options.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return .looseCurl }
        var ticket = Int.random(in: 0..<total)
        for option in options {
            ticket -= option.weight
            if ticket < 0 { return option.pose }
        }
        return .looseCurl
    }

    static func forHouse(_ breed: Breed, stage: Int) -> Self {
        let options = available(for: breed, stage: stage).map(\.pose)
        return [.tightCurl, .chinOnPaws, .looseCurl, .side].first { options.contains($0) } ?? .looseCurl
    }
}

struct DogRest {
    let pose: DogSleepPose
    var style = BedStyle.classic
    let breathPeriod = Double.random(in: 2.7...3.7)

    var settleDuration: Double {
        if style == .house { return DogHouse.entryDuration }
        switch pose {
        case .looseCurl, .tightCurl: return 1.65
        case .bellyUp: return 1.85
        case .side, .chinOnPaws, .sploot: return 1.35
        }
    }

    var wakeDuration: Double { pose == .tightCurl || pose == .bellyUp ? 2.6 : 2.3 }

    func wakingMotion(at elapsed: Double, breed: Breed, reduced: Bool, bedRise: CGFloat = 9) -> Motion {
        if reduced { return Motion(frame: .idle, rise: -bedRise) }
        if breed == .borderCollie && pose == .tightCurl {
            // Reverse the drawn curl through the low stretch before standing up.
            let progress = min(1, max(0, elapsed / (wakeDuration - 0.65)))
            let step = Int(((1 - progress) * Double(breed.curlFrameCount - 1)).rounded())
            let rise = -bedRise * smooth((elapsed - 1.65) / (wakeDuration - 1.65))
            return Motion(frame: .idle, rise: rise, curlStep: step > 0 ? step : nil)
        }
        // Unroll using each breed's own artwork, then stretch and stand.
        let unroll = 1.0
        if elapsed < unroll {
            return motion(at: settleDuration * max(0, 1 - elapsed / unroll), breed: breed, reduced: false)
        }
        let endsStanding = breed.largeDogGait != nil || (breed.curlFrameCount > 0 && pose == .tightCurl)
        let initialRise: CGFloat = endsStanding ? 0 : -8
        let stretch = smooth((elapsed - unroll) / 0.30)
        let stand = smooth((elapsed - (wakeDuration - 0.38)) / 0.38)
        return Motion(frame: stand > 0 ? .idle : .stretch,
                      height: 1 + 0.025 * sin(.pi * stretch) * (1 - stand),
                      rise: initialRise + (-bedRise - initialRise) * smooth((elapsed - unroll) / (wakeDuration - unroll)),
                      fadingFrom: stand > 0 ? .stretch : stretch < 1 ? (endsStanding ? .idle : .sniff) : nil,
                      blend: stand > 0 ? stand : stretch)
    }

    struct Motion {
        var frame = DogSprites.Frame.sleep
        var sleepPose: DogSleepPose?
        var width: CGFloat = 1
        var height: CGFloat = 1
        var angle: CGFloat = 0
        var rise: CGFloat = 0
        var shift: CGFloat = 0
        var fadingFrom: DogSprites.Frame?
        var blend: CGFloat = 1
        var curlStep: Int?
    }

    func motion(at elapsed: Double, breed: Breed, reduced: Bool) -> Motion {
        if reduced { return Motion(sleepPose: pose) }
        let progress = min(1, max(0, elapsed / settleDuration))
        if breed.curlFrameCount > 0 && pose == .tightCurl && progress < 1 {
            return Motion(curlStep: Int(progress * Double(breed.curlFrameCount)))
        }
        if breed.largeDogGait != nil && progress < 0.72 {
            if progress < 0.28 {
                return Motion(frame: .bow, fadingFrom: .idle, blend: smooth(progress / 0.28))
            }
            return Motion(frame: .bowRest, fadingFrom: .bow, blend: smooth((progress - 0.28) / 0.44))
        }
        if breed.largeDogGait != nil {
            let breath = CGFloat(1 - cos(max(0, elapsed - settleDuration) * 2 * .pi / breathPeriod)) / 2
            return Motion(sleepPose: pose, height: 1 + 0.016 * breath,
                          fadingFrom: .bowRest, blend: smooth((progress - 0.72) / 0.28))
        }
        if progress < 0.23 {
            let dip = smooth(progress / 0.23)
            return Motion(frame: .sniff, height: 1 - 0.10 * dip, rise: -8 + 10 * dip, shift: -2 * dip)
        }
        if progress < 0.55 {
            let lowering = smooth((progress - 0.23) / 0.32)
            if breed == .yorkie && pose == .tightCurl {
                // The Yorkie lowers its shoulders and haunches before tucking
                // the last paw. The muzzle and paws stay over the cushion.
                let blend = smooth(Double(lowering / 0.42))
                return Motion(frame: .bowRest, width: 1 - 0.07 * lowering, height: 0.90 - 0.04 * lowering,
                              angle: 0.06 * lowering, rise: 2 * (1 - lowering), shift: -2 - 3 * lowering,
                              fadingFrom: blend < 1 ? .sniff : nil, blend: blend)
            }
            if pose == .looseCurl || pose == .tightCurl {
                let turn = sin(.pi * lowering)
                let blend = smooth(Double((lowering - 0.30) / 0.40))
                return Motion(width: 1 - 0.20 * turn, height: 0.90 + 0.07 * lowering - 0.12 * turn,
                              angle: 0.08 * turn, rise: 2 * (1 - lowering), shift: -2 * (1 - lowering) - 3 * turn,
                              fadingFrom: blend < 1 ? .sniff : nil, blend: blend)
            }
            return Motion(frame: .bowRest, width: 1 - 0.05 * lowering, height: 0.90 - 0.20 * lowering,
                          angle: 0.05 * lowering, rise: 2 * (1 - lowering), shift: -2 * (1 - lowering),
                          fadingFrom: lowering < 0.30 ? .sniff : nil, blend: smooth(Double(lowering / 0.30)))
        }
        if pose == .bellyUp && progress < 0.73 {
            let roll = smooth((progress - 0.55) / 0.18)
            return Motion(frame: .roll, width: 0.95 + 0.05 * roll, height: 0.70 + 0.19 * roll,
                          angle: 0.05 - 0.09 * roll, rise: 2 * sin(.pi * roll), shift: -2 * sin(.pi * roll),
                          fadingFrom: roll < 0.55 ? .bowRest : nil, blend: smooth(Double(roll / 0.55)))
        }

        let landing = pose == .bellyUp ? 0.73 : 0.55
        let settle = 1 - smooth((progress - landing) / (1 - landing))
        let blend = smooth((progress - landing) / 0.10)
        let curled = pose == .looseCurl || pose == .tightCurl
        let sleepTime = max(0, elapsed - settleDuration)
        let breath = CGFloat(1 - cos(sleepTime * 2 * .pi / breathPeriod)) / 2
        let depth: CGFloat = breed == .pug ? 0.026 : pose == .bellyUp ? 0.022 : 0.016
        if breed == .yorkie && pose == .tightCurl {
            return Motion(sleepPose: pose, width: 1 - 0.07 * settle + 0.004 * breath,
                          height: 1 - 0.14 * settle + depth * breath, angle: 0.06 * settle,
                          shift: -5 * settle, fadingFrom: blend < 1 ? .bowRest : nil, blend: blend)
        }
        let previous: DogSprites.Frame = curled ? .sleep : pose == .bellyUp ? .roll : .bowRest
        let initialHeight: CGFloat = curled ? 0.97 : pose == .bellyUp ? 0.89 : 0.70
        return Motion(sleepPose: pose, width: 1 - (previous == .bowRest ? 0.05 : 0) * settle + 0.004 * breath,
                      height: 1 - (1 - initialHeight) * settle + depth * breath,
                      angle: (curled ? 0 : pose == .bellyUp ? -0.04 : 0.05) * settle,
                      fadingFrom: blend < 1 && pose != .looseCurl ? previous : nil, blend: blend)
    }

    private func smooth(_ value: Double) -> CGFloat {
        let t = CGFloat(min(1, max(0, value)))
        return t * t * (3 - 2 * t)
    }
}

extension Breed {
    var curlFrameCount: Int {
        switch self {
        case .dachshund: return 16
        case .blueHeelerMix, .borderCollie: return 24
        default: return 0
        }
    }
}
