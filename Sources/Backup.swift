import Foundation
import Compression
import CryptoKit
import Darwin
import UniformTypeIdentifiers

extension UTType {
    static let virtualPetBackup = UTType(exportedAs: "com.virtualpet.backup")
}

struct DogSave: Codable {
    static let fileName = "state.json"
    let pet: Pet
    let social: SocialSettings
    var roster: DogRoster? = nil
    var companion: CompanionJournal? = nil
}

struct SavedDog: Codable, Identifiable {
    let id: UUID
    var pet: Pet
}

struct LocalDogFriendship: Codable {
    var bond = 0
    var routine = VisitRoutine()
}

struct LocalPlaydateMemory: Codable, Identifiable {
    let id: UUID
    let homeID: UUID
    let guestID: UUID
    let date: Date
    let home: Playmate
    let guest: Playmate
    let activity: VisitActivity
    let receptive: Bool
}

struct DogRoster: Codable {
    var activeID = UUID()
    var otherDogs: [SavedDog] = []
    // Outgoing visits can finish after the dog that left has been swapped out.
    var visitDogs: [String: UUID] = [:]
    var localFriendships: [String: LocalDogFriendship]?
    var deletedDogVisitIDs: Set<String>?
    var memories: [LocalPlaydateMemory]?

    func dog(id: UUID, active pet: Pet) -> SavedDog? {
        id == activeID ? SavedDog(id: activeID, pet: pet) : otherDogs.first { $0.id == id }
    }

    func friendship(with dogID: UUID) -> LocalDogFriendship {
        friendship(between: activeID, and: dogID)
    }

    func friendship(between first: UUID, and second: UUID) -> LocalDogFriendship {
        localFriendships?[Self.friendshipKey(first, second)] ?? LocalDogFriendship()
    }

    private static func friendshipKey(_ first: UUID, _ second: UUID) -> String {
        [first.uuidString, second.uuidString].sorted().joined(separator: "/")
    }

    @discardableResult
    mutating func recordPlaydate(id: UUID, guestID: UUID, activity: VisitActivity,
                                 receptive: Bool, host: inout Pet) -> Bool {
        let visitID = id.uuidString
        guard guestID != activeID, host.kind == .dog,
              let index = otherDogs.firstIndex(where: { $0.id == guestID && $0.pet.kind == .dog }),
              !host.processed.contains(visitID), !otherDogs[index].pet.processed.contains(visitID) else { return false }
        let memory = LocalPlaydateMemory(id: id, homeID: activeID, guestID: guestID, date: .now,
                                         home: Playmate(pet: host), guest: Playmate(pet: otherDogs[index].pet),
                                         activity: activity, receptive: receptive)
        memories = Array(([memory] + (memories ?? [])).prefix(100))
        host.remember(visitID, activity.relayActivity, receptive: receptive, as: .dog)
        otherDogs[index].pet.remember(visitID, activity.relayActivity, receptive: receptive, as: .dog)

        var friendship = self.friendship(with: guestID)
        friendship.bond = min(12, 1 + min(12, max(0, friendship.bond)))
        friendship.routine.record(activity)
        var friendships = localFriendships ?? [:]
        friendships[Self.friendshipKey(activeID, guestID)] = friendship
        localFriendships = friendships
        return true
    }

    mutating func activate(_ dog: SavedDog, replacing pet: Pet) {
        let previous = SavedDog(id: activeID, pet: pet)
        if let index = otherDogs.firstIndex(where: { $0.id == dog.id }) {
            otherDogs[index] = previous
        } else {
            otherDogs.append(previous)
        }
        activeID = dog.id
    }

    mutating func removeDog(id: UUID, activePet: Pet) -> Pet? {
        let removed: Pet
        var next = activePet
        if id == activeID {
            removed = activePet
            if otherDogs.isEmpty {
                activeID = UUID()
                next = Pet(name: PuppyNames.suggestion(excluding: [removed.name]),
                           adoptedAt: .now, needsBreedChoice: true)
                next.startingTraits = next.traits
                next.assignSpecialtyIfNeeded()
            } else {
                let replacement = otherDogs.removeFirst()
                activeID = replacement.id
                next = replacement.pet
            }
        } else {
            guard let index = otherDogs.firstIndex(where: { $0.id == id }) else { return nil }
            removed = otherDogs.remove(at: index).pet
        }

        retireDog(id: id, pet: removed)
        return next
    }

