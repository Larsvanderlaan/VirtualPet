import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct LocalPlaydate {
    let id = UUID()
    let guest: SavedDog
    let companion: Playmate
    let bond: Int
    var activity: VisitActivity? = nil
    var receptive = false
    var message: String
}

@MainActor
final class Controller: ObservableObject {
    @Published private(set) var pet: Pet
    @Published private(set) var social: SocialSettings
    @Published private(set) var roster = DogRoster()
    @Published private(set) var inbox = Inbox.empty
    @Published private(set) var readingLetter: DogDelivery?
    @Published private(set) var friendConnections: [String: [FriendConnection]] = [:]
    @Published private(set) var pendingTrick: Trick?
    @Published private(set) var pendingHabit: Habit?
    @Published private(set) var busy = false
    @Published private(set) var syncingFriends = false
    @Published private(set) var focusUntil: Date?
    @Published private(set) var walkEnding = false
    @Published private(set) var toyOfferStatus: ToyOfferStatus?
    @Published private var pendingVisitEnds: [PendingVisitEnd] = []
    @Published private(set) var note = ""
    @Published private(set) var saveProblem: String?
    @Published private(set) var network = ""
    @Published private(set) var relayNeedsReconnect: String?
    @Published private(set) var playing: Visit?
    @Published private(set) var localPlaydate: LocalPlaydate?
    @Published private(set) var selectedActivity: VisitActivity?
    @Published private(set) var newFriendID: String?
    @Published private(set) var liveVisit: Visit?
    @Published private(set) var playdate: Playdate?
    @Published private(set) var tossBusy = false
    @Published private(set) var liveMessage = ""
    @Published var showingFriends = false
    @Published var inviteText = ""
    @Published private(set) var relayBackupBusy = false
    @Published private(set) var relayBackupStatus = ""
    @Published private(set) var companionStatus = ""
    @Published private(set) var companionBusy = false
    @Published private(set) var companionNeedsReconnect = false
    @Published private var companionCredentials: CompanionCredentials?
    private var companionJournal: CompanionJournal?
    private var companionSyncing = false
    private var companionScheduled: Task<Void, Never>?
    private var companionPoll: Timer?
    @Published private(set) var recoveryRequired = false
    private(set) var shouldOfferFirstPuppySetup = false
    @Published private(set) var soloPlay: SoloPlay?
    @Published private(set) var playPlacement: PlayPlacement?
    var aimingFetch: Bool { playPlacement != nil }
    @Published private(set) var deskToy: DogToy?
    @Published private(set) var resting = false
    @Published private(set) var waking = false

    let desktop = Desktop()
    private let disk = Disk()
    private var lastRemoteName: String?
    private var lastRemoteDogID: UUID?
    private var relayActionGeneration = 0
    private var focusTimer: Task<Void, Never>?
    private static let pendingVisitsFile = "pending-visit-ends.json"
    private static let focusFile = "focus-until.json"

    var isQuiet: Bool { pet.quiet || focusUntil != nil }
    private var desktopPet: Pet {
        var dog = pet
        dog.quiet = isQuiet
        return dog
    }

    var pendingPostcardCount: Int {
        guard let client else { return 0 }
        return pendingVisitEnds.filter { $0.belongs(to: client) }.count
    }

    private var pendingVisitIDs: Set<String> {
        guard let client else { return [] }
        return Set(pendingVisitEnds.filter { $0.belongs(to: client) }.map(\.id))
    }
    private var lastRemoteOwnerName: String?
    private var lastRemoteDetails: DogDetails?
    private var chosenVisitScene: VisitActivity?
    private var deadline: Date?
    private var preview: Task<Void, Never>?
    private var poll: Timer?
    private var liveTimer: Task<Void, Never>?
    private var tossNonce: String?
    private var lastToss = 0
    private var clickAction: (() -> Void)?
    private var puppySetup: PuppySetup?
    var badge: ((Int) -> Void)?

    var server: String? { social.selected }
    var hasSharedRelay: Bool { bundledRelay != nil }
    private var bundledRelay: String? {
        (Bundle.main.object(forInfoDictionaryKey: "VirtualPetRelayURL") as? String).flatMap(Relay.canonical)
    }
    var account: Account? { server.flatMap { social.accounts[$0] } }
    var invite: String? {
        guard let server, let account, relayNeedsReconnect != server else { return nil }
        let invite = Invite(server: server, code: account.code)
        return inbox.liveSupported == true ? invite.webLink : invite.link
    }
    var offersLive: Bool { inbox.liveSupported == true }
    var ownerName: String { social.ownerName ?? "" }
    var friendRequests: [FriendRequest] { inbox.friendRequests ?? [] }
    var deliveries: [DogDelivery] { inbox.deliveries ?? [] }
    var deliveryOutbox: [SentDogDelivery] { inbox.deliveryOutbox ?? [] }
    var dogs: [SavedDog] { [SavedDog(id: roster.activeID, pet: pet)] + roster.otherDogs }

    func sendingDog(_ id: UUID?) -> SavedDog {
        if inbox.socialHistorySupported == true, let id, let dog = roster.dog(id: id, active: pet) { return dog }
        return SavedDog(id: roster.activeID, pet: pet)
    }

