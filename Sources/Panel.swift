import AppKit
import SwiftUI

private let ink = Color(red: 0.17, green: 0.25, blue: 0.22)
private let forest = Color(red: 0.16, green: 0.34, blue: 0.28)
private let clay = Color(red: 0.64, green: 0.34, blue: 0.22)
private let cream = Color(red: 0.985, green: 0.965, blue: 0.92)
private let paper = Color(red: 1, green: 0.99, blue: 0.965)
private let rule = forest.opacity(0.17)
private let moss = Color(red: 0.91, green: 0.94, blue: 0.88)

private enum PanelPage: Hashable {
    case care, play, friends, customize, dogs, scrapbook
}

@MainActor
struct CarePanel: View {
    @ObservedObject var app: Controller
    let checkForUpdates: (() -> Void)?
    let closePanel: () -> Void
    @State private var dogPage: PanelPage = .care
    @State private var name = ""
    @State private var landing = 0.65
    @State private var tricksExpanded = false
    @State private var inviteExpanded: Bool?
    @State private var browsingFriendsOf: String?
    @State private var writingTo: Friend?
    @State private var draft = ""
    @State private var draftID = ""
    @State private var draftDogID: UUID?
    @State private var senderDogID: UUID?
    @State private var scrapbookDogID: UUID?
    @State private var sendAttempted = false
    @State private var mailExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var editingLetter: Bool

