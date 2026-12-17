import Foundation
import Synchronization

// Use --offline for model-free checks or provide a licensed model for inference tests.
@main
enum TranslationTests {
    static func main() async throws {
        try checkInputAndSegments()
        if CommandLine.arguments.dropFirst().elementsEqual(["--offline"]) {
            try await checkOfflineClipboard()
            return
        }
        guard (2...3).contains(CommandLine.arguments.count) else { throw TranslationError.load }
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        guard await ModelVerifier.shared.verify(file, model: .twoB) else { throw TranslationError.load }
        let eightB = CommandLine.arguments.dropFirst(2).first.flatMap {
            $0.isEmpty ? nil : URL(fileURLWithPath: $0)
        }
        if let eightB, !(await ModelVerifier.shared.verify(eightB, model: .eightB)) {
            throw TranslationError.load
        }
        try check(Translator(file: file))
        try await checkCancellation(file: file)
        try await checkUnloading(file: file)
        try await checkClipboard(file: file, eightB: eightB)
        print("PASS")
    }

    private static func checkCancellation(file: URL) async throws {
        let worker = Worker()
        let sample = "Please check the attached file."
        let first = try await worker.run(sample, .japanese, modelURL: file) { _ in }
        let job = Task {
            let text = "We will meet on Friday to discuss the plans for next year.\nPlease bring your notes."
            return try await worker.run(text, .japanese, modelURL: file, forceSegments: true) { progress in
                // Cancel on streamed text or at the next segment, even on a fast GPU.
                if !progress.text.isEmpty { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        do {
            _ = try await job.value
            throw TranslationError.inference
        } catch is CancellationError {}
        let next = try await worker.run(sample, .japanese, modelURL: file) { _ in }
        guard next.text == first.text, next.historyCount == 0 else { throw TranslationError.inference }
        await worker.shutDown()
        do {
            _ = try await worker.run(sample, .japanese, modelURL: file) { _ in }
            throw TranslationError.inference
        } catch is CancellationError {}
        print("Worker cancellation, context reuse and shutdown PASS")
    }

    private static func checkUnloading(file: URL) async throws {
        // Signal the same handler as system pressure without affecting other processes.
        let source = Mutex<DispatchSourceUserDataAdd?>(nil)
        let worker = Worker(idleTimeout: .seconds(1)) { queue in
            let event = DispatchSource.makeUserDataAddSource(queue: queue)
            source.withLock { $0 = event }
            return event
        }
        func waitForUnload(_ event: DispatchSourceUserDataAdd, within limit: Duration) async throws {
            let deadline = ContinuousClock.now + limit
            while !event.isCancelled {
                guard ContinuousClock.now < deadline else { throw TranslationError.inference }
                try await Task.sleep(for: .milliseconds(20))
            }
        }
        let sample = "Please check the attached file."
        let first = try await worker.run(sample, .japanese, modelURL: file) { _ in }
        guard let initial = source.withLock({ $0 }) else { throw TranslationError.inference }
        let warm = try await worker.run(sample, .japanese, modelURL: file) { _ in }
        guard !initial.isCancelled, first.text == warm.text else { throw TranslationError.inference }
        try await waitForUnload(initial, within: .seconds(3))

        let reloaded = try await worker.run(sample, .japanese, modelURL: file) { _ in
            source.withLock { $0?.add(data: 1) }
        }
        guard let pressure = source.withLock({ $0 }), pressure !== initial,
            reloaded.text == first.text
        else { throw TranslationError.inference }
        // Pressure must release the model before the one-second idle timeout.
        try await waitForUnload(pressure, within: .milliseconds(500))
        let final = try await worker.run(sample, .japanese, modelURL: file) { _ in }
        guard source.withLock({ $0 !== pressure }), final.text == first.text, final.historyCount == 0
        else { throw TranslationError.inference }
        await worker.shutDown()
        print("Warm reuse, idle unload, pressure during inference and reload PASS")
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