    var displayedScreens: [(id: UInt32, name: String)] {
        NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            return (number.uint32Value, screen.localizedName)
        }
    }
    var friendsBadgeCount: Int {
        incoming.count + friendRequests.filter(\.incoming).count + deliveries.filter { !$0.opened }.count
    }
    var dogFriends: [Friend] { inbox.friends.filter { $0.details?.breed != Breed.cat.rawValue } }
    private var relayDetails: DogDetails {
        DogDetails(pet: pet, supportsCats: inbox.catsSupported == true,
                   supportsExpandedBreeds: inbox.expandedBreedsSupported == true,
                   supportsBoxer: inbox.boxerSupported == true,
                   supportsDachshund: inbox.dachshundSupported == true,
                   supportsLargeDogs: inbox.largeDogsSupported == true,
                   supportsBlueHeelerMix: inbox.blueHeelerMixSupported == true,
                   supportsBorzoi: inbox.borzoiSupported == true,
                   supportsBorderCollie: inbox.borderCollieSupported == true)
    }
    private var relayAppearance: [String: Any] { relayAppearance(for: sendingDog(nil)) }

    private func relayAppearance(for dog: SavedDog) -> [String: Any] {
        let pet = dog.pet
        let details = DogDetails(pet: pet, supportsCats: inbox.catsSupported == true,
                                 supportsExpandedBreeds: inbox.expandedBreedsSupported == true,
                                 supportsBoxer: inbox.boxerSupported == true,
                                 supportsDachshund: inbox.dachshundSupported == true,
                                 supportsLargeDogs: inbox.largeDogsSupported == true,
                                 supportsBlueHeelerMix: inbox.blueHeelerMixSupported == true,
                                 supportsBorzoi: inbox.borzoiSupported == true,
                                 supportsBorderCollie: inbox.borderCollieSupported == true)
        var values: [String: Any] = [
            "social": pet.temperament.social, "playful": pet.temperament.playful,
            "coat": pet.coat, "stage": pet.stage, "breed": details.breed
        ]
        if pet.kind == .dog && pet.dogLook != .classic { values["dogLook"] = pet.dogLook.rawValue }
        if inbox.socialHistorySupported == true {
            values["dogID"] = dog.id.uuidString
            values["dogName"] = pet.name
        }
        return values
    }

    func tricksToShow(for dogID: UUID?) -> [Trick] {
        sendingDog(dogID).pet.masteredTricks.filter {
            $0 != .sit && $0 != .tailChase && (!$0.isCollectible || inbox.collectibleTricks == true)
        }
    }
    var canToss: Bool {
        guard !isQuiet, !resting, let playdate, playdate.status == "accepted" else { return false }
        return playdate.otherOnline && playdate.turnID == account?.id && !tossBusy
    }
    var isInVisit: Bool { playing != nil || liveVisit != nil || localPlaydate != nil }
    var canPlaySolo: Bool { !isQuiet && !desktop.isResting && !isInVisit && awayVisit == nil && soloPlay == nil }
    var incoming: [Visit] {
        inbox.visits.filter {
            $0.recipientID == account?.id && !pendingVisitIDs.contains($0.id) && ($0.status == "pending" || $0.status == "accepted" && !$0.isLegacyCatVisit)
        }
    }
    var outgoing: [Visit] {
        inbox.visits.filter { $0.senderID == account?.id && ["pending", "accepted"].contains($0.status) }
    }

    var awayVisit: Visit? { isInVisit ? nil : acceptedVisit(for: roster.activeID) }

    func acceptedVisit(for dogID: UUID) -> Visit? {
        guard inbox.visitCancellation == true, relayNeedsReconnect == nil else { return nil }
        return outgoing.first {
            $0.status == "accepted" && !$0.isLegacyCatVisit && roster.senderDogID(for: $0, active: pet) == dogID
        }
    }
    var postcards: [Visit] {
        inbox.visits.filter {
            ($0.senderID == account?.id || $0.recipientID == account?.id) && $0.status == "completed" && $0.sticker != nil
        }
    }

    init() {
        do {
            let (current, isNewDog) = try disk.readDogSave()
            shouldOfferFirstPuppySetup = isNewDog
            pet = current.pet
            social = current.social
            if let savedRoster = current.roster { roster = savedRoster }
            companionJournal = current.companion
            social.normalizeRelayAddresses()
        } catch {
            pet = Pet()
            social = SocialSettings()
            recoveryRequired = true
        }
        if pet.startingTraits == nil { pet.startingTraits = pet.traits }
        pet.assignSpecialtyIfNeeded()
        pendingVisitEnds = (try? disk.read([PendingVisitEnd].self, Self.pendingVisitsFile)) ?? []
        if let saved = try? disk.read(Date.self, Self.focusFile), saved > .now { focusUntil = saved }
        do {
            if let stored = try disk.read(CompanionCredentials.self, CompanionCredentials.fileName) {
                _ = try CompanionAPI.address(stored.origin.absoluteString, allowLoopbackHTTP: Self.allowsLocalCompanion)
                companionCredentials = stored
                companionStatus = "Connected to iPhone sync."
            }
        } catch {
            companionStatus = "Could not open iPhone sync on this Mac."
        }
    }

    func launch(openMenu: @escaping () -> Void) {
        clickAction = openMenu
        desktop.home.canvas.click = { [weak self] in self?.clickDog() }
        desktop.home.canvas.contextClick = openMenu
        desktop.onRestState = { [weak self] resting, waking in
            self?.resting = resting
            self?.waking = waking
            if resting { self?.clearReward() }
        }
        desktop.onHabit = { [weak self] habit in self?.notice(habit) }
        desktop.home.onSitWaitEnded = { [weak self] in
            if self?.pendingTrick == .sit { self?.clearReward() }
        }
        desktop.onSoloPlay = { [weak self] game in
            self?.soloPlay = game
            if game == nil { self?.walkEnding = false }
        }
        desktop.onWalkEnding = { [weak self] in self?.walkEnding = true }
        desktop.onToyOfferStatus = { [weak self] in self?.toyOfferStatus = $0 }
        desktop.onRoutineActivity = { [weak self] scene, receptive in
            self?.recordVisitActivity(scene, receptive: receptive)
        }
        desktop.onPlayPlacement = { [weak self] in self?.playPlacement = $0 }
        desktop.onDeskToy = { [weak self] toy in self?.deskToy = toy }
        save()
        scheduleFocusEnd()
        poll = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.resumeFocusIfExpired()
                await self?.refresh()
            }
        }
        companionPoll = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.syncCompanion() }
        }
        Task { await refresh() }
        Task { await syncCompanion() }
    }

    func displayChanged() {
        guard !recoveryRequired else { return }
        updateDesktop(moveToPerch: true)
    }

    func openFriends() async {
        if server == nil, let bundledRelay {
            await connect(bundledRelay)
        } else {
            await refresh()
        }
    }

    func rename(_ value: String) {
        let cleaned = Self.cleanedPetName(value)
        guard !cleaned.isEmpty else { note = "Choose a name for your dog."; return }
        guard cleaned != pet.name else { return }
        pet.name = cleaned
        save()
        note = "Meet \(pet.name)!"
        Task { await refresh() }
    }

    private static func cleanedPetName(_ value: String) -> String {
        String(String.UnicodeScalarView(value.trimmingCharacters(in: .whitespacesAndNewlines)
            .filter { !$0.isNewline && !$0.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) }
            .unicodeScalars.prefix(28)))
    }

    func editOwnerName() {
        let alert = NSAlert()
        alert.messageText = "Your name"
        alert.informativeText = "Your name is optional and appears next to your dog’s name for direct friends. Leave it blank to remove it."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        let input = LinkInput(frame: NSRect(x: 0, y: 0, width: 245, height: 22))
        input.stringValue = ownerName
        input.placeholderString = "Owner name"
        input.setAccessibilityLabel("Owner name")
        alert.accessoryView = input
        alert.window.initialFirstResponder = input
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { setOwnerName(input.stringValue) }
    }

    func setOwnerName(_ value: String) {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.unicodeScalars.count <= 40,
              cleaned.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }),
              !cleaned.contains(where: \.isNewline) else {
            network = "Use up to 40 printable characters for your name."
            return
        }
        guard cleaned != ownerName else { return }
        social.ownerName = cleaned
        save()
        Task { await refresh() }
    }

    func feed() {
        guard awayVisit == nil else { return }
        guard focusUntil == nil else {
            note = "End focus time before feeding \(pet.name)."
            return
        }
        desktop.comeHome()
        if isQuiet { wakeDog() }
        let mealTime = Date()
        pet.feed(at: mealTime)
        save(companionAction: CompanionOperation(kind: .feed, dogID: roster.activeID, at: mealTime))
        desktop.serveMeal()
        note = "Dinner is ready for \(pet.name)."
    }

    func cue(_ trick: Trick) {
        guard !isQuiet, !desktop.isResting else {
            note = "Let \(pet.name) rest, or choose Wake up first."
            return
        }
        guard soloPlay == nil, !aimingFetch, !isInVisit, awayVisit == nil else {
            note = "Finish the current activity before practicing a trick."
            return
        }
        guard pet.canPractice(trick) else { return }
        desktop.comeHome()
        clearReward()
        let learned = pet.mastered(trick)
        guard desktop.cue(trick, learned: learned) else { return }
        if trick == .sit {
            pendingTrick = .sit
            note = ""
        } else if learned {
            note = "\(pet.name) knows \(trick.label.lowercased())."
        } else {
            pendingTrick = trick
            note = "Give a treat to reward the attempt."
            startRewardWindow(45)
        }
    }

    func aimPlay(_ item: PlayPlacement, at landing: Double) {
        guard canPlaySolo else { return }
        desktop.aimPlay(item, at: landing)
    }

    func clearPlayPlacement() { desktop.clearPlayPlacement() }

    func completePlayPlacement(at landing: Double) {
        guard canPlaySolo else { return }
        switch playPlacement {
        case .ball: desktop.throwBall(at: landing)
        case .treat: desktop.hideTreat(at: landing)
        case nil: break
        }
    }

    func chaseCursor() {
        guard canPlaySolo else { return }
        desktop.chaseCursor()
    }

    func playTug() {
        guard canPlaySolo else { return }
        desktop.playTug()
    }

    func walkDog(automatic: Bool = false) {
        guard canPlaySolo else { return }
        walkEnding = false
        desktop.walkDog(automatic: automatic)
        note = automatic ? "\(pet.name) is taking a stroll."
            : "Move your cursor to lead \(pet.name). Pause at the grass to explore."
    }

    func petDog() {
        guard canPlaySolo, !aimingFetch else { return }
        desktop.react(.petting, "♥")
    }

    func giveBone() {
        guard canPlaySolo else { return }
        desktop.giveBone()
    }

    func giveToy(_ toy: DogToy) {
        guard canPlaySolo else { return }
        desktop.offerToy(toy)
    }

    func putToyAway() { desktop.putToyAway() }

    func endSoloPlay() { desktop.requestEndSoloPlay() }

    func reward() {
        guard !isQuiet, !desktop.isResting else { clearReward(); return }
        if pendingTrick == .sit {
            guard desktop.rewardSit() else { clearReward(); return }
            clearReward()
            if pet.mastered(.sit) {
                note = "Good dog!"
            } else {
                pet.reward(.sit)
                note = pet.mastered(.sit) ? "\(pet.name) learned to sit!" : "Good dog! One practice rewarded."
                save()
            }
            return
        }
        guard let deadline, Date() <= deadline else { clearReward(); return }
        let trick = pendingTrick
        let habit = pendingHabit
        clearReward()
        if let trick {
            pet.reward(trick)
            note = pet.mastered(trick) ? "\(pet.name) learned \(trick.label.lowercased())!" : "Good dog! One practice rewarded."
        } else if let habit {
            pet.reward(habit)
            note = "Good dog! \(pet.name) is more likely to do that again."
        } else {
            return
        }
        save()
        // Training can be rewarded while another game finishes without interrupting it.
        if soloPlay == nil && !aimingFetch && !isInVisit { desktop.react(.play, "♥") }
    }

    func wakeDog() {
        if focusUntil != nil { clearFocus() }
        if pet.quiet { toggleQuiet() }
        else { desktop.wakeFromNap() }
    }

    func toggleQuiet() {
        if focusUntil != nil { clearFocus(); return }
        pet.quiet.toggle()
        if pet.quiet { prepareForQuiet() }
        save()
    }

    func focus(for minutes: Int) {
        let deadline = Date().addingTimeInterval(Double(minutes) * 60)
        do {
            try disk.save(deadline, Self.focusFile, preservingPreviousSave: false)
        } catch {
            note = "Could not save focus time. \(error.localizedDescription)"
            return
        }
        focusUntil = deadline
        prepareForQuiet()
        scheduleFocusEnd()
        updateDesktop()
    }

    func clearFocus() {
        focusTimer?.cancel()
        focusTimer = nil
        focusUntil = nil
        do {
            try disk.save(Date.distantPast, Self.focusFile, preservingPreviousSave: false)
        } catch {
            note = "Could not clear the saved focus time. \(error.localizedDescription)"
        }
        updateDesktop()
    }

    private func prepareForQuiet() {
        clearReward()
        if playing != nil { endHostedVisit() }
        else { leavePlaydate() }
        if localPlaydate != nil { finishLocalPlaydate() }
    }

    private func scheduleFocusEnd() {
        focusTimer?.cancel()
        guard let focusUntil else { return }
        let seconds = max(0, focusUntil.timeIntervalSinceNow)
        focusTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.resumeFocusIfExpired()
        }
    }

    private func resumeFocusIfExpired() {
        if let focusUntil, focusUntil <= .now { clearFocus() }
    }

    var canChooseDisplay: Bool { !isInVisit && soloPlay == nil && !aimingFetch }

    func chooseDisplay(_ id: UInt32?) {
        guard canChooseDisplay, pet.display != id else { return }
        pet.display = id
        save()
    }

    func chooseDogGender(_ gender: DogGender?) {
        guard pet.dogGender != gender else { return }
        pet.dogGender = gender
        save()
    }

    func chooseDogLook(_ look: DogLook?) {
        guard pet.chosenDogLook != look else { return }
        pet.chosenDogLook = look
        save()
    }

    func customizeBed(_ bed: BedDecoration) {
        pet.chosenBed = bed.style.rawValue
        pet.chosenBedColor = bed.color.rawValue
        save()
    }

    func dressDog(_ wardrobe: DogWardrobe) {
        guard pet.kind == .dog else { return }
        pet.wearsSweater = wardrobe.sweater
        pet.wearsHat = wardrobe.hat
        pet.chosenOutfitColor = wardrobe.color.rawValue
        save()
    }

    func toggleBedtimeVisibility() {
        pet.hideBedtimePet = pet.showsBedtimePet
        save()
    }

    func setBarkSounds(_ enabled: Bool) {
        pet.barkSounds = enabled
        save()
    }

    func toggleWindowPerches() {
        pet.windowPerches = !pet.exploresWindows
        save()
    }

    func setSpontaneousCursorChase(_ enabled: Bool) {
        pet.spontaneousCursorChase = enabled
        save()
    }

    func favoriteHere() {
        guard let (value, display) = desktop.currentPerch() else { return }
        pet.perch = value
        pet.display = display
        save()
        note = "\(pet.name) will nap here."
    }

    func openInvite(_ link: String) {
        guard Invite(link) != nil else { return }
        inviteText = link
        showingFriends = true
        clickAction?()
        guard !recoveryRequired else { return }
        Task { [weak self] in
            guard let self else { return }
            for _ in 0..<40 {
                guard self.inviteText == link else { return }
                if !self.busy {
                    await self.add(link)
                    return
                }
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
    }

    func connect(_ input: String) async {
        guard let address = Relay.canonical(input) else {
            network = "Use an HTTPS relay address, or http://127.0.0.1:8765 for a local test."
            return
        }
        await run {
            _ = try await self.select(address)
            self.network = "Connected."
        }
        await synchronizeRelayBackup()
    }

    func configureFriendsRelay() {
        let alert = NSAlert()
        alert.messageText = "Friends relay"
        alert.informativeText = "Paste an HTTPS relay address or a friend's Pawalong invite link."
        alert.addButton(withTitle: "Connect")
        alert.addButton(withTitle: "Cancel")
        if let bundledRelay, server != bundledRelay {
            alert.addButton(withTitle: "Use Shared Relay")
        }
        let input = LinkInput(frame: NSRect(x: 0, y: 0, width: 245, height: 22))
        input.stringValue = server ?? ""
        alert.accessoryView = input.withPasteButton()
        alert.window.initialFirstResponder = input
        NSApp.activate(ignoringOtherApps: true)
        let choice = alert.runModal()
        if choice == .alertFirstButtonReturn {
            let text = input.stringValue
            Task {
                if Invite(text) != nil {
                    showingFriends = true
                    await add(text)
                } else {
                    await connect(text)
                }
            }
        } else if choice == .alertThirdButtonReturn, let bundledRelay {
            Task { await connect(bundledRelay) }
        }
    }

    func add(_ text: String) async {
        guard let invite = Invite(text) else { network = "Paste a Pawalong invite link."; return }
        await run {
            let previous = self.server == invite.server ? Set(self.inbox.friends.map(\.id)) : []
            let inbox = try await self.select(invite.server, inviteCode: invite.code)
            self.newFriendID = inbox.addedFriend ?? inbox.friends.first { !previous.contains($0.id) }?.id
            self.inviteText = ""
            self.network = "Friend added. You can send your first visit."
        }
        await synchronizeRelayBackup()
    }

    func copyInvite() {
        guard let invite else { return }
        network = PetClipboard.copy(invite) ? "Invite link copied." : "Couldn't copy the invite. Try again."
    }

    func pasteInvite() {
        guard let text = PetClipboard.text() else {
            network = "Copy a Pawalong invite link first."
            return
        }
        inviteText = text
    }

    func refresh() async {
        guard !syncingFriends, !busy, !relayBackupBusy, !recoveryRequired,
              let relay = client, relay.server != relayNeedsReconnect else { return }
        let generation = relayActionGeneration
        syncingFriends = true
        var refreshedDog: UUID?
        do {
            let dogID = roster.activeID
            let name = pet.name
            let ownerName = social.ownerName
            let details = relayDetails
            let needsProfile = dogID != lastRemoteDogID || name != lastRemoteName
                || details != lastRemoteDetails || ownerName != lastRemoteOwnerName
            let snapshot: Inbox
            if needsProfile {
                snapshot = try await updateProfile(on: relay, name: name, ownerName: ownerName, details: details, dogID: dogID)
            } else {
                snapshot = try await relay.request("inbox")
            }
            if canApplyRefresh(on: relay, generation: generation) {
                if needsProfile {
                    lastRemoteName = name
                    lastRemoteOwnerName = ownerName
                    lastRemoteDetails = details
                    lastRemoteDogID = dogID
                }
                apply(snapshot)
                refreshedDog = dogID
                if network.isEmpty || network.hasPrefix("Could") { network = "Connected." }
                await syncPendingVisits(on: relay, generation: generation)
                if canApplyRefresh(on: relay, generation: generation) { await presentDelivery(on: relay, generation: generation) }
            }
        } catch {
            if canApplyRefresh(on: relay, generation: generation) { reportRelayError(error) }
        }
        syncingFriends = false
        if canApplyRefresh(on: relay, generation: generation) {
            await synchronizeRelayBackup()
            if let refreshedDog, refreshedDog != roster.activeID {
                Task { [weak self] in await self?.refresh() }
            }
        }
    }

    private func canApplyRefresh(on relay: Relay, generation: Int) -> Bool {
        generation == relayActionGeneration && !busy && !recoveryRequired
            && client?.server == relay.server && client?.account?.id == relay.account?.id
    }

    func sendDelivery(to friend: Friend, id: String, note: String? = nil, dogID: UUID? = nil) async -> Bool {
        guard inbox.deliveriesSupported == true, !busy, !recoveryRequired, let relay = client else { return false }
        let message = note.map(DogDelivery.cleaned)
        guard message.map(DogDelivery.valid) ?? true else { return false }
        var sent = false
        await run {
            let dog = self.sendingDog(dogID)
            var values = self.relayAppearance(for: dog)
            values["id"] = id
            values["friend"] = friend.id
            if let message { values["note"] = message }
            let updated: Inbox = try await relay.request("deliveries", values)
            self.apply(updated)
            self.network = message == nil
                ? "Poke queued for \(friend.name). It expires after 15 minutes."
                : "Letter queued for \(friend.name)."
            sent = true
        }
        return sent
    }

    func openDelivery(_ delivery: DogDelivery, fromDesktop: Bool = false) {
        guard deliveries.contains(where: { $0.id == delivery.id }) else { return }
        if delivery.note != nil {
            readingLetter = delivery
            showingFriends = true
            if fromDesktop { clickAction?() }
        }
        desktop.sendCourierHome(delivery.id)
        if !delivery.opened { Task { await markDeliveryOpened(delivery.id) } }
    }

    func closeLetter() { readingLetter = nil }

    private func markDeliveryOpened(_ id: String) async {
        guard let relay = client else { return }
        for _ in 0..<50 {
            guard client?.server == relay.server, client?.account?.id == relay.account?.id else { return }
            if !busy { break }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        await run {
            let updated: Inbox = try await relay.request("deliveries/\(id)/open", [:])
            self.apply(updated)
        }
    }

    private func presentDelivery(on relay: Relay, generation: Int) async {
        guard readingLetter == nil, pendingTrick == nil, pendingHabit == nil, !isInVisit,
              desktop.canShowDelivery,
              let next = deliveries.last(where: { $0.canArrive && $0.dog.breed != Breed.cat.rawValue }) else { return }
        do {
            let reserve = inbox.socialHistorySupported == true
            let response: DeliveryClaim = try await relay.request(
                "deliveries/\(next.id)/arrive", reserve ? ["reserve": true] : [:])
            guard response.claimed, canApplyRefresh(on: relay, generation: generation),
                  readingLetter == nil, !isInVisit, desktop.canShowDelivery else { return }
            desktop.deliver(next, onArrival: { [weak self] in
                Task {
                    guard let self, self.client?.server == relay.server, self.client?.account?.id == relay.account?.id else { return }
                    if let token = response.claimToken { await self.markDeliveryArrived(next.id, token: token, on: relay) }
                    if next.note == nil { await self.markDeliveryOpened(next.id) }
                }
            }, open: { [weak self] in self?.openDelivery(next, fromDesktop: true) })
        } catch {
            if canApplyRefresh(on: relay, generation: generation),
               (error as? RelayFailure)?.rejectedRelay != nil { reportRelayError(error) }
        }
    }

    private func markDeliveryArrived(_ id: String, token: String, on relay: Relay) async {
        do {
            let _: Inbox = try await relay.request("deliveries/\(id)/delivered", ["claimToken": token])
        } catch {
            if client?.server == relay.server, client?.account?.id == relay.account?.id,
               (error as? RelayFailure)?.rejectedRelay != nil { reportRelayError(error) }
        }
    }

    func loadConnections(of friend: Friend) async {
        guard inbox.friendRequestsSupported == true, let relay = client else { return }
        await run {
            let connections: [FriendConnection] = try await relay.request("friends/\(friend.id)/connections")
            self.setConnections(connections, for: friend.id)
        }
    }

    private func setConnections(_ connections: [FriendConnection], for friendID: String) {
        friendConnections[friendID] = connections
    }

    func changeFriendRequest(_ action: FriendRequestAction, for id: String, name: String) async {
        guard inbox.friendRequestsSupported == true, let relay = client else { return }
        await run {
            let updated: Inbox = try await relay.request("friend-requests/\(id)/\(action.rawValue)", [:])
            self.apply(updated)
            switch action {
            case .send:
                if updated.friends.contains(where: { $0.id == id }) {
                    self.network = "You and \(name) are already friends."
                } else if self.friendRequests.contains(where: { $0.id == id && $0.incoming }) {
                    self.network = "\(name) already sent you a request."
                } else {
                    self.network = "Friend request sent to \(name)."
                }
            case .accept:
                self.newFriendID = updated.addedFriend
                self.network = "You and \(name) are friends."
            case .decline: self.network = "Request declined."
            case .cancel: self.network = "Request canceled."
            }
        }
    }

    private func recordVisitDog(_ dogID: UUID, for visitID: String) {
        roster.visitDogs[visitID] = dogID
    }

    func send(_ friend: Friend, trick: Trick?, dogID: UUID? = nil) async {
        guard friend.details?.breed != Breed.cat.rawValue, let relay = client else { return }
        await run {
            let dog = self.sendingDog(dogID)
            var values = self.relayAppearance(for: dog)
            values["friend"] = friend.id
            if let trick, self.tricksToShow(for: dog.id).contains(trick) { values["trick"] = trick.rawValue }
            let updated: Inbox = try await relay.request("visits", values)
            if let visit = updated.visits.first(where: {
                $0.senderID == relay.account?.id && $0.recipientID == friend.id && $0.status == "pending"
            }) {
                if self.roster.dog(id: dog.id, active: self.pet) != nil {
                    self.recordVisitDog(dog.id, for: visit.id)
                } else {
                    var deletedVisits = self.roster.deletedDogVisitIDs ?? []
                    deletedVisits.insert(visit.id)
                    self.roster.deletedDogVisitIDs = deletedVisits
                }
            }
            self.apply(updated, persist: true)
            if self.newFriendID == friend.id { self.newFriendID = nil }
            self.network = "Visit queued for \(friend.name)."
        }
    }

    func host(_ visit: Visit) async {
        guard !visit.isLegacyCatVisit, let relay = client, liveVisit == nil, localPlaydate == nil, awayVisit == nil,
              playing == nil || playing?.id == visit.id else { return }
        if visit.status == "accepted", let hostDogID = visit.recipientDogID, hostDogID != roster.activeID {
            network = "Switch to \(visit.recipientName) to resume this playdate."
            return
        }
        guard !isQuiet, !desktop.isResting else {
            network = "Choose Wake up before starting a playdate."
            return
        }
        let homeID = roster.activeID
        await run {
            if visit.status == "pending" {
                let updated: Inbox = try await relay.request("visits/\(visit.id)/accept", self.relayAppearance)
                self.apply(updated)
            }
            guard let active = self.incoming.first(where: { $0.id == visit.id && $0.status == "accepted" }) else {
                return
            }
            guard homeID == self.roster.activeID, self.localPlaydate == nil, self.awayVisit == nil else {
                self.network = "Visit accepted. Choose Resume when your dog is ready."
                return
            }
            guard !self.isQuiet, !self.desktop.isResting else {
                self.network = "Choose Wake up before welcoming \(active.senderName)."
                return
            }
            self.recordVisitDog(homeID, for: active.id)
            self.playing = active
            self.selectedActivity = nil
            self.chosenVisitScene = nil
            self.clearReward()
            let friend = self.inbox.friends.first { $0.id == active.senderID }
            self.desktop.greet(Playmate(visit: active), id: active.id, bond: friend?.bond ?? 0,
                               favorite: friend?.memory?.favorite, routine: self.social.routine(with: active.senderID))
            self.save()
            self.network = "\(active.senderName) is here!"
        }
    }

    func decline(_ visit: Visit) async {
        guard let relay = client else { return }
        await run {
            let updated: Inbox = try await relay.request("visits/\(visit.id)/decline", [:])
            self.apply(updated)
            self.network = "Visit declined."
        }
    }

    func cancelVisit(_ visit: Visit) async {
        guard let relay = client, inbox.visitCancellation == true else { return }
        await run {
            let path = "visits/\(visit.id)/cancel"
            let updated: Inbox
            do {
                updated = try await relay.request(path, [:])
            } catch let error as RelayFailure where error.status == 404 || error.status == 409 {
                let refreshed: Inbox = try await relay.request("inbox")
                if refreshed.visits.contains(where: { $0.id == visit.id && ["pending", "accepted"].contains($0.status) }) {
                    updated = try await relay.request(path, [:])
                } else {
                    updated = refreshed
                }
            }
            self.apply(updated)
            if self.pet.kind == .cat { self.desktop.comeHome() }
            if updated.visits.contains(where: { $0.id == visit.id && $0.status == "cancelled" }) {
                self.network = visit.status == "accepted" ? "Called \(visit.senderName) home." : "Visit request canceled."
            } else {
                self.network = "That visit already ended."
            }
        }
    }

    func showTrick() {
        guard let visit = playing, let trick = visit.showcase else { return }
        if isQuiet { wakeDog() }
        desktop.showTrick(trick)
        if pet.collect(trick) {
            save()
            network = "\(visit.senderName) showed \(pet.name) \(trick.label.lowercased()). It’s ready to practice in Care."
        }
    }

    private var canShareDogActivities: Bool {
        pet.kind == .dog && (localPlaydate != nil || playing.map { $0.breed != Breed.cat.rawValue } == true)
    }

    var availableVisitActivities: [VisitActivity] {
        VisitActivity.allCases.filter {
            (!$0.needsTwoDogs || canShareDogActivities)
                && ($0 != .fetch || liveVisit == nil || selectedActivity == .fetch)
        }
    }

    func choose(_ activity: VisitActivity) {
        guard activity != .fetch || liveVisit == nil, availableVisitActivities.contains(activity) else { return }
        let temperament: VisitTemperament
        if let localPlaydate {
            temperament = VisitTemperament(home: pet.temperament, guest: localPlaydate.companion,
                                           homeBreed: pet.appearance, bond: localPlaydate.bond)
        } else if let visit = playing {
            temperament = visitTemperament(for: visit)
        } else {
            return
        }
        guard !isQuiet, !desktop.isResting else {
            note = "Let the dogs finish resting, or choose Wake up."
            return
        }
        let warmedUp = selectedActivity == .space || selectedActivity == .sniff || selectedActivity == .nap
        selectedActivity = activity
        let receptive = temperament.isReceptive(afterWarmup: warmedUp)
        let scene = desktop.activity(activity, receptive: receptive)
        recordVisitActivity(scene, receptive: receptive)
    }

    private func recordVisitActivity(_ scene: VisitActivity, receptive: Bool) {
        let completed = scene == .play && !receptive ? nil : scene
        let message: String
        switch scene {
        case .space: message = "The dogs settle down side by side."
        case .sniff: message = "They take turns sniffing."
        case .play: message = receptive ? "They're having a good romp." : "One pup hangs back. Try sniffing or giving them space."
        case .tug: message = "They tug on the same rope."
        case .nap: message = "They curl up together on one big bed."
        case .fetch: message = "The dogs are playing fetch."
        }
        if var localPlaydate {
            if let completed {
                localPlaydate.activity = completed
                localPlaydate.receptive = receptive
            }
            localPlaydate.message = message
            self.localPlaydate = localPlaydate
        } else {
            chosenVisitScene = completed
            network = message
        }
    }

    func endHostedVisit(_ sticker: Sticker = .paw) {
        guard let visit = playing, queueVisitEnd(visit, sticker: sticker, scene: chosenVisitScene) else { return }
        stopLive()
        if isQuiet { desktop.clearVisit() } else { desktop.sendHome(sticker) }
        playing = nil
        selectedActivity = nil
        chosenVisitScene = nil
        syncVisitPresence()
        network = "\(visit.senderName) went home. Postcard queued."
        badge?(friendsBadgeCount)
    }

    func closeAcceptedVisit(_ visit: Visit) {
        guard !isInVisit, incoming.contains(where: { $0.id == visit.id && $0.status == "accepted" }),
              queueVisitEnd(visit, sticker: .paw, scene: nil) else { return }
        network = "\(visit.senderName)’s visit ended. Postcard queued."
        badge?(friendsBadgeCount)
    }

    private func queueVisitEnd(_ visit: Visit, sticker: Sticker, scene: VisitActivity?) -> Bool {
        guard let relay = client, let account = relay.account, visit.recipientID == account.id else { return false }
        let dogID = visit.recipientDogID ?? roster.visitDogs[visit.id] ?? roster.activeID
        let temperament = roster.dog(id: dogID, active: pet)?.pet.temperament
        let ending = PendingVisitEnd(id: visit.id, server: relay.server, accountID: account.id,
                                     dogID: dogID, friendID: visit.senderID, friendName: visit.senderName,
                                     sticker: sticker, scene: scene,
                                     social: temperament?.social ?? 0.5, playful: temperament?.playful ?? 0.5)
        pendingVisitEnds.removeAll { $0.id == ending.id && $0.belongs(to: relay) }
        pendingVisitEnds.append(ending)
        persistPendingVisits()
        Task { await refresh() }
        return true
    }

    private func persistPendingVisits() {
        do {
            try disk.save(pendingVisitEnds, Self.pendingVisitsFile, preservingPreviousSave: false)
        } catch {
            note = "Could not save the postcard queue. Keep Pawalong open to retry."
        }
    }

    private func syncPendingVisits(on relay: Relay, generation: Int) async {
        for ending in pendingVisitEnds.filter({ $0.belongs(to: relay) }).prefix(4) {
            guard canApplyRefresh(on: relay, generation: generation) else { return }
            do {
                let updated: Inbox = try await relay.request("visits/\(ending.id)/finish", ending.values)
                guard canApplyRefresh(on: relay, generation: generation) else { return }
                pendingVisitEnds.removeAll { $0.id == ending.id && $0.belongs(to: relay) }
                persistPendingVisits()
                if let scene = ending.scene { social.remember(scene, with: ending.friendID) }
                if roster.dog(id: ending.dogID, active: pet) != nil {
                    recordVisitDog(ending.dogID, for: ending.id)
                }
                apply(updated, persist: true)
                network = "Postcard sent for \(ending.friendName)’s visit."
            } catch let failure as RelayFailure where failure.status == 404 || failure.status == 409 {
                guard canApplyRefresh(on: relay, generation: generation) else { return }
                pendingVisitEnds.removeAll { $0.id == ending.id && $0.belongs(to: relay) }
                persistPendingVisits()
                network = "\(ending.friendName)’s visit closed before the postcard could sync."
            } catch {
                guard canApplyRefresh(on: relay, generation: generation) else { return }
                reportRelayError(error)
                return
            }
        }
    }

    func bond(with visit: Visit) -> Int { inbox.friends.first(where: { $0.id == visit.senderID })?.bond ?? 0 }

    private func visitTemperament(for visit: Visit) -> VisitTemperament {
        VisitTemperament(home: pet.temperament, guest: Playmate(visit: visit), homeBreed: pet.appearance,
                         bond: bond(with: visit))
    }

    func greeting(_ visit: Visit) -> String {
        if visitTemperament(for: visit).hangsBack { return "One pup is hanging back. A quiet hello might help." }
        if bond(with: visit) >= 4, let memory = inbox.friends.first(where: { $0.id == visit.senderID })?.memory {
            return memory.detail + "."
        }
        if bond(with: visit) >= 8 { return "They're already wagging at each other." }
        return "They're getting acquainted."
    }

    private var client: Relay? {
        guard let server, let account else { return nil }
        return Relay(server: server, account: account)
    }

    private func updateProfile(on relay: Relay, name: String, ownerName: String?, details: DogDetails,
                               dogID: UUID) async throws -> Inbox {
        var values: [String: Any] = ["name": name, "details": details.values, "dogID": dogID.uuidString]
        if let ownerName { values["ownerName"] = ownerName.isEmpty ? NSNull() as Any : ownerName }
        return try await relay.request("profile", values)
    }

    func reconnectRelay() async {
        guard let address = relayNeedsReconnect, !busy else { return }
        let alert = NSAlert()
        alert.messageText = "Create a new Friends account?"
        alert.informativeText = "This relay no longer recognizes your account. You can make a new invite and add your friends again. Your dog and its progress stay on this Mac."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Reconnect")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        await run {
            _ = try await self.select(address, replaceAccount: true)
            self.network = "Connected. Copy your new invite to add friends."
        }
    }

    private func select(_ address: String, inviteCode: String? = nil, replaceAccount: Bool = false) async throws -> Inbox {
        var configuration = social
        if configuration.accounts[address] == nil || replaceAccount {
            configuration.accounts[address] = try await Relay(server: address, account: nil)
                .request("profiles", ["name": pet.name, "dogID": roster.activeID.uuidString])
            if !replaceAccount {
                configuration.ownerName = social.ownerName
                try writeLocalDogSave(pet: pet, social: configuration, roster: roster)
                social = configuration
            }
        }
        let relay = Relay(server: address, account: configuration.accounts[address])
        let name = pet.name
        let dogID = roster.activeID
        let ownerName = social.ownerName
        var details = DogDetails(pet: pet)
        let latest: Inbox
        if let inviteCode {
            latest = try await relay.request("friends", ["code": inviteCode])
        } else {
            if pet.breed.requiresExpandedRelay || [.boxer, .dachshund].contains(pet.breed)
                || pet.breed.largeDogGait != nil || [.blueHeelerMix, .borderCollie].contains(pet.breed) {
                let capabilities: Inbox = try await relay.request("inbox")
                details = DogDetails(pet: pet, supportsCats: capabilities.catsSupported == true,
                                     supportsExpandedBreeds: capabilities.expandedBreedsSupported == true,
                                     supportsBoxer: capabilities.boxerSupported == true,
                                     supportsDachshund: capabilities.dachshundSupported == true,
                                     supportsLargeDogs: capabilities.largeDogsSupported == true,
                                     supportsBlueHeelerMix: capabilities.blueHeelerMixSupported == true,
                                     supportsBorzoi: capabilities.borzoiSupported == true,
                                     supportsBorderCollie: capabilities.borderCollieSupported == true)
            }
            latest = try await updateProfile(on: relay, name: name, ownerName: ownerName, details: details, dogID: dogID)
        }
        if social.selected != address || replaceAccount {
            leavePlaydate()
            newFriendID = nil
            friendConnections = [:]
            readingLetter = nil
            desktop.clearCourier()
            playing = nil
            if localPlaydate == nil {
                selectedActivity = nil
                desktop.clearVisit()
            }
        }
        configuration.selected = address
        configuration.ownerName = social.ownerName
        try writeLocalDogSave(pet: pet, social: configuration, roster: roster)
        social = configuration
        relayBackupStatus = ""
        relayNeedsReconnect = nil
        saveProblem = nil
        lastRemoteDogID = inviteCode == nil ? dogID : nil
        lastRemoteName = inviteCode == nil ? name : nil
        lastRemoteOwnerName = inviteCode == nil ? ownerName : nil
        lastRemoteDetails = inviteCode == nil ? details : nil
        apply(latest)
        return latest
    }

    private func apply(_ snapshot: Inbox, persist: Bool = false) {
        inbox = snapshot
        if let liveVisit, !snapshot.visits.contains(where: { $0.id == liveVisit.id && $0.status == "accepted" }) {
            if playing?.id != liveVisit.id { desktop.clearVisit() }
            stopLive()
        }
        if let playing, !incoming.contains(where: { $0.id == playing.id && $0.status == "accepted" }) {
            self.playing = nil
            selectedActivity = nil
            chosenVisitScene = nil
            if snapshot.visits.contains(where: { $0.id == playing.id && $0.status == "cancelled" }) {
                desktop.sendHome()
            } else {
                desktop.clearVisit()
            }
        }
        var updated = pet
        var updatedRoster = roster
        let visitsChanged = updatedRoster.applyVisits(snapshot.visits, accountID: account?.id, pet: &updated)
        if visitsChanged {
            roster = updatedRoster
            pet = updated
        }
        if visitsChanged || persist { save() }
        else { syncVisitPresence() }
        badge?(friendsBadgeCount)
    }

    private func run(_ action: () async throws -> Void) async {
        guard !busy, !recoveryRequired else { return }
        relayActionGeneration &+= 1
        busy = true
        defer { busy = false }
        do { try await action() }
        catch { reportRelayError(error) }
    }

    @discardableResult
    private func reportRelayError(_ error: Error) -> Bool {
        if let address = (error as? RelayFailure)?.rejectedRelay {
            relayNeedsReconnect = address
            syncVisitPresence()
            network = "The relay no longer recognizes your Friends account."
            return true
        }
        network = "Could not sync. \(error.localizedDescription)"
        return false
    }

    func retrySave() { save() }

    private func save(companionAction: CompanionOperation? = nil) {
        guard !recoveryRequired else { return }
        do {
            try writeLocalDogSave(pet: pet, social: social, roster: roster, companionAction: companionAction)
            saveProblem = nil
        } catch {
            saveProblem = "Could not save your pet. \(error.localizedDescription)"
        }
        updateDesktop()
    }

    private func updateDesktop(moveToPerch: Bool = false) {
        let visiting = awayVisit != nil
        if visiting && !desktop.isVisiting { clearReward() }
        desktop.update(with: desktopPet, moveToPerch: moveToPerch, visiting: visiting)
    }

    private func syncVisitPresence() {
        if desktop.isVisiting != (awayVisit != nil) { updateDesktop() }
    }

    private func clearReward() {
        let cancelSit = pendingTrick == .sit
        preview?.cancel()
        preview = nil
        deadline = nil
        pendingTrick = nil
        pendingHabit = nil
        if cancelSit { desktop.cancelSitWait() }
    }

    private func notice(_ habit: Habit) {
        guard pendingTrick == nil, !isInVisit else { return }
        clearReward()
        pendingHabit = habit
        startRewardWindow(24)
    }

    private func startRewardWindow(_ seconds: UInt64) {
        deadline = Date().addingTimeInterval(Double(seconds))
        preview = Task { [weak self] in
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.clearReward()
        }
    }

    private func clickDog() {
        if !isQuiet && !desktop.isResting && !isInVisit && pendingHabit == nil
            && pendingTrick == nil && soloPlay == nil && !aimingFetch && desktop.home.pose != .sit {
            cue(.come)
        }
        clickAction?()
    }
}

extension Controller {
    private struct CompanionLinkConflict: LocalizedError {
        let dogs: [String]
        var errorDescription: String? {
            let names = dogs.prefix(4).joined(separator: ", ") + (dogs.count > 4 ? ", and more" : "")
            return "The cloud save differs for \(names). This Mac’s dogs and progress are still saved locally."
        }
    }

    var companionConnected: Bool { companionCredentials != nil }
    var hasCompanionRecoveryCode: Bool { companionCredentials?.recoveryCode != nil }

    private static var allowsLocalCompanion: Bool {
        ProcessInfo.processInfo.environment["VIRTUALPET_SYNC_ALLOW_HTTP_LOOPBACK"] == "1"
    }

    private var configuredCompanionAddress: String {
        ProcessInfo.processInfo.environment["VIRTUALPET_SYNC_URL"]
            ?? Bundle.main.object(forInfoDictionaryKey: "VirtualPetSyncURL") as? String ?? ""
    }

    func configureCompanion(create: Bool) async {
        guard !companionConnected, !companionBusy, !recoveryRequired else { return }
        let alert = NSAlert()
        alert.messageText = create ? "Set up iPhone Sync" : "Connect to an existing account"
        alert.informativeText = create
            ? "Use the Pawalong website address. Your dogs and their history will be copied to your account and backed up on this Mac."
            : "Enter the Pawalong website address and your device link code or account recovery code. This Mac will check for conflicting saves before linking. Changes made here since disconnecting will sync when you reconnect to the same account."
        let address = NSTextField(string: configuredCompanionAddress)
        address.placeholderString = "https://your-pawalong.example"
        address.setAccessibilityLabel("Pawalong website address")
        let code = NSSecureTextField(string: "")
        code.placeholderString = "Device link code or recovery code"
        code.setAccessibilityLabel("Device link code or recovery code")
        let fields = NSStackView(views: create ? [address] : [address, code])
        fields.orientation = .vertical
        fields.distribution = .fillEqually
        fields.alignment = .leading
        fields.spacing = 6
        fields.frame.size = NSSize(width: 290, height: create ? 25 : 56)
        for field in fields.arrangedSubviews { field.widthAnchor.constraint(equalToConstant: 290).isActive = true }
        alert.accessoryView = fields
        alert.window.initialFirstResponder = address
        alert.addButton(withTitle: "Connect")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        companionBusy = true
        defer { companionBusy = false }
        do {
            let origin = try CompanionAPI.address(address.stringValue, allowLoopbackHTTP: Self.allowsLocalCompanion)
            let api = CompanionAPI(origin: origin)
            let account: CompanionAPI.Account
            var recovery: String?
            if create {
                account = try await api.createAccount()
                recovery = account.recoveryCode
            } else {
                let entered = code.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !entered.isEmpty else { throw CompanionAPI.Failure(message: "Enter a device link or recovery code.") }
                if entered.hasPrefix("vpr_") {
                    account = try await api.recover(entered)
                    recovery = entered
                } else {
                    account = try await api.redeem(entered)
                }
            }
            let remote = CompanionAPI(origin: origin, token: account.token)
            do {
                var accountID = account.accountID
                var remembered: CompanionJournal?
                if !create {
                    let cloud = try await remote.sync([], accountID: accountID)
                    guard let verifiedID = cloud.accountID else {
                        throw CompanionAPI.Failure(message: "This sync service could not verify the account. Update the service and try again.")
                    }
                    accountID = verifiedID
                    remembered = companionJournal.flatMap { $0.accountID == verifiedID && $0.origin == origin ? $0 : nil }
                    try checkCompanionLink(with: cloud, remembered: remembered)
                }
                let backup = "before-iphone-sync-\(UUID().uuidString).\(DogBackup.fileExtension)"
                try disk.save(DogBackup(pet: pet, social: social, roster: roster), backup)
                let credentials = CompanionCredentials(id: remembered?.sessionID ?? UUID(), origin: origin,
                                                       token: account.token, recoveryCode: recovery,
                                                       ownsInitialUpload: create, accountID: accountID)
                try disk.save(credentials, CompanionCredentials.fileName, preservingPreviousSave: false)
                companionCredentials = credentials
            } catch {
                try? await remote.revoke(accountID: account.accountID)
                throw error
            }
            companionStatus = "Connecting iPhone sync…"
            save()
            await syncCompanion()
            if create, let recovery { showCompanionRecoveryCode(recovery) }
        } catch let conflict as CompanionLinkConflict {
            showCompanionLinkConflict(conflict)
        } catch {
            companionStatus = "Could not connect iPhone sync. \(error.localizedDescription)"
        }
    }

    private func checkCompanionLink(with cloud: CompanionSnapshot, remembered: CompanionJournal?) throws {
        let local = try CompanionSnapshot(pet: pet, social: social, roster: roster)
        let conflicts = local.linkConflicts(with: cloud, remembered: remembered)
        guard conflicts.isEmpty else {
            throw CompanionLinkConflict(dogs: conflicts.compactMap { $0.pet["name"]?.text })
        }
    }

    private func showCompanionLinkConflict(_ conflict: CompanionLinkConflict) {
        companionStatus = "Link canceled. Your current dogs stay on this Mac."
        let alert = NSAlert()
        alert.messageText = "Keep your local save?"
        alert.informativeText = conflict.localizedDescription + " You can export a backup or use a different sync account."
        alert.addButton(withTitle: "Keep Dogs on This Mac")
        alert.addButton(withTitle: "Save a Backup…")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn { saveDogBackup() }
    }

    func reconnectCompanion() async {
        guard let credentials = companionCredentials, !companionBusy else { return }
        guard let accountID = companionJournal?.accountID ?? credentials.accountID else {
            companionStatus = "This Mac could not verify its original account. Your local save is intact."
            return
        }
        let alert = NSAlert()
        alert.messageText = "Reconnect iPhone Sync"
        alert.informativeText = "In Pawalong on your iPhone, create a fresh device link code. You can also enter your saved recovery code. Your saved changes will sync after reconnecting to the same account."
        let code = NSSecureTextField(string: "")
        code.placeholderString = "Device link code or recovery code"
        code.setAccessibilityLabel("Device link code or recovery code")
        code.frame = NSRect(x: 0, y: 0, width: 290, height: 25)
        alert.accessoryView = code
        alert.window.initialFirstResponder = code
        alert.addButton(withTitle: "Reconnect")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let entered = code.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !entered.isEmpty else { return }
        companionBusy = true
        defer { companionBusy = false }
        do {
            let api = CompanionAPI(origin: credentials.origin)
            let usingRecovery = entered.hasPrefix("vpr_")
            let account = try await (usingRecovery ? api.recover(entered, accountID: accountID)
                                                   : api.redeem(entered, accountID: accountID))
            let replacement = CompanionAPI(origin: credentials.origin, token: account.token)
            do {
                let verified = try await replacement.sync([], accountID: accountID)
                guard verified.accountID == accountID else {
                    throw CompanionAPI.Failure(message: "This code belongs to a different Pawalong account.")
                }
                try checkCompanionLink(with: verified, remembered: companionJournal)
                let refreshed = CompanionCredentials(id: credentials.id, origin: credentials.origin, token: account.token,
                                                     recoveryCode: usingRecovery ? entered : credentials.recoveryCode,
                                                     ownsInitialUpload: credentials.ownsInitialUpload, accountID: accountID)
                try disk.save(refreshed, CompanionCredentials.fileName, preservingPreviousSave: false)
                companionCredentials = refreshed
                companionNeedsReconnect = false
                companionStatus = "Connected to iPhone sync."
            } catch {
                try? await replacement.revoke(accountID: account.accountID)
                throw error
            }
            await syncCompanion()
        } catch let conflict as CompanionLinkConflict {
            showCompanionLinkConflict(conflict)
        } catch {
            companionStatus = "Could not reconnect iPhone sync. \(error.localizedDescription)"
        }
    }

    func copyCompanionRecoveryCode() {
        if let recovery = companionCredentials?.recoveryCode { showCompanionRecoveryCode(recovery) }
    }

    private func showCompanionRecoveryCode(_ code: String) {
        let alert = NSAlert()
        alert.messageText = "Save your Pawalong recovery code"
        alert.informativeText = "Save this code somewhere private. It signs in to your account if you lose access to your linked devices."
        alert.addButton(withTitle: "Copy Recovery Code")
        alert.addButton(withTitle: "Done")
        if alert.runModal() == .alertFirstButtonReturn { copyCompanionCode(code) }
    }

    func copyCompanionLink() async {
        guard let credentials = companionCredentials, !companionBusy else { return }
        companionBusy = true
        defer { companionBusy = false }
        await syncCompanion()
        guard companionJournal?.pending.isEmpty == true else {
            companionStatus = "Finish syncing your Mac’s changes before linking another device."
            return
        }
        do {
            let link = try await CompanionAPI(origin: credentials.origin, token: credentials.token)
                .createLink(accountID: credentials.accountID ?? companionJournal?.accountID)
            copyCompanionCode(link.code)
            let alert = NSAlert()
            alert.messageText = "Device link code copied"
            alert.informativeText = "Open \(credentials.origin.absoluteString) on your iPhone and paste the code into Link a device. The code expires shortly and works once."
            alert.addButton(withTitle: "Done")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        } catch {
            companionStatus = "Could not make a link code. \(error.localizedDescription)"
        }
    }

    private func copyCompanionCode(_ code: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
    }

    func openCompanionWebsite() {
        if let origin = companionCredentials?.origin { NSWorkspace.shared.open(origin) }
    }

    func disconnectCompanion() async {
        guard let credentials = companionCredentials, !companionBusy else { return }
        companionBusy = true
        defer { companionBusy = false }
        await syncCompanion()
        guard companionJournal?.pending.isEmpty != false else {
            companionStatus = "Your changes are saved on this Mac. Sync them before disconnecting."
            return
        }
        do {
            do {
                try await CompanionAPI(origin: credentials.origin, token: credentials.token)
                    .revoke(accountID: credentials.accountID ?? companionJournal?.accountID)
            }
            catch let error as CompanionAPI.Failure where error.status == 401 { }
            try FileManager.default.removeItem(at: disk.root.appendingPathComponent(CompanionCredentials.fileName))
            companionCredentials = nil
            companionNeedsReconnect = false
            companionStatus = "iPhone sync is disconnected. Your dogs are saved on this Mac."
            save()
        } catch {
            companionStatus = "Could not disconnect iPhone sync. \(error.localizedDescription)"
        }
    }

    func keepCompanionDogsLocal() {
        guard companionNeedsReconnect, companionConnected, !companionBusy, !recoveryRequired else { return }
        let alert = NSAlert()
        alert.messageText = "Keep your dogs on this Mac?"
        alert.informativeText = "Your dogs and their latest progress stay on this Mac. This removes the expired connection. You can enable sync again when you’re ready."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Keep Dogs on This Mac")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        do {
            try disk.save(DogSave(pet: pet, social: social, roster: roster, companion: companionJournal), DogSave.fileName)
            try FileManager.default.removeItem(at: disk.root.appendingPathComponent(CompanionCredentials.fileName))
            companionCredentials = nil
            companionNeedsReconnect = false
            saveProblem = nil
            companionStatus = "Your dogs are saved on this Mac."
        } catch {
            companionStatus = "Could not disconnect iPhone sync. \(error.localizedDescription)"
        }
    }

    private func writeLocalDogSave(pet: Pet, social: SocialSettings, roster: DogRoster,
                                   companionAction: CompanionOperation? = nil) throws {
        var state = DogSave(pet: pet, social: social, roster: roster)
        if let credentials = companionCredentials {
            let existing = companionJournal.flatMap { $0.sessionID == credentials.id ? $0 : nil }
            var journal = existing ?? CompanionJournal(sessionID: credentials.id, accountID: credentials.accountID)
            journal.origin = credentials.origin
            let snapshot = try CompanionSnapshot(pet: pet, social: social, roster: roster)
            try journal.record(snapshot, action: companionAction,
                               includeProfile: existing != nil || credentials.ownsInitialUpload)
            state.companion = journal
        } else {
            // Keep the last linked base so a later reconnect can distinguish local edits from stale values.
            state.companion = companionJournal
        }
        try disk.save(state, DogSave.fileName)
        companionJournal = state.companion
        scheduleCompanionSync()
    }

    private func scheduleCompanionSync() {
        guard companionCredentials != nil, companionScheduled == nil, companionJournal?.pending.isEmpty == false else { return }
        companionScheduled = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, !Task.isCancelled else { return }
            self.companionScheduled = nil
            await self.syncCompanion()
        }
    }

    func syncCompanion() async {
        guard let credentials = companionCredentials, let starting = companionJournal,
              starting.sessionID == credentials.id, !companionSyncing, !recoveryRequired,
              !companionNeedsReconnect, saveProblem == nil else { return }
        companionSyncing = true
        defer { companionSyncing = false }
        let sent = Array(starting.pending.prefix(20))
        do {
            let latest = try await CompanionAPI(origin: credentials.origin, token: credentials.token)
                .sync(sent, accountID: starting.accountID ?? credentials.accountID)
            guard companionCredentials == credentials, var journal = companionJournal,
                  journal.sessionID == credentials.id, !isInVisit, puppySetup == nil, saveProblem == nil else { return }
            if sent.isEmpty && journal.serverRevision == latest.revision {
                companionStatus = journal.pending.isEmpty ? "Synced with your linked devices." : "Sending saved changes…"
                return
            }
            let current = DogSave(pet: pet, social: social, roster: roster)
            if latest.deletedDogIDs?.isEmpty == false {
                try checkCompanionLink(with: latest, remembered: journal)
            }
            let remote = try journal.acknowledge(sent, latest: latest)
            var merged = try remote.mergedSave(current)
            guard let mergedRoster = merged.roster else { return }
            journal.setBaseline(try CompanionSnapshot(pet: merged.pet, social: merged.social, roster: mergedRoster))
            merged.companion = journal
            try disk.save(merged, DogSave.fileName)
            let changedDog = roster.activeID != mergedRoster.activeID
            let changedBreed = pet.breed != merged.pet.breed
            let nowQuiet = !pet.quiet && merged.pet.quiet
            pet = merged.pet
            roster = mergedRoster
            social = merged.social
            companionJournal = journal
            companionStatus = journal.pending.isEmpty ? "Synced with your linked devices." : "Sending saved changes…"
            if nowQuiet { prepareForQuiet() }
            if changedDog || changedBreed { clearReward() }
            updateDesktop(moveToPerch: changedDog || changedBreed)
            scheduleCompanionSync()
        } catch let conflict as CompanionLinkConflict {
            companionNeedsReconnect = true
            companionStatus = "Sync paused. \(conflict.localizedDescription) Choose Keep Dogs on This Mac to continue locally."
        } catch {
            if companionCredentials == credentials {
                if let status = (error as? CompanionAPI.Failure)?.status, status == 401 || status == 409 {
                    companionNeedsReconnect = true
                    companionStatus = "Reconnect iPhone Sync. Your changes are saved on this Mac."
                } else {
                    companionStatus = "Sync paused. Your dogs are saved on this Mac. \(error.localizedDescription)"
                }
            }
        }
    }
}

