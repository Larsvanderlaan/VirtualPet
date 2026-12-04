import Foundation

enum CompanionValue: Codable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([Self])
    case object([String: Self])

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() { self = .null }
        else if let boolean = try? value.decode(Bool.self) { self = .bool(boolean) }
        else if let number = try? value.decode(Double.self) { self = .number(number) }
        else if let string = try? value.decode(String.self) { self = .string(string) }
        else if let array = try? value.decode([Self].self) { self = .array(array) }
        else { self = .object(try value.decode([String: Self].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .null: try value.encodeNil()
        case let .bool(boolean): try value.encode(boolean)
        case let .number(number): try value.encode(number)
        case let .string(string): try value.encode(string)
        case let .array(array): try value.encode(array)
        case let .object(object): try value.encode(object)
        }
    }

    var items: [Self]? { if case let .array(array) = self { return array }; return nil }
    var text: String? { if case let .string(string) = self { return string }; return nil }
    var number: Double? { if case let .number(number) = self { return number }; return nil }
    var object: [String: Self]? { if case let .object(object) = self { return object }; return nil }

    static func from<T: Encodable>(_ value: T) throws -> Self {
        try JSONDecoder().decode(Self.self, from: JSONEncoder().encode(value))
    }

    func decoded<T: Decodable>(_ type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: JSONEncoder().encode(self))
    }
}

struct CompanionOperation: Codable {
    enum Kind: String, Codable { case create, change, delete, feed, profile }

    var id = UUID()
    let kind: Kind
    var dogID: UUID?
    var pet: [String: CompanionValue]?
    var set: [String: CompanionValue]?
    var inc: [String: Double]?
    var mapInc: [String: [String: Double]]?
    var union: [String: [CompanionValue]]?
    var at: Date?

    private static let accumulated = ["experience", "catExperience"]
    private static let accumulatedMaps = ["traits", "trustByKind", "practice", "habits"]
    private static let sets = ["processed", "collectedTricks"]

    static func changedDog(from old: CompanionDog, to new: CompanionDog) -> Self? {
        var values = differences(from: old.pet, to: new.pet, excluding: Set(sets))
        var increments: [String: Double] = [:]
        var mapIncrements: [String: [String: Double]] = [:]
        var additions: [String: [CompanionValue]] = [:]
        // Growth resets and undo are explicit edits. Normal growth adds to any progress from the phone.
        if old.pet["experienceBeforeReset"] == new.pet["experienceBeforeReset"] {
            for key in accumulated {
                guard let updated = values[key]?.number, updated > (old.pet[key]?.number ?? 0) else { continue }
                increments[key] = updated - (old.pet[key]?.number ?? 0)
                values.removeValue(forKey: key)
            }
        }
        for key in accumulatedMaps {
            guard let updated = values[key]?.object,
                  let changes = mapChanges(for: key, from: old.pet[key]?.object ?? [:], to: updated) else { continue }
            values.removeValue(forKey: key)
            if !changes.isEmpty { mapIncrements[key] = changes }
        }
        for key in sets {
            let previous = Set((old.pet[key]?.items ?? []).compactMap(\.text))
            let next = Set((new.pet[key]?.items ?? []).compactMap(\.text))
            let added = next.subtracting(previous)
            if !added.isEmpty { additions[key] = added.sorted().map(CompanionValue.string) }
        }
        guard !values.isEmpty || !increments.isEmpty || !mapIncrements.isEmpty || !additions.isEmpty else { return nil }
        return Self(kind: .change, dogID: new.id, set: values.isEmpty ? nil : values,
                    inc: increments.isEmpty ? nil : increments, mapInc: mapIncrements.isEmpty ? nil : mapIncrements,
                    union: additions.isEmpty ? nil : additions)
    }

