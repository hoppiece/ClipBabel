import AppKit
import SwiftUI

@MainActor final class Preferences: ObservableObject {
    private let store: UserDefaults
    private(set) var ui: InterfaceStrings
    var onLanguage: (() -> Void)?
    @Published var language: InterfaceLanguage {
        didSet {
            guard language != oldValue else { return }
            store.set(language.rawValue, forKey: "interfaceLanguage")
            ui = .forLanguage(language)
            onLanguage?()
        }
    }
    static let limits = [1000, 5000, 10000, 20000, 30000, 50000]
    @Published var floatWindow: Bool {
        didSet {
            store.set(floatWindow, forKey: "floatWindow")
            onLevel?(floatWindow)
        }
    }
    @Published var onCopy: Bool {
        didSet {
            store.set(onCopy, forKey: "onCopy")
            onWatch?(onCopy)
        }
    }
    @Published var onOpen: Bool { didSet { store.set(onOpen, forKey: "onOpen") } }
    @Published var limit: Int {
        didSet {
            store.set(limit, forKey: "characterLimit")
            onLimit?()
        }
    }
    var onLevel: ((Bool) -> Void)?
    var onWatch: ((Bool) -> Void)?
    var onLimit: (() -> Void)?
    var limitNote: UIKey { limit == Self.limits.last ? .tooLongMax : .tooLong }

    init(store: UserDefaults = .standard) {
        self.store = store
        let selected = InterfaceLanguage(rawValue: store.string(forKey: "interfaceLanguage") ?? "") ?? .system
        language = selected
        ui = .forLanguage(selected)
        floatWindow = store.bool(forKey: "floatWindow")
        onCopy = store.bool(forKey: "onCopy")
        onOpen = store.object(forKey: "onOpen") as? Bool ?? true
        let value = store.integer(forKey: "characterLimit")
        limit = Self.limits.contains(value) ? value : 30000
    }
}

enum InputGate {
    // Cap pathological sequences of combining characters as well as visible characters.
    static let maxBytes = 2 * 1024 * 1024
    static func accepts(_ text: String, limit: Int) -> Bool {
        guard text.utf8.count <= maxBytes, limit >= 0 else { return false }
        if text.utf8.count <= limit { return true }
        return text.index(text.startIndex, offsetBy: limit + 1, limitedBy: text.endIndex) == nil
    }

    static func canReplace(_ text: String, range: NSRange, with replacement: String, limit: Int) -> Bool {
        guard accepts(replacement, limit: limit), let selection = Range(range, in: text) else { return false }
        if replacement.isEmpty { return true }
        return accepts(text.replacingCharacters(in: selection, with: replacement), limit: limit)
    }
}

@MainActor enum LocalClipboard {
    private static var own: (NSPasteboard.Name, Int)?
    static func isOwnWrite(_ board: NSPasteboard, _ count: Int) -> Bool {
        own?.0 == board.name && own?.1 == count
    }
    static func write(_ text: String, to board: NSPasteboard = .general) -> Bool {
        board.prepareForNewContents(with: .currentHostOnly)
        let ok = board.setString(text, forType: .string)
        if ok { own = (board.name, board.changeCount) }
        return ok
    }
}

enum ClipboardInput: Sendable {
    case text(String)
    case tooLarge, unsupported, concealed, changed, denied, unavailable

    // Check the advertised types before requesting any payload. Pattern detection
    // cannot identify arbitrary plain text or the confidential/temporary markers.
    static func rejection(denied: Bool, types: @autoclosure () -> [NSPasteboard.PasteboardType]?)
        -> ClipboardInput?
    {
        if denied { return .denied }
        let types = Set(types() ?? [])
        if types.contains(.init("org.nspasteboard.ConcealedType"))
            || types.contains(.init("org.nspasteboard.TransientType"))
        {
            return .concealed
        }
        return types.contains(.fileURL) || !types.contains(.string) ? .unsupported : nil
    }

    static func read(boardName: String, revision: Int, limit: Int) -> ClipboardInput {
        // Obtain the requested pasteboard by name on the reader queue. Never ask
        // the main thread to decode, lay out or tokenize an unbounded string.
        let board = NSPasteboard(name: .init(boardName))
        var denied = false
        if #available(macOS 15.4, *) { denied = board.accessBehavior == .alwaysDeny }
        let rejection = rejection(denied: denied, types: board.types)
        guard board.changeCount == revision else { return .changed }
        if let rejection { return rejection }
        guard let bytes = board.data(forType: .string) else {
            // A failed read in Ask mode doesn't establish that access was denied.
            if #available(macOS 15.4, *), board.accessBehavior == .alwaysDeny { return .denied }
            return .unavailable
        }
        guard bytes.count <= InputGate.maxBytes else { return .tooLarge }
        guard let value = String(data: bytes, encoding: .utf8) else { return .unsupported }
        guard InputGate.accepts(value, limit: limit) else { return .tooLarge }
        guard value.contains(where: { !$0.isWhitespace }) else { return .unsupported }
        return board.changeCount == revision ? .text(value) : .changed
    }
}