extension Controller {
    var canManageDogs: Bool { !recoveryRequired && !isInVisit }
    var localPlaymates: [SavedDog] {
        guard pet.kind == .dog else { return [] }
        return roster.otherDogs.filter { $0.id != roster.activeID && $0.pet.kind == .dog && acceptedVisit(for: $0.id) == nil }
    }

    @discardableResult
    func startLocalPlaydate(with id: UUID) -> Bool {
        guard canManageDogs, awayVisit == nil, let guest = localPlaymates.first(where: { $0.id == id }) else { return false }
        let companion = Playmate(pet: guest.pet)
        let friendship = roster.friendship(with: id)
        let temperament = VisitTemperament(home: pet.temperament, guest: companion,
                                           homeBreed: pet.appearance, bond: friendship.bond)
        let message: String
        if temperament.hangsBack {
            message = "One pup is hanging back. A quiet hello might help."
        } else if friendship.bond >= 4 {
            message = "They’re already wagging at each other."
        } else {
            message = "\(guest.pet.name) is here to play."
        }
        let visit = LocalPlaydate(guest: guest, companion: companion, bond: friendship.bond, message: message)
        guard !isQuiet, !desktop.isResting else {
            note = "Choose Wake up before starting a playdate."
            return false
        }
        guard desktop.greet(companion, id: visit.id.uuidString, bond: friendship.bond,
                            favorite: friendship.routine.favorite?.relayActivity,
                            routine: friendship.routine.favorite, wardrobe: guest.pet.wardrobe) else {
            note = "Your dogs need an active display to start a playdate."
            return false
        }
        clearReward()
        localPlaydate = visit
        selectedActivity = nil
        note = ""
        return true
    }

