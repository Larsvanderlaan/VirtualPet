import Foundation

struct BreedTemperament {
    let sociability: Double
    let curiosity: Double
    let playfulness: Double
    let activity: Double
    let retrieving: Double
    let chasing: Double

    init(sociability: Double = 0, curiosity: Double = 0, playfulness: Double = 0,
         activity: Double = 1, retrieving: Double = 1, chasing: Double = 1) {
        self.sociability = sociability
        self.curiosity = curiosity
        self.playfulness = playfulness
        self.activity = activity
        self.retrieving = retrieving
        self.chasing = chasing
    }

    func applying(to individual: Temperament) -> Temperament {
        Temperament(social: min(1, max(0, individual.social + sociability)),
                    curious: min(1, max(0, individual.curious + curiosity)),
                    playful: min(1, max(0, individual.playful + playfulness)))
    }
}

extension Breed {
    var temperament: BreedTemperament {
        // Modest game weights inspired by AKC breed profiles (akc.org/dog-breeds/),
        // the Italian Greyhound Club of America, and each breed's historical work.
        // The saved individual traits have a wider range than any breed adjustment.
        switch self {
        case .mixed, .cat:
            return BreedTemperament()
        case .yorkie:
            // Alert, spirited terrier with a history of chasing small prey.
            return BreedTemperament(curiosity: 0.06, playfulness: 0.05, activity: 1.07, chasing: 1.20)
        case .goldenRetriever:
            return BreedTemperament(sociability: 0.10, playfulness: 0.05, activity: 1.12, retrieving: 1.55)
        case .italianGreyhound:
            // Reserved greetings and quick bursts of chase suit this little sighthound.
            return BreedTemperament(sociability: -0.08, activity: 0.98, chasing: 1.50)
        case .borzoi:
            return BreedTemperament(sociability: -0.075, curiosity: 0.03, activity: 0.93,
                                    retrieving: 0.90, chasing: 1.52)
        case .lab:
            return BreedTemperament(sociability: 0.09, playfulness: 0.08, activity: 1.18, retrieving: 1.70)
        case .australianShepherd:
            // Alert, active herder that often takes its time with strangers.
            return BreedTemperament(sociability: -0.04, curiosity: 0.08, playfulness: 0.06,
                                    activity: 1.25, chasing: 1.20)
        case .borderCollie:
            return BreedTemperament(sociability: -0.03, curiosity: 0.10, playfulness: 0.07,
                                    activity: 1.27, retrieving: 1.12, chasing: 1.30)
        case .blueHeelerMix:
            return BreedTemperament(sociability: -0.03, curiosity: 0.09, playfulness: 0.04,
                                    activity: 1.17, chasing: 1.16)
        case .sheepdog:
            return BreedTemperament(sociability: 0.05, playfulness: 0.04, activity: 1.05)
        case .corgi:
            return BreedTemperament(sociability: 0.03, curiosity: 0.06, playfulness: 0.04,
                                    activity: 1.12, chasing: 1.15)
        case .pug:
            // An outgoing, playful companion with a lower activity rate.
            return BreedTemperament(sociability: 0.07, playfulness: 0.04, activity: 0.86)
        case .boxer:
            return BreedTemperament(sociability: 0.04, playfulness: 0.09, activity: 1.20, chasing: 1.15)
        case .dachshund:
            // Small-game scent hound. Curiosity chiefly shows up as sniffing and exploring.
            return BreedTemperament(curiosity: 0.10, playfulness: 0.04, activity: 1.05)
        case .mastiff:
            return BreedTemperament(sociability: -0.04, playfulness: -0.08, activity: 0.78)
        case .greatDane:
            return BreedTemperament(sociability: 0.06, activity: 0.94)
        }
    }
}
