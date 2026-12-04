import Foundation

@main
struct ActivityPacingTests {
    static func main() {
        var clock = ActivityPacing()
        clock.reset(at: 100)
        precondition(!clock.canStart(at: 111.99, busy: false))
        precondition(clock.canStart(at: 112, busy: false))
        clock.begin(.nap)
        // An expired decision timer cannot finish walking, sleeping, or waking.
        precondition(clock.update(at: 1_000, busy: true, activity: 1, unit: 0) == nil)
        precondition(!clock.canStart(at: 1_000, busy: false))
        precondition(clock.update(at: 1_005, busy: false, activity: 1, unit: 0) == .nap)
        precondition(clock.nextActivityAt == 1_027)
        precondition(!clock.canStart(at: 1_026.99, busy: false))
        precondition(clock.canStart(at: 1_027, busy: false))
        // Idle frames must not keep extending the quiet interval.
        clock.update(at: 1_010, busy: false, activity: 1, unit: 1)
        precondition(clock.nextActivityAt == 1_027)
        for activity in [0.65, 0.9, 1, 1.3, 1.5] {
            for kind in [ActivityPacing.Activity.walk, .habit, .nap, .play, .water, .attention, .surprise, .chase, .interaction] {
                var minimum = ActivityPacing(), maximum = ActivityPacing()
                minimum.begin(kind); maximum.begin(kind)
                minimum.update(at: 300, busy: false, activity: activity, unit: 0)
                maximum.update(at: 300, busy: false, activity: activity, unit: 1)
                precondition(minimum.nextActivityAt >= 310)
                precondition(maximum.nextActivityAt > minimum.nextActivityAt)
                precondition(!minimum.canStart(at: minimum.nextActivityAt, busy: true))
            }
            let short = ActivityPacing.napDuration(activity: activity, unit: 0)
            let long = ActivityPacing.napDuration(activity: activity, unit: 1)
            precondition((35...100).contains(short) && (35...100).contains(long) && long >= short)
            let fed = ActivityPacing.dogNapChance(activity: activity, hunger: 0)
            let overdueMeal = ActivityPacing.dogNapChance(activity: activity, hunger: 1)
            precondition(fed > 0 && overdueMeal > fed && overdueMeal < 0.5)
        }
        // A deliberate interaction can start during the ambient pause.
        clock.begin(.interaction)
        clock.update(at: 1_030, busy: true, activity: 1)
        precondition(clock.active == .interaction)
        clock.update(at: 1_040, busy: false, activity: 1, unit: 0)
        precondition(clock.nextActivityAt == 1_052)
        testCursorAmbush()
        testTreatTrail()
        print("Activity pacing regressions passed.")
    }

    private static func testCursorAmbush() {
        var ambush = CursorAmbush()
        let floorDog = CGPoint(x: 400, y: 25)
        var rolls = 0
        func sample(_ x: CGFloat?, at time: Double, y: CGFloat = 85,
                    draw: Double = 0.15) -> CursorAmbush.Reaction? {
            ambush.reaction(to: x.map { CGPoint(x: $0, y: y) }, near: floorDog, at: time, chaseChance: 0.25) {
                rolls += 1
                return draw
            }
        }
        precondition(sample(470, at: 0) == nil && sample(470, at: 0.03) == nil)
        precondition(sample(473, at: 0.06) == nil && rolls == 0, "A stationary or slow cursor should get no roll")
        precondition(sample(487, at: 0.09, draw: 0.80) == nil && rolls == 1)
        precondition(sample(503, at: 0.12) == nil && rolls == 1, "One roll per dart")
        precondition(sample(480, at: 1, y: 175) == nil && sample(500, at: 1.04, y: 175) == nil && rolls == 1)
        precondition(sample(470, at: 2) == nil && sample(490, at: 2.04) == .chase && rolls == 2)
        precondition(sample(nil, at: 2.05) == nil, "Busy or hidden dogs clear the previous pointer sample")
        precondition(sample(470, at: 20) == nil && sample(490, at: 20.03) == nil && rolls == 2)
        precondition(sample(470, at: 85) == nil && sample(490, at: 85.03) == .glance && rolls == 3)
        precondition(sample(470, at: 900) == nil && sample(490, at: 900.03) == .glance && rolls == 4)
        precondition(sample(470, at: 902) == nil && sample(490, at: 902.05) == .chase && rolls == 5)

        var waiting = CursorAmbush()
        let stationary = CGPoint(x: 470, y: 85)
        let dart = CGPoint(x: 490, y: 85)
        precondition(waiting.reaction(to: stationary, near: floorDog, at: 9.97,
                                      canReact: false, chaseChance: 1) == nil)
        precondition(waiting.reaction(to: dart, near: floorDog, at: 10, chaseChance: 1) == .chase,
                     "The first ready tick must still see a pointer sample from cooldown")

        let pointer = CGPoint(x: 480, y: 85)
        var round = CursorAmbush.Round(pointer: pointer, at: 100, duration: 4)
        precondition(round.shouldContinue(pointer: pointer, dog: floorDog, at: 100.65))
        precondition(!round.shouldContinue(pointer: pointer, dog: floorDog, at: 100.71))
        precondition(!round.shouldContinue(pointer: CGPoint(x: 630, y: 85), dog: floorDog, at: 100.3))
        precondition(!round.shouldContinue(pointer: CGPoint(x: 480, y: 176), dog: floorDog, at: 100.3))
        for beat in 1...9 {
            let next = CGPoint(x: beat.isMultiple(of: 2) ? 480 : 495, y: 85)
            precondition(round.shouldContinue(pointer: next, dog: floorDog, at: 100 + Double(beat) / 2))
        }
        precondition(round.pace(distance: 100, at: 104.60) < 95, "Ease off before the chase expires")
        precondition(!round.shouldContinue(pointer: pointer, dog: floorDog, at: 104.65))
    }

    private static func testTreatTrail() {
        let limits: ClosedRange<CGFloat> = 60...380
        for spot in stride(from: limits.lowerBound, through: limits.upperBound, by: 5) {
            for dog in stride(from: limits.lowerBound, through: limits.upperBound, by: 15) {
                let trail = HiddenTreatTrail(spot: spot, from: dog, within: limits)
                precondition(limits.contains(trail.firstStop) && trail.spot == spot)
                precondition((spot - trail.firstStop) * trail.facing >= 72,
                             "The dog needs space to approach from the side it is facing")
            }
        }
    }
}