    func finishLocalPlaydate() {
        guard let visit = localPlaydate else { return }
        localPlaydate = nil
        selectedActivity = nil
        if isQuiet { desktop.clearVisit() } else { desktop.sendHome() }

        if let activity = visit.activity {
            var updatedPet = pet
            var updatedRoster = roster
            if updatedRoster.recordPlaydate(id: visit.id, guestID: visit.guest.id, activity: activity,
                                           receptive: visit.receptive, host: &updatedPet) {
                pet = updatedPet
                roster = updatedRoster
            }
        }
        note = "\(visit.guest.pet.name) is heading back."
        save()
    }

    func chooseFirstPuppy() {
        guard canManageDogs, pet.canChooseStartingBreed else { return }
        showPuppySetup(.firstPuppy(pet), namesInUse: otherDogNames)
    }

    func editDogProfile() {
        guard canManageDogs, pet.kind == .dog else { return }
        showPuppySetup(.edit(pet), namesInUse: otherDogNames)
    }

    private func showPuppySetup(_ mode: PuppySetup.Mode, namesInUse: [String]) {
        if let puppySetup {
            puppySetup.show()
            return
        }
        let dogID = roster.activeID
        puppySetup = PuppySetup(mode, namesInUse: namesInUse) { [weak self] draft in
            guard let self else { return false }
            guard self.canManageDogs else {
                self.showDogSetupMessage("Try again in a moment or after the current visit ends.")
                return false
            }
            switch mode {
            case .adoption:
                return self.adoptPuppy(draft)
            case .firstPuppy:
                guard self.roster.activeID == dogID, self.pet.canChooseStartingBreed else {
                    self.showDogSetupMessage("Reopen dog setup from the menu for the active dog.")
                    return false
                }
                return self.applyDogProfile(draft, firstPuppy: true)
            case .edit:
                guard self.roster.activeID == dogID, self.pet.kind == .dog else {
                    self.showDogSetupMessage("Reopen Edit Dog from the menu for the active dog.")
                    return false
                }
                return self.applyDogProfile(draft, firstPuppy: false)
            }
        } onClose: { [weak self] in
            self?.puppySetup = nil
        }
        puppySetup?.show()
    }

