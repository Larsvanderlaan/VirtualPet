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
        }
        // A deliberate interaction can start during the ambient pause.
        clock.begin(.interaction)
        clock.update(at: 1_030, busy: true, activity: 1)
        precondition(clock.active == .interaction)
        clock.update(at: 1_040, busy: false, activity: 1, unit: 0)
        precondition(clock.nextActivityAt == 1_052)
        print("Activity pacing regressions passed.")
    }
}
