import Foundation

enum PetKind: String, CaseIterable, Codable, Identifiable {
    case dog, cat
    var id: String { rawValue }
    var name: String { self == .cat ? "Cat" : "Dog" }
}

// Paw motion uses sprite pixels. A stride is measured on the desktop before applying the breed’s size.
struct DogGait {
    let size: CGFloat
    let reach: Double
    let lift: Double
    let legDepth: Int
    let stride: CGFloat

    init(_ size: CGFloat, _ reach: Double, _ lift: Double, _ legDepth: Int, _ stride: CGFloat) {
        self.size = size
        self.reach = reach
        self.lift = lift
        self.legDepth = legDepth
        self.stride = stride
    }
}

enum Breed: String, CaseIterable, Codable, Identifiable {
    case mixed
    case yorkie
    case goldenRetriever = "golden-retriever"
    case italianGreyhound = "italian-greyhound"
    case borzoi
    case lab
    case australianShepherd = "australian-shepherd"
    case borderCollie = "border-collie"
    case blueHeelerMix = "blue-heeler-mix"
    case sheepdog
    case corgi
    case pug
    case boxer
    case dachshund
    case mastiff
    case greatDane = "great-dane"
    case cat

    var id: String { rawValue }
    var requiresExpandedRelay: Bool { self == .corgi || self == .pug }

    var gait: DogGait {
        switch self {
        case .yorkie: return DogGait(0.87, 8, 5, 24, 22)
        case .corgi: return DogGait(0.91, 9, 4, 22, 23)
        case .pug: return DogGait(0.88, 9, 5, 24, 25)
        case .mixed: return DogGait(0.97, 11, 6, 30, 30)
        case .australianShepherd: return DogGait(1.00, 13, 7, 37, 34)
        case .borderCollie: return DogGait(1.01, 16, 8, 44, 29)
        case .blueHeelerMix: return DogGait(1.00, 15, 7.5, 40, 23)
        case .goldenRetriever: return DogGait(1.04, 14, 7, 39, 37)
        case .lab: return DogGait(1.03, 13, 7, 37, 35)
        case .sheepdog: return DogGait(1.04, 12, 6, 32, 33)
        case .italianGreyhound: return DogGait(1.01, 19, 9, 49, 44)
        case .borzoi: return DogGait(1.10, 20, 9, 55, 29)
        case .boxer: return DogGait(1, 16, 8, 54, 24.2)
        case .dachshund: return DogGait(0.96, 13, 6, 23, 20)
        case .mastiff: return DogGait(1.16, 14, 6, 54, 21.5)
        case .greatDane: return DogGait(1.09, 19, 9, 68, 29)
        case .cat: return DogGait(1, 9, 4, 26, 24)
        }
    }

    func walkStride(stage: Int) -> CGFloat {
        guard stage <= 0 else { return gait.stride }
        if let largeDogGait { return largeDogGait.puppyStride }
        switch self {
        case .boxer: return 16.7
        case .yorkie, .dachshund, .cat: return gait.stride
        default: return gait.stride * 0.8
        }
    }

    // Strides in desktop points, matching the half-size rendering of each frame.
    struct LargeDogGait {
        let puppyStride: CGFloat
        let tugStride: CGFloat
        let walkPace: CGFloat
    }

    var largeDogGait: LargeDogGait? {
        switch self {
        case .mastiff: return LargeDogGait(puppyStride: 18, tugStride: 9.5, walkPace: 41)
        case .greatDane: return LargeDogGait(puppyStride: 23, tugStride: 11, walkPace: 62)
        case .borzoi: return LargeDogGait(puppyStride: 20, tugStride: 11, walkPace: 68)
        default: return nil
        }
    }

