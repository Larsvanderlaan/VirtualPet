import AppKit

@main
struct CheckTugJump {
    static let screen = CGRect(x: 0, y: 0, width: 800, height: 420)
    static let floor: CGFloat = 8
    static let art = CGRect(x: 0, y: 0, width: 144, height: 98)
    static let dogLimits: ClosedRange<CGFloat> = 60...740
    static let frame = 1.0 / 60

    static func main() {
        var failures: [String] = []
        for breed in Breed.allCases where breed != .cat {
            for stage in 0...2 {
                let dog = PuppyArt.tugDog(breed: breed, stage: stage, in: art)
                for side: CGFloat in [-1, 1] {
                    let name = "\(breed.rawValue), stage \(stage), facing \(side)"
                    let low = jump(dog: dog, side: side, rise: 0.60 * dog.jumpHeight)
                    let high = jump(dog: dog, side: side, rise: 0.94 * dog.jumpHeight)
                    let unreachable = jump(dog: dog, side: side, rise: dog.jumpHeight + 27)
                    if low.round == nil || high.round == nil || high.peak - low.peak < 5
                        || high.peak > dog.jumpHeight || unreachable.peak > 0 {
                        failures.append("\(name): low \(low.peak) (caught: \(low.round != nil)), "
                                        + "high \(high.peak) (caught: \(high.round != nil)), unreachable \(unreachable.peak)")
                    }
                }
            }
        }
        let yorkie = PuppyArt.tugDog(breed: .yorkie, stage: 1, in: art)
        if yorkie.jumpHeight < 42 { failures.append("The full Yorkie jump is still too low") }
        if !endsAfterLanding(dog: yorkie) { failures.append("Ending a jump should let the dog land before the rope fades") }
        for breed in [Breed.yorkie, .italianGreyhound, .mastiff] {
            let dog = PuppyArt.tugDog(breed: breed, stage: 1, in: art)
            for side: CGFloat in [-1, 1] {
                let fewer = pullFrames(dog: dog, side: side, playfulness: 0.15)
                let more = pullFrames(dog: dog, side: side, playfulness: 0.85)
                if let fewer, let more, fewer >= 7, more > fewer { continue }
                failures.append("\(breed.rawValue), facing \(side): grip fell too soon or resisted a sustained pull "
                                + "(\(String(describing: fewer)), \(String(describing: more)))")
            }
        }
        if !failures.isEmpty {
            failures.forEach { print($0) }
            exit(1)
        }
        print("Tug takeoff, low and high catches, landings, and rope anchors passed for all breeds and ages.")
        print("Grip resisted a short yank, released under a sustained pull, and held longer for more playful dogs.")
        print("Ending an airborne tug let the dog land before fading the rope.")
    }

    private static func jump(dog: TugRound.Dog, side: CGFloat, rise: CGFloat, playfulness: Double = 0.65)
        -> (peak: CGFloat, round: TugRound?) {
        var round = TugRound(startX: 400, startsAt: 0, playfulness: playfulness)
        let pointer = CGPoint(x: 400 + side * (dog.muzzle.x + 9), y: floor + 145 + dog.muzzle.y + rise)
        var launchX: CGFloat?
        var pushed = false
        var caught = false
        var landed = false
        var checkedAnchor = false
        var peak: CGFloat = 0
        var gripFrames = 0
        for _ in 0..<200 {
            step(&round, toward: pointer, dog: dog)
            peak = max(peak, round.stance.lift)
            if let phase = round.stance.jumpPhase, phase < TugJump.pushEnd {
                if launchX == nil { launchX = round.x }
                let heel = dog.rearPaw.applying(round.stance.transform(rearPaw: dog.rearPaw))
                if let launchX, round.x == launchX, round.stance.lift == 0, round.stance.pitch > 0.12,
                   hypot(heel.x - dog.rearPaw.x, heel.y - dog.rearPaw.y) < 0.6 {
                    pushed = true
                }
            }
            caught = caught || (round.stance.lift > 0 && round.gripping)
            landed = landed || (caught && round.stance.jumpPhase == nil && round.stance.lift == 0)
            gripFrames = round.gripping ? gripFrames + 1 : 0
            if gripFrames >= 5, let knot = round.points.first {
                let jaw = dog.muzzle(in: round.stance)
                let error = hypot(knot.x - round.x - round.facing * jaw.x, knot.y - floor - jaw.y)
                checkedAnchor = checkedAnchor || error < 0.01
            }
            if pushed && caught && landed && checkedAnchor { return (peak, round) }
        }
        return (peak, nil)
    }

    private static func pullFrames(dog: TugRound.Dog, side: CGFloat, playfulness: Double) -> Int? {
        guard var round = jump(dog: dog, side: side, rise: 0.75 * dog.jumpHeight,
                               playfulness: playfulness).round, let start = round.points.last else { return nil }
        func pointer(span: CGFloat, round: TugRound) -> CGPoint {
            let jaw = dog.muzzle(in: round.stance)
            return CGPoint(x: round.x + side * (jaw.x + span), y: floor + jaw.y)
        }
        for index in 1...16 {
            let settled = pointer(span: 128, round: round)
            let progress = CGFloat(index) / 16
            step(&round, toward: CGPoint(x: start.x + (settled.x - start.x) * progress,
                                         y: start.y + (settled.y - start.y) * progress), dog: dog)
        }
        guard round.gripping else { return nil }
        step(&round, toward: pointer(span: 228, round: round), dog: dog)
        for _ in 0..<14 { step(&round, toward: pointer(span: 128, round: round), dog: dog) }
        guard round.gripping else { return nil }

        let startX = round.x
        for index in 1...40 {
            step(&round, toward: pointer(span: 181, round: round), dog: dog)
            if !round.gripping { return (round.x - startX) * side > 3 ? index : nil }
        }
        return nil
    }

    private static func endsAfterLanding(dog: TugRound.Dog) -> Bool {
        var round = TugRound(startX: 400, startsAt: 0, playfulness: 0.65)
        let pointer = CGPoint(x: 409 + dog.muzzle.x, y: floor + 145 + dog.muzzle.y + 0.94 * dog.jumpHeight)
        for _ in 0..<200 {
            step(&round, toward: pointer, dog: dog)
            if round.stance.lift > 0 { break }
        }
        guard round.stance.lift > 0 else { return false }
        round.end()
        var faded = false
        for _ in 0..<120 {
            step(&round, toward: pointer, dog: dog)
            if round.stance.lift > 0 && round.ropeOpacity < 1 { return false }
            if round.ropeOpacity > 0 && round.ropeOpacity < 1 { faded = true }
            if round.finished { return faded && round.stance.lift == 0 && !round.gripping }
        }
        return false
    }

    private static func step(_ round: inout TugRound, toward pointer: CGPoint, dog: TugRound.Dog) {
        round.advance(pointer: pointer, floor: floor, visible: screen, dogLimits: dogLimits,
                      dog: dog, delta: frame, reducedMotion: false)
    }
}
