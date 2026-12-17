import Foundation

// Run explicitly with a local model for which you have accepted PFN's license.
@main
enum TranslationTests {
    static func main() async throws {
        guard (2...3).contains(CommandLine.arguments.count) else { throw TranslationError.load }
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        guard ModelFiles.verify(file) else { throw TranslationError.load }
        let eightB = CommandLine.arguments.dropFirst(2).first.flatMap {
            $0.isEmpty ? nil : URL(fileURLWithPath: $0)
        }
        if let eightB, !ModelFiles.verify(eightB, model: .eightB) { throw TranslationError.load }
        let selection = NSRange(location: 1, length: 2)
        guard InputGate.canReplace("a🌿c", range: selection, with: "あ", limit: 3),
            !InputGate.canReplace("a🌿c", range: selection, with: "あい", limit: 3),
            InputGate.accepts(String(repeating: "語", count: 30000), limit: 30000),
            !InputGate.accepts(String(repeating: "字", count: 30001), limit: 30000),
            !InputGate.accepts(String(repeating: "あ", count: 500000), limit: 30000)
        else {
            throw TranslationError.size
        }
        try check(Translator(file: file))
        try await checkClipboard(file: file, eightB: eightB)
        print("PASS")
    }

    private static func check(_ engine: Translator) throws {
        let cases: [(String, Target, String)] = [
            ("会議は来週の月曜日に変更されました。", .automatic, "Monday"),
            ("Please check the attached file.", .japanese, "ファイル"),
            ("資料を金曜日までに送ってください。", .english, "Friday"),
        ]
        for (source, target, word) in cases {
            let result = try engine.translate(source, into: target)
            print(result.text)
            guard result.text.localizedCaseInsensitiveContains(word), result.historyCount == 0 else {
                throw TranslationError.inference
            }
        }
        do {
            _ = try engine.translate(" \n ", into: .automatic)
            throw TranslationError.inference
        } catch TranslationError.empty {}
        for n in [3999, 4000, 8400] {
            let text = String(repeating: " apple", count: n)
            let doc = try engine.document(text)
            print(doc.sourceCount, "tokens", doc.segments.count, "segments")
            guard doc.sourceCount == n, (doc.segments.count > 1) == (n >= 4000),
                doc.segments.map(\.original).joined() == text
            else { throw TranslationError.inference }
        }
        let text = "We will meet on Friday.\r\n\r\nPlease bring your notes.\nThe meeting starts at noon."
        var counts = [Int: Int]()
        let result = try engine.translate(text, into: .automatic, forceSegments: true) {
            counts[$0.part] = $0.historyCount
        }
        guard counts == [1: 0, 2: 1, 3: 2], result.text.contains("\r\n\r\n"),
            result.text.contains("金曜"), !result.text.contains("<|plamo:")
        else { throw TranslationError.inference }
        let second = try engine.translate("Thank you!", into: .japanese)
        guard second.historyCount == 0 else { throw TranslationError.inference }
        print("Pair history, boundaries and reset PASS")
    }
}
