import Foundation

struct Friend: Codable, Identifiable {
    let id: String
    let name: String
    let bond: Int
    let memory: FriendshipMemory?
    let details: DogDetails?
    var ownerName: String? = nil
    var nickname: String {
        switch bond {
        case 0: return "Just met"
        case 1...3: return "Getting to know each other"
        case 4...7: return "Playmates"
        default: return "Best buds"
        }
    }
}

struct FriendConnection: Decodable, Identifiable {
    let id: String
    let name: String
}

struct FriendRequest: Decodable, Identifiable {
    let id: String
    let name: String
    let incoming: Bool
}

enum FriendRequestAction: String {
    case send, accept, decline, cancel
}

struct DogDetails: Codable, Equatable {
    let breed: String
    let stage: Int
    let temperament: [String]
    let tricks: [String]
    var gender: DogGender? = nil

    init(pet: Pet, supportsCats: Bool = true, supportsExpandedBreeds: Bool = true,
         supportsBoxer: Bool = true, supportsDachshund: Bool = true, supportsLargeDogs: Bool = true,
         supportsBlueHeelerMix: Bool = true, supportsBorzoi: Bool = true,
         supportsBorderCollie: Bool = true) {
        let appearance = pet.kind == .cat && !supportsCats ? pet.breed : pet.appearance
        let supported = (!appearance.requiresExpandedRelay || supportsExpandedBreeds)
            && (appearance != .boxer || supportsBoxer)
            && (appearance != .dachshund || supportsDachshund)
            && (![Breed.mastiff, .greatDane].contains(appearance) || supportsLargeDogs)
            && (appearance != .blueHeelerMix || supportsBlueHeelerMix)
            && (appearance != .borzoi || supportsBorzoi)
            && (appearance != .borderCollie || supportsBorderCollie)
        breed = (supported ? appearance : .mixed).rawValue
        stage = pet.stage
        temperament = pet.temperament.labels
        // Existing relays accept only these shared tricks; keep newer local cues out of the profile.
        let sharedTricks: [Trick] = [.come, .spin, .bow, .highFive, .rollOver]
        tricks = pet.masteredTricks.filter { sharedTricks.contains($0) }.map(\.rawValue)
        gender = pet.kind == .dog ? pet.dogGender : nil
    }

    var breedName: String { (Breed(rawValue: breed) ?? .mixed).name }
    var age: String { Pet.ageLabel(stage, kind: breed == Breed.cat.rawValue ? .cat : .dog) }
    var mastered: [Trick] { tricks.compactMap(Trick.init(rawValue:)) }
    var values: [String: Any] {
        var values: [String: Any] = ["breed": breed, "stage": stage, "temperament": temperament, "tricks": tricks]
        values["gender"] = gender?.rawValue
        return values
    }
}

struct FriendshipMemory: Codable {
    let visits: Int
    let favorite: Activity?

    var detail: String {
        guard let favorite else { return visits == 1 ? "1 visit together" : "\(visits) visits together" }
        switch favorite {
        case .space: return "They like quiet time together"
        case .sniff: return "They like sniffing together"
        case .play: return "They like to romp"
        case .fetch: return "They like to play fetch"
        }
    }
}

struct Visit: Codable, Identifiable {
    let id: String
    let senderID: String
    let recipientID: String
    let senderName: String
    let recipientName: String
    let social: Double
    let playful: Double
    let coat: Int
    let stage: Int
    let trick: Trick?
    let status: String
    let activity: Activity?
    let sticker: Sticker?
    let receptive: Bool?
    let hasRoom: Bool?
    let playedFetch: Bool?
    let breed: String?
    let collectibleTrick: String?
    var hostBreed: String? = nil
    var dogLook: DogLook? = nil
    var senderDogID: UUID? = nil
    var recipientDogID: UUID? = nil
    var createdAt: TimeInterval? = nil
    var updatedAt: TimeInterval? = nil
    var scene: VisitActivity? = nil
    var date: Date? { (updatedAt ?? createdAt).map(Date.init(timeIntervalSince1970:)) }
    var showcase: Trick? { collectibleTrick.flatMap(Trick.init(rawValue:)) ?? trick }
    var isLegacyCatVisit: Bool { breed == Breed.cat.rawValue || hostBreed == Breed.cat.rawValue }
}