    private func showDogSetupMessage(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Dog setup is unavailable right now"
        alert.informativeText = message
        alert.runModal()
    }

    private func applyDogProfile(_ selection: Pet, firstPuppy: Bool) -> Bool {
        var dog = pet
        let name = Self.cleanedPetName(selection.name)
        if !name.isEmpty { dog.name = name }
        dog.chosenBreed = selection.chosenBreed
        dog.dogGender = selection.dogGender
        dog.chosenDogLook = selection.chosenDogLook
        dog.needsBreedChoice = false
        return saveAndShowDog(dog, roster: roster, message: firstPuppy ? "Meet \(dog.name)!" : "Saved \(dog.name)’s details.",
                              resetDesktop: firstPuppy || dog.breed != pet.breed)
    }

    private var otherDogNames: [String] { roster.otherDogs.map(\.pet.name) }

    func chooseNewDog() {
        guard canManageDogs else { return }
        showPuppySetup(.adoption(pet.breed), namesInUse: otherDogNames + [pet.name])
    }

    private func adoptPuppy(_ draft: Pet) -> Bool {
        var dog = draft
        let cleaned = Self.cleanedPetName(dog.name)
        dog.name = cleaned.isEmpty ? PuppyNames.suggestion(excluding: otherDogNames + [pet.name]) : cleaned
        dog.adoptedAt = .now
        dog.startingTraits = dog.traits
        dog.assignSpecialtyIfNeeded()
        var updatedRoster = roster
        updatedRoster.activate(SavedDog(id: UUID(), pet: dog), replacing: pet)
        return saveAndShowDog(dog, roster: updatedRoster, message: "Meet \(dog.name)!")
    }

