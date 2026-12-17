import AppKit
import SwiftUI

// Exercise menu validation without activating the test process or changing the user's key window.
private final class EditorTestWindow: NSWindow {
    var active = false {
        didSet {
            let name = active ? NSWindow.didBecomeKeyNotification : NSWindow.didResignKeyNotification
            NotificationCenter.default.post(name: name, object: self)
        }
    }
    override var isKeyWindow: Bool { active }
}

extension TranslationTests {
    @MainActor static func checkEditor(_ hub: TranslationHub) async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        hub.prefs.onCopy = false
        hub.clear()
        hub.showClipboard()
        let host = NSHostingView(rootView: TranslationWindow(hub: hub, settings: {}))
        let window = EditorTestWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 375),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        guard let input = window.initialFirstResponder as? LocalTextView, input.isEditable,
            input.board.name == hub.board.name, window.makeFirstResponder(input)
        else { throw TranslationError.inference }
        let menu = NSMenu()
        hub.addTranslateItem(to: menu)
        let command = menu.items[0]
        func enabled() -> Bool {
            menu.update()
            return command.isEnabled
        }
        guard
            let key = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: "\r",
                charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)
        else { throw TranslationError.inference }
        window.active = true
        precondition(!enabled())
        let none = NSRange(location: NSNotFound, length: 0)
        input.setMarkedText("あす", selectedRange: NSRange(location: 2, length: 0), replacementRange: none)
        precondition(input.hasMarkedText() && !hub.draft.hasText)
        input.insertText("明日", replacementRange: none)
        try await Task.sleep(for: .milliseconds(100))
        precondition(hub.windowState.source == "明日" && window.firstResponder === input)
        precondition(enabled())
        window.active = false
        try await Task.sleep(for: .milliseconds(100))
        precondition(!enabled())
        _ = menu.performKeyEquivalent(with: key)
        precondition(!hub.draft.busy)
        precondition(!window.performKeyEquivalent(with: key) && !hub.draft.busy)
        precondition(hub.canSubmit)
        hub.submit()
        precondition(hub.draft.busy)
        hub.draft.resetResult()
        window.active = true
        try await Task.sleep(for: .milliseconds(100))
        precondition(enabled() && window.performKeyEquivalent(with: key) && hub.draft.busy)
        hub.draft.resetResult()
        try await Task.sleep(for: .milliseconds(100))
        input.setMarkedText("は", selectedRange: NSRange(location: 1, length: 0), replacementRange: none)
        try await Task.sleep(for: .milliseconds(100))
        precondition(!enabled() && !window.performKeyEquivalent(with: key))
        precondition(!hub.canSubmit)
        hub.submit()
        precondition(!hub.windowState.busy)
        input.insertText("", replacementRange: none)
        try await Task.sleep(for: .milliseconds(100))
        precondition(enabled() && window.performKeyEquivalent(with: key) && hub.draft.busy)
        hub.draft.resetResult()
        input.insertNewline(nil)
        _ = LocalClipboard.write("会いましょう。", to: hub.board)
        input.paste(nil)
        precondition(hub.draft.source == "明日\n会いましょう。")
        input.setSelectedRange(NSRange(location: 0, length: 2))
        input.cut(nil)
        precondition(hub.board.string(forType: .string) == "明日" && hub.draft.source == "\n会いましょう。")
        try await Task.sleep(for: .milliseconds(100))
        input.undoManager?.undo()
        try await Task.sleep(for: .milliseconds(100))
        precondition(hub.draft.source == "明日\n会いましょう。")
        input.undoManager?.redo()
        precondition(hub.draft.source == "\n会いましょう。")
        try await Task.sleep(for: .milliseconds(850))
        precondition(!hub.draft.busy && hub.draft.error == nil && hub.draft.output.isEmpty)
        hub.clearWindow()
        try await Task.sleep(for: .milliseconds(100))
        precondition(input.string.isEmpty && input.undoManager?.canUndo == false)
        // Programmatic readers skip marked items, but explicit paste still inserts their plain text.
        let markers: [NSPasteboard.PasteboardType] = [
            .init("org.nspasteboard.ConcealedType"), .init("org.nspasteboard.TransientType"), .fileURL,
        ]
        for (index, marker) in markers.enumerated() {
            let text = "example-\(index).txt"
            hub.board.prepareForNewContents(with: .currentHostOnly)
            hub.board.setString(marker == .fileURL ? "file:///example.txt" : "", forType: marker)
            hub.board.setString(text, forType: .string)
            input.selectAll(nil)
            input.paste(nil)
            precondition(hub.draft.source == text && !hub.draft.busy)
        }
        var starts = 0
        hub.draft.activity = { if $0 { starts += 1 } }
        precondition(enabled() && menu.performKeyEquivalent(with: key))
        precondition(hub.draft.busy && !enabled())
        hub.submit()
        precondition(starts == 1)
        hub.clearWindow()
        print("Command-Return dispatch, menu validation and IME isolation PASS")
        print("Editable source, IME composition, newline, explicit paste, cut, undo and redo PASS")
    }
}