// The window follows the clipboard until the first edit. The panel can then
// continue to translate new copies without overwriting the in-memory draft.
@MainActor final class TranslationHub: NSObject, ObservableObject, NSMenuItemValidation {
    enum Trigger { case watch, open, refresh }
    let prefs: Preferences
    let board: NSPasteboard
    let clip: Workspace
    let draft: Workspace
    @Published private(set) var showingDraft = false
    var windowState: Workspace { showingDraft ? draft : clip }
    weak var input: NSTextView?
    var activity: ((Bool) -> Void)?
    private let worker = Worker()
    @Published private(set) var reading = false
    @Published private(set) var message: UIKey?
    private var watcher: Timer?
    private var request: Task<Void, Never>?
    private var revision: Int?
    private var observed = 0

    var limitExceeded: Bool { message == .tooLong || message == .tooLongMax }
    var emptyMessage: UIKey { message ?? (prefs.onCopy ? .waiting : .manual) }

    init(prefs: Preferences, board: NSPasteboard, modelURL: URL) {
        self.prefs = prefs
        self.board = board
        clip = Workspace(prefs: prefs, worker: worker, modelURL: modelURL)
        draft = Workspace(prefs: prefs, worker: worker, modelURL: modelURL)
        super.init()
        for state in [clip, draft] {
            state.activity = { [weak self] _ in
                guard let self else { return }
                activity?(clip.busy || draft.busy)
            }
        }
        prefs.onWatch = { [weak self] enabled in self?.watch(enabled) }
        prefs.onLimit = { [weak self] in self?.limitChanged() }
        watch(prefs.onCopy)
    }

    // A floating window can receive a click even when keyboard focus is elsewhere.
    var canSubmit: Bool { input?.hasMarkedText() != true && windowState.canSubmit }
    var canSubmitCommand: Bool { input?.window?.isKeyWindow == true && canSubmit }

    func submit() {
        guard canSubmit else { return }
        windowState.translate()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool { canSubmitCommand }

    @objc private func submitFromMenu(_ sender: NSMenuItem) {
        guard canSubmitCommand else { return }
        submit()
    }

    func addTranslateItem(to menu: NSMenu) {
        let item = menu.addItem(
            withTitle: prefs.ui[.translate], action: #selector(submitFromMenu(_:)), keyEquivalent: "\r")
        item.keyEquivalentModifierMask = .command
        item.target = self
    }

    func edit(_ text: String) {
        let previous = windowState.completedOutput
        if !showingDraft {
            draft.clear()
            draft.target = clip.target
            showingDraft = true
        }
        draft.edit(text, previous: previous)
    }

    func showClipboard() { showingDraft = false }

    func showDraft() {
        if draft.hasText { showingDraft = true }
    }

    func clearWindow() {
        if showingDraft {
            draft.clear()
        } else {
            clear()
        }
    }

    func switchModel(to url: URL) {
        let previous = clip.modelURL
        guard previous != url else { return }
        windowState.switchModel(to: url)
        (showingDraft ? clip : draft).switchModel(to: url)
        Task { await worker.unload(previous) }
    }

    private func watch(_ enabled: Bool) {
        watcher?.invalidate()
        watcher = nil
        guard enabled else {
            cancelRead()
            return
        }
        // Enabling automatic translation only subscribes to future copies.
        observed = board.changeCount
        let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        watcher = timer
    }

    func poll() {
        guard watcher != nil, board.changeCount != observed else { return }
        read(.watch)
    }

    private func cancelRead() {
        request?.cancel()
        request = nil
        if reading { revision = nil }
        reading = false
    }

    private func limitChanged() {
        cancelRead()
        draft.recheckLimit()
        if limitExceeded {
            message = nil
            revision = nil
        }
        if !InputGate.accepts(clip.source, limit: prefs.limit) {
            clip.clear()
            message = prefs.limitNote
            revision = nil
        }
    }

    func read(_ trigger: Trigger) {
        let number = board.changeCount
        let newCopy = watcher != nil && observed != number
        if watcher != nil { observed = number }
        // An explicit reload may translate our own copy. Automatic reads never do.
        if trigger != .refresh && LocalClipboard.isOwnWrite(board, number) {
            cancelRead()
            return
        }
        if trigger == .open && !prefs.onOpen && !newCopy {
            if revision != number {
                clear()
                // The new item has not been read. It remains eligible if the user enables onOpen.
                revision = nil
            }
            return
        }
        if trigger != .refresh && number == revision { return }
        cancelRead()
        clip.clear()
        message = nil
        revision = number
        reading = true
        let limit = prefs.limit
        let name = board.name.rawValue
        request = Task {
            let value = await Task.detached(priority: .userInitiated) {
                ClipboardInput.read(boardName: name, revision: number, limit: limit)
            }.value
            guard !Task.isCancelled else { return }
            self.request = nil
            self.reading = false
            guard self.board.changeCount == number else {
                self.revision = nil
                if trigger != .watch { self.message = .changed }
                return
            }
            switch value {
            case .text(let text):
                if !draft.hasText { showClipboard() }
                clip.accept(text)
            case .tooLarge: self.message = self.prefs.limitNote
            case .unsupported: self.message = .unsupported
            case .concealed: self.message = .concealed
            case .denied:
                self.message = .clipboardDenied
                self.revision = nil
            case .unavailable:
                self.message = .clipboardUnavailable
                self.revision = nil
            case .changed: self.message = .changed
            }
        }
    }

    func clear() {
        cancelRead()
        clip.clear()
        message = nil
        if watcher != nil { observed = board.changeCount }
        revision = board.changeCount
    }

    func shutDown() async {
        watch(false)
        clear()
        draft.clear()
        await worker.shutDown()
    }
}
