import AppKit
import SwiftUI

extension TranslationTests {
    @MainActor static func checkEditor(_ hub: TranslationHub) async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        hub.prefs.onCopy = false
        hub.clear()
        hub.showClipboard()
        let host = NSHostingView(rootView: TranslationWindow(hub: hub, settings: {}))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 375),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        guard let input = window.initialFirstResponder as? LocalTextView, input.isEditable,
            input.board.name == hub.board.name, window.makeFirstResponder(input)
        else { throw TranslationError.inference }
        let none = NSRange(location: NSNotFound, length: 0)
        input.setMarkedText("あす", selectedRange: NSRange(location: 2, length: 0), replacementRange: none)
        precondition(input.hasMarkedText() && !hub.draft.hasText)
        input.insertText("明日", replacementRange: none)
        try await Task.sleep(for: .milliseconds(100))
        precondition(hub.windowState.source == "明日" && window.firstResponder === input)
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
        print("Editable source, IME composition, newline, explicit paste, cut, undo and redo PASS")
    }
}
