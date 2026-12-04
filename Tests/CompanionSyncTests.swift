import Foundation

struct CompanionSyncTests {
    static func run() throws {
        try testLegacySave()
        try testPrivateProjection()
        try testFeedAndConcurrentChanges()
        try testConcurrentTrainingAndCare()
        try testRosterAndDevicePreferences()
        try testAccountIdentity()
        try testDisconnectedEditsAndLinkConflicts()
        try testServiceAddress()
        print("Mac companion save, replay, and endpoint checks passed")
    }

    private static func testConcurrentTrainingAndCare() throws {
        let roster = DogRoster()
        let social = SocialSettings()
        var pet = Pet(name: "Pip")
        pet.traits = Temperament(social: 0.5, curious: 0.5, playful: 0.5)
        let initial = try CompanionSnapshot(pet: pet, social: social, roster: roster)

        var trained = pet
        trained.reward(.spin)
        let local = try CompanionSnapshot(pet: trained, social: social, roster: roster)
        let changes = initial.changes(to: local)
        precondition(changes.count == 1)
        precondition(changes[0].set?["traits"] == nil && changes[0].set?["trustByKind"] == nil)
        precondition(changes[0].mapInc?["practice"] == ["spin": 1])
        precondition(changes[0].mapInc?["traits"]?["social"] == nil)

        pet.feed(at: Date(timeIntervalSinceReferenceDate:  25_000))
        pet.reward(.come)
        let onlineProgress = pet
        var online = try CompanionSnapshot(pet: pet, social: social, roster: roster)
        try online.apply(changes[0])
        let merged = try online.mergedSave(DogSave(pet: trained, social: social, roster: roster)).pet
        precondition(merged.practice == ["come": 1, "spin": 1])
        precondition(merged.experience == 3)
        precondition(merged.traits.social == onlineProgress.traits.social)
        precondition(abs(merged.ownerBond - 0.62) < 1e-12)
        precondition(abs(merged.traits.curious - (onlineProgress.traits.curious + 0.0325)) < 1e-12)
    }

    private static func testDisconnectedEditsAndLinkConflicts() throws {
        let roster = DogRoster()
        let social = SocialSettings()
        var pet = Pet(name: "Pip")
        pet.processed = ["first", "second"]
        var initial = try CompanionSnapshot(pet: pet, social: social, roster: roster)
        initial.accountID = UUID()
        var journal = CompanionJournal(sessionID: UUID(), accountID: initial.accountID)
        journal.setBaseline(initial)

        // The user edits this Mac's dog after disconnecting. The disk retains the prior sync base.
        pet.wearsHat = true
        let save = DogSave(pet: pet, social: social, roster: roster, companion: journal)
        let restored = try JSONDecoder().decode(DogSave.self, from: JSONEncoder().encode(save))
        guard var remembered = restored.companion else { preconditionFailure("Missing the disconnected sync base") }
        let local = try CompanionSnapshot(pet: restored.pet, social: restored.social, roster: roster)
        precondition(local.linkConflicts(with: initial, remembered: remembered).isEmpty)
        precondition(local.linkConflicts(with: initial, remembered: nil).map(\.id) == [roster.activeID])
        precondition(initial.linkConflicts(with: initial, remembered: nil).isEmpty)
        var equivalent = initial
        equivalent.dogs[0].pet["processed"] = .array(Array(initial.dogs[0].pet["processed"]!.items!.reversed()))
        equivalent.dogs[0].pet["wearsHat"] = .null
        equivalent.dogs[0].pet["perch"] = .number(0.18)
        precondition(initial.linkConflicts(with: equivalent, remembered: nil).isEmpty)

        // The cloud deleted the old dog ID. A reconnect with local progress must pause before acknowledging or replacing it.
        var retired = initial
        retired.dogs.removeAll()
        retired.deletedDogIDs = [roster.activeID]
        precondition(local.linkConflicts(with: retired, remembered: remembered).map(\.id) == [roster.activeID])
        precondition(initial.linkConflicts(with: retired, remembered: remembered).isEmpty)
        precondition(initial.linkConflicts(with: retired, remembered: nil).map(\.id) == [roster.activeID])
        precondition(remembered.pending.isEmpty)

        // Reconnecting to the intact account uploads the edit under the original dog ID.
        try remembered.record(local)
        precondition(remembered.pending.map(\.kind) == [.change])
        precondition(remembered.pending[0].dogID == roster.activeID)
        precondition(remembered.pending[0].set?["wearsHat"] == .bool(true))
        precondition(local.linkConflicts(with: retired, remembered: remembered).map(\.id) == [roster.activeID])
    }

    private static func testLegacySave() throws {
        let data = try JSONEncoder().encode(DogSave(pet: Pet(), social: SocialSettings()))
        let save = try JSONDecoder().decode(DogSave.self, from: data)
        precondition(save.companion == nil && save.roster == nil)
    }

    private static func testPrivateProjection() throws {
        var pet = Pet(name: "Pip", adoptedAt: Date(timeIntervalSinceReferenceDate: 99))
        pet.display = 5
        pet.perch = 0.2
        pet.windowPerches = false
        pet.hideBedtimePet = true
        pet.barkSounds = true
        pet.spontaneousCursorChase = true
        var social = SocialSettings()
        social.ownerName = "Lars"
        let roster = DogRoster()
        let snap = try CompanionSnapshot(pet: pet, social: social, roster: roster)
        precondition(snap.dogs.count == 1 && snap.dogs.first?.id == roster.activeID)
        let fields = snap.dogs[0].pet
        for setting in ["display", "perch", "windowPerches", "hideBedtimePet", "barkSounds", "spontaneousCursorChase"] {
            precondition(fields[setting] == nil)
        }
        precondition(fields["adoptedAt"]?.number == 99)
        precondition(snap.profile == ["ownerName": .string("Lars")])
        var linked = CompanionJournal(sessionID: UUID())
        try linked.record(snap, includeProfile: false)
        precondition(linked.pending.count == 1 && linked.pending[0].kind == .create)
    }

