import AppKit
import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let prefs = Preferences()
    private var ui: InterfaceStrings { prefs.ui }
    private let library = ModelLibrary()
    private var hub: TranslationHub!
    private let popover = NSPopover()
    private var settingsWindow: NSWindow?
    private var animation: StatusAnimation?
    private var window: NSWindow!
    private var status: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        makeMenus()
        makeStatusItem()
        prefs.onLanguage = { [weak self] in self?.refreshLanguage() }
        prefs.onLevel = { [weak self] _ in self?.updateLevel() }
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 310),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false)
        window.title = InterfaceStrings.appName
        window.titleVisibility = .visible
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let setup = Setup(
            model: library.standard, prefs: prefs, settings: { [weak self] in self?.showSettings() },
            quit: { NSApp.terminate(nil) })
        let setupHost = NSHostingView(rootView: setup)
        setupHost.sizingOptions = []
        window.contentView = setupHost
        window.contentMinSize = .init(width: 500, height: 310)
        library.didSelect = { [weak self] url in
            guard let self else { return }
            if let hub { hub.switchModel(to: url) } else { startTranslation(modelURL: url) }
        }
        library.start()
        if library.standard.phase == .verifying {
            // Use the translation window size immediately on a normal relaunch.
            window.setContentSize(.init(width: 620, height: 530))
        }
        window.center()
        updateLevel()
        showWindow()
    }

    // The clipboard reader and model worker are created only after consent and verification.
    private func startTranslation(modelURL: URL) {
        hub = TranslationHub(prefs: prefs, board: .general, modelURL: modelURL)
        makeMenus()
        hub.activity = { [weak self] in self?.animation?.setBusy($0) }
        let root = TranslationWindow(hub: hub, settings: { [weak self] in self?.showSettings() })
        let size = window.contentLayoutRect.size
        if size.height < 375 {
            window.setContentSize(.init(width: max(size.width, 620), height: 530))
            window.center()
        }
        window.contentView = NSHostingView(rootView: root)
        window.contentView?.layoutSubtreeIfNeeded()
        window.makeFirstResponder(window.initialFirstResponder)
        window.contentMinSize = .init(width: 480, height: 375)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return true
    }

    private func refreshLanguage() {
        makeMenus()
        settingsWindow?.title = ui[.settings]
        animation?.updateLanguage(ui)
    }

    private func updateLevel() {
        let level: NSWindow.Level = prefs.floatWindow ? .floating : .normal
        window.level = level
        settingsWindow?.level = level
    }

    @objc private func showSettings() {
        popover.performClose(nil)
        if settingsWindow == nil {
            let panel = NSWindow(
                contentRect: .init(x: 0, y: 0, width: 436, height: library.ready ? 500 : 354),
                styleMask: [.titled, .closable], backing: .buffered, defer: false)
            panel.title = ui[.settings]
            panel.isReleasedWhenClosed = false
            panel.isRestorable = false
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            panel.contentView = NSHostingView(rootView: SettingsPane(library: library, prefs: prefs))
            panel.center()
            settingsWindow = panel
        }
        updateLevel()
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func togglePanel() {
        guard let button = status.button else { return }
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            popover.performClose(nil)
            let menu = NSMenu()
            menu.addItem(withTitle: ui[.showWindow], action: #selector(showWindow), keyEquivalent: "")
                .target = self
            menu.addItem(withTitle: ui[.settingsMenu], action: #selector(showSettings), keyEquivalent: ",")
                .target = self
            menu.addItem(.separator())
            menu.addItem(
                withTitle: ui[.quit], action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
            ).target = NSApp
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
            return
        }
        guard let hub else {
            showWindow()
            return
        }
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        hub.read(.open)
        // On a mirrored menu bar the status item's window can belong to another display.
        let screen =
            NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
            ?? button.window?.screen ?? NSScreen.main
        makePopover(hub: hub, screenHeight: screen?.visibleFrame.height ?? 800)
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        library.experimental.suspend()
        guard let hub else {
            library.standard.suspend()
            return .terminateNow
        }
        // Metal must release the loaded weights before the C++ runtime tears down its devices.
        Task {
            await hub.shutDown()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    @objc func showWindow() {
        guard let window else { return }
        popover.performClose(nil)
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func showHelp() {
        showWindow()
        let help = NSAlert()
        help.messageText = InterfaceStrings.appName
        let guide = hub == nil ? ui[.setupRequired] : ui[.helpIntro]
        help.informativeText = guide + "\n\nBuilt with PLaMo"
        help.addButton(withTitle: ui[.close])
        help.addButton(withTitle: ui[.licenseTitle] + " ↗")
        let url = ui.modelLicenseURL
        help.beginSheetModal(for: window) { response in
            if response == .alertSecondButtonReturn { NSWorkspace.shared.open(url) }
        }
    }

    private func makeMenus() {
        let menuBar = NSMenu()
        func submenu(_ name: String) -> NSMenu {
            let item = menuBar.addItem(withTitle: name, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: name)
            item.submenu = menu
            return menu
        }
        let app = submenu(InterfaceStrings.appName)
        app.addItem(withTitle: ui[.settingsMenu], action: #selector(showSettings), keyEquivalent: ",")
            .target = self
        app.addItem(withTitle: ui[.help], action: #selector(showHelp), keyEquivalent: "").target = self
        app.addItem(.separator())
        app.addItem(withTitle: ui[.hide], action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: ui[.quit], action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = submenu(ui[.edit])
        edit.addItem(withTitle: ui[.undo], action: NSSelectorFromString("undo:"), keyEquivalent: "z")
        edit.addItem(withTitle: ui[.redo], action: NSSelectorFromString("redo:"), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: ui[.cut], action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: ui[.copy], action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: ui[.paste], action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: ui[.selectAll], action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        if let hub {
            edit.addItem(.separator())
            hub.addTranslateItem(to: edit)
        }
        let windowMenu = submenu(ui[.window])
        windowMenu.addItem(
            withTitle: ui[.close], action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(
            withTitle: ui[.minimize], action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: ui[.showWindow], action: #selector(showWindow), keyEquivalent: "")
            .target = self
        NSApp.mainMenu = menuBar
    }

    private func makeStatusItem() {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = status.button {
            button.target = self
            button.action = #selector(togglePanel)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            animation = StatusAnimation(button, ui: ui)
        }
    }

    private func makePopover(hub: TranslationHub, screenHeight: CGFloat) {
        popover.behavior = .transient
        // A close followed by an immediate reopen should never lose the second click.
        popover.animates = false
        let quick = QuickPanel(
            hub: hub, screenHeight: screenHeight, show: { [weak self] in self?.showWindow() },
            settings: { [weak self] in self?.showSettings() },
            close: { [weak self] in self?.popover.close() },
            quit: { NSApp.terminate(nil) })
        popover.contentViewController = NSHostingController(rootView: quick)
    }
}
