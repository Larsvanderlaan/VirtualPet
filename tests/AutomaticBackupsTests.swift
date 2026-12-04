import Foundation

@main
struct AutomaticBackupTests {
    static func check(_ value: Bool) { precondition(value) }
    static func main() throws {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("VirtualPet-backup-test-\(UUID())")
        setenv("VIRTUALPET_HOME", temporary.path, 1)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let disk = Disk()
        var adult = Pet(name: "Nori")
        adult.experience = 25
        adult.practice = ["come": 3]
        var roster = DogRoster()
        roster.otherDogs = [SavedDog(id: UUID(), pet: Pet(name: "Maple"))]
        let account = Account(id: String(repeating: "a", count: 32), token: String(repeating: "b", count: 64), code: String(repeating: "c", count: 32))
        var social = SocialSettings()
        social.selected = "https://relay.test"
        social.accounts = ["https://relay.test": account]
        try disk.save(adult, "pet.json")
        try disk.save(social, "social.json")
        let (legacy, isNew) = try disk.readDogSave()
        precondition(!isNew && legacy.pet.name == "Nori" && legacy.pet.experience == 25)
        try disk.save(DogSave(pet: adult, social: social, roster: roster), DogSave.fileName)
        let first = try FileManager.default.contentsOfDirectory(at: disk.automaticBackups, includingPropertiesForKeys: nil)
        precondition(first.count == 1)
        let previous = try DogBackup.read(from: first[0])
        precondition(previous.pet.experience == 25 && previous.social?.accounts["https://relay.test"]?.token == account.token)
        try disk.preserveDogSaveIfNeeded(buildID: "new-build")
        let names = try FileManager.default.contentsOfDirectory(at: disk.automaticBackups, includingPropertiesForKeys: nil)
        precondition(names.count == 2)
        let complete = try names.map(DogBackup.read).first { $0.roster != nil }!
        precondition(complete.roster?.otherDogs.first?.pet.name == "Maple")
        adult.experience = 30
        try disk.save(DogSave(pet: adult, social: social, roster: roster), DogSave.fileName)
        check(try disk.readDogSave().save.pet.experience == 30)
        check(try DogBackup.read(from: first[0]).pet.experience == 25)
        let cloud = DogBackup(pet: adult, roster: roster)
        let raw = try JSONSerialization.data(withJSONObject: cloud.relayValues(manual: false))
        precondition(!String(decoding: raw, as: UTF8.self).contains(account.token))
        check(try cloud.validatedRelayBackup().roster?.otherDogs.count == 1)
        for n in 0..<35 {
            try disk.preserveDogSaveIfNeeded(now: Date().addingTimeInterval(Double(n) * 86400), buildID: "build-\(n)")
        }
        let kept = try FileManager.default.contentsOfDirectory(at: disk.automaticBackups, includingPropertiesForKeys: nil)
        precondition(kept.count == 30)
        let permissions = try FileManager.default.attributesOfItem(atPath: kept[0].path)[.posixPermissions] as! NSNumber
        precondition(permissions.intValue == 0o600)
        let bad = Data("not JSON".utf8)
        try writePrivateFile(bad, to: disk.root.appendingPathComponent(DogSave.fileName))
        do { _ = try disk.readDogSave(); fatalError("corrupt save was accepted") } catch { }
        try disk.recoverDogSave(DogSave(pet: adult, social: social, roster: roster))
        let archived = try FileManager.default.contentsOfDirectory(at: disk.root, includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("state-recovery-") }!
        check(try Data(contentsOf: archived) == bad)
        check(try disk.readDogSave().save.pet.name == "Nori")
        try checkLocalPlaydates()
        try checkDogDeletion(disk: disk, social: social)
        try checkVisitAttribution()
        var firstPuppy = Pet(needsBreedChoice: true)
        firstPuppy.feed()
        check(firstPuppy.canChooseStartingBreed)
        print("Passed migration, roster preservation, upgrade snapshots, private encoding, retention, corrupt-save recovery, local playdate history, and dog deletion.")
    }