    private static func mapChanges(for field: String, from old: [String: CompanionValue],
                                   to new: [String: CompanionValue]) -> [String: Double]? {
        guard old.keys.allSatisfy({ new[$0] != nil }) else { return nil }
        let members: Set<String>?
        switch field {
        case "traits": members = ["social", "curious", "playful"]
        case "trustByKind": members = ["dog", "cat"]
        default: members = nil
        }
        var changes: [String: Double] = [:]
        for (member, value) in new where old[member] != value {
            guard members?.contains(member) != false, let number = value.number else { return nil }
            let delta = number - (old[member]?.number ?? defaultMapValue(field, member))
            let limit = mapLimit(field)
            let lower = limit == 1 ? -1.0 : 0.0
            guard (lower...limit).contains(delta), limit == 1 || delta.rounded() == delta else { return nil }
            if delta != 0 { changes[member] = delta }
        }
        return changes
    }

    fileprivate static func defaultMapValue(_ field: String, _ member: String) -> Double {
        if field == "trustByKind" { return member == "cat" ? 0.18 : 0.42 }
        return 0
    }

    fileprivate static func mapLimit(_ field: String) -> Double {
        switch field {
        case "practice": return 3
        case "habits": return 12
        default: return 1
        }
    }

    static func changedProfile(from old: [String: CompanionValue], to new: [String: CompanionValue]) -> Self? {
        let values = differences(from: old, to: new, excluding: ["memories"])
        let previousIDs = Set((old["memories"]?.items ?? []).compactMap(memoryID))
        let additions = (new["memories"]?.items ?? []).filter {
            guard let id = memoryID($0) else { return false }
            return !previousIDs.contains(id)
        }
        guard !values.isEmpty || !additions.isEmpty else { return nil }
        return Self(kind: .profile, set: values.isEmpty ? nil : values,
                    union: additions.isEmpty ? nil : ["memories": additions])
    }

    private static func differences(from old: [String: CompanionValue], to new: [String: CompanionValue],
                                    excluding: Set<String>) -> [String: CompanionValue] {
        var values: [String: CompanionValue] = [:]
        for key in Set(old.keys).union(new.keys).subtracting(excluding) where old[key] != new[key] {
            values[key] = new[key] ?? .null
        }
        return values
    }

    static func memoryID(_ value: CompanionValue) -> String? { value.object?["id"]?.text?.lowercased() }
}

struct CompanionDog: Codable, Equatable {
    private static let deviceFields = ["perch", "display", "windowPerches", "hideBedtimePet", "barkSounds", "spontaneousCursorChase"]
    let id: UUID
    var pet: [String: CompanionValue]

    init(id: UUID, pet: [String: CompanionValue]) {
        self.id = id
        self.pet = pet
    }

    init(_ dog: SavedDog) throws {
        id = dog.id
        pet = try CompanionValue.from(dog.pet).object ?? [:]
        for field in Self.deviceFields { pet.removeValue(forKey: field) }
    }

    func hasSameSharedState(as other: Self) -> Bool {
        let sets = ["processed", "collectedTricks"]
        let shared = pet.filter { $0.value != .null && !Self.deviceFields.contains($0.key) && !sets.contains($0.key) }
        let otherShared = other.pet.filter { $0.value != .null && !Self.deviceFields.contains($0.key) && !sets.contains($0.key) }
        return shared == otherShared && sets.allSatisfy { field in
            Set((pet[field]?.items ?? []).compactMap(\.text)) == Set((other.pet[field]?.items ?? []).compactMap(\.text))
        }
    }

    func decoded(keeping localPet: Pet?) throws -> SavedDog {
        var fields = pet
        fields["perch"] = .number(localPet?.perch ?? 0.73)
        var dog = try CompanionValue.object(fields).decoded(Pet.self)
        dog.display = localPet?.display
        dog.windowPerches = localPet?.windowPerches
        dog.hideBedtimePet = localPet?.hideBedtimePet
        dog.barkSounds = localPet?.barkSounds
        dog.spontaneousCursorChase = localPet?.spontaneousCursorChase
        return SavedDog(id: id, pet: dog)
    }
}

