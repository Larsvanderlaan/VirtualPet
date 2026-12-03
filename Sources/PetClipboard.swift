import AppKit

@MainActor
enum PetClipboard {
    static func text(from pasteboard: NSPasteboard = .general) -> String? {
        for kind in [NSPasteboard.PasteboardType.string, .URL] {
            if let text = pasteboard.string(forType: kind)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !text.isEmpty { return text }
        }
        return nil
    }

    static func copy(_ text: String, to pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}

@MainActor
final class LinkInput: NSTextField {
    func withPasteButton() -> NSStackView {
        let button = NSButton(title: "Paste", target: self, action: #selector(pasteLink))
        let row = NSStackView(views: [self, button])
        row.frame.size = NSSize(width: 320, height: 24)
        row.spacing = 6
        row.alignment = .firstBaseline
        widthAnchor.constraint(greaterThanOrEqualToConstant: 245).isActive = true
        return row
    }

    @objc private func pasteLink() {
        guard let text = PetClipboard.text() else { NSSound.beep(); return }
        currentEditor()?.string = text
        stringValue = text
    }
}