    func switchDog(to id: UUID) {
        guard canManageDogs, let dog = roster.otherDogs.first(where: { $0.id == id }) else { return }
        var updatedRoster = roster
        updatedRoster.activate(dog, replacing: pet)
        saveAndShowDog(dog.pet, roster: updatedRoster, message: "Welcome back, \(dog.pet.name)!")
    }

    func deleteDog(id: UUID) {
        guard canManageDogs, acceptedVisit(for: id) == nil else { return }
        if let puppySetup {
            puppySetup.show()
            return
        }
        let activeID = roster.activeID
        let deletingActive = id == activeID
        guard let dog = deletingActive ? pet : roster.otherDogs.first(where: { $0.id == id })?.pet else { return }
        let needsNewPuppy = deletingActive && roster.otherDogs.isEmpty
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Delete \(dog.name)?"
        let duplicate = dogs.contains { $0.id != id && $0.pet.name == dog.name && $0.pet.breed == dog.breed }
        let label = duplicate ? "\(dog.breed.name) · \(dog.age) · \(id.uuidString.suffix(4))" : "\(dog.breed.name) · \(dog.age)"
        alert.informativeText = "\(label)\nThis removes \(dog.name)’s profile and progress from your current save."
        if companionConnected { alert.informativeText += " This deletes the dog on your linked devices, too." }
        if roster.memories?.contains(where: { $0.homeID == id || $0.guestID == id }) == true {
            alert.informativeText += " Shared scrapbook entries with \(dog.name) will also be removed."
        }
        if needsNewPuppy { alert.informativeText += " Puppy setup will open next." }
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Delete Dog").hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn, canManageDogs, roster.activeID == activeID,
              acceptedVisit(for: id) == nil else { return }

        var updatedRoster = roster
        guard let next = updatedRoster.removeDog(id: id, activePet: pet),
              saveAndShowDog(next, roster: updatedRoster, message: "Deleted \(dog.name).",
                             resetDesktop: deletingActive) else { return }
        if needsNewPuppy { chooseFirstPuppy() }
    }

