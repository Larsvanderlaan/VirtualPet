import Foundation

@main
struct CompanionRoundTrip {
    static let dogID = UUID(uuidString: "5899c710-bc9a-4285-9e3a-e5d6f4b09f04")!
    static let guestID = UUID(uuidString: "14204e93-fe26-4997-aebe-772497a09151")!

    struct HarnessInput: Decodable {
        let command: String
        var token: String?
    }

    struct WireRequest: Encodable {
        let path: String
        let token: String?
        let body: CompanionValue
    }

    struct WireResponse: Decodable {
        let status: Int
        let body: CompanionValue
    }

    struct Result: Encodable {
        let token: String?
        let code: String?
    }

    enum Check: Error { case missingInput, invalidSnapshot, missingAccount }

    static func main() async throws {
        if CommandLine.arguments.dropFirst().first == "--unit" {
            try CompanionSyncTests.run()
            return
        }
        guard let line = readLine() else { throw Check.missingInput }
        let input = try JSONDecoder().decode(HarnessInput.self, from: Data(line.utf8))
        let origin = try CompanionAPI.address("https://virtualpet.example")
        var api = CompanionAPI(origin: origin, token: input.token, transport: sendRequest)
        var roster = DogRoster()
        roster.activeID = dogID
        var dog = Pet(name: "Juniper", adoptedAt: Date(timeIntervalSinceReferenceDate: 600_000_000))
        dog.chosenBreed = Breed.borderCollie.rawValue
        dog.lastMeal = Date().addingTimeInterval(-24 * 3600)
        dog.lastGrowthMeal = dog.lastMeal
        dog.experience = 7
        dog.processed = ["previous-visit"]
        dog.perch = 0.2
        var guest = Pet(name: "Sable", adoptedAt: dog.adoptedAt)
        guest.chosenBreed = Breed.borzoi.rawValue
        roster.otherDogs = [SavedDog(id: guestID, pet: guest)]
        _ = roster.recordPlaydate(id: UUID(), guestID: guestID, activity: .fetch, receptive: true, host: &dog)
        dog.experience = 7
        dog.traits = Temperament(social: 0.55, curious: 0.43, playful: 0.5)
        dog.trustByKind = ["dog": 0.42]
        var social = SocialSettings()
        social.ownerName = "Human"
        let legacy = DogSave(pet: dog, social: social, roster: roster)

        switch input.command {
        case "seed":
            let account = try await api.createAccount()
            api.token = account.token
            var journal = CompanionJournal(sessionID: UUID())
            try journal.record(CompanionSnapshot(pet: dog, social: social, roster: roster))
            let sent = journal.pending
            let snapshot = try await api.sync(sent)
            let merged = try journal.acknowledge(sent, latest: snapshot).mergedSave(legacy)
            guard journal.pending.isEmpty, merged.pet.experience == 7, merged.pet.perch == 0.2 else {
                throw Check.invalidSnapshot
            }
            let link = try await api.createLink()
            try write(result: Result(token: account.token, code: link.code))
        case "train":
            guard api.token != nil else { throw Check.missingAccount }
            var journal = CompanionJournal(sessionID: UUID())
            journal.setBaseline(try CompanionSnapshot(pet: dog, social: social, roster: roster))
            dog.reward(.come)
            dog.wearsSweater = true
            try journal.record(CompanionSnapshot(pet: dog, social: social, roster: roster))
            let snapshot = try await api.sync(journal.pending)
            guard let trained = snapshot.dogs.first(where: { $0.id == dogID }),
                  try trained.decoded(keeping: nil).pet.progress(.come) == 1 else { throw Check.invalidSnapshot }
            try write(result: Result(token: nil, code: nil))
        case "verify":
            guard api.token != nil else { throw Check.missingAccount }
            let snapshot = try await api.sync([])
            let merged = try snapshot.mergedSave(legacy)
            guard merged.roster?.activeID == dogID, merged.roster?.otherDogs.first?.id == guestID,
                  merged.roster?.memories?.first?.activity == .fetch,
                  merged.pet.name == "Juniper", merged.pet.chosenBreed == Breed.borderCollie.rawValue,
                  merged.pet.adoptedAt == dog.adoptedAt, merged.pet.experience == 9,
                  merged.pet.lastMeal > dog.lastMeal, merged.pet.processed.contains("previous-visit"),
                  merged.pet.wearsSweater == true, merged.pet.perch == 0.2,
                  merged.pet.progress(.come) == 1, abs(merged.pet.ownerBond - 0.56) < 1e-9,
                  merged.social.ownerName == "Human" else { throw Check.invalidSnapshot }
            try write(result: Result(token: nil, code: nil))
        default:
            throw Check.missingInput
        }
    }

    static func sendRequest(_ request: URLRequest) async throws -> (Data, URLResponse) {
        guard let url = request.url else { throw Check.missingInput }
        let body = try JSONDecoder().decode(CompanionValue.self, from: request.httpBody ?? Data("{}".utf8))
        let token = request.value(forHTTPHeaderField: "Authorization")
        try write(request: WireRequest(path: url.path, token: token, body: body))
        guard let line = readLine() else { throw Check.missingInput }
        let reply = try JSONDecoder().decode(WireResponse.self, from: Data(line.utf8))
        guard let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil) else {
            throw Check.missingInput
        }
        return (try JSONEncoder().encode(reply.body), response)
    }

    static func write<T: Encodable>(request: T) throws { try write(["request": request]) }
    static func write<T: Encodable>(result: T) throws { try write(["result": result]) }
    private static func write<T: Encodable>(_ value: T) throws {
        var line = try JSONEncoder().encode(value)
        line.append(0x0a)
        try FileHandle.standardOutput.write(contentsOf: line)
    }
}