    private static func testFeedAndConcurrentChanges() throws {
        var pet = Pet(name: "Pip", adoptedAt: Date(timeIntervalSinceReferenceDate: 1))
        pet.lastMeal = Date(timeIntervalSinceReferenceDate: 0)
        let roster = DogRoster()
        let social = SocialSettings()
        var journal = CompanionJournal(sessionID: UUID())
        let original = try CompanionSnapshot(pet: pet, social: social, roster: roster)
        try journal.record(original)
        let initialRequest = journal.pending

        let meal = Date(timeIntervalSinceReferenceDate: 20_000)
        pet.feed(at: meal)
        try journal.record(CompanionSnapshot(pet: pet, social: social, roster: roster),
                           action: CompanionOperation(kind: .feed, dogID: roster.activeID, at: meal))
        precondition(journal.pending.map(\.kind) == [.create, .feed])
        pet.name = "Pippa"
        try journal.record(CompanionSnapshot(pet: pet, social: social, roster: roster))
        precondition(journal.pending.map(\.kind) == [.create, .feed, .change])

        // The response includes a phone edit made while the Mac created the dog.
        var response = original
        response.revision = 3
        response.dogs[0].pet["wearsHat"] = .bool(true)
        let optimistic = try journal.acknowledge(initialRequest, latest: response)
        let latest = try optimistic.mergedSave(DogSave(pet: pet, social: social, roster: roster))
        precondition(latest.pet.name == "Pippa")
        precondition(latest.pet.experience == 1 && latest.pet.lastMeal == meal)
        precondition(latest.pet.wearsHat == true && journal.pending.map(\.kind) == [.feed, .change])

        // Persisting and reopening keeps the same operation IDs for a safe retry.
        let encoded = try JSONEncoder().encode(journal)
        let reopened = try JSONDecoder().decode(CompanionJournal.self, from: encoded)
        precondition(reopened.pending.map(\.id) == journal.pending.map(\.id))
        precondition(reopened.serverRevision == 3)
    }

    private static func testRosterAndDevicePreferences() throws {
        var pet = Pet(name: "Pip")
        pet.display = 8
        pet.perch = 0.1
        pet.wearsHat = false
        let secondID = UUID()
        var roster = DogRoster()
        roster.otherDogs = [SavedDog(id: secondID, pet: Pet(name: "Maple"))]
        let social = SocialSettings()
        var response = try CompanionSnapshot(pet: pet, social: social, roster: roster)
        response.dogs[0].pet["wearsHat"] = .bool(true)
        response.dogs[0].pet["display"] = .number(200)
        response.dogs[0].pet["perch"] = .number(0.99)
        response.dogs[1].pet["name"] = .string("Sprout")
        let save = DogSave(pet: pet, social: social, roster: roster)
        let merged = try response.mergedSave(save)
        precondition(merged.pet.wearsHat == true && merged.pet.display == 8 && merged.pet.perch == 0.1)
        precondition(merged.roster?.activeID == roster.activeID && merged.roster?.otherDogs[0].id == secondID)

        roster.visitDogs["existing-visit"] = roster.activeID
        response.dogs.removeFirst()
        let removed = try response.mergedSave(DogSave(pet: pet, social: social, roster: roster))
        precondition(removed.pet.name == "Sprout" && removed.roster?.activeID == secondID)
        precondition(removed.roster?.deletedDogVisitIDs?.contains("existing-visit") == true)
    }

    private static func testServiceAddress() throws {
        let origin = try CompanionAPI.address("https://example.org/")
        precondition(origin.absoluteString == "https://example.org")
        precondition((try? CompanionAPI.address("http://example.org", allowLoopbackHTTP: true)) == nil)
        precondition((try? CompanionAPI.address("http://localhost:9222")) == nil)
        precondition((try? CompanionAPI.address("http://localhost:9222", allowLoopbackHTTP: true)) != nil)
        for invalid in ["https://example.org/api", "https://example.org/?key=abc", "https://person@example.org"] {
            precondition((try? CompanionAPI.address(invalid)) == nil)
        }
    }

    private static func testAccountIdentity() throws {
        var expected = CompanionSnapshot()
        expected.accountID = UUID()
        var journal = CompanionJournal(sessionID: UUID())
        _ = try journal.acknowledge([], latest: expected)
        let queued = try CompanionSnapshot(pet: Pet(name: "Pip"), social: SocialSettings(), roster: DogRoster())
        try journal.record(queued)
        let pending = journal.pending.map(\.id)
        precondition(!pending.isEmpty)
        var wrong = expected
        wrong.accountID = UUID()
        do {
            _ = try journal.acknowledge(journal.pending, latest: wrong)
            preconditionFailure("A response for another account must not clear pending ops")
        } catch let error as CompanionAPI.Failure {
            precondition(error.status == 409)
        }
        precondition(journal.accountID == expected.accountID && journal.pending.map(\.id) == pending)
    }
}