    func restartDogGrowth() {
        guard canManageDogs, pet.experience > 0 else { return }
        let dogID = roster.activeID
        let alert = NSAlert()
        alert.messageText = "Start over as a puppy?"
        alert.informativeText = "\(pet.name) will go back to the puppy stage and grow up again. Their tricks, bond, and personality are kept. You can undo this from My Dogs."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Start Over")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn, canManageDogs, roster.activeID == dogID else { return }
        var puppy = pet
        puppy.restartGrowth()
        saveAndShowDog(puppy, roster: roster, message: "\(puppy.name) is a puppy again.")
    }

    func undoDogGrowthReset() {
        guard canManageDogs, pet.experienceBeforeReset != nil else { return }
        var restored = pet
        restored.undoGrowthReset()
        saveAndShowDog(restored, roster: roster, message: "\(restored.name)’s growth was restored.")
    }

    @discardableResult
    private func saveAndShowDog(_ dog: Pet, roster updatedRoster: DogRoster, message: String,
                                resetDesktop: Bool = true) -> Bool {
        do {
            try writeLocalDogSave(pet: dog, social: social, roster: updatedRoster)
        } catch {
            reportBackupError(error)
            return false
        }
        pet = dog
        roster = updatedRoster
        saveProblem = nil
        if resetDesktop {
            clearReward()
            desktop.clearVisit()
            showingFriends = false
        }
        updateDesktop(moveToPerch: resetDesktop)
        note = message
        Task { await refresh() }
        return true
    }
}

extension Controller {
    private var previousBackup: URL { disk.root.appendingPathComponent("before-restore.virtualpet") }
    var canUndoRestore: Bool { FileManager.default.fileExists(atPath: previousBackup.path) }

    func saveDogBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.virtualPetBackup]
        let name = pet.name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let fileName = roster.otherDogs.isEmpty ? name : "All-Dogs"
        panel.nameFieldStringValue = "Pawalong-\(fileName).\(DogBackup.fileExtension)"
        panel.message = "This private backup includes all your dogs and relay accounts."
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard response == .OK, let self, let url = panel.url else { return }
            do {
                try DogBackup(pet: self.pet, social: self.social, roster: self.roster).write(to: url)
                self.showingFriends = false
                self.note = "Backup saved."
            } catch {
                self.reportBackupError(error)
            }
        }
    }

    func copyDogRestoreLink() {
        do {
            let link = try DogBackup(pet: pet).restoreLink()
            showingFriends = false
            note = PetClipboard.copy(link.absoluteString) ? "Restore link copied. It includes \(pet.name) and their progress."
                : "Couldn't copy the restore link. Try again."
        } catch {
            reportBackupError(error)
        }
    }

    func chooseDogBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.virtualPetBackup]
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            if response == .OK, let url = panel.url { self?.openDogBackupFile(url) }
        }
    }

    func pasteDogRestoreLink() {
        let alert = NSAlert()
        alert.messageText = "Restore a pet from a link"
        alert.informativeText = "Paste your Pawalong restore link or backup code."
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Cancel")
        let input = LinkInput(frame: NSRect(x: 0, y: 0, width: 245, height: 22))
        input.placeholderString = "virtualpet://restore?code=…"
        if let clipboard = PetClipboard.text(),
           let url = URL(string: clipboard), DogBackup.isRestoreLink(url) {
            input.stringValue = clipboard
        }
        alert.accessoryView = input.withPasteButton()
        alert.window.initialFirstResponder = input
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { openDogBackupLink(input.stringValue) }
    }

    func undoDogRestore() { openDogBackupFile(previousBackup) }

    func startFreshAfterRecovery() {
        guard recoveryRequired else { return }
        let alert = NSAlert()
        alert.messageText = "Start with a new pet?"
        alert.informativeText = "Your old save will stay in the app's data folder."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Start Fresh")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        do {
            let puppy = Pet(name: PuppyNames.suggestion(), adoptedAt: .now, needsBreedChoice: true)
            try installRestoredSave(DogBackup(pet: puppy))
            note = "Meet \(pet.name)!"
            chooseFirstPuppy()
        } catch {
            reportBackupError(error)
        }
    }

    func openDogBackupFile(_ url: URL) {
        do { try confirmDogRestore(DogBackup.read(from: url)) }
        catch { reportBackupError(error) }
    }

    func openDogBackupLink(_ link: String) {
        do { try confirmDogRestore(DogBackup.readLink(link)) }
        catch { reportBackupError(error) }
    }

    private func confirmDogRestore(_ backup: DogBackup) throws {
        let alert = NSAlert()
        alert.messageText = backup.roster == nil ? "Restore \(backup.pet.name)?" : "Restore your dogs?"
        let date = backup.savedAt.formatted(date: .abbreviated, time: .shortened)
        let local = recoveryRequired ? "Your old save will stay in the app's data folder." :
            "Your current dogs will be saved under Undo Last Restore."
        let scope = backup.roster == nil ? "This replaces your active dog." : "This replaces your list of dogs."
        let accounts = backup.social == nil ? "" : " This file also restores the saved relay accounts."
        alert.informativeText = "Use the save from \(date). \(scope) \(local)\(accounts)"
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Restore")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        try installRestoredSave(backup)
    }

    private func installRestoredSave(_ backup: DogBackup) throws {
        guard !companionConnected || recoveryRequired else {
            throw CompanionAPI.Failure(message: "Disconnect iPhone Sync before restoring a local backup.")
        }
        guard !busy, !relayBackupBusy, !tossBusy else {
            throw RelayFailure(error: "A playdate, backup, or relay change is syncing. Try restoring again in a moment.")
        }
        var restored = backup.pet
        if restored.startingTraits == nil { restored.startingTraits = restored.traits }
        restored.assignSpecialtyIfNeeded()
        var configuration = backup.social ?? social
        configuration.normalizeRelayAddresses()
        var restoredRoster = backup.roster ?? roster
        if backup.roster == nil { restoredRoster.adoptRestoredIdentity(replacing: pet, with: restored) }
        let state = DogSave(pet: restored, social: configuration, roster: restoredRoster)
        if recoveryRequired {
            if companionConnected {
                // Preserve account access privately while keeping a recovered save local until the owner reconnects.
                let session = disk.root.appendingPathComponent(CompanionCredentials.fileName)
                let archived = disk.root.appendingPathComponent("before-recovery-sync-\(UUID().uuidString).json")
                try FileManager.default.moveItem(at: session, to: archived)
                companionCredentials = nil
                companionJournal = nil
                companionNeedsReconnect = false
            }
            try disk.recoverDogSave(state)
        } else {
            try disk.save(DogBackup(pet: pet, social: social, roster: roster), previousBackup.lastPathComponent)
            try disk.save(state, DogSave.fileName)
        }
        leavePlaydate()
        desktop.comeHome()
        desktop.clearVisit()
        desktop.clearCourier()
        clearReward()
        pet = restored
        roster = restoredRoster
        social = configuration
        companionJournal = nil
        recoveryRequired = false
        relayBackupStatus = ""
        relayNeedsReconnect = nil
        saveProblem = nil
        relayActionGeneration &+= 1
        lastRemoteName = nil
        lastRemoteDogID = nil
        lastRemoteOwnerName = nil
        lastRemoteDetails = nil
        playing = nil
        localPlaydate = nil
        selectedActivity = nil
        newFriendID = nil
        inbox = .empty
        readingLetter = nil
        friendConnections = [:]
        network = ""
        inviteText = ""
        showingFriends = false
        note = "\(pet.name) was restored."
        badge?(0)
        updateDesktop(moveToPerch: true)
        Task { await refresh() }
    }

    private func reportBackupError(_ error: Error) {
        let alert = NSAlert(error: error)
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

extension Controller {
    func joinPlaydate(_ visit: Visit) async {
        guard !visit.isLegacyCatVisit, let relay = client, liveVisit == nil, localPlaydate == nil,
              playing == nil || playing?.id == visit.id else { return }
        guard !isQuiet, !desktop.isResting else {
            network = "Choose Wake up before starting a playdate."
            return
        }
        let homeID = roster.activeID
        let visitor = visit.senderID == relay.account?.id
        let participantID = visitor ? roster.senderDogID(for: visit, active: pet) : visit.recipientDogID
        if let participantID, participantID != homeID {
            network = "Switch to \(visitor ? visit.senderName : visit.recipientName) to join."
            return
        }
        await run {
            let room: Playdate = try await relay.request("visits/\(visit.id)/live/join", self.relayAppearance)
            guard room.status == "accepted" else {
                self.network = "That visit has ended."
                return
            }
            if room.partner.breed == Breed.cat.rawValue {
                let _: Playdate? = try? await relay.request("visits/\(visit.id)/live/leave", [:])
                self.network = "This playdate needs two dogs."
                return
            }
            guard homeID == self.roster.activeID, self.localPlaydate == nil, !self.isQuiet, !self.desktop.isResting else {
                let _: Playdate? = try? await relay.request("visits/\(visit.id)/live/leave", [:])
                self.network = "Choose Wake up before starting a playdate."
                return
            }
            self.clearReward()
            self.liveVisit = visit
            if self.desktop.isVisiting { self.updateDesktop(moveToPerch: true) }
            self.lastToss = room.sequence
            let otherID = visit.senderID == self.account?.id ? visit.recipientID : visit.senderID
            let friend = self.inbox.friends.first { $0.id == otherID }
            self.desktop.cancelVisitRoutine()
            if self.selectedActivity == .fetch { self.selectedActivity = nil }
            self.desktop.greet(room.partner, id: visit.id, bond: friend?.bond ?? 0, favorite: friend?.memory?.favorite)
            self.apply(room, visitID: visit.id)
            self.network = ""
            self.liveTimer = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_100_000_000)
                    guard !Task.isCancelled else { return }
                    await self?.pollPlaydate(visit.id, relay: relay)
                }
            }
        }
    }

    func tossBall() async {
        guard canToss, let visit = liveVisit, let relay = client else { return }
        tossBusy = true
        defer { tossBusy = false }
        let nonce = tossNonce ?? UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
        tossNonce = nonce
        do {
            let room: Playdate = try await relay.request("visits/\(visit.id)/live/toss", ["nonce": nonce])
            tossNonce = nil
            apply(room, visitID: visit.id)
        } catch {
            if error is RelayFailure { tossNonce = nil }
            if reportRelayError(error) {
                if playing?.id != visit.id { desktop.clearVisit() }
                stopLive()
            } else { liveMessage = "The toss could not sync. Try again on your turn." }
        }
    }

    func leavePlaydate() {
        guard let visit = liveVisit else { return }
        let relay = client
        if playing?.id != visit.id { desktop.clearVisit() }
        stopLive()
        Task {
            let _: Playdate? = try? await relay?.request("visits/\(visit.id)/live/leave", [:])
        }
    }

    private func pollPlaydate(_ id: String, relay: Relay) async {
        guard liveVisit?.id == id else { return }
        do {
            let room: Playdate = try await relay.request("visits/\(id)/live/poll", [:])
            apply(room, visitID: id)
        } catch {
            guard liveVisit?.id == id else { return }
            if (error as? RelayFailure)?.rejectedRelay != nil {
                if playing?.id != id { desktop.clearVisit() }
                reportRelayError(error)
                stopLive()
            } else {
                liveMessage = "Reconnecting to the playdate…"
            }
        }
    }

    private func apply(_ room: Playdate, visitID: String) {
        guard let visit = liveVisit, visit.id == visitID, room.sequence >= lastToss else { return }
        guard room.status == "accepted" else {
            if playing?.id != visitID { desktop.clearVisit() }
            stopLive()
            Task { await refresh() }
            return
        }
        playdate = room
        let newEvents = room.events.filter { $0.sequence > lastToss }.sorted { $0.sequence < $1.sequence }
        for event in newEvents {
            guard event.sequence > lastToss else { continue }
            desktop.toss(fromHome: event.who == account?.id, sequence: event.sequence)
            if event.who == account?.id { tossNonce = nil }
            lastToss = event.sequence
        }
        if !newEvents.isEmpty, playing?.id == visitID {
            selectedActivity = .fetch
            chosenVisitScene = .fetch
        }
        if room.otherOnline {
            liveMessage = room.turnID == account?.id ? "Your turn to toss the ball." : "Waiting for your friend's toss."
        } else {
            liveMessage = "Waiting for your friend to join."
        }
    }

    private func stopLive() {
        liveTimer?.cancel()
        liveTimer = nil
        liveVisit = nil
        playdate = nil
        tossNonce = nil
        liveMessage = ""
        syncVisitPresence()
    }
}