    static func checkLocalPlaydates() throws {
        struct LegacyRoster: Encodable {
            let activeID: UUID
            let otherDogs: [SavedDog]
            let visitDogs: [String: UUID] = [:]
        }

        let hostID = UUID()
        let guestID = UUID()
        let thirdID = UUID()
        let guest = SavedDog(id: guestID, pet: Pet(name: "Maple"))
        let third = SavedDog(id: thirdID, pet: Pet(name: "Sprig"))
        let legacy = LegacyRoster(activeID: hostID, otherDogs: [guest, third])
        let oldSave = try JSONEncoder().encode(legacy)
        var roster = try JSONDecoder().decode(DogRoster.self, from: oldSave)
        var host = Pet(name: "Nori")
        let visit = UUID()

        check(roster.friendship(with: guestID).bond == 0)
        check(!roster.recordPlaydate(id: visit, guestID: hostID, activity: .tug, receptive: true, host: &host))
        check(roster.recordPlaydate(id: visit, guestID: guestID, activity: .tug, receptive: true, host: &host))
        check(!roster.recordPlaydate(id: visit, guestID: guestID, activity: .nap, receptive: true, host: &host))
        check(roster.activeID == hostID && host.experience == 1)
        check(roster.otherDogs[0].pet.experience == 1 && roster.otherDogs[1].pet.experience == 0)
        check(roster.friendship(with: guestID).bond == 1 && roster.friendship(with: thirdID).bond == 0)

        let saved = try JSONEncoder().encode(roster)
        roster = try JSONDecoder().decode(DogRoster.self, from: saved)
        let visitor = roster.otherDogs[0]
        roster.activate(visitor, replacing: host)
        var active = visitor.pet
        check(roster.friendship(with: hostID).bond == 1)
        check(roster.recordPlaydate(id: UUID(), guestID: hostID, activity: .tug, receptive: true, host: &active))
        let friendship = roster.friendship(with: hostID)
        check(friendship.bond == 2 && friendship.routine.favorite == .tug)
        check(active.experience == 2 && roster.otherDogs[0].pet.experience == 2)
    }

    static func checkVisitAttribution() throws {
        var active = Pet(name: "Moose")
        let original = SavedDog(id: UUID(), pet: Pet(name: "Pip"))
        var roster = DogRoster()
        roster.otherDogs = [original]
        var visit = Visit(id: "old-fetch", senderID: "me", recipientID: "friend",
                          senderName: "Pip", recipientName: "Buddy", social: 0.5, playful: 0.5,
                          coat: 0, stage: 2, trick: nil, status: "completed", activity: .play,
                          sticker: .ball, receptive: true, hasRoom: nil, playedFetch: true,
                          breed: nil, collectibleTrick: nil)
        visit.senderDogID = original.id
        check(roster.applyVisits([visit], accountID: "me", pet: &active))
        check(active.experience == 0 && roster.otherDogs[0].pet.experience == 1)
        check(!roster.applyVisits([visit], accountID: "me", pet: &active))

        func legacyVisit(status: String, senderName: String = "Pip") -> Visit {
            Visit(id: "legacy-visit", senderID: "me", recipientID: "friend", senderName: senderName,
                  recipientName: "Buddy", social: 0.5, playful: 0.5, coat: 0, stage: 2, trick: nil,
                  status: status, activity: nil, sticker: nil, receptive: nil, hasRoom: nil,
                  playedFetch: nil, breed: nil, collectibleTrick: nil)
        }
        let accepted = legacyVisit(status: "accepted")
        check(roster.senderDogID(for: accepted, active: active) == original.id)
        check(roster.senderDogID(for: legacyVisit(status: "accepted", senderName: "Unrecognized"), active: active) == nil)
        check(roster.applyVisits([accepted], accountID: "me", pet: &active))
        check(roster.visitDogs[accepted.id] == original.id)
        check(roster.applyVisits([legacyVisit(status: "cancelled")], accountID: "me", pet: &active))
        check(roster.visitDogs[accepted.id] == nil)
        check(active.experience == 0 && roster.otherDogs[0].pet.experience == 1)

        let oldID = roster.activeID
        active.adoptedAt = Date(timeIntervalSince1970: 100)
        var renamed = active
        renamed.name = "Sprig"
        roster.adoptRestoredIdentity(replacing: active, with: renamed)
        check(roster.activeID == oldID)
        roster.visitDogs["awaiting-completion"] = oldID
        renamed.adoptedAt = Date(timeIntervalSince1970: 200)
        roster.adoptRestoredIdentity(replacing: active, with: renamed)
        check(roster.activeID != oldID && roster.otherDogs.first?.id == original.id)
        check(roster.visitDogs["awaiting-completion"] == nil)
        check(roster.deletedDogVisitIDs?.contains("awaiting-completion") == true)
    }