    mutating func adoptRestoredIdentity(replacing pet: Pet, with restored: Pet) {
        let sameAdoption: Bool
        if let adoptedAt = pet.adoptedAt {
            sameAdoption = adoptedAt == restored.adoptedAt
        } else {
            sameAdoption = restored.adoptedAt == nil && pet.name == restored.name && pet.breed == restored.breed
        }
        guard !sameAdoption else { return }
        retireDog(id: activeID, pet: pet)
        activeID = UUID()
    }

    private mutating func retireDog(id: UUID, pet: Pet) {
        // Keep visit IDs so replayed or pending visits cannot award progress to another dog.
        let removedVisits = pet.processed.union(visitDogs.lazy.filter { $0.value == id }.map(\.key))
        if !removedVisits.isEmpty {
            deletedDogVisitIDs = (deletedDogVisitIDs ?? []).union(removedVisits)
            visitDogs = visitDogs.filter { $0.value != id }
        }
        let removedKey = id.uuidString
        localFriendships = localFriendships?.filter { !$0.key.split(separator: "/").contains(removedKey[...]) }
        memories = memories?.filter { $0.homeID != id && $0.guestID != id }
    }

    func senderDogID(for visit: Visit, active pet: Pet) -> UUID? {
        if let id = visit.senderDogID ?? visitDogs[visit.id] { return id }
        if otherDogs.isEmpty { return activeID }
        let dogs = [SavedDog(id: activeID, pet: pet)] + otherDogs
        let matches = dogs.filter { $0.pet.name == visit.senderName }
        return matches.count == 1 ? matches.first?.id : nil
    }

    mutating func applyVisits(_ visits: [Visit], accountID: String?, pet: inout Pet) -> Bool {
        var changed = false
        var processed = pet.processed
        for dog in otherDogs { processed.formUnion(dog.pet.processed) }
        for visit in visits {
            guard deletedDogVisitIDs?.contains(visit.id) != true else { continue }
            let sent = visit.senderID == accountID
            let snapshotID = sent ? visit.senderDogID : visit.recipientDogID
            if visit.status == "pending" || visit.status == "accepted" {
                let id = sent ? senderDogID(for: visit, active: pet)
                    : (visit.status == "accepted" ? snapshotID : nil)
                if let id, visitDogs[visit.id] != id, dog(id: id, active: pet) != nil {
                    visitDogs[visit.id] = id
                    changed = true
                }
                continue
            }
            let savedID = visitDogs.removeValue(forKey: visit.id)
            changed = changed || savedID != nil
            let dogID = snapshotID ?? savedID
            if let dogID, dog(id: dogID, active: pet) == nil { continue }
            guard visit.status == "completed", let activity = visit.activity,
                  processed.insert(visit.id).inserted else { continue }
            let breed = visit.senderID == accountID ? visit.breed : visit.hostBreed
            let species: PetKind = breed == Breed.cat.rawValue ? .cat : .dog
            let played = visit.playedFetch == true ? .fetch : activity
            if let dogID, let index = otherDogs.firstIndex(where: { $0.id == dogID }) {
                otherDogs[index].pet.remember(visit.id, played, receptive: visit.receptive ?? false, as: species)
            } else {
                pet.remember(visit.id, played, receptive: visit.receptive ?? false, as: species)
            }
            changed = true
        }
        return changed
    }
}

extension Disk {
    func readDogSave() throws -> (save: DogSave, isNewDog: Bool) {
        if let current = try read(DogSave.self, DogSave.fileName) { return (current, false) }
        let savedPet = try read(Pet.self, "pet.json")
        let social = try read(SocialSettings.self, "social.json") ?? SocialSettings()
        let pet = savedPet ?? Pet(name: PuppyNames.suggestion(), adoptedAt: .now, needsBreedChoice: true)
        return (DogSave(pet: pet, social: social), savedPet == nil)
    }