    var name: String {
        switch self {
        case .mixed: return "Mixed breed"
        case .yorkie: return "Yorkie"
        case .goldenRetriever: return "Golden Retriever"
        case .italianGreyhound: return "Italian Greyhound"
        case .borzoi: return "Borzoi"
        case .lab: return "Labrador Retriever"
        case .australianShepherd: return "Australian Shepherd"
        case .borderCollie: return "Border Collie"
        case .blueHeelerMix: return "Blue Heeler Mix"
        case .sheepdog: return "Old English Sheepdog"
        case .corgi: return "Pembroke Welsh Corgi"
        case .pug: return "Pug"
        case .boxer: return "Boxer"
        case .dachshund: return "Miniature Dachshund"
        case .mastiff: return "English Mastiff"
        case .greatDane: return "Great Dane"
        case .cat: return "Cat"
        }
    }
}

enum DogGender: String, Codable, CaseIterable {
    case boy, girl

    var label: String { rawValue.capitalized }
    var suggestedLook: DogLook { self == .boy ? .boy : .girl }
    var subject: String { self == .boy ? "he" : "she" }
    var object: String { self == .boy ? "him" : "her" }
    var possessive: String { self == .boy ? "his" : "her" }
}

enum DogLook: String, Codable, CaseIterable {
    case classic, boy, girl

    var label: String { rawValue.capitalized }
}

enum Trick: String, CaseIterable, Codable, Identifiable {
    case sit, come, spin
    case tailChase = "tail-chase"
    case bow
    case highFive = "high-five"
    case rollOver = "roll-over"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .sit: return "Sit"
        case .come: return "Come here"
        case .spin: return "Spin"
        case .tailChase: return "Tail chase"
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

    func name(for kind: PetKind) -> String {
        guard kind == .cat else { return name }
        switch self {
        case .ball: return "Bats at a toy"
        case .stretch: return "Settles into a loaf"
        case .checkIn: return "Comes for attention"
        }
    }