    static func checkDogDeletion(disk: Disk, social: SocialSettings) throws {
        var roster = DogRoster()
        let activeID = roster.activeID
        let deleted = SavedDog(id: UUID(), pet: Pet(name: "Maple", processed: ["completed"]))
        let survivor = SavedDog(id: UUID(), pet: Pet(name: "Sprig", experience: 17, practice: ["come": 3]))
        roster.otherDogs = [deleted, survivor]
        roster.visitDogs = ["pending": deleted.id, "surviving": survivor.id]
        var active = Pet(name: "Nori", experience: 25)
        let localVisit = UUID()
        check(roster.recordPlaydate(id: localVisit, guestID: deleted.id, activity: .tug, receptive: true, host: &active))
        check(roster.recordPlaydate(id: UUID(), guestID: survivor.id, activity: .nap, receptive: true, host: &active))
        let progress = active.experience

        check(roster.removeDog(id: UUID(), activePet: active) == nil)
        check(roster.removeDog(id: deleted.id, activePet: active)?.experience == progress)
        check(roster.activeID == activeID && roster.otherDogs.map(\.id) == [survivor.id])
        check(roster.friendship(with: deleted.id).bond == 0 && roster.friendship(with: survivor.id).bond == 1)
        check(roster.visitDogs == ["surviving": survivor.id])
        check(roster.deletedDogVisitIDs == ["completed", "pending", localVisit.uuidString])

        let next = roster.removeDog(id: activeID, activePet: active)!
        check(roster.activeID == survivor.id && roster.otherDogs.isEmpty)
        check(next.name == survivor.pet.name && next.practice == survivor.pet.practice)
        try disk.save(DogSave(pet: next, social: social, roster: roster), DogSave.fileName)
        let saved = try disk.readDogSave().save
        let account = saved.social.accounts["https://relay.test"]!
        check(account.token == social.accounts["https://relay.test"]?.token)
        roster = saved.roster!
        active = saved.pet
        let savedProgress = active.experience

        func visit(_ id: String, status: String) -> Visit {
            Visit(id: id, senderID: account.id, recipientID: "friend", senderName: "Nori",
                  recipientName: "Buddy", social: 0.5, playful: 0.5, coat: 0, stage: 2, trick: nil,
                  status: status, activity: .fetch, sticker: nil, receptive: true, hasRoom: nil,
                  playedFetch: nil, breed: nil, collectibleTrick: nil)
        }
        let deletedVisits = [visit("pending", status: "accepted"), visit("pending", status: "completed"),
                             visit("completed", status: "completed")]
        check(!roster.applyVisits(deletedVisits, accountID: account.id, pet: &active))
        check(active.experience == savedProgress && roster.visitDogs == ["surviving": survivor.id])
        check(roster.applyVisits([visit("surviving", status: "completed")], accountID: account.id, pet: &active))
        check(active.processed.contains("surviving"))

        let puppy = roster.removeDog(id: survivor.id, activePet: active)!
        check(roster.activeID != survivor.id && roster.otherDogs.isEmpty)
        check(puppy.canChooseStartingBreed && puppy.experience == 0 && puppy.practice.isEmpty)
        let backup = try DogBackup(pet: puppy, roster: roster).validatedRelayBackup()
        check(backup.roster?.deletedDogVisitIDs?.contains("surviving") == true)
    }
}
