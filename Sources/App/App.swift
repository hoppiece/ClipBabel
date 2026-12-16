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
    private let model = ModelStore()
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
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 530),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false)
        window.title = InterfaceStrings.appName
        window.titleVisibility = .visible
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let setup = Setup(
            model: model, prefs: prefs, settings: { [weak self] in self?.showSettings() },
            quit: { NSApp.terminate(nil) })
        let setupHost = NSHostingView(rootView: setup)
        // Keep the scrollable license from changing the window's preferred size.
        setupHost.sizingOptions = []
        window.contentView = setupHost
        window.contentMinSize = .init(width: 520, height: 440)
        model.didBecomeReady = { [weak self] in self?.startTranslation() }
        model.checkInstallation()
        window.center()
        updateLevel()
        showWindow()
    }

    // The clipboard reader and model worker are created only after consent and verification.
    private func startTranslation() {
        guard model.ready, hub == nil else { return }
        hub = TranslationHub(prefs: prefs, board: .general, modelURL: model.files.installed)
        hub.clip.activity = { [weak self] in self?.animation?.setBusy($0) }
        let root = TranslationWindow(hub: hub, settings: { [weak self] in self?.showSettings() })
        window.contentView = NSHostingView(rootView: root)
        window.contentMinSize = .init(width: 480, height: 375)
        makePopover()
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
                contentRect: .init(x: 0, y: 0, width: 436, height: 354),
                styleMask: [.titled, .closable], backing: .buffered, defer: false)
            panel.title = ui[.settings]
            panel.isReleasedWhenClosed = false
            panel.isRestorable = false
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            panel.contentView = NSHostingView(rootView: SettingsPane(prefs: prefs))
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
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let hub else {
            model.cancel()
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
        help.addButton(withTitle: ui[.licenseButton])
        help.beginSheetModal(for: window) { [weak self] response in
            if response == .alertSecondButtonReturn { self?.showLicense() }
        }
    }

    private func showLicense() {
        guard
            let url = Bundle.main.url(
                forResource: "PLaMo-" + ui.code, withExtension: "txt", subdirectory: "Licenses"),
            let terms = try? String(contentsOf: url, encoding: .utf8)
        else { return }
        let alert = NSAlert()
        alert.messageText = ui[.licenseTitle]
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 440, height: 310))
        let text = NSTextView(frame: scroll.bounds)
        text.isEditable = false
        text.writingToolsBehavior = .none
        text.font = .systemFont(ofSize: 13)
        text.string = terms
        text.textContainerInset = .init(width: 7, height: 7)
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        alert.accessoryView = scroll
        alert.addButton(withTitle: ui[.close])
        alert.beginSheetModal(for: window)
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
        edit.addItem(withTitle: ui[.copy], action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: ui[.selectAll], action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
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

    private func makePopover() {
        popover.behavior = .transient
        // A close followed by an immediate reopen should never lose the second click.
        popover.animates = false
        let quick = QuickPanel(
            hub: hub, show: { [weak self] in self?.showWindow() },
            settings: { [weak self] in self?.showSettings() },
            close: { [weak self] in self?.popover.close() },
            quit: { NSApp.terminate(nil) })
        popover.contentViewController = NSHostingController(rootView: quick)
        popover.contentSize = NSSize(width: 384, height: 336)
    }
}