extension Controller {
    private var relayBackupKey: String? {
        guard let server, let account else { return nil }
        return server + "/" + account.id
    }

    var dailyRelayBackups: Bool {
        guard let key = relayBackupKey else { return false }
        return social.relayBackups?[key]?.enabled == true
    }

    var relayBackupSummary: String {
        if !relayBackupStatus.isEmpty { return relayBackupStatus }
        guard let key = relayBackupKey else { return "Connect to a relay to back up your dogs." }
        if social.relayBackups?[key]?.deletePending == true { return "Waiting to delete relay backups." }
        guard dailyRelayBackups else { return "Daily relay backups are off." }
        if let date = social.relayBackups?[key]?.lastSavedAt {
            return "Last backup: " + date.formatted(date: .abbreviated, time: .shortened)
        }
        return "Waiting for the first relay backup."
    }

    func openAutomaticBackups() {
        do {
            try FileManager.default.createDirectory(at: disk.automaticBackups, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            NSWorkspace.shared.open(disk.automaticBackups)
        } catch { reportBackupError(error) }
    }

    private func storeBackupPreference(_ preference: RelayBackupPreference, key: String) {
        var preferences = social.relayBackups ?? [:]
        preferences[key] = preference
        social.relayBackups = preferences
        save()
    }

    private func askToEnableRelayBackups() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Back up your dogs each day?"
        alert.informativeText = "Save all your dogs, traits, training, and progress to \(server ?? "your relay") while Pawalong is open and connected. The relay keeps up to 30 snapshots. Only your relay account and the relay operator can read them. Relay passwords and letters are excluded. Restoring always asks first. You can turn this off and delete relay backups in Settings → Backup."
        alert.addButton(withTitle: "Enable Daily Backups")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    func setDailyRelayBackups(_ enabled: Bool) {
        guard !busy, !relayBackupBusy, !recoveryRequired, let key = relayBackupKey,
              inbox.backupsSupported == true, enabled != dailyRelayBackups else { return }
        var preference = social.relayBackups?[key] ?? RelayBackupPreference()
        if enabled {
            guard askToEnableRelayBackups(), relayBackupKey == key else { return }
            preference.enabled = true
            preference.deletePending = false
        } else {
            let alert = NSAlert()
            alert.messageText = "Turn off daily relay backups?"
            alert.informativeText = "This also deletes the snapshots stored on your relay when it next connects. Your local dogs and backup files stay on this Mac. Any copies previously exported by the relay operator are separate."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Turn Off and Delete")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertSecondButtonReturn, relayBackupKey == key else { return }
            preference.enabled = false
            preference.deletePending = true
            preference.lastDailyDay = nil
            preference.lastSavedAt = nil
        }
        relayBackupStatus = ""
        storeBackupPreference(preference, key: key)
        Task { await synchronizeRelayBackup() }
    }

    func backUpDogsNow() async { await synchronizeRelayBackup(manual: true) }

    private func synchronizeRelayBackup(manual: Bool = false) async {
        guard !busy, !relayBackupBusy, !recoveryRequired, saveProblem == nil,
              inbox.backupsSupported == true, let relay = client, let key = relayBackupKey,
              relay.server != relayNeedsReconnect else { return }
        // Also protects the nested AppKit modal run loop against another timer-triggered upload.
        relayBackupBusy = true
        defer { relayBackupBusy = false }
        var preference: RelayBackupPreference
        if let previous = social.relayBackups?[key] {
            preference = previous
        } else {
            // Ask once per account; an update never silently uploads an existing local save.
            preference = RelayBackupPreference(enabled: askToEnableRelayBackups())
            guard relayBackupKey == key else { return }
            storeBackupPreference(preference, key: key)
            guard saveProblem == nil else { return }
        }
        if !preference.enabled && preference.deletePending != true { return }
        if preference.enabled && !manual && preference.lastDailyDay == BackupDay.key() { return }
        do {
            if preference.deletePending == true {
                let result: RelayBackupDeletion = try await relay.request("backups/delete", [:])
                guard relayBackupKey == key, result.deleted else { return }
                preference.deletePending = false
                storeBackupPreference(preference, key: key)
                relayBackupStatus = "Relay backups deleted."
                return
            }
            // Omit SocialSettings, which contains relay account credentials.
            let snapshot = DogBackup(pet: pet, roster: roster)
            let stored: RelaySnapshot = try await relay.request("backups", snapshot.relayValues(manual: manual, includesRecentHistory: inbox.socialHistorySupported == true))
            guard relayBackupKey == key else { return }
            preference.lastSavedAt = stored.date
            if !manual { preference.lastDailyDay = BackupDay.key(stored.date) }
            storeBackupPreference(preference, key: key)
            relayBackupStatus = "Last backup: " + stored.date.formatted(date: .abbreviated, time: .shortened)
        } catch {
            if relayBackupKey == key { relayBackupStatus = "Backup pending: " + error.localizedDescription }
        }
    }

    func restoreRelayBackup() async {
        guard !busy, !relayBackupBusy, !recoveryRequired, let relay = client, let key = relayBackupKey else { return }
        relayBackupBusy = true
        do {
            let list: RelaySnapshotList = try await relay.request("backups")
            guard relayBackupKey == key else { relayBackupBusy = false; return }
            guard !list.snapshots.isEmpty else {
                relayBackupStatus = "No relay backups yet."
                relayBackupBusy = false
                return
            }
            let alert = NSAlert()
            alert.messageText = "Choose a dog backup"
            alert.informativeText = "Choose a dated snapshot. You can review the date before replacing your dogs."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Review Restore")
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 340, height: 26))
            for (index, snapshot) in list.snapshots.enumerated() {
                picker.addItem(withTitle: "\(index + 1). " + snapshot.date.formatted(date: .abbreviated, time: .standard)
                    + " · \(snapshot.dogCount) " + (snapshot.dogCount == 1 ? "dog" : "dogs"))
            }
            alert.accessoryView = picker
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertSecondButtonReturn else { relayBackupBusy = false; return }
            let selected = list.snapshots[picker.indexOfSelectedItem]
            let downloaded: RelaySnapshotDownload = try await relay.request("backups/" + selected.id)
            guard relayBackupKey == key else { relayBackupBusy = false; return }
            let backup = try downloaded.backup.validatedRelayBackup()
            relayBackupBusy = false
            try confirmDogRestore(backup)
        } catch {
            relayBackupBusy = false
            reportBackupError(error)
        }
    }
}
