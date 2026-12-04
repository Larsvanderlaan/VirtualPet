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
    case care, play, friends, customize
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
    }

    private var saveRecovery: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                section("Your pet’s save needs recovery")
                Spacer(minLength: 4)
                closeButton
            }
            Text("VirtualPet couldn’t read your save. Restore a backup or start fresh. Your old save will be kept.")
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
            button("Quit VirtualPet", icon: nil) { NSApp.terminate(nil) }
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
                if page == .customize { customizeNavigation } else { tabs }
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
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch page {
                    case .care: care
                    case .play: play
                    case .friends: friends
                    case .customize: customize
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
            decorPreview(.idle, width: 68, height: 54)
                .background(moss, in: RoundedRectangle(cornerRadius: 15))
                .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(rule) }
                .clipShape(RoundedRectangle(cornerRadius: 15))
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
                    quickAction(app.waking ? "Waking up…" : app.pet.quiet || app.resting ? "Wake up" : "Bedtime",
                                icon: app.pet.quiet || app.resting ? "sun.max" : "moon") {
                        if app.pet.quiet || app.resting { app.wakeDog() } else { app.toggleQuiet() }
                    }
                    .disabled(app.waking)
                }
                .padding(.top, 3)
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
                    myDogs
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

    private var myDogs: some View {
        Menu {
            Text("\(app.pet.name) · \(app.pet.breed.name) (Active)")
            ForEach(app.roster.otherDogs) { dog in
                Button("\(dog.pet.name) · \(dog.pet.breed.name)") { app.switchDog(to: dog.id) }
            }
            if !app.localPlaymates.isEmpty {
                Menu("Playdate with…") {
                    ForEach(app.localPlaymates) { dog in
                        Button("\(dog.pet.name) · \(dog.pet.breed.name)") {
                            if app.startLocalPlaydate(with: dog.id) { open(.play) }
                        }
                    }
                }
            }
            Divider()
            Button("Adopt a Dog…") {
                closePanel()
                Task { @MainActor in app.chooseNewDog() }
            }
            if app.pet.experience > 0 {
                Button("Start Over as a Puppy…") { app.restartDogGrowth() }
            }
            if app.pet.experienceBeforeReset != nil {
                Button("Undo Growth Reset") { app.undoDogGrowthReset() }
            }
            Divider()
            Menu("Delete a Dog") {
                let active = SavedDog(id: app.roster.activeID, pet: app.pet)
                ForEach([active] + app.roster.otherDogs) { dog in
                    let suffix = dog.id == active.id ? " (Active)" : ""
                    Button("\(dog.pet.name) · \(dog.pet.breed.name)\(suffix)…", role: .destructive) {
                        closePanel()
                        Task { @MainActor in app.deleteDog(id: dog.id) }
                    }
                }
            }
        } label: {
            Label("My Dogs", systemImage: "pawprint")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(!app.canManageDogs)
    }

    private var play: some View {
        Group {
            if let visit = app.localPlaydate {
                localPlaydateCard(visit)
            } else {
                soloPlay
            }
            if app.pet.kind == .dog { toys }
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
                                       icon: trick == .come ? "hand.wave" : "arrow.clockwise") { app.cue(trick) }
                                    .accessibilityLabel("\(app.pet.mastered(trick) ? "Cue" : "Practice") \(trick.label)")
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

    private var customizeNavigation: some View {
        HStack(spacing: 8) {
            button("Care", icon: "chevron.left") { open(.care) }
                .accessibilityLabel("Back to Care")
            section("Customize")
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

    private func decorPreview(_ pose: Pose, width: CGFloat = 91, height: CGFloat? = nil) -> some View {
        let pet = app.pet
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
            if app.pet.quiet || app.resting {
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
                let (title, instructions) = switch game {
                case .fetch: ("Fetch", "\(app.pet.name) is fetching the ball.")
                case .cursor: ("Cursor chase", "Move your pointer and \(app.pet.name) will chase it.")
                case .tug: ("Tug-of-war", "Bring the loose end to your dog. Hold the end just above \(app.pet.objectPronoun) for a jump. Give the rope a firm pull to win it back.")
                case .walk: ("On a walk", "Move your cursor to hold the leash. Lead \(app.pet.name) to the grass and pause to let \(app.pet.objectPronoun) sniff. Click any little mess to clean up; End walk finishes the current stop.")
                case .bone: ("Chew time", "\(app.pet.name) is enjoying a bone.")
                case .toy: ("Toy time", "\(app.pet.name) is playing on \(app.pet.possessivePronoun) own.")
                case .hiddenTreat: ("Hidden treat", "\(app.pet.name) is sniffing for the treat.")
                }
                section(title)
                Text(instructions).fixedSize(horizontal: false, vertical: true)
            } else if let item = app.playPlacement {
                section(item == .ball ? "Aim your throw" : "Pick a hiding spot")
                Slider(value: $landing) {
                    Text(item == .ball ? "Landing spot" : "Hiding spot")
                } minimumValueLabel: {
                    Image(systemName: "arrow.left")
                } maximumValueLabel: {
                    Image(systemName: "arrow.right")
                }
                .onChange(of: landing) { app.aimPlay(item, at: $0) }
                HStack {
                    if item == .ball {
                        button("Throw", icon: "tennisball", primary: true) { app.throwBall(at: landing) }
                    } else {
                        button("Hide treat", icon: "magnifyingglass", primary: true) {
                            app.hideTreat(at: landing)
                            closePanel()
                        }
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
                    quickAction("Find a treat", icon: "magnifyingglass") { app.aimPlay(.treat, at: landing) }
                }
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
                .disabled(!app.canPlaySolo || app.playPlacement != nil)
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
            }
        }
        .font(.system(size: 11))
    }

    private var friends: some View {
        Group {
            if !app.network.isEmpty {
                Text(app.network).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(forest).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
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
                            }
                            if visit.status == "pending" {
                                button("Decline", icon: nil) { Task { await app.decline(visit) } }
                            }
                        }
                        .disabled(app.busy || app.isInVisit)
                    }
                }
            }
            if !app.friendRequests.isEmpty { friendRequestsCard }
            if !app.deliveries.isEmpty { mailCard }
            if let id = app.newFriendID, let friend = app.dogFriends.first(where: { $0.id == id }),
               !app.outgoing.contains(where: { $0.recipientID == id }) {
                card {
                    section("Meet \(friend.name)")
                    button("Send first visit", icon: "paperplane", primary: true) {
                        Task { await app.send(friend, trick: nil) }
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
            if !app.postcards.isEmpty {
                card {
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(app.postcards.prefix(12)) { visit in
                                let visitText = visit.playedFetch == true ? "played fetch with" : visit.activity == .play ? "played with" : "visited"
                                Text("\(visit.sticker?.icon ?? "")  \(app.pet.name) \(visitText) \(visit.recipientName).")
                            }
                        }
                        .font(.system(size: 11))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                    } label: {
                        section("Postcards")
                    }
                }
            }
        }
    }

    private var addFriendCard: some View {
        card {
            DisclosureGroup(isExpanded: Binding(get: { inviteExpanded ?? app.dogFriends.isEmpty },
                                                 set: { inviteExpanded = $0 })) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("Paste a VirtualPet invite link", text: $app.inviteText)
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
                        if await app.sendDelivery(to: friend, id: draftID, note: cleaned) { writingTo = nil }
                    }
                }
                .disabled(!valid || app.busy)
            }
        }
        .onAppear { editingLetter = true }
    }

    @ViewBuilder private func deliveryCommands(to friend: Friend) -> some View {
        Button("Poke") { Task { _ = await app.sendDelivery(to: friend, id: DogDelivery.newID()) } }
        Button("Send note…") {
            draft = ""
            draftID = DogDelivery.newID()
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
                    button("Cancel visit", icon: nil) { Task { await app.cancelVisit(visit) } }
                        .disabled(app.busy)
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
                Button("Just visit") { Task { await app.send(friend, trick: nil) } }
                ForEach(app.tricksToShow) { trick in
                    Button("Show \(trick.label.lowercased())") { Task { await app.send(friend, trick: trick) } }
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

    private var visitActivityPicker: some View {
        HStack(spacing: 8) {
            Picker("Activity", selection: Binding<VisitActivity?>(get: { app.selectedActivity }, set: {
                if let activity = $0 { app.choose(activity) }
            })) {
                Text("Choose an activity").tag(nil as VisitActivity?)
                ForEach(app.availableVisitActivities) { activity in
                    Text(activity.label).tag(Optional(activity))
                }
            }
            .labelsHidden()
            .accessibilityLabel("Visit activity")
            if let activity = app.selectedActivity, activity != .fetch || app.liveVisit == nil {
                button("Again", icon: "arrow.clockwise") { app.choose(activity) }
                    .accessibilityLabel("Repeat visit activity")
            }
        }
    }

    private func localPlaydateCard(_ visit: LocalPlaydate) -> some View {
        card {
            section("Playdate with \(visit.guest.pet.name)")
            Text(visit.message)
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
            visitActivityPicker
            button("End playdate", icon: "stop.circle") { app.finishLocalPlaydate() }
        }
    }

    private func visitCard(_ visit: Visit) -> some View {
        card {
            section("Visiting with \(visit.senderName)")
            Text(app.greeting(visit)).font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
            if let trick = visit.showcase {
                button("Watch \(trick.label.lowercased())", icon: "sparkles") { app.showTrick() }
            }
            visitActivityPicker
                .disabled(app.busy)
            if app.liveVisit?.id == visit.id {
                liveControls
            } else if app.offersLive {
                button("Start live playdate", icon: "tennisball") { Task { await app.joinPlaydate(visit) } }
                    .disabled(app.busy || app.liveVisit != nil)
            }
            HStack(spacing: 6) {
                Text("Send home with").font(.system(size: 10))
                Spacer(minLength: 0)
                ForEach(Sticker.allCases) { sticker in
                    Button(sticker.icon) { Task { await app.finish(sticker) } }
                        .buttonStyle(.bordered)
                        .help("Send \(sticker.rawValue) sticker")
                        .accessibilityLabel("Send \(sticker.rawValue) sticker")
                }
            }
            .disabled(app.busy)
        }
    }

    private var liveControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(app.liveMessage)
                .font(.system(size: 11))
                .foregroundStyle(forest)
            HStack {
                button("Toss ball", icon: "tennisball", primary: true) { Task { await app.tossBall() } }
                    .disabled(!app.canToss)
                button("Leave live playdate", icon: nil) { app.leavePlaydate() }
            }
        }
    }

    private var activeActions: some View {
        HStack(spacing: 8) {
            if let trick = app.pendingTrick {
                Label(trick.label, systemImage: "sparkles")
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
                button(app.soloPlay == .walk ? "End walk" : "End play", icon: "stop.circle") { app.endSoloPlay() }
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
            Menu("Behavior") {
                Button("Make this \(app.pet.possessivePronoun) favorite spot") { app.favoriteHere() }
                    .disabled(app.pet.quiet)
                Toggle("Window perches", isOn: Binding(get: { app.pet.exploresWindows },
                                                      set: { if app.pet.exploresWindows != $0 { app.toggleWindowPerches() } }))
                Toggle("Show pet and bed at bedtime", isOn: Binding(get: { app.pet.showsBedtimePet },
                                                                    set: { if app.pet.showsBedtimePet != $0 { app.toggleBedtimeVisibility() } }))
                Toggle("Bark sounds", isOn: Binding(get: { app.pet.barkSounds == true },
                                                   set: { app.setBarkSounds($0) }))
                Toggle("Occasional cursor chase", isOn: Binding(get: { app.pet.chasesCursorAutomatically },
                                                                set: { app.setSpontaneousCursorChase($0) }))
            }
            Menu("Friends Settings") {
                Button("Relay Address…") { app.configureFriendsRelay() }
                    .disabled(app.busy)
                Button("Refresh Friends") { Task { await app.openFriends() } }
                    .disabled(app.busy)
            }
            Menu("Backup") {
                Button("Open Automatic Backups…") { app.openAutomaticBackups() }
                Divider()
                Toggle("Daily relay backups", isOn: Binding(get: { app.dailyRelayBackups },
                    set: { app.setDailyRelayBackups($0) }))
                    .disabled(app.busy || app.relayBackupBusy || app.inbox.backupsSupported != true)
                Text(app.relayBackupSummary)
                Button("Back Up to Relay Now") { Task { await app.backUpDogsNow() } }
                    .disabled(app.busy || app.relayBackupBusy || !app.dailyRelayBackups)
                Button("Restore from Relay…") { Task { await app.restoreRelayBackup() } }
                    .disabled(app.busy || app.relayBackupBusy || app.inbox.backupsSupported != true)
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
            Button("Quit VirtualPet") { NSApp.terminate(nil) }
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
