import Foundation
import CryptoKit

struct RelayBackupPreference: Codable {
    var enabled = false
    var lastDailyDay: String?
    var lastSavedAt: Date?
    var deletePending: Bool? = nil
}

struct RelaySnapshot: Decodable, Identifiable {
    let id: String
    let savedAt: Double
    let dogCount: Int
    var date: Date { Date(timeIntervalSince1970: savedAt) }
}
struct RelaySnapshotList: Decodable { let snapshots: [RelaySnapshot] }
struct RelaySnapshotDownload: Decodable { let backup: DogBackup }
struct RelayBackupDeletion: Decodable { let deleted: Bool }

enum BackupDay {
    static func key(_ date: Date = Date()) -> String {
        let format = DateFormatter()
        format.calendar = Calendar(identifier: .gregorian)
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(secondsFromGMT: 0)
        format.dateFormat = "yyyy-MM-dd"
        return format.string(from: date)
    }
}

extension Disk {
    var automaticBackups: URL { root.appendingPathComponent("Backups", isDirectory: true) }

    // Different executable timestamps distinguish source installs sharing a bundle version.
    private static var backupBuildID: String {
        let executable = Bundle.main.executableURL
        let values = try? executable?.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let stamp = "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") ?? "development")-\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)-\(values?.fileSize ?? 0)"
        return SHA256.hash(data: Data(stamp.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    // Preserve the on-disk state before a new build or the next day's first write changes it.
    func preserveDogSaveIfNeeded(now: Date = Date(), buildID: String? = nil) throws {
        let manager = FileManager.default
        let fingerprint = SHA256.hash(data: Data((buildID ?? Self.backupBuildID).utf8))
            .prefix(6).map { String(format: "%02x", $0) }.joined()
        let destination = automaticBackups.appendingPathComponent("automatic-\(BackupDay.key(now))-\(fingerprint).virtualpet")
        guard !manager.fileExists(atPath: destination.path) else { return }
        let state: DogSave
        if let saved = try read(DogSave.self, DogSave.fileName) {
            state = saved
        } else if let legacy = try read(Pet.self, "pet.json") {
            state = DogSave(pet: legacy, social: try read(SocialSettings.self, "social.json") ?? SocialSettings())
        } else {
            return
        }
        try manager.createDirectory(at: automaticBackups, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        try DogBackup(pet: state.pet, social: state.social, roster: state.roster).write(to: destination)
        let candidates = try manager.contentsOfDirectory(at: automaticBackups,
            includingPropertiesForKeys: [.contentModificationDateKey]).filter {
                $0.lastPathComponent.hasPrefix("automatic-") && $0.pathExtension == DogBackup.fileExtension
            }.sorted {
                let first = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let second = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return first == second ? $0.lastPathComponent > $1.lastPathComponent : first > second
            }
        for old in candidates.dropFirst(30) { try? manager.removeItem(at: old) }
    }
}

extension DogBackup {
    static let relayLimit = 256 * 1024

    func relayValues(manual: Bool, includesRecentHistory: Bool = true) throws -> [String: Any] {
        guard social == nil else { throw BackupError.invalid }
        var compatible = roster
        if !includesRecentHistory {
            compatible?.localFriendships = nil
            compatible?.deletedDogVisitIDs = nil
            compatible?.memories = nil
        }
        let snapshot = includesRecentHistory ? self : DogBackup(pet: pet, roster: compatible)
        let bytes = try JSONEncoder().encode(snapshot)
        let value = try JSONSerialization.jsonObject(with: bytes)
        let body: [String: Any] = ["backup": value, "manual": manual]
        guard try JSONSerialization.data(withJSONObject: body).count <= Self.relayLimit else {
            throw RelayFailure(error: "Your dog history is too large for a relay backup. Save a backup file instead.")
        }
        return body
    }

    func validatedRelayBackup() throws -> DogBackup {
        guard social == nil else { throw BackupError.invalid }
        return try Self.decode(JSONEncoder().encode(self))
    }
}