struct Playmate: Codable {
    let name: String
    let social: Double
    let playful: Double
    let coat: Int
    let stage: Int
    let breed: String?
    let dogLook: DogLook?
    var dogID: UUID? = nil

    init(visit: Visit) {
        name = visit.senderName
        social = visit.social
        playful = visit.playful
        coat = visit.coat
        stage = visit.stage
        breed = visit.breed
        dogLook = visit.dogLook
        dogID = visit.senderDogID
    }

    init(pet: Pet) {
        name = pet.name
        social = pet.temperament.social
        playful = pet.temperament.playful
        coat = pet.coat
        stage = pet.stage
        breed = pet.appearance.rawValue
        dogLook = pet.dogLook
    }
}

struct DogDelivery: Decodable, Identifiable {
    let id: String
    let note: String?
    let opened: Bool
    let canArrive: Bool
    let dog: Playmate
    var recipientDogID: UUID? = nil
    var recipientName: String? = nil
    var createdAt: TimeInterval? = nil
    var arrivedAt: TimeInterval? = nil

    static let noteLimit = 240
    static func newID() -> String { UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "") }

    static func cleaned(_ input: String) -> String {
        input.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func valid(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.count <= noteLimit
            && text.split(separator: "\n", omittingEmptySubsequences: false).count <= 10
            && text.unicodeScalars.allSatisfy { scalar in
                scalar == "\n" || (scalar.properties.generalCategory != .control
                    && scalar != "\u{2028}" && scalar != "\u{2029}")
            }
    }
}

enum DogDeliveryStatus: String, Decodable {
    case queued, arrived, expired
}

struct SentDogDelivery: Decodable, Identifiable {
    let id: String
    let recipientID: String
    let senderName: String
    let recipientName: String
    let isNote: Bool
    let status: DogDeliveryStatus
    let createdAt: TimeInterval
    let arrivedAt: TimeInterval?
    let expiresAt: TimeInterval?
    let senderDogID: UUID?
    let recipientDogID: UUID?
}

struct DeliveryClaim: Decodable {
    let claimed: Bool
    var claimToken: String? = nil
}

struct Toss: Decodable {
    let sequence: Int
    let who: String
}

struct Playdate: Decodable {
    let status: String
    let turnID: String
    let otherOnline: Bool
    let sequence: Int
    let events: [Toss]
    let partner: Playmate
}

struct Account: Codable {
    let id: String
    let token: String
    let code: String
}

struct SocialSettings: Codable {
    var selected: String?
    var accounts: [String: Account] = [:]
    var ownerName: String?
    var visitRoutines: [String: VisitRoutine]?
    var relayBackups: [String: RelayBackupPreference]?

    func routine(with friendID: String) -> VisitActivity? {
        guard let key = routineKey(for: friendID) else { return nil }
        return visitRoutines?[key]?.favorite
    }

    mutating func remember(_ activity: VisitActivity, with friendID: String) {
        guard let key = routineKey(for: friendID) else { return }
        var routines = visitRoutines ?? [:]
        routines[key, default: VisitRoutine()].record(activity)
        visitRoutines = routines
    }

    private func routineKey(for friendID: String) -> String? {
        guard let selected, let account = accounts[selected] else { return nil }
        return account.id + ":" + friendID
    }

    mutating func normalizeRelayAddresses() {
        if let selected, let canonical = Relay.canonical(selected), canonical != selected {
            // Keep the account the user was using. An older build could have
            // registered distinct accounts for both spellings.
            if let current = accounts[selected] {
                let other = accounts.updateValue(current, forKey: canonical)
                accounts[selected] = other?.id == current.id ? nil : other
            }
            self.selected = canonical
        }
        for address in accounts.keys.sorted() {
            guard let canonical = Relay.canonical(address), canonical != address,
                  let account = accounts[address] else { continue }
            if accounts[canonical] == nil { accounts[canonical] = account }
            if accounts[canonical]?.id == account.id { accounts.removeValue(forKey: address) }
        }
    }
}

