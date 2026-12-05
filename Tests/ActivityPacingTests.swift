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
                    canGlance: Bool = true, canInvite: Bool = false, canChase: Bool = false,
                    draw: Double = 0.15) -> CursorAmbush.Reaction? {
            ambush.reaction(to: x.map { CGPoint(x: $0, y: y) }, near: floorDog, at: time,
                            canGlance: canGlance, canInvite: canInvite, canChase: canChase, chaseChance: 0.25) {
                rolls += 1
                return draw
            }
        }
        precondition(sample(470, at: 0, y: 172) == nil)
        precondition(sample(470, at: 0.1, y: 169) == .glance && rolls == 0,
                     "A slow vertical approach gets a glance during ambient cooldown")
        precondition(sample(470, at: 10, canGlance: false) == nil)
        precondition(sample(470, at: 11) == nil, "A parked cursor doesn't repeatedly get noticed")
        precondition(sample(555, at: 12) == nil && sample(540, at: 13) == nil, "Ignore movement at the edge")
        precondition(sample(580, at: 14) == nil && sample(330, at: 15) == .glance)
        precondition(sample(nil, at: 16) == nil && sample(470, at: 17) == nil, "The glance cooldown survives reentry")

        ambush = CursorAmbush()
        precondition(sample(470, at: 20) == .glance)
        precondition(sample(490, at: 20.04, canChase: true, draw: 0.80) == nil && rolls == 1)
        precondition(sample(510, at: 20.08, canChase: true) == nil && rolls == 1, "One roll per dart")
        precondition(sample(470, at: 21) == nil)
        precondition(sample(490, at: 21.04, canChase: true) == .chase(invited: false) && rolls == 2,
                     "An eligible dart uses the pointer sample from ambient cooldown")
        precondition(sample(470, at: 900) == nil && sample(490, at: 900.03, canChase: true) == nil && rolls == 2)
        precondition(sample(470, at: 922) == nil)
        precondition(sample(490, at: 922.04, canChase: true) == .chase(invited: false) && rolls == 3)

        ambush = CursorAmbush()
        func wiggle(_ time: Double, y: CGFloat = 85, canInvite: Bool = true,
                    offsets: [CGFloat] = [50, 110, 50, 110], interval: Double = 0.2) -> [CursorAmbush.Reaction] {
            offsets.enumerated().compactMap { index, offset in
                sample(400 + offset, at: time + Double(index) * interval, y: y,
                       canGlance: index == 0, canInvite: canInvite)
            }
        }
        precondition(wiggle(1, offsets: [-10, 10, -10, 10]) == [.glance], "Short petting strokes don't invite a chase")
        precondition(wiggle(3, offsets: [50, 80, 110, 140]).isEmpty, "One-way movement isn't a play invitation")
        precondition(wiggle(5, interval: 1).isEmpty, "Slow reversals don't start a chase")
        precondition(wiggle(10, y: 260).isEmpty, "Movement far above the dog is out of range")
        precondition(sample(nil, at: 10.9) == nil)
        precondition(wiggle(11, canInvite: false) == [.glance], "A glance can be available when chasing is disabled")
        ambush = CursorAmbush()
        precondition(wiggle(13) == [.glance, .chase(invited: true)] && rolls == 3,
                     "A deliberate invitation works during a glance and outside ambient pacing")
        precondition(wiggle(22).isEmpty, "An invited chase has its own cooldown")
        precondition(wiggle(28) == [.chase(invited: true)] && rolls == 3,
                     "Deliberate invitations don't wait for the spontaneous chase cooldown")
        ambush = CursorAmbush()
        precondition(wiggle(50, y: 195) == [.chase(invited: true)], "A sideways sweep above the dog invites play")
        ambush = CursorAmbush()
        let vertical = [180.0, 235, 180, 235].enumerated().compactMap { index, height in
            sample(410, at: 55 + Double(index) * 0.2, y: height, canInvite: true)
        }
        precondition(vertical == [.chase(invited: true)], "A vertical tease above the dog invites play")

        let pointer = CGPoint(x: 480, y: 85)
        let reach = CGSize(width: 50, height: 75)
        var round = CursorAmbush.Round(pointer: pointer, at: 100, duration: 4)
        precondition(round.action(for: CGPoint(x: 630, y: 85), near: floorDog, reach: reach, at: 100.3) == .finish)
        precondition(round.action(for: CGPoint(x: 480, y: 176), near: floorDog, reach: reach, at: 100.3) == .finish)
        precondition(round.action(for: pointer, near: floorDog, reach: reach, at: 100.65) == .chase)
        precondition(round.action(for: pointer, near: floorDog, reach: reach, at: 100.71) == .finish)

        round = CursorAmbush.Round(pointer: pointer, at: 100, duration: 4)
        for beat in 1...9 {
            let next = CGPoint(x: beat.isMultiple(of: 2) ? 480 : 495, y: 85)
            let action = round.action(for: next, near: floorDog, reach: reach, at: 100 + Double(beat) / 2)
            precondition(action == (beat == 1 ? .bow : .chase))
        }
        precondition(round.pace(distance: 100, at: 104.60) < 95, "Ease off before the chase expires")
        precondition(round.action(for: pointer, near: floorDog, reach: reach, at: 104.65) == .finish)

        let high = CGPoint(x: 480, y: 200)
        let close = CGPoint(x: 432, y: 75)
        var invited = CursorAmbush.Round(pointer: high, at: 200, invited: true, duration: 4)
        precondition(invited.action(for: high, near: floorDog, reach: reach, at: 200.35) == .bow)
        precondition(invited.action(for: high, near: floorDog, reach: reach, at: 200.65) == .watch)
        precondition(invited.action(for: pointer, near: floorDog, reach: reach, at: 200.75) == .stalk)
        precondition(invited.action(for: CGPoint(x: 520, y: 85), near: floorDog, reach: reach, at: 200.88) == .chase)
        precondition(invited.action(for: close, near: floorDog, reach: reach, at: 200.97) == .watch)
        precondition(invited.action(for: close, near: floorDog, reach: reach, at: 201.16) == .pounce)
        precondition(invited.action(for: close, near: floorDog, reach: reach, at: 201.30) == .watch,
                     "A stationary cursor doesn't get pounced on repeatedly")
        precondition(invited.action(for: close, near: floorDog, reach: reach, at: 201.70) == .finish)

        let aboveShortDog = CGPoint(x: 428, y: 95)
        invited = CursorAmbush.Round(pointer: aboveShortDog, at: 300, invited: true, duration: 4)
        let shortDogReach = CGSize(width: 40, height: 45)
        precondition(invited.action(for: aboveShortDog, near: floorDog, reach: shortDogReach, at: 300.7) == .watch,
                     "A shorter dog watches a cursor it can't reach")
        invited.end(at: 300.8)
        precondition(invited.action(for: close, near: floorDog, reach: reach, at: 300.8) == .finish)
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