struct CompanionSnapshot: Codable {
    var revision = 0
    var accountID: UUID?
    var dogs: [CompanionDog] = []
    var deletedDogIDs: [UUID]?
    var profile: [String: CompanionValue] = [:]

    init() {}

    init(pet: Pet, social: SocialSettings, roster: DogRoster) throws {
        let ownedDogs = [SavedDog(id: roster.activeID, pet: pet)] + roster.otherDogs
        dogs = try ownedDogs.filter { !$0.pet.canChooseStartingBreed }.map(CompanionDog.init)
        if let name = social.ownerName, !name.isEmpty { profile["ownerName"] = .string(name) }
        if let memories = roster.memories, !memories.isEmpty { profile["memories"] = try .from(memories) }
        if let friendships = roster.localFriendships, !friendships.isEmpty {
            profile["localFriendships"] = try .from(friendships)
        }
    }

    func linkConflicts(with cloud: Self, remembered journal: CompanionJournal?) -> [CompanionDog] {
        let online = Dictionary(cloud.dogs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let deleted = Set(cloud.deletedDogIDs ?? [])
        guard let journal, let accountID = cloud.accountID, journal.accountID == accountID else {
            return dogs.filter { dog in
                deleted.contains(dog.id) || online[dog.id].map { !$0.hasSameSharedState(as: dog) } == true
            }
        }
        let original = Dictionary(journal.view.dogs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let pendingDogs = Set(journal.pending.compactMap { $0.kind == .delete ? nil : $0.dogID })
        return dogs.filter { dog in
            deleted.contains(dog.id) && (original[dog.id]?.hasSameSharedState(as: dog) != true || pendingDogs.contains(dog.id))
        }
    }

    func changes(to next: Self) -> [CompanionOperation] {
        let previous = Dictionary(dogs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let remaining = Set(next.dogs.map(\.id))
        var changes = dogs.filter { !remaining.contains($0.id) }.map {
            CompanionOperation(kind: .delete, dogID: $0.id)
        }
        for dog in next.dogs {
            if let old = previous[dog.id] {
                if let change = CompanionOperation.changedDog(from: old, to: dog) { changes.append(change) }
            } else {
                changes.append(CompanionOperation(kind: .create, dogID: dog.id, pet: dog.pet))
            }
        }
        if let profileChange = CompanionOperation.changedProfile(from: profile, to: next.profile) {
            changes.append(profileChange)
        }
        return changes
    }

    mutating func apply(_ op: CompanionOperation) throws {
        if op.kind == .profile {
            for (key, value) in op.set ?? [:] { profile[key] = value }
            if let added = op.union?["memories"] {
                var ids: Set<String> = []
                let combined = (added + (profile["memories"]?.items ?? [])).filter { memory in
                    guard let id = CompanionOperation.memoryID(memory) else { return false }
                    return ids.insert(id).inserted
                }
                profile["memories"] = .array(Array(combined.prefix(100)))
            }
            return
        }
        guard let dogID = op.dogID else { return }
        let index = dogs.firstIndex { $0.id == dogID }
        switch op.kind {
        case .create:
            guard index == nil, let pet = op.pet else { return }
            dogs.append(CompanionDog(id: dogID, pet: pet))
        case .delete:
            dogs.removeAll { $0.id == dogID }
        case .feed:
            guard let index, let time = op.at else { return }
            var pet = try dogs[index].decoded(keeping: nil).pet
            let previousMeal = pet.lastMeal
            pet.feed(at: time)
            pet.lastMeal = max(previousMeal, pet.lastMeal)
            dogs[index] = try CompanionDog(SavedDog(id: dogID, pet: pet))
        case .change:
            guard let index else { return }
            var fields = dogs[index].pet
            for (key, value) in op.set ?? [:] {
                if ["lastMeal", "lastGrowthMeal"].contains(key), let old = fields[key]?.number {
                    fields[key] = value.number.map { .number(max(old, $0)) } ?? fields[key]
                } else {
                    fields[key] = value == .null ? nil : value
                }
            }
            for (key, increment) in op.inc ?? [:] { fields[key] = .number((fields[key]?.number ?? 0) + increment) }
            for (key, increments) in op.mapInc ?? [:] {
                var members = fields[key]?.object ?? [:]
                let limit = CompanionOperation.mapLimit(key)
                for (member, increment) in increments {
                    let old = members[member]?.number ?? CompanionOperation.defaultMapValue(key, member)
                    members[member] = .number(min(limit, max(0, old + increment)))
                }
                fields[key] = .object(members)
            }
            for (key, additions) in op.union ?? [:] {
                let members = Set(((fields[key]?.items ?? []) + additions).compactMap(\.text))
                fields[key] = .array(members.sorted().map(CompanionValue.string))
            }
            dogs[index].pet = fields
        case .profile:
            break
        }
    }

    func mergedSave(_ current: DogSave) throws -> DogSave {
        var roster = current.roster ?? DogRoster()
        var pet = current.pet
        let local = [SavedDog(id: roster.activeID, pet: pet)] + roster.otherDogs
        let localPets = Dictionary(local.map { ($0.id, $0.pet) }, uniquingKeysWith: { first, _ in first })
        let remoteDogs = try dogs.map { try $0.decoded(keeping: localPets[$0.id]) }
        let remoteByID = Dictionary(remoteDogs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for dog in local where remoteByID[dog.id] == nil && !dog.pet.canChooseStartingBreed {
            if let replacement = roster.removeDog(id: dog.id, activePet: pet) { pet = replacement }
        }
        if let active = remoteByID[roster.activeID] ?? remoteByID[current.roster?.activeID ?? roster.activeID] ?? remoteDogs.first {
            pet = active.pet
            roster.activeID = active.id
            let existing = roster.otherDogs.compactMap { remoteByID[$0.id] }.filter { $0.id != active.id }
            let included = Set(existing.map(\.id)).union([active.id])
            roster.otherDogs = existing + remoteDogs.filter { !included.contains($0.id) }
        }
        var social = current.social
        if let ownerName = profile["ownerName"] { social.ownerName = ownerName.text }
        if let memories = profile["memories"] {
            let decoded = try memories.decoded([LocalPlaydateMemory]?.self)
            roster.memories = decoded?.filter { remoteByID[$0.homeID] != nil && remoteByID[$0.guestID] != nil }
        }
        if let friendships = profile["localFriendships"] {
            let decoded = try friendships.decoded([String: LocalDogFriendship]?.self)
            roster.localFriendships = decoded?.filter { entry in
                entry.key.split(separator: "/").allSatisfy { entryID in
                    UUID(uuidString: String(entryID)).map { remoteByID[$0] != nil } ?? false
                }
            }
        }
        return DogSave(pet: pet, social: social, roster: roster)
    }
}

struct CompanionJournal: Codable {
    let sessionID: UUID
    var origin: URL?
    private(set) var serverRevision: Int?
    private(set) var accountID: UUID?
    private(set) var view = CompanionSnapshot()
    private(set) var pending: [CompanionOperation] = []

    init(sessionID: UUID, accountID: UUID? = nil) {
        self.sessionID = sessionID
        self.accountID = accountID
    }

    mutating func record(_ next: CompanionSnapshot, action: CompanionOperation? = nil,
                         includeProfile: Bool = true) throws {
        if let action, view.dogs.contains(where: { $0.id == action.dogID }) {
            try view.apply(action)
            pending.append(action)
        }
        for var change in view.changes(to: next) {
            if change.kind == .profile && !includeProfile {
                // Linking into an existing account adds local scrapbook entries without replacing its profile.
                guard change.union?.isEmpty == false else { continue }
                change.set = nil
            }
            pending.append(change)
        }
        view = next
    }

    mutating func acknowledge(_ sent: [CompanionOperation], latest: CompanionSnapshot) throws -> CompanionSnapshot {
        if let accountID, latest.accountID != accountID {
            throw CompanionAPI.Failure(status: 409, message: "This device is linked to a different Pawalong account.")
        }
        accountID = latest.accountID
        let sentIDs = Set(sent.map(\.id))
        pending.removeAll { sentIDs.contains($0.id) }
        serverRevision = latest.revision
        var snapshot = latest
        for change in pending { try snapshot.apply(change) }
        return snapshot
    }

    mutating func setBaseline(_ snapshot: CompanionSnapshot) { view = snapshot }
}

struct CompanionCredentials: Codable, Equatable {
    static let fileName = "iphone-sync-session.json"
    var id = UUID()
    let origin: URL
    let token: String
    let recoveryCode: String?
    let ownsInitialUpload: Bool
    var accountID: UUID? = nil
}

struct CompanionAPI {
    struct Account: Decodable { let token: String; let recoveryCode: String?; let accountID: UUID? }
    struct Link: Decodable { let code: String }
    struct Failure: LocalizedError {
        var status: Int? = nil
        let message: String
        var errorDescription: String? { message }
    }

    private struct SyncRequest: Encodable { let ops: [CompanionOperation]; let accountID: UUID? }
    private struct AccountRequest: Encodable { var accountID: UUID?; var code: String?; var recoveryCode: String? }
    private struct ErrorBody: Decodable { let error: String }
    private struct Acknowledgement: Decodable {}
    private final class NoRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }()

    let origin: URL
    var token: String? = nil
    var transport: ((URLRequest) async throws -> (Data, URLResponse))? = nil

    static func address(_ candidate: String, allowLoopbackHTTP: Bool = false) throws -> URL {
        let cleaned = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: cleaned), let host = components.host, !host.isEmpty,
              components.scheme == "https" || (allowLoopbackHTTP && components.scheme == "http"
                    && ["localhost", "127.0.0.1", "[::1]"].contains(host)),
              components.user == nil, components.password == nil, components.query == nil,
              components.fragment == nil, ["", "/"].contains(components.percentEncodedPath) else {
            throw Failure(message: "Enter the HTTPS address of your Pawalong sync service.")
        }
        components.path = ""
        guard let origin = components.url else { throw Failure(message: "Enter a valid sync service address.") }
        return origin
    }

    func createAccount() async throws -> Account { try await post("account", [String: String]()) }
    func recover(_ code: String, accountID: UUID? = nil) async throws -> Account {
        try await post("recover", AccountRequest(accountID: accountID, recoveryCode: code))
    }
    func redeem(_ code: String, accountID: UUID? = nil) async throws -> Account {
        try await post("link/redeem", AccountRequest(accountID: accountID, code: code))
    }
    func createLink(accountID: UUID? = nil) async throws -> Link {
        try await post("link", AccountRequest(accountID: accountID))
    }
    func revoke(accountID: UUID? = nil) async throws {
        let _: Acknowledgement = try await post("session/revoke", AccountRequest(accountID: accountID))
    }
    func sync(_ operations: [CompanionOperation], accountID: UUID? = nil) async throws -> CompanionSnapshot {
        try await post("sync", SyncRequest(ops: operations, accountID: accountID))
    }

    private func post<Body: Encodable, Response: Decodable>(_ path: String, _ body: Body) async throws -> Response {
        let url = origin.appendingPathComponent("api").appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response): (Data, URLResponse)
        if let transport { (data, response) = try await transport(request) }
        else { (data, response) = try await Self.session.data(for: request) }
        guard let http = response as? HTTPURLResponse else { throw Failure(message: "Sync service unavailable.") }
        guard (200..<300).contains(http.statusCode) else {
            let details = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error
            throw Failure(status: http.statusCode, message: details ?? "Sync service returned HTTP \(http.statusCode).")
        }
        return try JSONDecoder().decode(Response.self, from: data.isEmpty ? Data("{}".utf8) : data)
    }
}