    func recoverDogSave(_ state: DogSave) throws {
        let source = root.appendingPathComponent(DogSave.fileName)
        let archive = root.appendingPathComponent("state-recovery-\(UUID().uuidString).json")
        do {
            // The atomic save replaces the directory entry and leaves this copy of the old file intact.
            try FileManager.default.linkItem(at: source, to: archive)
        } catch let error as CocoaError where [.fileNoSuchFile, .fileReadNoSuchFile].contains(error.code) {
            // A failed legacy import can leave only pet.json or social.json.
        }
        try save(state, DogSave.fileName, preservingPreviousSave: false)
    }
}

enum BackupError: LocalizedError {
    case invalid
    case tooLarge
    case version

    var errorDescription: String? {
        switch self {
        case .invalid: return "This Pawalong backup is incomplete or unreadable."
        case .tooLarge: return "This save is too large for a restore link. Use a backup file instead."
        case .version: return "Open this backup with a newer version of Pawalong."
        }
    }
}

struct DogBackup: Codable {
    static let fileExtension = "virtualpet"
    static let fileLimit = 4 * 1024 * 1024
    private static let linkLimit = 65_536
    private static let linkPrefix = "vp1."
    private static let digestSize = 32

    let version: Int
    let savedAt: Date
    let pet: Pet
    let social: SocialSettings?
    let roster: DogRoster?

    init(pet: Pet, social: SocialSettings? = nil, roster: DogRoster? = nil) {
        version = roster == nil ? 1 : 2
        savedAt = Date()
        self.pet = pet
        self.social = social
        self.roster = roster
    }

    func write(to url: URL) throws {
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.fileLimit else { throw BackupError.tooLarge }
        try writePrivateFile(data, to: url)
    }

    static func read(from url: URL) throws -> Self {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let size = values.fileSize, size <= fileLimit else {
            throw BackupError.invalid
        }
        return try decode(Data(contentsOf: url, options: .mappedIfSafe))
    }

    func restoreLink() throws -> URL {
        let portable = DogBackup(pet: pet)
        let raw = try JSONEncoder().encode(portable)
        guard raw.count <= Self.fileLimit else { throw BackupError.tooLarge }
        let compressed = try (raw as NSData).compressed(using: .lzfse) as Data
        let useCompression = compressed.count < raw.count
        var packet = Data([useCompression ? 1 : 0])
        packet.append(contentsOf: SHA256.hash(data: raw))
        packet.append(useCompression ? compressed : raw)
        let code = packet.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        let text = Self.linkPrefix + code
        guard text.utf8.count <= Self.linkLimit else { throw BackupError.tooLarge }
        var components = URLComponents()
        components.scheme = "virtualpet"
        components.host = "restore"
        components.queryItems = [URLQueryItem(name: "code", value: text)]
        guard let url = components.url else { throw BackupError.invalid }
        return url
    }

    static func isRestoreLink(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "virtualpet" && url.host == "restore"
    }

    static func readLink(_ input: String) throws -> Self {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.utf8.count <= linkLimit + 100 else { throw BackupError.tooLarge }
        var text = trimmed
        if let url = URL(string: trimmed), isRestoreLink(url) {
            guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let code = parts.queryItems?.first(where: { $0.name == "code" })?.value
            else { throw BackupError.invalid }
            text = code
        }
        guard text.hasPrefix(linkPrefix) else { throw BackupError.invalid }
        var encoded = String(text.dropFirst(linkPrefix.count)).replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        encoded.append(String(repeating: "=", count: (4 - encoded.utf8.count % 4) % 4))
        guard let packet = Data(base64Encoded: encoded), packet.count > digestSize + 1,
              let flag = packet.first, flag == 0 || flag == 1 else { throw BackupError.invalid }
        let expected = packet.dropFirst().prefix(digestSize)
        let body = Data(packet.dropFirst(digestSize + 1))
        let raw = try flag == 1 ? decompress(body) : body
        guard expected.elementsEqual(SHA256.hash(data: raw)) else { throw BackupError.invalid }
        let backup = try decode(raw)
        guard backup.social == nil, backup.roster == nil else { throw BackupError.invalid }
        return backup
    }