    func cue(for kind: PetKind) -> String {
        guard kind == .cat else { return cue }
        switch self {
        case .ball: return "Pounce!"
        case .stretch: return "Loaf time"
        case .checkIn: return "Mrrp"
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
        if trick == .spin || trick == .tailChase { playful += 0.10 * (1 - playful) }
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
    var adoptedAt: Date?
    var lastMeal = Date().addingTimeInterval(-3 * 3600)
    var lastGrowthMeal: Date?
    var traits = Temperament()
    var startingTraits: Temperament?
    var coat = Int.random(in: 0..<4)
    var experience = 0
    var experienceBeforeReset: Int?
    var practice: [String: Int] = [:]
    var processed: Set<String> = []
    var quiet = false
    var perch = 0.73
    var display: UInt32?
    var habits: [String: Int]?
    var windowPerches: Bool?
    var chosenBreed: String? = Breed.yorkie.rawValue
    var needsBreedChoice: Bool?
    var dogGender: DogGender?
    var chosenDogLook: DogLook?
    var hideBedtimePet: Bool?
    var specialtyTrick: String?
    var collectedTricks: Set<String>?
    var selectedKind: PetKind?
    var catExperience: Int?
    var catLastMeal: Date?
    var catLastGrowthMeal: Date?
    var trustByKind: [String: Double]?
    var allowCatOutings: Bool?
    var chosenBed: String?
    var chosenBedColor: String?
    var wearsSweater: Bool?
    var wearsHat: Bool?
    var chosenOutfitColor: String?
    var barkSounds: Bool?
    var spontaneousCursorChase: Bool?

    static let catsEnabled = false
    static let adultExperience = 12
    var kind: PetKind { Self.catsEnabled ? selectedKind ?? .dog : .dog }
    var canChooseStartingBreed: Bool { needsBreedChoice == true }
    var stage: Int {
        let progress = kind == .cat ? catExperience ?? 0 : experience
        return progress >= Self.adultExperience ? 2 : progress >= 5 ? 1 : 0
    }
    var age: String { Self.ageLabel(stage, kind: kind) }
    static func ageLabel(_ stage: Int, kind: PetKind = .dog) -> String {
        let labels = kind == .cat ? ["Kitten", "Young cat", "Adult cat"] : ["Puppy", "Young dog", "Adult dog"]
        return labels[min(2, max(0, stage))]
    }

    func adoptionLabel(at date: Date, calendar: Calendar = .current) -> String? {
        guard let adoptedAt else { return nil }
        let adoptionDay = calendar.startOfDay(for: adoptedAt)
        let today = calendar.startOfDay(for: date)
        guard adoptionDay < today else { return "Adopted today" }

        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.allowedUnits = [.year, .month, .day]
        formatter.unitsStyle = .full
        formatter.zeroFormattingBehavior = .dropAll
        let elapsed = calendar.dateComponents([.year, .month, .day], from: adoptionDay, to: today)
        return formatter.string(from: elapsed).map { "Adopted \($0) ago" }
    }

    mutating func restartGrowth() {
        experienceBeforeReset = max(experienceBeforeReset ?? 0, experience)
        experience = 0
    }

    mutating func undoGrowthReset() {
        guard let previous = experienceBeforeReset else { return }
        experience = max(experience, previous)
        experienceBeforeReset = nil
    }
    var breed: Breed {
        let choice = chosenBreed.flatMap(Breed.init(rawValue:)) ?? .mixed
        return choice == .cat ? .mixed : choice
    }
    var appearance: Breed { kind == .cat ? .cat : breed }
    var temperament: Temperament {
        guard kind == .dog else { return traits }
        let starting = startingTraits ?? traits
        // Experience can change behavior while the dog's original temperament still shows through.
        let individual = Temperament(social: 0.6 * starting.social + 0.4 * traits.social,
                                     curious: 0.6 * starting.curious + 0.4 * traits.curious,
                                     playful: 0.6 * starting.playful + 0.4 * traits.playful)
        return breed.temperament.applying(to: individual)
    }

    var ambientActivity: Double {
        let individual = temperament
        return appearance.temperament.activity * (0.85 + 0.30 * individual.playful)
    }
    var dogLook: DogLook { chosenDogLook ?? dogGender?.suggestedLook ?? .classic }
    var subjectPronoun: String { dogGender?.subject ?? "they" }
    var objectPronoun: String { dogGender?.object ?? "them" }
    var possessivePronoun: String { dogGender?.possessive ?? "their" }
    var ownerBond: Double { trustByKind?[kind.rawValue] ?? (kind == .cat ? 0.18 : 0.42) }
    var canWander: Bool { kind == .cat && allowCatOutings == true }
    var chasesCursorAutomatically: Bool { spontaneousCursorChase != false }
    var bedroom: BedDecoration {
        BedDecoration(style: chosenBed.flatMap(BedStyle.init(rawValue:)) ?? .classic,
                      color: chosenBedColor.flatMap(DecorColor.init(rawValue:)) ?? .sage)
    }
    var wardrobe: DogWardrobe {
        guard kind == .dog else { return DogWardrobe() }
        return DogWardrobe(sweater: wearsSweater ?? false, hat: wearsHat ?? false,
                           color: chosenOutfitColor.flatMap(DecorColor.init(rawValue:)) ?? .rose)
    }

    mutating func chooseKind(_ kind: PetKind, at date: Date = Date()) {
        guard kind == .dog || Self.catsEnabled else { return }
        selectedKind = kind
        if kind == .cat, catLastMeal == nil { catLastMeal = date.addingTimeInterval(-3 * 3600) }
    }

    var showsBedtimePet: Bool { !(hideBedtimePet ?? false) }
    func hunger(at date: Date = Date()) -> Double {
        let meal = kind == .cat ? catLastMeal ?? lastMeal : lastMeal
        return min(1, max(0, date.timeIntervalSince(meal) / (8 * 3600)))
    }
    func progress(_ trick: Trick) -> Int { practice[trick.rawValue, default: 0] }
    func mastered(_ trick: Trick) -> Bool { progress(trick) >= 3 }
    var availableTricks: [Trick] { Trick.allCases.filter(canPractice) }
    var masteredTricks: [Trick] { availableTricks.filter(mastered) }
    func canPractice(_ trick: Trick) -> Bool {
        if trick == .sit || trick == .tailChase { return kind == .dog }
        return !trick.isCollectible || trick.rawValue == specialtyTrick || collectedTricks?.contains(trick.rawValue) == true
    }

    mutating func assignSpecialtyIfNeeded() {
        if specialtyTrick == nil { specialtyTrick = Trick.collectible.randomElement()?.rawValue }
    }

    @discardableResult
    mutating func collect(_ trick: Trick) -> Bool {
        guard trick.isCollectible, !canPractice(trick) else { return false }
        var collection = collectedTricks ?? []
        collection.insert(trick.rawValue)
        collectedTricks = collection
        return true
    }
    var exploresWindows: Bool { kind == .cat && (windowPerches ?? true) }
    func habitRewards(_ habit: Habit) -> Int { habits?[habit.rawValue] ?? 0 }

    mutating func reward(_ habit: Habit) {
        guard habitRewards(habit) < 12 else { return }
        var previous = habits ?? [:]
        previous[habit.rawValue] = habitRewards(habit) + 1
        habits = previous
        buildTrust(0.045)
    }

    func spontaneousHabit(unit: Double = .random(in: 0..<1)) -> Habit {
        let individual = temperament
        let profile = appearance.temperament
        let weights = Habit.allCases.map { habit in
            let base: Double
            switch habit {
            case .ball:
                base = kind == .cat ? 0.65 + individual.playful
                    : (0.25 + 1.4 * individual.playful) * profile.retrieving
            case .stretch:
                base = kind == .cat ? 1.15 : 0.8 / profile.activity
            case .checkIn:
                base = kind == .cat ? 0.18 + ownerBond * 0.85
                    : 0.18 + individual.social + 0.50 * ownerBond
            }
            return base + 0.35 * Double(habitRewards(habit))
        }
        var threshold = min(0.999_999, max(0, unit)) * weights.reduce(0, +)
        for (index, weight) in weights.enumerated() {
            if threshold < weight { return Habit.allCases[index] }
            threshold -= weight
        }
        return .checkIn
    }

    mutating func feed(at date: Date = Date()) {
        let previousGrowthMeal = kind == .cat ? catLastGrowthMeal : lastGrowthMeal
        if kind == .cat { catLastMeal = date } else { lastMeal = date }
        if previousGrowthMeal.map({ date.timeIntervalSince($0) >= 3 * 3600 }) ?? true {
            if kind == .cat { catLastGrowthMeal = date } else { lastGrowthMeal = date }
            grow()
            buildTrust(0.08)
            traits.social += 0.045 * (0.67 - traits.social)
        }
    }

    mutating func reward(_ trick: Trick) {
        guard canPractice(trick), !mastered(trick) else { return }
        practice[trick.rawValue] = progress(trick) + 1
        grow()
        buildTrust(0.06)
        traits.learn(trick)
    }

    mutating func remember(_ id: String, _ activity: Activity, receptive: Bool, as species: PetKind) {
        guard processed.insert(id).inserted else { return }
        grow(species)
        traits.meet(activity, receptive: receptive)
    }

    private mutating func grow(_ species: PetKind? = nil) {
        if (species ?? kind) == .cat { catExperience = (catExperience ?? 0) + 1 } else { experience += 1 }
    }

    private mutating func buildTrust(_ amount: Double) {
        let rate = kind == .cat ? 0.55 : 1
        var previous = trustByKind ?? [:]
        previous[kind.rawValue] = min(1, ownerBond + amount * rate)
        trustByKind = previous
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

    func read<T: Decodable>(_ type: T.Type, _ name: String) throws -> T? {
        let bytes: Data
        do {
            bytes = try Data(contentsOf: root.appendingPathComponent(name))
        } catch let error as CocoaError where [.fileNoSuchFile, .fileReadNoSuchFile].contains(error.code) {
            return nil
        }
        return try JSONDecoder().decode(type, from: bytes)
    }

    func save<T: Encodable>(_ value: T, _ name: String, preservingPreviousSave: Bool = true) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        if name == DogSave.fileName && preservingPreviousSave { try preserveDogSaveIfNeeded() }
        let place = root.appendingPathComponent(name)
        try writePrivateFile(JSONEncoder().encode(value), to: place)
    }
}
