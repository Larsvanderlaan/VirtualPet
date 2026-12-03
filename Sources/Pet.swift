import Foundation

enum Breed: String, CaseIterable, Codable, Identifiable {
    case mixed
    case yorkie
    case goldenRetriever = "golden-retriever"
    case italianGreyhound = "italian-greyhound"
    case lab
    case australianShepherd = "australian-shepherd"
    case sheepdog

    var id: String { rawValue }

    var name: String {
        switch self {
        case .mixed: return "Mixed breed"
        case .yorkie: return "Yorkie"
        case .goldenRetriever: return "Golden Retriever"
        case .italianGreyhound: return "Italian Greyhound"
        case .lab: return "Labrador Retriever"
        case .australianShepherd: return "Australian Shepherd"
        case .sheepdog: return "Old English Sheepdog"
        }
    }
}

enum Trick: String, CaseIterable, Codable, Identifiable {
    case come, spin
    case bow
    case highFive = "high-five"
    case rollOver = "roll-over"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .come: return "Come here"
        case .spin: return "Spin"
        case .bow: return "Play bow"
        case .highFive: return "High five"
        case .rollOver: return "Roll over"
        }
    }
    static let collectible: [Trick] = [.bow, .highFive, .rollOver]
    var isCollectible: Bool { Self.collectible.contains(self) }
}

enum Activity: String, CaseIterable, Codable, Identifiable {
    case space, sniff, play, fetch
    var id: String { rawValue }
    var label: String {
        switch self {
        case .space: return "Give them space"
        case .sniff: return "Let them sniff"
        case .play: return "Play together"
        case .fetch: return "Play fetch"
        }
    }
}

enum Habit: String, CaseIterable, Codable, Identifiable {
    case ball, stretch, checkIn
    var id: String { rawValue }
    var name: String {
        switch self {
        case .ball: return "Brings a ball"
        case .stretch: return "Does a big stretch"
        case .checkIn: return "Comes to say hello"
        }
    }
    var cue: String {
        switch self {
        case .ball: return "🎾"
        case .stretch: return "Big stretch"
        case .checkIn: return "Hi!"
        }
    }
}

enum Sticker: String, CaseIterable, Codable, Identifiable {
    case paw, ball, heart, star
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .paw: return "🐾"
        case .ball: return "🎾"
        case .heart: return "💚"
        case .star: return "⭐"
        }
    }
}

struct Temperament: Codable {
    var social = Double.random(in: 0.23...0.77)
    var curious = Double.random(in: 0.26...0.74)
    var playful = Double.random(in: 0.27...0.73)

    var labels: [String] {
        [social < 0.42 ? "Shy" : social > 0.60 ? "Outgoing" : "Gentle",
         curious > 0.52 ? "Curious" : "Observant",
         playful > 0.52 ? "Playful" : "Easygoing"]
    }

    mutating func learn(_ trick: Trick) {
        curious += 0.065 * (1 - curious)
        if trick == .come { social += 0.07 * (1 - social) }
        if trick == .spin { playful += 0.10 * (1 - playful) }
    }

    mutating func meet(_ activity: Activity, receptive: Bool) {
        switch activity {
        case .space:
            social += 0.05 * (0.87 - social)
        case .sniff:
            curious += 0.08 * (1 - curious)
            social += 0.06 * (1 - social)
        case .play, .fetch:
            playful += 0.10 * ((receptive ? 1 : 0.3) - playful)
            if receptive { social += 0.07 * (1 - social) }
        }
    }
}

struct Pet: Codable {
    var name = "Sprig"
    var lastMeal = Date().addingTimeInterval(-3 * 3600)
    var lastGrowthMeal: Date?
    var traits = Temperament()
    var startingTraits: Temperament?
    var coat = Int.random(in: 0..<4)
    var experience = 0
    var practice: [String: Int] = [:]
    var processed: Set<String> = []
    var quiet = false
    var perch = 0.73
    var display: UInt32?
    var habits: [String: Int]?
    var windowPerches: Bool?
    var chosenBreed: String?
    var hideBedtimePet: Bool?
    var specialtyTrick: String?
    var collectedTricks: Set<String>?