    private static func decompress(_ data: Data) throws -> Data {
        var output = Data(count: fileLimit + 1)
        let limit = output.count
        let result = output.withUnsafeMutableBytes { destination in
            data.withUnsafeBytes { source -> Int in
                guard let target = destination.bindMemory(to: UInt8.self).baseAddress,
                      let bytes = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(target, limit, bytes, data.count, nil, COMPRESSION_LZFSE)
            }
        }
        guard result > 0, result < limit else { throw BackupError.invalid }
        output.count = result
        return output
    }

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= fileLimit,
              let archive = try? JSONDecoder().decode(Self.self, from: data) else { throw BackupError.invalid }
        guard archive.version == 1 || archive.version == 2 else { throw BackupError.version }
        guard (archive.version == 2) == (archive.roster != nil) else { throw BackupError.invalid }
        try validate(archive.pet)
        if let roster = archive.roster {
            var ids: Set<UUID> = [roster.activeID]
            for dog in roster.otherDogs {
                guard ids.insert(dog.id).inserted else { throw BackupError.invalid }
                try validate(dog.pet)
            }
            guard roster.visitDogs.values.allSatisfy(ids.contains) else { throw BackupError.invalid }
            if let memories = roster.memories {
                guard memories.count <= 100, Set(memories.map(\.id)).count == memories.count,
                      memories.allSatisfy({ $0.homeID != $0.guestID && ids.contains($0.homeID) && ids.contains($0.guestID) })
                else { throw BackupError.invalid }
                for memory in memories {
                    try validate(memory.home)
                    try validate(memory.guest)
                }
            }
        }
        if let social = archive.social {
            for (address, account) in social.accounts {
                guard Relay.canonical(address) == address, hex(account.id, size: 32),
                      hex(account.code, size: 32), hex(account.token, size: 64) else { throw BackupError.invalid }
            }
            if let address = social.selected, social.accounts[address] == nil { throw BackupError.invalid }
        }
        return archive
    }

    private static func validate(_ dog: Playmate) throws {
        guard !dog.name.isEmpty, dog.name.unicodeScalars.count <= 28,
              (0...1).contains(dog.social), (0...1).contains(dog.playful),
              (0...3).contains(dog.coat), (0...2).contains(dog.stage) else { throw BackupError.invalid }
    }

    private static func validate(_ dog: Pet) throws {
        let values = [dog.traits.social, dog.traits.curious, dog.traits.playful, dog.perch]
        guard !dog.name.isEmpty, dog.name.unicodeScalars.count <= 28,
              values.allSatisfy({ (0...1).contains($0) }),
              (0...3).contains(dog.coat), dog.experience >= 0, dog.experience <= Int.max / 2,
              (0...Int.max / 2).contains(dog.experienceBeforeReset ?? 0),
              (0...Int.max / 2).contains(dog.catExperience ?? 0),
              dog.trustByKind?.values.allSatisfy({ (0...1).contains($0) }) ?? true,
              dog.practice.values.allSatisfy({ (0...3).contains($0) }),
              dog.habits?.values.allSatisfy({ (0...12).contains($0) }) ?? true else { throw BackupError.invalid }
    }

    private static func hex(_ text: String, size: Int) -> Bool {
        text.utf8.count == size && text.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

func writePrivateFile(_ data: Data, to url: URL) throws {
    let manager = FileManager.default
    let temporary = url.deletingLastPathComponent().appendingPathComponent(".virtualpet-\(UUID().uuidString)")
    defer { try? manager.removeItem(at: temporary) }
    guard manager.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    let status = temporary.withUnsafeFileSystemRepresentation { source in
        url.withUnsafeFileSystemRepresentation { destination in
            guard let source, let destination else { return Int32(-1) }
            return rename(source, destination)
        }
    }
    guard status == 0 else { throw CocoaError(.fileWriteUnknown) }
}
