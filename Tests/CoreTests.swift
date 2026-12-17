import AppKit

extension TranslationTests {
    static func checkInputAndSegments() throws {
        let selection = NSRange(location: 1, length: 2)
        guard InputGate.canReplace("a🌿c", range: selection, with: "あ", limit: 3),
            !InputGate.canReplace("a🌿c", range: selection, with: "あい", limit: 3),
            InputGate.accepts(String(repeating: "語", count: 30000), limit: 30000),
            !InputGate.accepts(String(repeating: "字", count: 30001), limit: 30000),
            !InputGate.accepts(String(repeating: "あ", count: 500000), limit: 30000)
        else {
            throw TranslationError.size
        }
        // Count one token per character so CI can test the exact split boundary without weights.
        func tokens(_ text: String) -> [Int32] { Array(repeating: 1, count: text.count) }
        for length in [3999, 4000, 8400] {
            let source = String(repeating: "語", count: length)
            let document = try Document(source, tokenize: tokens)
            precondition((document.segments.count > 1) == (length >= 4000))
            precondition(document.segments.map(\.original).joined() == source)
            if length >= 4000 {
                precondition(document.segments.allSatisfy { $0.tokens.count <= Document.segmentLimit })
            }
        }
        let source = "  First.\r\n\r\n次の段落です。\n"
        let paragraphs = try Document(source, forceSegments: true, tokenize: tokens)
        precondition(paragraphs.segments.count == 2)
        precondition(paragraphs.segments.map(\.original).joined() == source)
        precondition(paragraphs.segments[0].displayed(" 最初。 ") == "  最初。\r\n\r\n")
        print("PASS input limits, split boundary, whitespace and paragraphs")
    }

    @MainActor static func checkOfflineClipboard() async throws {
        let board = NSPasteboard.withUniqueName()
        let suite = "offline." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            board.releaseGlobally()
            defaults.removePersistentDomain(forName: suite)
        }
        let prefs = Preferences(store: defaults)
        let hub = TranslationHub(
            prefs: prefs, board: board,
            modelURL: FileManager.default.temporaryDirectory.appendingPathComponent(suite))
        func read(_ text: String, marker: String? = nil) -> ClipboardInput {
            board.prepareForNewContents(with: .currentHostOnly)
            if let marker { board.setString("", forType: .init(marker)) }
            board.setString(text, forType: .string)
            return ClipboardInput.read(
                boardName: board.name.rawValue, revision: board.changeCount, limit: 1000)
        }
        func unexpectedRead() -> [NSPasteboard.PasteboardType]? {
            preconditionFailure("A denied read must not query the pasteboard")
        }
        guard case .denied = ClipboardInput.rejection(denied: true, types: unexpectedRead()),
            case .unsupported = ClipboardInput.rejection(denied: false, types: [.fileURL, .string]),
            case .text("hello") = read("hello"),
            case .tooLarge = read(String(repeating: "字", count: 500_000)),
            case .concealed = read("test", marker: "org.nspasteboard.ConcealedType"),
            case .concealed = read("test", marker: "org.nspasteboard.TransientType"),
            case .unsupported = read("  \n")
        else { throw TranslationError.inference }
        // Advertise a string without supplying data. The next open may retry the same revision.
        board.declareTypes([.string], owner: nil)
        hub.read(.open)
        for _ in 0..<100 where hub.reading { try await Task.sleep(for: .milliseconds(10)) }
        precondition(hub.message == .clipboardUnavailable)
        hub.read(.open)
        precondition(hub.reading)
        hub.clear()
        precondition(MemoryUsage.current != "—")
        hub.edit(String(repeating: "A", count: 1001))
        prefs.limit = 1000
        precondition(hub.draft.error == .tooLong)
        hub.draft.target = .japanese
        precondition(hub.draft.error == .tooLong && !hub.draft.busy)
        prefs.limit = 5000
        precondition(!hub.draft.busy && hub.draft.error == nil)
        hub.edit(" ")
        hub.draft.translate()
        precondition(hub.draft.error == .empty)
        hub.draft.target = .automatic
        precondition(hub.draft.error == nil && !hub.draft.busy)
        hub.draft.edit("Draft", previous: "Earlier result")
        hub.draft.target = .english
        hub.switchModel(to: hub.draft.modelURL.appendingPathExtension("new"))
        precondition(!hub.draft.busy && hub.draft.displayedOutput == "Earlier result")
        hub.showClipboard()
        hub.showDraft()
        precondition(hub.windowState.source == "Draft" && hub.clip.source.isEmpty)
        hub.clearWindow()
        precondition(hub.draft.displayedOutput.isEmpty)
        print("PASS clipboard filtering, access denial, draft isolation and manual model/limit changes")
        try await checkEditor(hub)
        await hub.shutDown()
    }
}
