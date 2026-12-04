import AppKit

@main
struct CheckTugJump {
    static func main() {
        let screen = CGRect(x: 0, y: 0, width: 800, height: 420)
        let floor: CGFloat = 8
        let art = CGRect(x: 0, y: 0, width: 144, height: 98)
        var failures: [String] = []
        for breed in Breed.allCases where breed != .cat {
            for stage in 0...2 {
                let dog = PuppyArt.tugDog(breed: breed, stage: stage, in: art)
                for side: CGFloat in [-1, 1] {
                    var round = TugRound(startX: 400, startsAt: 0, playfulness: 0.65)
                    let pointer = CGPoint(x: 400 + side * (dog.muzzle.x + 9),
                                          y: floor + 145 + dog.muzzle.y + 0.75 * dog.jumpHeight)
                    var launchX: CGFloat?
                    var pushed = false
                    var caught = false
                    var landed = false
                    var checkedAnchor = false
                    var gripFrames = 0
                    for _ in 0..<200 {
                        round.advance(pointer: pointer, floor: floor, visible: screen, dogLimits: 60...740,
                                      dog: dog, delta: 1.0 / 60, reducedMotion: false)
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
                        if pushed && caught && landed && checkedAnchor { break }
                    }
                    if !pushed || !caught || !landed || !checkedAnchor {
                        failures.append("\(breed.rawValue), stage \(stage), facing \(side): "
                            + "push \(pushed), catch \(caught), land \(landed), anchor \(checkedAnchor)")
                    }
                }
            }
        }
        if !failures.isEmpty {
            for failure in failures { print(failure) }
            exit(1)
        }
        print("Tug jump takeoff, catch, and landing passed in both directions for every breed and growth stage.")
    }
}
