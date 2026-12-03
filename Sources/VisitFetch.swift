import AppKit

struct VisitToss {
    let fromHome: Bool
    private let outcome: UInt64

    init(fromHome: Bool, sequence: Int) {
        self.fromHome = fromHome
        // Both sides of a live playdate use the same sequence, with home and guest reversed.
        var value = UInt64(truncatingIfNeeded: sequence) &+ 0x9e3779b97f4a7c15
        value = (value ^ (value >> 30)) &* 0xbf58476d1ce4e5b9
        value = (value ^ (value >> 27)) &* 0x94d049bb133111eb
        outcome = value ^ (value >> 31)
    }

    var homeWins: Bool { (outcome % 2 == 0) == fromHome }
    var fumbles: Bool { (outcome >> 8) % 5 == 0 }
    var partnerRecovers: Bool { (outcome >> 16) % 3 != 0 }
}

@MainActor
final class VisitFetchRound {
    private enum Phase {
        case chase, pickup(until: Double), carrying(until: Double), drop, secondPickup(until: Double), returnRun
    }

    private let toss: VisitToss
    private let winner: DogWindow
    private let partner: DogWindow
    private let winnerStart: CGFloat
    private let ball: TennisBall
    private let bounds: ClosedRange<CGFloat>
    private let direction: CGFloat
    private var phase = Phase.chase
    private var carrier: DogWindow { secondCarrier ?? winner }
    private var secondCarrier: DogWindow?

    init(toss: VisitToss, home: DogWindow, guest: DogWindow, ball: TennisBall,
         bounds: ClosedRange<CGFloat>, at time: Double) {
        self.toss = toss
        self.ball = ball
        self.bounds = bounds
        winner = toss.homeWins ? home : guest
        partner = toss.homeWins ? guest : home
        winnerStart = winner.x
        let middle = (home.x + guest.x) / 2
        direction = middle < (bounds.lowerBound + bounds.upperBound) / 2 ? 1 : -1
        let lead = direction > 0 ? max(home.x, guest.x) : min(home.x, guest.x)
        let landing = clamp(lead + direction * 155)
        let winnerEnd = clamp(landing - direction * muzzle(winner))
        let partnerEnd = clamp(winnerEnd - direction * 65)
        partner.fetchLaneHeight = 7
        let travel = max(abs(winnerEnd - winner.x), abs(partnerEnd - partner.x))
        let seconds = max(0.87, Double(travel / 380))
        let thrower = toss.fromHome ? home : guest
        ball.toss(from: clamp(thrower.x + direction * 26), to: landing, at: time, staysOnGround: true)
        for (dog, end, duration) in [(winner, winnerEnd, seconds), (partner, partnerEnd, seconds + 0.20)] {
            dog.canvas.facing = direction
            dog.move(to: end, speed: max(24, abs(end - dog.x) / duration), facing: direction)
        }
    }

    func step(at time: Double) -> Bool {
        switch phase {
        case .chase:
            guard !ball.flying, winner.target == nil else { return true }
            winner.canvas.facing = direction
            winner.act(.sniff, for: 0.25, now: time)
            phase = .pickup(until: time + 0.23)
        case .pickup(let until):
            guard time >= until else { return true }
            ball.clear()
            winner.act(.carry, for: 1.2, now: time)
            partner.act(.sniff, for: 0.6, now: time)
            phase = .carrying(until: time + (toss.fumbles ? 0.72 : 0.52))
        case .carrying(let until):
            guard time >= until else { return true }
            if !toss.fumbles {
                returnToPack()
                break
            }
            let breed = winner.canvas.breed
            let stage = winner.canvas.stage
            let mouth = PuppyArt.carriedBallOffset(breed: breed, stage: stage)
            let start = winner.x + direction * mouth.x
            // The loose ball bounces across the gap toward the other dog.
            let landing = clamp(start - direction * 81)
            ball.drop(from: start, height: mouth.y, to: landing, at: time)
            winner.act(.sniff, for: 0.40, now: time)
            let retriever = toss.partnerRecovers ? partner : winner
            let side = retriever === partner ? direction : -direction
            retriever.canvas.facing = side
            retriever.move(to: clamp(landing - side * muzzle(retriever)), speed: 136,
                           then: .sniff, seconds: 0.85, facing: side)
            secondCarrier = retriever
            phase = .drop
        case .drop:
            guard !ball.flying, carrier.target == nil else { return true }
            phase = .secondPickup(until: time + 0.27)
        case .secondPickup(let until):
            guard time >= until else { return true }
            ball.clear()
            returnToPack()
        case .returnRun:
            guard carrier.target == nil, time >= carrier.until else { return true }
            partner.fetchLaneHeight = 0
            return false
        }
        return true
    }

    private func returnToPack() {
        carrier.move(to: clamp(winnerStart), speed: 190, then: .carry, seconds: 0.85, traveling: .carryRun)
        phase = .returnRun
    }

    private func clamp(_ x: CGFloat) -> CGFloat {
        min(bounds.upperBound, max(bounds.lowerBound, x))
    }

    private func muzzle(_ dog: DogWindow) -> CGFloat {
        PuppyArt.diningMuzzle(breed: dog.canvas.breed, stage: dog.canvas.stage, in: dog.canvas.artBounds) + 2
    }
}