    var body: some View {
        Group {
            if app.recoveryRequired { saveRecovery }
            else {
                ZStack {
                    let hasOverlay = app.readingLetter != nil || writingTo != nil
                    petPanel
                        .allowsHitTesting(!hasOverlay)
                        .accessibilityHidden(hasOverlay)
                    if let letter = app.readingLetter, let note = letter.note {
                        letterOverlay { readLetter(letter, note: note) }
                    } else if let friend = writingTo {
                        letterOverlay { writeLetter(to: friend) }
                    }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: app.readingLetter?.id)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: writingTo?.id)
            }
        }
        .frame(width: 356, height: 434)
        .foregroundStyle(ink)
        .background(cream)
        .preferredColorScheme(.light)
        .onChange(of: app.dogs.map(\.id)) { ids in
            if let senderDogID, !ids.contains(senderDogID) { self.senderDogID = nil }
            if let scrapbookDogID, !ids.contains(scrapbookDogID) { self.scrapbookDogID = nil }
        }
    }

    private var saveRecovery: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                section("Your pet’s save needs recovery")
                Spacer(minLength: 4)
                closeButton
            }
            Text("Pawalong couldn’t read your save. Restore a backup or start fresh. Your old save will be kept.")
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
            button("Open Automatic Backups…", icon: "folder") { app.openAutomaticBackups() }
            button("Restore from File…", icon: "doc", primary: true) { app.chooseDogBackup() }
            button("Restore from Link…", icon: "link") { app.pasteDogRestoreLink() }
            if app.canUndoRestore {
                button("Restore previous pet…", icon: "arrow.uturn.backward") { app.undoDogRestore() }
            }
            button("Start Fresh…", icon: nil) { app.startFreshAfterRecovery() }
            Spacer()
            button("Quit Pawalong", icon: nil) { NSApp.terminate(nil) }
        }
        .padding(19)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var page: PanelPage { app.showingFriends ? .friends : dogPage }

    private func open(_ destination: PanelPage) {
        if destination == .friends {
            app.showingFriends = true
            Task { await app.openFriends() }
        } else {
            dogPage = destination
            app.showingFriends = false
            if destination == .customize { name = app.pet.name }
        }
    }

    private var petPanel: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 19)
                .padding(.top, 18)
                .padding(.bottom, 13)
            Group {
                switch page {
                case .customize: subpageNavigation("Customize")
                case .dogs: subpageNavigation("My Dogs")
                case .scrapbook: subpageNavigation("Scrapbook")
                default: tabs
                }
            }
            .padding(.horizontal, 19)
            .padding(.bottom, 12)
            if let problem = app.saveProblem {
                HStack(alignment: .top) {
                    Text(problem)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(clay)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    button("Retry save", icon: "arrow.clockwise") { app.retrySave() }
                }
                .padding(.horizontal, 19)
                .padding(.bottom, 5)
            }
            if let visit = app.awayVisit { awayVisitBanner(visit) }
            else if app.isInVisit { activeVisitBanner }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch page {
                    case .care: care
                    case .play: play
                    case .friends: friends
                    case .customize: customize
                    case .dogs: dogsPage
                    case .scrapbook: scrapbook
                    }
                    if page != .friends && app.saveProblem == nil && !app.note.isEmpty && app.pendingTrick == nil {
                        Text(app.note)
                            .font(.system(size: 11))
                            .foregroundStyle(forest)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 19)
                .padding(.top, 2)
                .padding(.bottom, 15)
            }
            .id(page)
            if app.pendingTrick != nil || app.pendingHabit != nil || app.soloPlay != nil {
                activeActions
            }
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            Button { open(.dogs) } label: {
                VStack(spacing: 0) {
                    decorPreview(.idle, width: 66, height: 46)
                    Label("My Dogs", systemImage: "chevron.down")
                        .font(.system(size: 9, weight: .medium))
                        .labelStyle(.titleAndIcon)
                        .padding(.bottom, 4)
                }
                .background(moss, in: RoundedRectangle(cornerRadius: 13))
                .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(rule) }
            }
            .buttonStyle(.plain)
            .help("Switch dogs, adopt, or start a playdate")
            .accessibilityLabel("My Dogs")
            VStack(alignment: .leading, spacing: 4) {
                Text(app.pet.name)
                    .font(.system(size: 27, weight: .regular, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .accessibilityAddTraits(.isHeader)
                Text("\(app.pet.breed.name) · \(app.pet.age)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(forest)
                    .lineLimit(2)
                if app.pet.adoptedAt != nil {
                    TimelineView(.periodic(from: .now, by: 60)) { timeline in
                        if let adoption = app.pet.adoptionLabel(at: timeline.date) {
                            Text(adoption)
                                .font(.system(size: 11))
                                .foregroundStyle(forest)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            Spacer(minLength: 2)
            HStack(spacing: 4) {
                settings
                closeButton
            }
        }
    }

    private var closeButton: some View {
        Button(action: closePanel) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 28, height: 28)
                .background(forest.opacity(0.10), in: Circle())
        }
        .buttonStyle(.plain)
        .help("Close panel")
        .accessibilityLabel("Close panel")
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            tab("Care", icon: "heart", destination: .care)
            tab("Play", icon: "tennisball", destination: .play)
            tab("Friends", icon: "person.2", destination: .friends, count: app.friendsBadgeCount)
        }
        .padding(4)
        .background(forest.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
    }

    private func tab(_ label: String, icon: String, destination: PanelPage, count: Int = 0) -> some View {
        let selected = page == destination
        return Button { open(destination) } label: {
            HStack(spacing: 5) {
                Label(label, systemImage: icon)
                if count > 0 {
                    Text(count > 99 ? "99+" : "\(count)")
                        .font(.system(size: 9, weight: .semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .foregroundStyle(paper)
                        .background(forest, in: Capsule())
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 31)
            .background(selected ? paper : .clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count > 0 ? "\(label), \(count) notifications" : label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var care: some View {
        Group {
            card {
                if app.pet.canChooseStartingBreed {
                    firstPuppySetupButton
                    Divider()
                }
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    let hunger = app.pet.hunger(at: timeline.date)
                    HStack {
                        section("Fullness")
                        Spacer()
                        Text(hunger >= 0.62 ? "Hungry" : hunger >= 0.24 ? "Ready for a snack" : "Fed")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(hunger >= 0.62 ? clay : forest)
                    }
                    ProgressView(value: 1 - hunger)
                        .tint(hunger >= 0.62 ? clay : forest)
                        .accessibilityLabel("Fullness")
                }
                HStack(spacing: 8) {
                    quickAction("Feed", icon: "fork.knife", primary: true) { app.feed() }
                        .disabled(app.focusUntil != nil || app.awayVisit != nil)
                        .help(app.awayVisit != nil ? "Call your dog home before feeding" : "End focus time to feed your dog")
                    quickAction(app.waking ? "Waking up…" : app.isQuiet || app.resting ? "Wake up" : "Bedtime",
                                icon: app.isQuiet || app.resting ? "sun.max" : "moon") {
                        if app.isQuiet || app.resting { app.wakeDog() } else { app.toggleQuiet() }
                    }
                    .disabled(app.waking || app.awayVisit != nil)
                }
                .padding(.top, 3)
                HStack {
                    focusControl
                    Spacer(minLength: 4)
                    button("Pet", icon: "heart") { app.petDog() }
                        .disabled(!app.canPlaySolo || app.aimingFetch)
                }
            }
            card {
                HStack {
                    section("Bond")
                    Spacer()
                    Text(app.pet.ownerBond, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(forest)
                        .monospacedDigit()
                }
                ProgressView(value: app.pet.ownerBond)
                    .tint(forest)
                    .accessibilityLabel("Bond with you")
                Text(app.pet.temperament.labels.joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundStyle(forest)
                    .fixedSize(horizontal: false, vertical: true)
            }
            card {
                HStack(spacing: 9) {
                    Button { open(.customize) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "paintbrush")
                                .font(.system(size: 13, weight: .medium))
                                .frame(width: 28, height: 28)
                                .background(moss, in: RoundedRectangle(cornerRadius: 8))
                            Text("Customize").font(.system(size: 13, weight: .semibold))
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(forest)
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Customize")
                    .accessibilityHint("Change name, look, bed, or outfits")
                    Spacer(minLength: 3)
                    button("Scrapbook", icon: "book.closed") { open(.scrapbook) }
                }
            }
        }
    }

    private var firstPuppySetupButton: some View {
        button("Set Up Puppy…", icon: "pawprint", primary: true) {
            closePanel()
            Task { @MainActor in app.chooseFirstPuppy() }
        }
            .disabled(!app.canManageDogs)
    }

    private var focusControl: some View {
        Group {
            if let until = app.focusUntil {
                button("Focus until \(until.formatted(date: .omitted, time: .shortened))", icon: "moon.circle") {
                    app.clearFocus()
                }
                .help("End focus time")
                .accessibilityHint("Ends focus time")
            } else {
                Menu("Focus time") {
                    Button("30 minutes") { app.focus(for: 30) }
                    Button("1 hour") { app.focus(for: 60) }
                    Button("Until I wake my dog") { if !app.isQuiet { app.toggleQuiet() } }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .font(.system(size: 11))
                .disabled(app.isQuiet)
            }
        }
    }

    private var dogsPage: some View {
        Group {
            if app.isInVisit {
                Text("End the playdate before switching, adopting, or deleting a dog.")
                    .font(.system(size: 11))
                    .foregroundStyle(forest)
            }
            ForEach(app.dogs) { dog in
                let active = dog.id == app.roster.activeID
                let visit = active ? app.awayVisit : app.acceptedVisit(for: dog.id)
                card {
                    HStack(spacing: 10) {
                        decorPreview(.idle, width: 70, height: 55, for: dog.pet)
                            .background(moss, in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 3) {
                            section(dog.pet.name)
                            Text(dogDetail(dog))
                                .font(.system(size: 11))
                                .foregroundStyle(forest)
                            if let visit {
                                Label("Visiting \(visit.recipientName)", systemImage: "door.left.hand.open")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(forest)
                            } else if active {
                                Label("On your desktop", systemImage: "checkmark")
                                    .font(.system(size: 10, weight: .medium))
                            }
                        }
                        Spacer(minLength: 3)
                        Menu {
                            if dog.id == app.roster.activeID {
                                Button("Edit Dog…") {
                                    closePanel()
                                    Task { @MainActor in app.editDogProfile() }
                                }
                                if app.pet.experience > 0 {
                                    Button("Start Over as a Puppy…") { app.restartDogGrowth() }
                                }
                                if app.pet.experienceBeforeReset != nil {
                                    Button("Undo Growth Reset") { app.undoDogGrowthReset() }
                                }
                            } else {
                                Button("Switch to this dog") { app.switchDog(to: dog.id) }
                                Button("Start playdate together") {
                                    if app.startLocalPlaydate(with: dog.id) { open(.play) }
                                }
                                .disabled(app.isQuiet || app.resting || app.awayVisit != nil || visit != nil)
                            }
                            Divider()
                            Button("Delete this dog…", role: .destructive) {
                                closePanel()
                                Task { @MainActor in app.deleteDog(id: dog.id) }
                            }
                            .disabled(visit != nil)
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .disabled(!app.canManageDogs)
                        .accessibilityLabel("Actions for \(dog.pet.name), \(dogDetail(dog))")
                    }
                }
            }
            HStack {
                button("Adopt a Dog…", icon: "plus", primary: true) {
                    closePanel()
                    Task { @MainActor in app.chooseNewDog() }
                }
                .disabled(!app.canManageDogs)
                button("Scrapbook", icon: "book.closed") { open(.scrapbook) }
            }
        }
    }

    private func dogDetail(_ dog: SavedDog) -> String {
        let duplicate = app.dogs.contains { $0.id != dog.id && $0.pet.name == dog.pet.name && $0.pet.breed == dog.pet.breed }
        let identifier = duplicate ? " · \(dog.id.uuidString.suffix(4))" : ""
        return "\(dog.pet.breed.name) · \(dog.pet.age)" + identifier
    }

    private func awayVisitBanner(_ visit: Visit) -> some View {
        HStack(spacing: 6) {
            Label("\(app.pet.name) is visiting \(visit.recipientName)", systemImage: "pawprint")
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(2)
            Spacer(minLength: 2)
            recallButton(visit)
        }
        .padding(.horizontal, 19)
        .padding(.vertical, 7)
        .background(moss)
    }

    private func recallButton(_ visit: Visit) -> some View {
        button("Call home", icon: "house") {
            app.showingFriends = true
            Task { await app.cancelVisit(visit) }
        }
        .disabled(app.busy)
        .accessibilityLabel("Call \(visit.senderName) home")
    }

    private var activeVisitBanner: some View {
        let remote = app.playing ?? app.liveVisit
        let remoteName = remote.map { $0.senderID == app.account?.id ? $0.recipientName : $0.senderName }
        let partner = app.localPlaydate?.guest.pet.name ?? remoteName ?? "a friend"
        return HStack(spacing: 6) {
            Button {
                open(.play)
            } label: {
                Label("\(app.pet.name) & \(partner)", systemImage: "pawprint")
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens playdate controls")
            Spacer(minLength: 2)
            if app.resting {
                button(app.waking ? "Waking…" : "Wake", icon: "sun.max") { app.wakeDog() }
                    .disabled(app.waking)
            }
            if let visit = app.liveVisit, visit.senderID == app.account?.id, app.inbox.visitCancellation == true {
                recallButton(visit)
            } else {
                button("End", icon: "stop.circle") {
                    if app.localPlaydate != nil { app.finishLocalPlaydate() }
                    else if app.playing != nil { app.endHostedVisit() }
                    else { app.leavePlaydate() }
                }
                .accessibilityLabel("End playdate")
            }
        }
        .padding(.horizontal, 19)
        .padding(.vertical, 7)
        .background(moss)
    }

    private var scrapbook: some View {
        let local = (app.roster.memories ?? []).filter {
            scrapbookDogID == nil || $0.homeID == scrapbookDogID || $0.guestID == scrapbookDogID
        }
        let remote = app.postcards.filter {
            scrapbookDogID == nil || $0.senderDogID == scrapbookDogID || $0.recipientDogID == scrapbookDogID
        }
        return Group {
            Picker("Dog", selection: $scrapbookDogID) {
                Text("All dogs").tag(nil as UUID?)
                ForEach(app.dogs) { dog in Text("\(dog.pet.name) · \(dogDetail(dog))").tag(Optional(dog.id)) }
            }
            .font(.system(size: 11))
            if local.isEmpty && remote.isEmpty {
                Text("Playdates and postcards will appear here.")
                    .font(.system(size: 11))
                    .foregroundStyle(forest)
            }
            ForEach(local) { memory in
                card {
                    HStack(spacing: 2) {
                        scrapbookPortrait(memory.home)
                        scrapbookPortrait(memory.guest)
                        Spacer()
                        Text(memory.date, format: .dateTime.month().day().year())
                            .font(.system(size: 10))
                            .foregroundStyle(forest)
                    }
                    section("\(memory.home.name) & \(memory.guest.name)")
                    HStack {
                        Text(memory.activity.label)
                        if let favorite = app.roster.friendship(between: memory.homeID, and: memory.guestID).routine.favorite {
                            Spacer()
                            Label("Favorite: \(favorite.label)", systemImage: "heart.fill")
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(forest)
                }
            }
            ForEach(remote.prefix(30)) { visit in
                card {
                    HStack {
                        scrapbookPortrait(Playmate(visit: visit))
                        if let date = visit.date {
                            Spacer()
                            Text(date, format: .dateTime.month().day().year()).font(.system(size: 10))
                        }
                    }
                    Text(postcardText(visit)).font(.system(size: 12, weight: .medium))
                }
            }
        }
    }

    private func postcardText(_ visit: Visit) -> String {
        let action = { () -> String in
            switch visit.scene {
            case .tug: return "played tug with"
            case .nap: return "napped with"
            case .fetch: return "played fetch with"
            default: return visit.playedFetch == true ? "played fetch with"
                : visit.activity == .play ? "played with" : "visited"
            }
        }()
        if visit.senderDogID == nil {
            let friend = visit.senderID == app.account?.id ? visit.recipientName : visit.senderName
            return "\(visit.sticker?.icon ?? "") Playdate with \(friend)."
        }
        return "\(visit.sticker?.icon ?? "") \(visit.senderName) \(action) \(visit.recipientName)."
    }

    private func scrapbookPortrait(_ dog: Playmate) -> some View {
        Canvas { graphics, size in
            graphics.withCGContext { context in
                let breed = dog.breed.flatMap(Breed.init(rawValue:)) ?? .mixed
                PuppyArt.draw(in: context, rect: CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4),
                              coat: dog.coat, stage: dog.stage, pose: .idle, facing: 1, time: 1,
                              phase: 0.5, visitor: false, breed: breed, dogLook: dog.dogLook ?? .classic)
            }
        }
        .frame(width: 59, height: 43)
        .background(moss, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityLabel(dog.name)
    }

    private var play: some View {
        Group {
            if app.liveVisit != nil {
                card {
                    section("Live playdate games")
                    liveControls
                }
            } else if let visit = app.localPlaydate {
                localPlaydateCard(visit)
            } else if let visit = app.playing {
                visitCard(visit)
            } else {
                soloPlay
            }
            if app.pet.kind == .dog && !app.isInVisit { toys }
            card {
                DisclosureGroup(isExpanded: $tricksExpanded) {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(app.pet.availableTricks) { trick in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(trick.label).font(.system(size: 12, weight: .semibold))
                                    Text(app.pet.mastered(trick) ? "Learned" : "\(app.pet.progress(trick)) of 3 practices")
                                        .font(.system(size: 11)).foregroundStyle(forest)
                                }
                                Spacer()
                                button(app.pet.mastered(trick) ? "Cue" : "Practice",
                                       icon: trick == .sit ? "pawprint" : trick == .come ? "hand.wave" : "arrow.clockwise") { app.cue(trick) }
                                    .accessibilityLabel("\(app.pet.mastered(trick) ? "Cue" : "Practice") \(trick.label)")
                                    .disabled(!app.canPlaySolo || app.aimingFetch)
                            }
                        }
                        let collected = app.pet.availableTricks.filter(\.isCollectible).count
                        Text("\(collected) of \(Trick.collectible.count) specialty tricks found. Watch a visitor show a trick to discover more.")
                            .font(.system(size: 11))
                            .foregroundStyle(forest)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 8)
                } label: {
                    section("Trick book")
                }
            }
            card {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 5) {
                        let learned = Habit.allCases.filter { app.pet.habitRewards($0) > 0 }
                        if learned.isEmpty {
                            Text("Reward things your dog does on \(app.pet.possessivePronoun) own to see them more often.")
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            ForEach(learned) { habit in
                                Label(habit.name(for: app.pet.kind), systemImage: "heart")
                            }
                        }
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(forest)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
                } label: {
                    section("Habits")
                }
            }
        }
    }

    private func subpageNavigation(_ title: String) -> some View {
        HStack(spacing: 8) {
            button("Care", icon: "chevron.left") { open(.care) }
                .accessibilityLabel("Back to Care")
            section(title)
            Spacer()
        }
        .frame(minHeight: 39)
    }

    private var customize: some View {
        Group {
            card {
                section("Your dog")
                HStack {
                    TextField("Pet name", text: $name)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(saveName)
                    button("Save name", icon: nil) { saveName() }
                        .disabled(name == app.pet.name)
                }
                if app.pet.canChooseStartingBreed { firstPuppySetupButton }
                appearanceChoices
            }
            customization
        }
        .onChange(of: app.pet.name) { name = $0 }
    }

    private var appearanceChoices: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Gender")
                Spacer(minLength: 5)
                Picker("Gender", selection: Binding(get: { app.pet.dogGender }, set: { app.chooseDogGender($0) })) {
                    Text("Unspecified").tag(nil as DogGender?)
                    ForEach(DogGender.allCases, id: \.self) { gender in
                        Text(gender.label).tag(Optional(gender))
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            HStack {
                Text("Look")
                Spacer(minLength: 5)
                Picker("Look", selection: Binding(get: { app.pet.chosenDogLook }, set: { app.chooseDogLook($0) })) {
                    Text("Automatic").tag(nil as DogLook?)
                    ForEach(DogLook.allCases, id: \.self) { look in
                        Text(look.label).tag(Optional(look))
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
        .font(.system(size: 11, weight: .medium))
    }

    private var customization: some View {
        Group {
            card {
                DisclosureGroup {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Picker("Style", selection: bedChoice(\.style)) {
                                ForEach(BedStyle.allCases) { Text($0.label).tag($0) }
                            }
                            Picker("Color", selection: bedChoice(\.color)) { colorChoices }
                        }
                        decorPreview(.sleep)
                    }
                    .font(.system(size: 11))
                    .padding(.top, 7)
                } label: {
                    section("Bed")
                }
            }
            card {
                DisclosureGroup {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Toggle("Knit sweater", isOn: clothingChoice(\.sweater))
                            Toggle("Pom-pom hat", isOn: clothingChoice(\.hat))
                            Picker("Color", selection: clothingChoice(\.color)) { colorChoices }
                                .disabled(!app.pet.wardrobe.sweater && !app.pet.wardrobe.hat)
                        }
                        decorPreview(.idle)
                    }
                    .font(.system(size: 11))
                    .padding(.top, 7)
                } label: {
                    section("Outfits")
                }
            }
        }
    }

    private var colorChoices: some View {
        ForEach(DecorColor.allCases) { Text($0.label).tag($0) }
    }

    private func bedChoice<Value>(_ key: WritableKeyPath<BedDecoration, Value>) -> Binding<Value> {
        Binding(get: { app.pet.bedroom[keyPath: key] }, set: { value in
            var bed = app.pet.bedroom
            bed[keyPath: key] = value
            app.customizeBed(bed)
        })
    }

    private func clothingChoice<Value>(_ key: WritableKeyPath<DogWardrobe, Value>) -> Binding<Value> {
        Binding(get: { app.pet.wardrobe[keyPath: key] }, set: { value in
            var wardrobe = app.pet.wardrobe
            wardrobe[keyPath: key] = value
            app.dressDog(wardrobe)
        })
    }

    private func decorPreview(_ pose: Pose, width: CGFloat = 91, height: CGFloat? = nil,
                              for profile: Pet? = nil) -> some View {
        let pet = profile ?? app.pet
        let rest = pose == .sleep
            ? DogRest(pose: DogSleepPose.preview(for: pet.breed, stage: pet.stage))
                .motion(at: 0, breed: pet.breed, reduced: true)
            : nil
        return Canvas { graphics, size in
            graphics.withCGContext { context in
                let headroom: CGFloat = pet.breed.largeDogGait != nil && pose != .sleep ? 10 : 0
                let rect = CGRect(x: 0, y: headroom, width: size.width, height: size.height - headroom)
                PuppyArt.draw(in: context, rect: rect, coat: pet.coat,
                              stage: pet.stage, pose: pose, facing: 1, time: 1, phase: 0.5, visitor: false,
                              breed: pet.appearance, inBed: pose == .sleep,
                              bedDecoration: pet.bedroom, wardrobe: pet.wardrobe, rest: rest, dogLook: pet.dogLook)
            }
        }
        .frame(width: width, height: height ?? (pose == .sleep ? 65 : 74))
        .accessibilityHidden(true)
    }

    private var soloPlay: some View {
        VStack(spacing: 10) {
            if app.isQuiet || app.resting {
                card {
                    Text(app.waking ? "\(app.pet.name) is stretching and getting out of bed."
                         : "\(app.pet.name) is resting. Games can wait until after a nap.")
                        .font(.system(size: 11))
                    button(app.waking ? "Waking up…" : "Wake up", icon: "sun.max") { app.wakeDog() }
                        .disabled(app.waking)
                }
            }
            soloPlayControls
        }
    }

    private var soloPlayControls: some View {
        card {
            if let game = app.soloPlay {
                let (title, instructions) = { () -> (String, String) in
                    switch game {
                    case .fetch: return ("Fetch", "\(app.pet.name) is fetching the ball.")
                    case .cursor: return ("Cursor chase", "Move your pointer and \(app.pet.name) will chase it.")
                    case .tug: return ("Tug-of-war", "Bring the loose end to your dog. Hold it above \(app.pet.objectPronoun) for a jump. Once the rope is taut, pull firmly away until your dog lets go.")
                    case .walk: return app.walkEnding
                        ? ("Ending walk…", "\(app.pet.name) is finishing the current stop.")
                        : ("On a walk", "Lead \(app.pet.name) to the grass and pause for a sniff. Click any little mess to clean up.")
                    case .bone: return ("Chew time", "\(app.pet.name) is enjoying a bone.")
                    case .toy: return ("Toy time", "\(app.pet.name) is playing with a toy.")
                    case .hiddenTreat: return ("Treat hunt", "\(app.pet.name) is following the scent.")
                    }
                }()
                section(title)
                Text(instructions).fixedSize(horizontal: false, vertical: true)
            } else if let placement = app.playPlacement {
                section(placement == .ball ? "Aim your throw" : "Pick a hiding spot")
                Slider(value: $landing) {
                    Text(placement == .ball ? "Landing spot" : "Hiding spot")
                } minimumValueLabel: {
                    Image(systemName: "arrow.left")
                } maximumValueLabel: {
                    Image(systemName: "arrow.right")
                }
                .onChange(of: landing) { app.aimPlay(placement, at: $0) }
                HStack {
                    button(placement == .ball ? "Throw" : "Hide", icon: placement == .ball ? "tennisball" : "magnifyingglass", primary: true) {
                        app.completePlayPlacement(at: landing)
                        if placement == .treat { closePanel() }
                    }
                    button("Cancel", icon: nil) { app.clearPlayPlacement() }
                }
            } else {
                section("Games")
                HStack(spacing: 8) {
                    quickAction("Throw ball", icon: "tennisball") {
                        app.aimPlay(.ball, at: landing)
                    }
                    quickAction("Chase cursor", icon: "cursorarrow") { app.chaseCursor() }
                }
                HStack(spacing: 8) {
                    quickAction("Tug-of-war", icon: "hand.draw") { app.playTug() }
                    quickAction("Give bone", icon: "gift") { app.giveBone() }
                }
                HStack(spacing: 8) {
                    quickAction("Take a walk", icon: "figure.walk") {
                        app.walkDog()
                        closePanel()
                    }
                    quickAction("Auto-stroll", icon: "leaf") {
                        app.walkDog(automatic: true)
                        closePanel()
                    }
                }
                quickAction("Hide a treat", icon: "magnifyingglass") { app.aimPlay(.treat, at: landing) }
                Text("Lead to the grass and pause to sniff. Auto-stroll takes your dog there for you.")
                    .foregroundStyle(forest)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Move your mouse back and forth over your dog to pet \(app.pet.objectPronoun).")
                    .foregroundStyle(forest)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: 11))
        .disabled(!app.canPlaySolo && app.soloPlay == nil)
        .onChange(of: app.canPlaySolo) { if !$0 { app.clearPlayPlacement() } }
        .onDisappear { app.clearPlayPlacement() }
    }

    private var toys: some View {
        card {
            HStack {
                section("Toys")
                Spacer()
                Menu {
                    ForEach(DogToy.allCases) { toy in
                        Button { app.giveToy(toy) } label: { Label(toy.label, systemImage: toy.icon) }
                    }
                } label: {
                    Label("Give a toy", systemImage: "gift")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(!app.canPlaySolo || app.aimingFetch)
            }
            let favorite = app.pet.favoriteToy
            Label("\(app.pet.name)’s favorite is the \(favorite.label.lowercased()).", systemImage: "heart.fill")
                .foregroundStyle(forest)
                .fixedSize(horizontal: false, vertical: true)
            if let toy = app.deskToy {
                HStack {
                    Label(toy.label, systemImage: toy.icon)
                    Spacer()
                    button("Put away", icon: nil) { app.putToyAway() }
                        .accessibilityLabel("Put away \(toy.label.lowercased())")
                }
                let status = { () -> String in
                    switch app.toyOfferStatus {
                    case .offered: return "\(app.pet.name) can check it out after the current activity."
                    case .playing: return "\(app.pet.name) is playing with it."
                    case .leftForLater: return "\(app.pet.name) left it for later."
                    case nil: return ""
                    }
                }()
                if !status.isEmpty {
                    Text(status).foregroundStyle(forest).fixedSize(horizontal: false, vertical: true)
                }
                Text("Wiggle or drag low to play · Flick to toss").foregroundStyle(forest)
            }
        }
        .font(.system(size: 11))
    }

    private var friends: some View {
        Group {
            Group {
                if !app.network.isEmpty {
                    Text(app.network).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(forest).fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                if app.pendingPostcardCount > 0 {
                    Text("\(app.pendingPostcardCount) postcard\(app.pendingPostcardCount == 1 ? "" : "s") waiting to sync")
                        .font(.system(size: 11))
                        .foregroundStyle(forest)
                }
                if app.relayNeedsReconnect != nil {
                    button("Reconnect Friends…", icon: "arrow.clockwise", primary: true) {
                        Task { await app.reconnectRelay() }
                    }
                    .disabled(app.busy)
                }
                if let liveVisit = app.liveVisit, liveVisit.id != app.playing?.id {
                    card {
                        section("Live with \(liveVisit.recipientName)")
                        liveControls
                    }
                }
                if let visit = app.playing { visitCard(visit) }
                if !app.incoming.isEmpty {
                    ForEach(app.incoming.filter { $0.id != app.playing?.id }) { visit in
                        card {
                            section("\(visit.senderName) wants to visit")
                            HStack {
                                if visit.isLegacyCatVisit {
                                    Text("This visit needs a dog.").font(.system(size: 10))
                                } else {
                                    button(visit.status == "accepted" ? "Resume" : "Welcome", icon: "door.left.hand.open",
                                           primary: true) { Task { await app.host(visit) } }
                                    .disabled(app.busy || app.awayVisit != nil)
                                }
                                if visit.status == "pending" {
                                    button("Decline", icon: nil) { Task { await app.decline(visit) } }
                                        .disabled(app.busy)
                                } else {
                                    button("End visit", icon: "stop.circle") { app.closeAcceptedVisit(visit) }
                                }
                            }
                            .disabled(app.isInVisit)
                        }
                    }
                }
            }
            if !app.friendRequests.isEmpty { friendRequestsCard }
            if !app.deliveries.isEmpty { mailCard }
            if !app.deliveryOutbox.isEmpty { sentMailCard }
            if app.dogs.count > 1 && app.inbox.socialHistorySupported == true { senderPicker }
            if let id = app.newFriendID, let friend = app.dogFriends.first(where: { $0.id == id }),
               !app.outgoing.contains(where: { $0.recipientID == id }) {
                card {
                    section("Meet \(friend.name)")
                    button("Send first visit", icon: "paperplane", primary: true) {
                        Task { await app.send(friend, trick: nil, dogID: senderDogID) }
                    }
                    .disabled(app.busy)
                }
            }
            addFriendCard
            if !app.dogFriends.isEmpty {
                section("Pet friends")
                ForEach(app.dogFriends.sorted(by: { left, right in
                    if left.bond != right.bond { return left.bond > right.bond }
                    return left.name.localizedStandardCompare(right.name) == .orderedAscending
                })) { friend in
                    friendCard(friend)
                }
            }
            if !app.postcards.isEmpty || !(app.roster.memories ?? []).isEmpty {
                button("Scrapbook", icon: "book.closed") { open(.scrapbook) }
            }
        }
    }

    private var senderPicker: some View {
        card {
            Picker("Send as", selection: $senderDogID) {
                Text("Active dog · \(app.pet.name)").tag(nil as UUID?)
                ForEach(app.dogs) { dog in Text("\(dog.pet.name) · \(dogDetail(dog))").tag(Optional(dog.id)) }
            }
            .font(.system(size: 11))
        }
    }

    private var sentMailCard: some View {
        card {
            DisclosureGroup("Sent mail & pokes") {
                ForEach(app.deliveryOutbox.prefix(12)) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(item.senderName) → \(item.recipientName)")
                            Text(item.isNote ? "Letter" : "Poke")
                                .foregroundStyle(forest)
                        }
                        Spacer()
                        Text(item.status.rawValue.capitalized)
                            .foregroundStyle(item.status == .expired ? clay : forest)
                    }
                    .font(.system(size: 11))
                    .padding(.top, 5)
                }
            }
            .font(.system(size: 12, weight: .medium))
        }
    }

    private var addFriendCard: some View {
        card {
            DisclosureGroup(isExpanded: Binding(get: { inviteExpanded ?? app.dogFriends.isEmpty },
                                                 set: { inviteExpanded = $0 })) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("Paste a Pawalong invite link", text: $app.inviteText)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(add)
                        button("Paste", icon: nil) { app.pasteInvite() }
                        button("Add", icon: nil, primary: true, action: add)
                            .disabled(app.inviteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if app.invite != nil {
                        button("Copy invite", icon: "doc.on.doc") { app.copyInvite() }
                    } else if app.server == nil && !app.hasSharedRelay {
                        button("Connect to relay…", icon: "link") { app.configureFriendsRelay() }
                    }
                    if app.inbox.friendRequestsSupported == true || app.server == nil {
                        button(app.ownerName.isEmpty ? "Set your name" : "Your name · \(app.ownerName)",
                               icon: "person.crop.circle") { app.editOwnerName() }
                    }
                }
                .padding(.top, 8)
                .disabled(app.busy)
            } label: {
                section("Add a friend")
            }
        }
        .onAppear { if !app.inviteText.isEmpty { inviteExpanded = true } }
        .onChange(of: app.inviteText) { if !$0.isEmpty { inviteExpanded = true } }
    }

    private var mailCard: some View {
        card {
            let unread = app.deliveries.filter { !$0.opened }.count
            DisclosureGroup(isExpanded: $mailExpanded) {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(app.deliveries) { delivery in
                        HStack {
                            Image(systemName: delivery.note == nil ? "pawprint" : delivery.opened ? "envelope.open" : "envelope.badge.fill")
                                .accessibilityHidden(true)
                            Text(delivery.note == nil ? "\(delivery.dog.name) says hi!" : delivery.dog.name)
                                .font(.system(size: 11, weight: delivery.opened ? .regular : .semibold))
                                .lineLimit(1)
                            Spacer()
                            button(delivery.note == nil ? "Dismiss" : "Read", icon: nil) { app.openDelivery(delivery) }
                        }
                    }
                }
                .padding(.top, 5)
            } label: {
                section(unread > 0 ? "Mail (\(unread))" : "Mail")
            }
        }
    }

    private func letterOverlay<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack {
            ink.opacity(0.19).ignoresSafeArea()
            content()
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(paper, in: RoundedRectangle(cornerRadius: 15))
                .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(rule) }
                .shadow(color: ink.opacity(0.15), radius: 10, y: 4)
                .padding(18)
        }
        .transition(.scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
    }

    private var letterFont: Font {
        NSFont(name: "Noteworthy-Light", size: 19) == nil
            ? .system(size: 18, design: .serif) : .custom("Noteworthy-Light", size: 19)
    }

    private func letterHeader(_ label: String, icon: String, close: @escaping () -> Void) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(forest)
                    .accessibilityHidden(true)
                section(label)
            }
            Spacer(minLength: 8)
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .background(forest.opacity(0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close letter")
        }
    }

    private func readLetter(_ letter: DogDelivery, note: String) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            letterHeader("From \(letter.dog.name)", icon: "envelope.open.fill") { app.closeLetter() }
            if let recipient = letter.recipientName {
                Text("For \(recipient)").font(.system(size: 11)).foregroundStyle(forest)
            }
            Divider()
            ScrollView {
                Text(note)
                    .font(letterFont)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 100, maxHeight: 245)
        }
    }

    private func writeLetter(to friend: Friend) -> some View {
        let cleaned = DogDelivery.cleaned(draft)
        let valid = DogDelivery.valid(cleaned)
        return VStack(alignment: .leading, spacing: 10) {
            letterHeader("To \(friend.name)", icon: "envelope") { writingTo = nil }
            Text("From \(app.sendingDog(draftDogID).pet.name)")
                .font(.system(size: 11))
                .foregroundStyle(forest)
            TextEditor(text: $draft)
                .font(letterFont)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 160)
                .background(cream, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Your message")
                .focused($editingLetter)
            if sendAttempted && !app.busy && !app.network.isEmpty {
                Text(app.network).font(.system(size: 10)).foregroundStyle(clay)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !cleaned.isEmpty && !valid {
                Text("Use 240 printable characters and up to 10 lines.")
                    .font(.system(size: 10)).foregroundStyle(clay)
            }
            HStack {
                Text("\(cleaned.unicodeScalars.count) / \(DogDelivery.noteLimit)")
                    .font(.system(size: 10)).foregroundStyle(forest)
                Spacer()
                button("Send note", icon: "envelope", primary: true) {
                    sendAttempted = true
                    Task {
                        if await app.sendDelivery(to: friend, id: draftID, note: cleaned, dogID: draftDogID) { writingTo = nil }
                    }
                }
                .disabled(!valid || app.busy)
            }
        }
        .onAppear { editingLetter = true }
    }

    @ViewBuilder private func deliveryCommands(to friend: Friend) -> some View {
        Button("Poke") {
            Task { _ = await app.sendDelivery(to: friend, id: DogDelivery.newID(), dogID: senderDogID) }
        }
        Button("Send note…") {
            draft = ""
            draftID = DogDelivery.newID()
            draftDogID = app.sendingDog(senderDogID).id
            sendAttempted = false
            writingTo = friend
        }
    }

    private var friendRequestsCard: some View {
        card {
            section("Friend requests")
            ForEach(app.friendRequests) { request in
                VStack(alignment: .leading, spacing: 4) {
                    Text(request.incoming ? "\(request.name) sent you a request" : "Waiting for \(request.name)")
                        .font(.system(size: 11, weight: .medium))
                    HStack {
                        if request.incoming {
                            requestButton("Accept", .accept, id: request.id, name: request.name, primary: true)
                            requestButton("Decline", .decline, id: request.id, name: request.name)
                        } else {
                            requestButton("Cancel request", .cancel, id: request.id, name: request.name)
                        }
                    }
                }
            }
        }
    }

    private func requestButton(_ label: String, _ action: FriendRequestAction,
                               id: String, name: String, primary: Bool = false) -> some View {
        button(label, icon: nil, primary: primary) {
            Task { await app.changeFriendRequest(action, for: id, name: name) }
        }
        .disabled(app.busy)
    }

    private func friendCard(_ friend: Friend) -> some View {
        card {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(friend.name).font(.system(size: 13, weight: .semibold))
                    if let ownerName = friend.ownerName, !ownerName.isEmpty {
                        Label(ownerName, systemImage: "person.crop.circle")
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(forest)
                            .lineLimit(1)
                            .help(ownerName)
                    }
                    if let details = friend.details, details.breed != Breed.cat.rawValue {
                        Text(details.breedName + " · " + details.age)
                            .font(.system(size: 10))
                            .foregroundStyle(forest)
                    }
                }
                Spacer()
                friendAction(friend)
            }
            Text(friend.nickname)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(forest)
            DisclosureGroup("Pet stats") {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Friendship \(friend.bond) of 12")
                    if let details = friend.details, details.breed != Breed.cat.rawValue {
                        Text(details.temperament.joined(separator: " · "))
                        Text(details.mastered.isEmpty ? "Practicing \(details.gender?.possessive ?? "their") first trick" :
                            "Mastered " + details.mastered.map(\.label).joined(separator: ", "))
                    }
                    if let memory = friend.memory {
                        Text(memory.visits == 1 ? "1 visit together" : "\(memory.visits) visits together")
                        if memory.favorite != nil { Text(memory.detail) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 3)
            }
            .font(.system(size: 10))
            .foregroundStyle(forest)
            if app.inbox.friendRequestsSupported == true { friendsOf(friend) }
        }
    }

    private func friendsOf(_ friend: Friend) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            let expanded = browsingFriendsOf == friend.id
            button(expanded ? "Hide friends" : "See friends", icon: "person.2") {
                browsingFriendsOf = expanded ? nil : friend.id
                if !expanded { Task { await app.loadConnections(of: friend) } }
            }
            .disabled(app.busy)
            if expanded, let connections = app.friendConnections[friend.id] {
                if connections.isEmpty {
                    Text("No other friends yet.").font(.system(size: 10))
                }
                ForEach(connections) { connection in
                    HStack {
                        Text(connection.name).font(.system(size: 11)).lineLimit(1)
                        Spacer()
                        if app.inbox.friends.contains(where: { $0.id == connection.id }) {
                            Text("Friends").font(.system(size: 10)).foregroundStyle(forest)
                        } else if let request = app.friendRequests.first(where: { $0.id == connection.id }) {
                            if request.incoming {
                                requestButton("Accept", .accept, id: request.id, name: request.name)
                            } else {
                                Text("Requested").font(.system(size: 10)).foregroundStyle(forest)
                            }
                        } else {
                            requestButton("Send request", .send, id: connection.id, name: connection.name)
                        }
                    }
                }
            } else if expanded && app.busy {
                ProgressView().controlSize(.small)
                    .accessibilityLabel("Loading friends")
            } else if expanded {
                button("Try again", icon: "arrow.clockwise") { Task { await app.loadConnections(of: friend) } }
            }
        }
    }

    @ViewBuilder private func friendAction(_ friend: Friend) -> some View {
        if let visit = app.outgoing.first(where: { $0.recipientID == friend.id }) {
            VStack(alignment: .trailing, spacing: 3) {
                if visit.hasRoom == true && !visit.isLegacyCatVisit && app.liveVisit?.id != visit.id {
                    button("Join live", icon: "tennisball", primary: true) {
                        Task { await app.joinPlaydate(visit) }
                    }
                    .disabled(app.busy || app.isInVisit)
                } else {
                    Text(visit.status == "pending" ? "Waiting" : "Visiting")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(forest)
                }
                if app.inbox.visitCancellation == true {
                    if visit.status == "accepted" {
                        recallButton(visit)
                    } else {
                        button("Cancel visit", icon: nil) { Task { await app.cancelVisit(visit) } }
                            .disabled(app.busy)
                    }
                }
                if app.inbox.deliveriesSupported == true {
                    Menu { deliveryCommands(to: friend) } label: { Label("Mail", systemImage: "envelope") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .disabled(app.busy)
                }
            }
        } else {
            Menu {
                Button("Just visit") { Task { await app.send(friend, trick: nil, dogID: senderDogID) } }
                ForEach(app.tricksToShow(for: senderDogID)) { trick in
                    Button("Show \(trick.label.lowercased())") { Task { await app.send(friend, trick: trick, dogID: senderDogID) } }
                }
                if app.inbox.deliveriesSupported == true {
                    Divider()
                    deliveryCommands(to: friend)
                }
            } label: {
                Label(app.inbox.deliveriesSupported == true ? "Send" : "Visit", systemImage: "paperplane")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(app.busy)
        }
    }

    private var sharedVisitGames: some View {
        VStack(alignment: .leading, spacing: 8) {
            if app.resting {
                Text("Let the dogs finish resting, or wake them to play.")
                    .fixedSize(horizontal: false, vertical: true)
                button(app.waking ? "Waking…" : "Wake up", icon: "sun.max") { app.wakeDog() }
                    .disabled(app.waking)
            }
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    visitGame(.fetch, label: "Throw ball", icon: "tennisball")
                    visitGame(.tug, label: "Tug together", icon: "hand.draw")
                }
                HStack(spacing: 8) {
                    visitGame(.play, label: "Play together", icon: "pawprint")
                    visitGame(.nap, label: "Nap together", icon: "moon.zzz")
                }
                HStack(spacing: 8) {
                    visitGame(.sniff, label: "Say hello", icon: "heart")
                    visitGame(.space, label: "Give space", icon: "leaf")
                }
            }
            .disabled(app.isQuiet || app.resting || app.busy)
            Text("Solo games, walks and toys are available again after the playdate.")
                .font(.system(size: 11))
                .foregroundStyle(forest)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func visitGame(_ activity: VisitActivity, label: String, icon: String) -> some View {
        quickAction(label, icon: icon) { app.choose(activity) }
            .disabled(!app.availableVisitActivities.contains(activity))
    }

    private func localPlaydateCard(_ visit: LocalPlaydate) -> some View {
        card {
            section("Playdate with \(visit.guest.pet.name)")
            Text(visit.message)
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
            sharedVisitGames
            button("End playdate", icon: "stop.circle") { app.finishLocalPlaydate() }
        }
    }

    private func visitCard(_ visit: Visit) -> some View {
        card {
            section("Visiting with \(visit.senderName)")
            Text(app.greeting(visit)).font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
            if app.liveVisit?.id == visit.id {
                liveControls
            } else {
                if let trick = visit.showcase {
                    button("Watch \(trick.label.lowercased())", icon: "sparkles") { app.showTrick() }
                }
                sharedVisitGames
                if app.offersLive {
                    button("Start live playdate", icon: "tennisball") { Task { await app.joinPlaydate(visit) } }
                        .disabled(app.busy || app.liveVisit != nil)
                }
            }
            HStack(spacing: 6) {
                Text("Send home with").font(.system(size: 10))
                Spacer(minLength: 0)
                ForEach(Sticker.allCases) { sticker in
                    Button(sticker.icon) { app.endHostedVisit(sticker) }
                        .buttonStyle(.bordered)
                        .help("Send \(sticker.rawValue) sticker")
                        .accessibilityLabel("Send \(sticker.rawValue) sticker")
                }
            }
        }
    }

    private var liveControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(app.liveMessage)
                .font(.system(size: 11))
                .foregroundStyle(forest)
            HStack {
                button("Throw ball", icon: "tennisball", primary: true) { Task { await app.tossBall() } }
                    .disabled(!app.canToss)
                button("Leave live playdate", icon: nil) { app.leavePlaydate() }
            }
            Text("Take turns throwing the ball. Both dogs chase it on both screens. Other games are not synchronized in live playdates yet.")
                .font(.system(size: 11))
                .foregroundStyle(forest)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var activeActions: some View {
        HStack(spacing: 8) {
            if let trick = app.pendingTrick {
                Label(trick == .sit ? "Waiting for a treat" : trick.label, systemImage: "sparkles")
                    .font(.system(size: 11, weight: .medium))
            } else if let habit = app.pendingHabit {
                Label(habit.name(for: app.pet.kind), systemImage: "heart")
                    .font(.system(size: 11, weight: .medium))
            }
            Spacer(minLength: 0)
            if app.pendingTrick != nil || app.pendingHabit != nil {
                button("Give a treat", icon: "gift", primary: true) { app.reward() }
            }
            if app.soloPlay != nil {
                button(app.walkEnding ? "Ending…" : app.soloPlay == .walk ? "End walk" : "End play",
                       icon: "stop.circle") { app.endSoloPlay() }
                    .disabled(app.walkEnding)
            }
        }
        .padding(.horizontal, 19)
        .padding(.vertical, 9)
        .background(moss)
        .overlay(alignment: .top) { Divider() }
    }

    private var settings: some View {
        Menu {
            if app.pet.kind == .dog {
                Button("Edit Dog…") {
                    closePanel()
                    Task { @MainActor in app.editDogProfile() }
                }
                    .disabled(!app.canManageDogs)
                Divider()
            }
            Menu("Focus time") {
                if app.focusUntil != nil {
                    Button("End focus time") { app.clearFocus() }
                } else {
                    Button("30 minutes") { app.focus(for: 30) }
                    Button("1 hour") { app.focus(for: 60) }
                    Button(app.isQuiet ? "Wake dog" : "Until I wake my dog") {
                        if app.isQuiet { app.wakeDog() } else { app.toggleQuiet() }
                    }
                }
            }
            Menu("Behavior") {
                Button("Make this \(app.pet.possessivePronoun) favorite spot") { app.favoriteHere() }
                    .disabled(app.isQuiet)
                if app.pet.kind == .cat {
                    Toggle("Window perches", isOn: Binding(get: { app.pet.exploresWindows },
                                                          set: { if app.pet.exploresWindows != $0 { app.toggleWindowPerches() } }))
                }
                Toggle("Show pet and bed at bedtime", isOn: Binding(get: { app.pet.showsBedtimePet },
                                                                    set: { if app.pet.showsBedtimePet != $0 { app.toggleBedtimeVisibility() } }))
                Toggle("Bark sounds", isOn: Binding(get: { app.pet.barkSounds == true },
                                                   set: { app.setBarkSounds($0) }))
                Toggle("React to nearby cursor", isOn: Binding(get: { app.pet.chasesCursorAutomatically },
                                                                set: { app.setSpontaneousCursorChase($0) }))
            }
            Menu("Display") {
                Button(app.pet.display == nil ? "✓ Default display" : "Default display") { app.chooseDisplay(nil) }
                ForEach(app.displayedScreens, id: \.id) { screen in
                    Button((app.pet.display == screen.id ? "✓ " : "") + screen.name) {
                        app.chooseDisplay(screen.id)
                    }
                }
            }
            .disabled(!app.canChooseDisplay)
            Menu("iPhone Sync") {
                if app.companionConnected {
                    Button("Copy Device Link Code…") { Task { await app.copyCompanionLink() } }
                    Button("Open Pawalong Website") { app.openCompanionWebsite() }
                    Button("Sync Now") { Task { await app.syncCompanion() } }
                    if app.companionNeedsReconnect {
                        Button("Reconnect iPhone Sync…") { Task { await app.reconnectCompanion() } }
                        Button("Keep Dogs on This Mac…") { app.keepCompanionDogsLocal() }
                    }
                    if app.hasCompanionRecoveryCode {
                        Button("Get Recovery Code…") { app.copyCompanionRecoveryCode() }
                    }
                    Divider()
                    Button("Disconnect This Mac") { Task { await app.disconnectCompanion() } }
                } else {
                    Button("Enable Sync…") { Task { await app.configureCompanion(create: true) } }
                    Button("Connect Existing Account…") { Task { await app.configureCompanion(create: false) } }
                }
                if !app.companionStatus.isEmpty { Text(app.companionStatus) }
            }
            .disabled(app.companionBusy)
            Menu("Friends Settings") {
                Button("Relay Address…") { app.configureFriendsRelay() }
                    .disabled(app.busy)
                Button("Refresh Friends") { Task { await app.openFriends() } }
                    .disabled(app.busy)
            }
            Menu("Backup") {
                Group {
                    Button("Open Automatic Backups…") { app.openAutomaticBackups() }
                    Divider()
                    Toggle("Daily relay backups", isOn: Binding(get: { app.dailyRelayBackups },
                        set: { app.setDailyRelayBackups($0) }))
                        .disabled(app.busy || app.relayBackupBusy || app.inbox.backupsSupported != true)
                    Text(app.relayBackupSummary)
                    if app.inbox.backupsSupported == true && app.inbox.socialHistorySupported != true {
                        Text("Update your relay to back up scrapbook and playdate history.")
                    }
                    Button("Back Up to Relay Now") { Task { await app.backUpDogsNow() } }
                        .disabled(app.busy || app.relayBackupBusy || !app.dailyRelayBackups)
                    Button("Restore from Relay…") { Task { await app.restoreRelayBackup() } }
                        .disabled(app.busy || app.relayBackupBusy || app.inbox.backupsSupported != true)
                }
                Divider()
                Button("Save Backup File…") { app.saveDogBackup() }
                Button("Copy Restore Link") { app.copyDogRestoreLink() }
                Divider()
                Button("Restore from File…") { app.chooseDogBackup() }
                Button("Restore from Link…") { app.pasteDogRestoreLink() }
                if app.canUndoRestore {
                    Button("Undo Last Restore…") { app.undoDogRestore() }
                }
            }
            Divider()
            if let checkForUpdates {
                Button("Check for Updates…", action: checkForUpdates)
            }
            Button("Quit Pawalong") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 14, weight: .medium))
                .frame(width: 28, height: 28)
        }
        .menuIndicator(.hidden)
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Settings")
        .accessibilityLabel("Settings")
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(paper, in: RoundedRectangle(cornerRadius: 13))
            .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(rule) }
    }

    private func section(_ label: String) -> some View {
        Text(label).font(.system(size: 15, weight: .medium, design: .serif))
            .accessibilityAddTraits(.isHeader)
    }

    private func button(_ label: String, icon: String?, primary: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon) }
                Text(label)
            }
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
        }
        .buttonStyle(PetButton(primary: primary))
    }

    private func quickAction(_ label: String, icon: String, primary: Bool = false,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 35)
                .contentShape(Rectangle())
        }
        .buttonStyle(PetButton(primary: primary))
    }

    private func saveName() {
        app.rename(name)
    }

    private func add() {
        Task { await app.add(app.inviteText) }
    }
}

private struct PetButton: ButtonStyle {
    var primary: Bool
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(primary ? paper : forest)
            .background(primary ? forest : forest.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
            .opacity(enabled ? configuration.isPressed ? 0.70 : 1 : 0.42)
    }
}
