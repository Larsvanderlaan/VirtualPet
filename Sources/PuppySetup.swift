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
final class PuppySetup: NSObject {
    enum Mode {
        case firstPuppy(Pet)
        case adoption(Breed)
        case edit(Pet)
    }

    struct Selection {
        let breed: Breed
        let name: String
        let gender: DogGender?
        let look: DogLook?
    }

    private let namesInUse: [String]
    private let mode: Mode
    private var suggestedName: String
    private let breeds = Breed.allCases.filter { $0 != .cat }
    private let genders: [DogGender?] = [nil] + DogGender.allCases.map(Optional.some)
    private let looks: [DogLook?] = [nil] + DogLook.allCases.map(Optional.some)
    private let name = NSTextField()
    private let breed = NSPopUpButton(frame: .zero, pullsDown: false)
    private let gender = NSPopUpButton(frame: .zero, pullsDown: false)
    private let look = NSPopUpButton(frame: .zero, pullsDown: false)

    init(_ mode: Mode, namesInUse: [String]) {
        self.mode = mode
        self.namesInUse = namesInUse
        let existingDog: Pet?
        let defaultBreed: Breed
        switch mode {
        case .firstPuppy(let dog), .edit(let dog):
            existingDog = dog
            defaultBreed = dog.breed
        case .adoption(let breed):
            existingDog = nil
            defaultBreed = breed
        }
        suggestedName = existingDog?.name ?? PuppyNames.suggestion(excluding: namesInUse)
        super.init()

        name.stringValue = suggestedName
        name.setAccessibilityLabel("Dog name")
        name.widthAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true

        breed.addItems(withTitles: breeds.map(\.name))
        breed.selectItem(withTitle: defaultBreed.name)
        breed.setAccessibilityLabel("Breed")

        gender.addItems(withTitles: genders.map { $0?.label ?? "Unspecified" })
        gender.selectItem(at: genders.firstIndex(of: existingDog?.dogGender) ?? 0)
        gender.setAccessibilityLabel("Gender")

        look.addItems(withTitles: looks.map { $0?.label ?? "Automatic" })
        look.selectItem(at: looks.firstIndex(of: existingDog?.chosenDogLook) ?? 0)
        look.setAccessibilityLabel("Look")
    }

    func run() -> Selection? {
        let shuffle = NSButton(title: "Shuffle", target: self, action: #selector(shuffleName))
        shuffle.setAccessibilityLabel("Shuffle dog name")
        let nameRow = NSStackView(views: [name, shuffle])
        nameRow.alignment = .firstBaseline
        nameRow.spacing = 6

        let alert = NSAlert()
        switch mode {
        case .firstPuppy:
            alert.messageText = "Set up your first puppy"
            alert.addButton(withTitle: "Meet Your Puppy")
            alert.addButton(withTitle: "Later")
        case .adoption:
            alert.messageText = "Adopt a puppy"
            alert.informativeText = "Your other dogs will stay in My Dogs."
            alert.addButton(withTitle: "Adopt")
            alert.addButton(withTitle: "Cancel")
        case .edit:
            alert.messageText = "Edit dog"
            alert.addButton(withTitle: "Save Changes")
            alert.addButton(withTitle: "Cancel")
        }
        alert.buttons.last?.keyEquivalent = "\u{1b}"
        let form = NSGridView(views: [
            [NSTextField(labelWithString: "Breed"), breed],
            [NSTextField(labelWithString: "Name"), nameRow],
            [NSTextField(labelWithString: "Gender"), gender],
            [NSTextField(labelWithString: "Look"), look]
        ])
        form.rowSpacing = 8
        form.columnSpacing = 12
        form.column(at: 0).xPlacement = .trailing
        form.column(at: 1).xPlacement = .leading
        alert.accessoryView = form
        alert.window.initialFirstResponder = name

        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn,
              breeds.indices.contains(breed.indexOfSelectedItem) else { return nil }
        let enteredName = (name.currentEditor()?.string ?? name.stringValue)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Selection(breed: breeds[breed.indexOfSelectedItem],
                         name: enteredName.isEmpty ? suggestedName : enteredName,
                         gender: genders[gender.indexOfSelectedItem],
                         look: looks[look.indexOfSelectedItem])
    }

    @objc private func shuffleName() {
        let currentName = name.currentEditor()?.string ?? name.stringValue
        suggestedName = PuppyNames.suggestion(excluding: namesInUse + [currentName, suggestedName])
        name.window?.makeFirstResponder(nil)
        name.stringValue = suggestedName
        name.selectText(nil)
    }
}