struct Inbox: Decodable {
    let friends: [Friend]
    let visits: [Visit]
    let liveSupported: Bool?
    let addedFriend: String?
    let collectibleTricks: Bool?
    let catsSupported: Bool?
    var visitCancellation: Bool? = nil
    var expandedBreedsSupported: Bool? = nil
    var boxerSupported: Bool? = nil
    var dachshundSupported: Bool? = nil
    var largeDogsSupported: Bool? = nil
    var blueHeelerMixSupported: Bool? = nil
    var borzoiSupported: Bool? = nil
    var borderCollieSupported: Bool? = nil
    var friendRequestsSupported: Bool? = nil
    var friendRequests: [FriendRequest]? = nil
    var backupsSupported: Bool? = nil
    var deliveriesSupported: Bool? = nil
    var deliveries: [DogDelivery]? = nil
    var socialHistorySupported: Bool? = nil
    var deliveryOutbox: [SentDogDelivery]? = nil
    static let empty = Inbox(friends: [], visits: [], liveSupported: nil, addedFriend: nil,
                             collectibleTricks: nil, catsSupported: nil)
}

struct Invite {
    let server: String
    let code: String

    var link: String {
        var url = URLComponents()
        url.scheme = "virtualpet"
        url.host = "add"
        url.queryItems = [.init(name: "relay", value: server), .init(name: "code", value: code)]
        return url.string ?? ""
    }

    var webLink: String {
        server + "/invite/" + code
    }

    init(server: String, code: String) { self.server = server; self.code = code }

    init?(_ link: String) {
        guard var url = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.user == nil, url.password == nil else { return nil }
        let path = url.path.split(separator: "/")
        if ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
           path.count == 2, path[0] == "invite", Self.valid(String(path[1])),
           url.query == nil, url.fragment == nil {
            url.path = ""
            guard let address = url.string, let server = Relay.canonical(address) else { return nil }
            self.init(server: server, code: String(path[1]))
            return
        }
        guard url.scheme?.lowercased() == "virtualpet", url.host == "add",
              let address = url.queryItems?.first(where: { $0.name == "relay" })?.value,
              let server = Relay.canonical(address),
              let code = url.queryItems?.first(where: { $0.name == "code" })?.value,
              Self.valid(code) else { return nil }
        self.init(server: server, code: code)
    }

    private static func valid(_ code: String) -> Bool {
        code.range(of: "^[a-f0-9]{32}$", options: .regularExpression) != nil
    }
}

struct RelayFailure: LocalizedError, Decodable {
    let error: String
    let status: Int?
    let rejectedRelay: String?
    var errorDescription: String? { error }

    init(error: String, status: Int? = nil, rejectedRelay: String? = nil) {
        self.error = error
        self.status = status
        self.rejectedRelay = rejectedRelay
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct Relay {
    let server: String
    let account: Account?
    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)

    static func canonical(_ input: String) -> String? {
        guard var value = URLComponents(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = value.host?.lowercased(), !host.isEmpty, let scheme = value.scheme?.lowercased(),
              value.user == nil, value.password == nil, value.query == nil, value.fragment == nil,
              ["", "/"].contains(value.path),
              scheme == "https" || (scheme == "http" && ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host))
        else { return nil }
        value.host = host
        value.scheme = scheme
        if (scheme == "https" && value.port == 443) || (scheme == "http" && value.port == 80) {
            value.port = nil
        }
        value.path = ""
        return value.string
    }

    func request<T: Decodable>(_ path: String, _ values: [String: Any]? = nil) async throws -> T {
        guard let base = URL(string: server) else { throw RelayFailure(error: "Enter a relay address.") }
        let url = path.split(separator: "/").reduce(base.appendingPathComponent("v1")) {
            $0.appendingPathComponent(String($1))
        }
        var request = URLRequest(url: url, timeoutInterval: 9)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let account { request.setValue("Bearer \(account.token)", forHTTPHeaderField: "Authorization") }
        if let values {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: values)
        }
        let (bytes, response) = try await Self.session.data(for: request)
        let decoder = JSONDecoder()
        guard let response = response as? HTTPURLResponse else { throw RelayFailure(error: "No relay response.") }
        guard (200..<300).contains(response.statusCode) else {
            let message = (try? decoder.decode(RelayFailure.self, from: bytes))?.error
                ?? "Relay unavailable (HTTP \(response.statusCode))."
            throw RelayFailure(error: message, status: response.statusCode,
                               rejectedRelay: response.statusCode == 401 && account != nil ? server : nil)
        }
        return try decoder.decode(T.self, from: bytes)
    }
}
