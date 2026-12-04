import AppKit
import SwiftUI
#if VIRTUALPET_SPARKLE
import Sparkle
#endif

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = Controller()
    private let popover = NSPopover()
    private var receivedOpenURL = false
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    #if VIRTUALPET_SPARKLE
    private var updateController: SPUStandardUpdaterController?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        configureMenu()
        if let button = status.button {
            button.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "Pawalong")
            button.toolTip = "Pawalong"
            button.target = self
            button.action = #selector(toggle)
        }
        status.autosaveName = "VirtualPet"
        popover.behavior = .transient
        popover.animates = false
        #if VIRTUALPET_SPARKLE
        updateController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        let updateAction: (() -> Void)? = { [weak self] in
            self?.popover.performClose(nil)
            NSApp.activate(ignoringOtherApps: true)
            self?.updateController?.checkForUpdates(nil)
        }
        #else
        let updateAction: (() -> Void)? = nil
        #endif
        let panel = CarePanel(app: controller, checkForUpdates: updateAction) { [weak self] in
            self?.popover.performClose(nil)
        }
        popover.contentViewController = NSHostingController(rootView: panel)
        controller.badge = { [weak self] count in
            self?.status.button?.title = count > 0 ? " \(count)" : ""
            self?.status.button?.setAccessibilityLabel(count > 0 ? "Pawalong, \(count) Friends notifications" : "Pawalong")
        }
        controller.launch { [weak self] in self?.show() }
        if controller.showingFriends || controller.recoveryRequired { show() }
        if controller.shouldOfferFirstPuppySetup {
            Task { [weak self] in
                guard let self, !self.receivedOpenURL else { return }
                self.controller.chooseFirstPuppy()
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(displayChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        receivedOpenURL = true
        if let file = urls.first(where: { $0.isFileURL && $0.pathExtension == DogBackup.fileExtension }) {
            Task { controller.openDogBackupFile(file) }
            return
        }
        if let restore = urls.first(where: DogBackup.isRestoreLink) {
            Task { controller.openDogBackupLink(restore.absoluteString) }
            return
        }
        if let invite = urls.first(where: { Invite($0.absoluteString) != nil }) {
            controller.openInvite(invite.absoluteString)
        }
    }

    @objc private func displayChanged() { controller.displayChanged() }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil) } else { show() }
    }

    private func show() {
        guard !popover.isShown, let button = status.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func configureMenu() {
        let main = NSMenu()
        let applicationItem = NSMenuItem()
        let application = NSMenu(title: "Pawalong")
        application.addItem(withTitle: "Quit Pawalong", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        applicationItem.submenu = application
        main.addItem(applicationItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }
}

@main
enum VirtualPet {
    @MainActor static func main() {
        let system = NSApplication.shared
        system.setActivationPolicy(.accessory)
        let owner = AppDelegate()
        system.delegate = owner
        withExtendedLifetime(owner) { system.run() }
    }
}
