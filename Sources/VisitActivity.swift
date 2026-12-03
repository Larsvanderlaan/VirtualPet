import CoreGraphics
import Foundation

enum VisitActivity: String, CaseIterable, Identifiable {
    case space, sniff, play, tug, nap, fetch

    var id: String { rawValue }

    var relayActivity: Activity {
        switch self {
        case .space, .nap: return .space
        case .sniff: return .sniff
        case .play, .tug: return .play
        case .fetch: return .fetch
        }
    }

    var label: String {
        switch self {
        case .tug: return "Tug together"
        case .nap: return "Nap together"
        default: return relayActivity.label
        }
    }

    var needsTwoDogs: Bool { self == .tug || self == .nap }
}

struct VisitScene {
    let activity: VisitActivity
    let homeSpot: CGFloat
    let guestSpot: CGFloat
    let facing: CGFloat
    private let roomToMove: CGFloat
    var startedAt: Double?

    init(activity: VisitActivity, homeX: CGFloat, guestX: CGFloat, bounds: ClosedRange<CGFloat>) {
        self.activity = activity
        facing = homeX <= guestX ? 1 : -1
        let span = bounds.upperBound - bounds.lowerBound
        let desiredGap: CGFloat = activity == .nap ? 124 : activity == .tug ? 114 : 92
        let gap = min(desiredGap, span)
        let desiredMotion: CGFloat = activity == .nap ? 0 : activity == .tug ? 16 : 56
        roomToMove = min(desiredMotion, (span - gap) / 2)
        let inset = gap / 2 + roomToMove
        let middle = min(bounds.upperBound - inset, max(bounds.lowerBound + inset, (homeX + guestX) / 2))
        homeSpot = middle - facing * gap / 2
        guestSpot = middle + facing * gap / 2
    }

    var duration: Double {
        switch activity {
        case .tug: return 6.8
        case .nap: return 22
        default: return 4.6
        }
    }

    struct Motion {
        let homeX: CGFloat
        let guestX: CGFloat
        let homeFacing: CGFloat
        let guestFacing: CGFloat
        var homeBrace: CGFloat = 0
        var guestBrace: CGFloat = 0
        var ropeSag: CGFloat = 7
    }

    func motion(at elapsed: Double, reduced: Bool) -> Motion {
        let time = CGFloat(min(duration, max(0, elapsed)))
        let grip = reduced ? 0 : min(1, time / 0.48, CGFloat(duration - Double(time)) / 0.55)
        if activity == .tug {
            let sway = roomToMove * 0.74 * sin(time * 4.2) * grip
            let pull = grip * min(roomToMove * 0.24, 1.5 + 0.5 * sin(time * 6.5))
            return Motion(homeX: homeSpot + facing * (sway - pull),
                          guestX: guestSpot + facing * (sway + pull),
                          homeFacing: facing, guestFacing: -facing,
                          homeBrace: pull * (1 + 0.24 * sin(time * 4.2)),
                          guestBrace: pull * (1 - 0.24 * sin(time * 4.2)),
                          ropeSag: 7 - 1.8 * pull)
        }
        let angle = time * .pi / CGFloat(duration)
        let offset = roomToMove * sin(angle * 2) * sin(angle) * grip
        let direction: CGFloat = cos(2 * angle) * sin(angle) * 2 + sin(2 * angle) * cos(angle) < 0 ? -1 : 1
        return Motion(homeX: homeSpot + offset, guestX: guestSpot + offset,
                      homeFacing: reduced ? facing : direction, guestFacing: reduced ? -facing : direction)
    }

    static func rope(from home: CGPoint, to guest: CGPoint, sag: CGFloat, floor: CGFloat) -> [CGPoint] {
        (0...8).map { step in
            let t = CGFloat(step) / 8
            return CGPoint(x: home.x + (guest.x - home.x) * t,
                           y: max(floor + 3, home.y + (guest.y - home.y) * t - sin(t * .pi) * sag))
        }
    }
}