    var stage: Int { experience >= 12 ? 2 : experience >= 5 ? 1 : 0 }
    var age: String { Self.ageLabel(stage) }
    static func ageLabel(_ stage: Int) -> String {
        ["Puppy", "Young dog", "Adult dog"][min(2, max(0, stage))]
    }
    var breed: Breed { chosenBreed.flatMap(Breed.init(rawValue:)) ?? .mixed }
    var showsBedtimePet: Bool { !(hideBedtimePet ?? false) }
    func hunger(at date: Date = Date()) -> Double {
        min(1, max(0, date.timeIntervalSince(lastMeal) / (8 * 3600)))
    }
    func progress(_ trick: Trick) -> Int { practice[trick.rawValue, default: 0] }
    func mastered(_ trick: Trick) -> Bool { progress(trick) >= 3 }
    var availableTricks: [Trick] { Trick.allCases.filter(canPractice) }
    var masteredTricks: [Trick] { availableTricks.filter(mastered) }
    func canPractice(_ trick: Trick) -> Bool {
        !trick.isCollectible || trick.rawValue == specialtyTrick || collectedTricks?.contains(trick.rawValue) == true
    }

    mutating func assignSpecialtyIfNeeded() {
        if specialtyTrick == nil { specialtyTrick = Trick.collectible.randomElement()?.rawValue }
    }

    @discardableResult
    mutating func collect(_ trick: Trick) -> Bool {
        guard !canPractice(trick) else { return false }
        var collection = collectedTricks ?? []
        collection.insert(trick.rawValue)
        collectedTricks = collection
        return true
    }
    var exploresWindows: Bool { windowPerches ?? true }
    func habitRewards(_ habit: Habit) -> Int { habits?[habit.rawValue] ?? 0 }

    mutating func reward(_ habit: Habit) {
        var previous = habits ?? [:]
        previous[habit.rawValue] = min(12, habitRewards(habit) + 1)
        habits = previous
    }

    func spontaneousHabit(unit: Double = .random(in: 0..<1)) -> Habit {
        let weights = [0.5 + traits.playful, 0.8, 0.4 + traits.social].enumerated().map { index, base in
            base + 0.35 * Double(habitRewards(Habit.allCases[index]))
        }
        var threshold = min(0.999_999, max(0, unit)) * weights.reduce(0, +)
        for (index, weight) in weights.enumerated() {
            if threshold < weight { return Habit.allCases[index] }
            threshold -= weight
        }
        return .checkIn
    }

    mutating func feed(at date: Date = Date()) {
        lastMeal = date
        if lastGrowthMeal.map({ date.timeIntervalSince($0) >= 3 * 3600 }) ?? true {
            lastGrowthMeal = date
            experience += 1
            traits.social += 0.045 * (0.67 - traits.social)
        }
    }

    mutating func reward(_ trick: Trick) {
        guard canPractice(trick), !mastered(trick) else { return }
        practice[trick.rawValue] = progress(trick) + 1
        experience += 1
        traits.learn(trick)
    }

    mutating func remember(_ id: String, _ activity: Activity, receptive: Bool) {
        guard processed.insert(id).inserted else { return }
        experience += 1
        traits.meet(activity, receptive: receptive)
    }
}

struct Disk {
    let root: URL

    init() {
        if let override = ProcessInfo.processInfo.environment["VIRTUALPET_HOME"], !override.isEmpty {
            root = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("VirtualPet", isDirectory: true)
        }
    }

    func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let bytes = try? Data(contentsOf: root.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: bytes)
    }

    func save<T: Encodable>(_ value: T, _ name: String) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let place = root.appendingPathComponent(name)
        try writePrivateFile(JSONEncoder().encode(value), to: place)
    }
}
