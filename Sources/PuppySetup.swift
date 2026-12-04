import AppKit

enum PuppyNames {
    private static let bank = [
        "Acorn", "Alfie", "Aspen", "Bean", "Biscuit", "Blue", "Bramble", "Bruno",
        "Clover", "Coco", "Cricket", "Daisy", "Fig", "Finn", "Hazel", "Juniper",
        "Louie", "Luna", "Maple", "Milo", "Mochi", "Moss", "Nellie", "Nori",
        "Olive", "Otis", "Peaches", "Pepper", "Pickle", "Pip", "Poppy", "Rio",
        "Rosie", "Ruby", "Sage", "Scout", "Sprig", "Sunny", "Teddy", "Winnie"
    ]

    static func suggestion(excluding names: [String] = []) -> String {
        let used = Set(names.map { $0.lowercased() })
        if let name = bank.filter({ !used.contains($0.lowercased()) }).randomElement() {
            return name
        }
        var number = 2
        while used.contains("puppy \(number)") { number += 1 }
        return "Puppy \(number)"
    }
}

@MainActor
final class PuppySetup: NSObject, NSWindowDelegate {
    enum Mode {
        case firstPuppy(Pet)
        case adoption(Breed)
        case edit(Pet)
    }

    private let namesInUse: [String]
    private let onConfirm: (Pet) -> Bool
    private let onClose: () -> Void
    private var puppy: Pet
    private var suggestedName: String
    private let breeds = Breed.allCases.filter { $0 != .cat }
    private let genders: [DogGender?] = [nil] + DogGender.allCases.map(Optional.some)
    private let looks: [DogLook?] = [nil] + DogLook.allCases.map(Optional.some)
    private let portraitSize = NSSize(width: 356, height: 170)
    private let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable],
                                  backing: .buffered, defer: true)
    private let preview = NSImageView()
    private let name = NSTextField()
    private let breed = NSPopUpButton(frame: .zero, pullsDown: false)
    private let age = NSPopUpButton(frame: .zero, pullsDown: false)
    private let gender = NSPopUpButton(frame: .zero, pullsDown: false)
    private let look = NSPopUpButton(frame: .zero, pullsDown: false)

    init(_ mode: Mode, namesInUse: [String],
         onConfirm: @escaping (Pet) -> Bool, onClose: @escaping () -> Void) {
        self.namesInUse = namesInUse
        self.onConfirm = onConfirm
        self.onClose = onClose
        let title: String
        let confirmTitle: String
        let cancelTitle: String
        let setupHint: NSTextField?
        let canChooseAge: Bool
        switch mode {
        case .firstPuppy(let dog):
            puppy = dog
            title = "Set Up Your Puppy"
            confirmTitle = "Meet Your Puppy"
            cancelTitle = "Later"
            setupHint = NSTextField(wrappingLabelWithString: "Click the paw in your Mac’s menu bar for Care, Play, and Friends. If you choose Later, you can finish setup from Care any time.")
            canChooseAge = false
        case .adoption(let breed):
            puppy = Pet(name: PuppyNames.suggestion(excluding: namesInUse), chosenBreed: breed.rawValue)
            title = "Adopt a Dog"
            confirmTitle = "Adopt"
            cancelTitle = "Cancel"
            setupHint = nil
            canChooseAge = true
        case .edit(let dog):
            puppy = dog
            title = "Edit Dog"
            confirmTitle = "Save Changes"
            cancelTitle = "Cancel"
            setupHint = nil
            canChooseAge = false
        }
        suggestedName = puppy.name
        super.init()

        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = self

        name.stringValue = suggestedName
        name.setAccessibilityLabel("Dog name")

        breed.addItems(withTitles: breeds.map(\.name))
        breed.selectItem(withTitle: puppy.breed.name)
        breed.setAccessibilityLabel("Breed")

        if canChooseAge {
            age.addItems(withTitles: [Pet.ageLabel(0), Pet.ageLabel(2)])
            age.item(at: 1)?.tag = Pet.adultExperience
            age.setAccessibilityLabel("Age")
        }

        gender.addItems(withTitles: genders.map { $0?.label ?? "Unspecified" })
        gender.selectItem(at: genders.firstIndex(of: puppy.dogGender) ?? 0)
        gender.setAccessibilityLabel("Gender")

        look.addItems(withTitles: looks.map { $0?.label ?? "Automatic" })
        look.selectItem(at: looks.firstIndex(of: puppy.chosenDogLook) ?? 0)
        look.setAccessibilityLabel("Look")
        for popup in [breed, age, gender, look] {
            popup.target = self
            popup.action = #selector(updateAppearance)
        }
        let shuffle = NSButton(title: "Shuffle", target: self, action: #selector(shuffleName))
        shuffle.setAccessibilityLabel("Shuffle dog name")
        let nameRow = NSStackView(views: [name, shuffle])
        nameRow.alignment = .firstBaseline
        nameRow.spacing = 6

        var rows: [[NSView]] = [[NSTextField(labelWithString: "Breed"), breed]]
        if canChooseAge { rows.append([NSTextField(labelWithString: "Age"), age]) }
        rows += [
            [NSTextField(labelWithString: "Name"), nameRow],
            [NSTextField(labelWithString: "Gender"), gender],
            [NSTextField(labelWithString: "Look"), look]
        ]
        let form = NSGridView(views: rows)
        form.rowSpacing = 10
        form.columnSpacing = 12
        form.column(at: 0).xPlacement = .trailing
        form.column(at: 1).xPlacement = .fill

        let portrait = NSBox()
        portrait.boxType = .custom
        portrait.borderWidth = 0
        portrait.cornerRadius = 14
        portrait.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.09)
        portrait.contentViewMargins = .zero
        portrait.contentView = preview
        preview.imageScaling = .scaleProportionallyUpOrDown

        let confirm = NSButton(title: confirmTitle, target: self, action: #selector(confirmChoices))
        confirm.keyEquivalent = "\r"
        let cancel = NSButton(title: cancelTitle, target: window, action: #selector(NSWindow.performClose(_:)))
        cancel.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [cancel, confirm])
        buttons.alignment = .centerY
        let content = NSStackView(views: [portrait, form] + (setupHint.map { [$0] } ?? []) + [buttons])
        content.orientation = .vertical
        content.alignment = .trailing
        content.spacing = 18
        content.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.addSubview(content)
        window.contentView = container
        let padding: CGFloat = 20
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: padding),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -padding),
            content.topAnchor.constraint(equalTo: container.topAnchor, constant: padding),
            content.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -padding),
            portrait.widthAnchor.constraint(equalToConstant: portraitSize.width),
            portrait.heightAnchor.constraint(equalToConstant: portraitSize.height),
            form.widthAnchor.constraint(equalTo: portrait.widthAnchor)
        ])
        if let setupHint {
            setupHint.textColor = .secondaryLabelColor
            setupHint.widthAnchor.constraint(equalTo: portrait.widthAnchor).isActive = true
        }
        updateAppearance()
        let size = content.fittingSize
        window.setContentSize(NSSize(width: size.width + 2 * padding, height: size.height + 2 * padding))
        window.defaultButtonCell = confirm.cell as? NSButtonCell
        window.initialFirstResponder = name
        window.center()
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
    }

    @objc private func updateAppearance() {
        puppy.chosenBreed = breeds[breed.indexOfSelectedItem].rawValue
        if let experience = age.selectedItem?.tag { puppy.experience = experience }
        puppy.dogGender = genders[gender.indexOfSelectedItem]
        puppy.chosenDogLook = looks[look.indexOfSelectedItem]
        let pet = puppy
        preview.setAccessibilityLabel("\(pet.age) preview, \(pet.breed.name)")
        preview.image = NSImage(size: portraitSize, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            PuppyArt.draw(in: context, rect: rect.insetBy(dx: 12, dy: 14), coat: pet.coat,
                          stage: pet.stage, pose: .idle, facing: 1, time: 1, phase: 0, visitor: false,
                          breed: pet.breed, wardrobe: pet.wardrobe, dogLook: pet.dogLook)
            return true
        }
    }

    @objc private func confirmChoices() {
        let enteredName = (name.currentEditor()?.string ?? name.stringValue)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        puppy.name = enteredName.isEmpty ? suggestedName : enteredName
        if onConfirm(puppy) { window.close() }
    }

    @objc private func shuffleName() {
        let currentName = name.currentEditor()?.string ?? name.stringValue
        suggestedName = PuppyNames.suggestion(excluding: namesInUse + [currentName, suggestedName])
        name.window?.makeFirstResponder(nil)
        name.stringValue = suggestedName
        name.selectText(nil)
    }
}
