import AppKit

extension TranslationTests {
    @MainActor static func checkClipboard(file: URL) async throws {
        let board = NSPasteboard.withUniqueName()
        let suite = "clipboard." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            board.releaseGlobally()
            defaults.removePersistentDomain(forName: suite)
        }
        let prefs = Preferences(store: defaults)
        let hub = TranslationHub(prefs: prefs, board: board, modelURL: file)
        var translations = 0
        hub.clip.activity = { if $0 { translations += 1 } }

        func copy(_ text: String, marked: String? = nil) {
            board.prepareForNewContents(with: .currentHostOnly)
            if let marked { board.setString("", forType: .init(marked)) }
            board.setString(text, forType: .string)
        }
        func waitForResult() async throws {
            for _ in 0..<1000 {
                if !hub.reading && !hub.clip.busy { return }
                try await Task.sleep(for: .milliseconds(20))
            }
            throw TranslationError.inference
        }

        precondition(!prefs.onCopy && prefs.onOpen)
        copy("The meeting is on Friday.")
        hub.poll()
        precondition(!hub.reading && hub.clip.source.isEmpty)
        hub.read(.open)
        try await waitForResult()
        precondition(hub.clip.output.contains("金曜") && translations == 1)
        precondition(board.string(forType: .string) == "The meeting is on Friday.")
        hub.read(.open)
        precondition(!hub.reading && translations == 1)
        prefs.onOpen = false
        prefs.onCopy = true
        hub.clip.copyResult(to: board)
        hub.poll()
        hub.read(.open)
        precondition(!hub.reading && hub.clip.output.contains("金曜") && translations == 1)

        copy(String(repeating: "A new train will arrive this evening. ", count: 500))
        hub.poll()
        for _ in 0..<100 where hub.reading { try await Task.sleep(for: .milliseconds(10)) }
        precondition(hub.clip.busy)
        copy("月曜日に会いましょう。")
        hub.poll()
        hub.read(.open)
        try await waitForResult()
        precondition(hub.clip.output.contains("Monday") && translations == 3)
        print("Latest copy wins, menu reuses the result and output never loops PASS")

        for mark in ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"] {
            copy("Test", marked: mark)
            hub.poll()
            try await waitForResult()
            precondition(hub.message == .concealed && hub.clip.source.isEmpty)
        }
        copy(String(repeating: "字", count: 500_000))
        hub.poll()
        try await waitForResult()
        precondition(hub.limitExceeded && hub.clip.output.isEmpty && translations == 3)
        prefs.onCopy = false
        copy("Please bring the file on Friday.")
        hub.poll()
        hub.read(.open)
        precondition(!hub.reading && hub.clip.source.isEmpty && translations == 3)
        hub.read(.refresh)
        try await waitForResult()
        precondition(hub.clip.output.contains("金曜") && translations == 4)
        hub.clear()
        precondition(hub.clip.source.isEmpty && hub.clip.output.isEmpty)
        copy("Please send the report on Friday.")
        hub.read(.open)
        precondition(!hub.reading && hub.clip.source.isEmpty)
        prefs.onOpen = true
        hub.read(.open)
        try await waitForResult()
        precondition(hub.clip.output.contains("金曜") && translations == 5)
        await hub.shutDown()
        print("Concealed, transient, oversized and manual clipboard handling PASS")
    }
}
