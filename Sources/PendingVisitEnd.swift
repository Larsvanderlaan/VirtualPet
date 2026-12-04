import Foundation

struct PendingVisitEnd: Codable {
    let id: String
    let server: String
    let accountID: String
    let dogID: UUID
    let friendID: String
    let friendName: String
    let sticker: Sticker
    let scene: VisitActivity?
    let social: Double
    let playful: Double

    var values: [String: Any] {
        var values: [String: Any] = [
            "activity": (scene ?? .space).relayActivity.rawValue,
            "sticker": sticker.rawValue, "social": social, "playful": playful
        ]
        if let scene { values["scene"] = scene.rawValue }
        return values
    }

    func belongs(to relay: Relay) -> Bool {
        server == relay.server && accountID == relay.account?.id
    }
}
