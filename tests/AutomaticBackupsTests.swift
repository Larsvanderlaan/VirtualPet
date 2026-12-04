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
        print("Passed migration, roster preservation, upgrade snapshots, private encoding, retention, and corrupt-save recovery.")
    }
}
