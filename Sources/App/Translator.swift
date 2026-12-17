import Foundation
import llama

enum TranslationError: Error, LocalizedError {
    case empty, size, load, context, inference, truncated, noText

    var key: UIKey {
        switch self {
        case .empty: return .empty
        case .size: return .size
        case .load: return .load
        case .context: return .context
        case .inference: return .inference
        case .truncated: return .truncated
        case .noText: return .noText
        }
    }
    var errorDescription: String? { InterfaceStrings.forLanguage(.system)[key] }
}

// One context per loaded model. Only explicit pairs carry history between segments.
final class Translator {
    private let model: OpaquePointer
    private let vocab: OpaquePointer
    private let ctx: OpaquePointer
    private let batch: OpaquePointer
    private let sampler: UnsafeMutablePointer<llama_sampler>
    private let contextSize = 8192
    private let batchSize = 512

    private static let backend: Void = {
        llama_log_set({ _, _, _ in }, nil)
        llama_backend_init()
    }()

    init(file: URL) throws {
        _ = Self.backend
        let options = llama_model_default_params()
        guard let loaded = llama_model_load_from_file(file.path, options) else {
            throw TranslationError.load
        }
        guard let vocabulary = llama_model_get_vocab(loaded) else {
            llama_model_free(loaded)
            throw TranslationError.load
        }
        var params = llama_context_default_params()
        params.n_ctx = UInt32(contextSize)
        params.n_batch = UInt32(batchSize)
        params.n_ubatch = UInt32(batchSize)
        params.n_seq_max = 1
        guard let context = llama_init_from_model(loaded, params) else {
            llama_model_free(loaded)
            throw TranslationError.context
        }
        guard let tokens = llama_batch_ext_init(context) else {
            llama_free(context)
            llama_model_free(loaded)
            throw TranslationError.context
        }
        guard let greedy = llama_sampler_init_greedy() else {
            llama_batch_ext_free(tokens)
            llama_free(context)
            llama_model_free(loaded)
            throw TranslationError.context
        }
        model = loaded
        vocab = vocabulary
        ctx = context
        batch = tokens
        sampler = greedy
    }

    deinit {
        llama_sampler_free(sampler)
        llama_batch_ext_free(batch)
        llama_free(ctx)
        llama_model_free(model)
    }

    private func tokenize(_ s: String, bos: Bool = false, special: Bool = true) throws -> [llama_token] {
        guard s.utf8.count < Int32.max - 8 else { throw TranslationError.size }
        let capacity = s.utf8.count + 8
        var ids = [llama_token](repeating: 0, count: capacity)
        let count = llama_tokenize(vocab, s, Int32(s.utf8.count), &ids, Int32(capacity), bos, special)
        guard count >= 0 else { throw TranslationError.size }
        return Array(ids.prefix(Int(count)))
    }

    // PLaMo's tokenizer can recognize a literal tag even with parse_special off.
    // Split the delimiter only when needed, keeping all the visible characters.
    func sourceTokens(_ text: String) throws -> [llama_token] {
        guard text.contains("<|plamo:") else { return try tokenize(text, special: false) }
        let parts = text.components(separatedBy: "<|plamo:")
        var result = try tokenize(parts[0], special: false)
        let bracket = try tokenize("<", special: false)
        for part in parts.dropFirst() {
            result += bracket
            result += try tokenize("|plamo:" + part, special: false)
        }
        return result
    }

    func document(_ source: String, forceSegments: Bool = false) throws -> Document {
        try Document(source, forceSegments: forceSegments, tokenize: sourceTokens)
    }

    // The marker after a completed output is also the next input marker (§6.3.1).
    func prompt(
        _ segment: Segment, target: Target, segmented: Bool, history: [Pair],
        reserve: Int
    ) throws -> (tokens: [Int32], pairs: Int) {
        let header = target.headers(for: segment.original, segmented: segmented)
        let dataset = try tokenize("<|plamo:tag|>dataset<|plamo:msg|>translation", bos: true)
        let input = try tokenize(header.0)
        let output = try tokenize(header.1)
        var body = input + segment.tokens + output
        var kept = 0
        for pair in history.reversed() {
            let pairSize = input.count + pair.source.count + output.count + pair.translation.count
            if dataset.count + body.count + pairSize + reserve > contextSize { break }
            body = input + pair.source + output + pair.translation + body
            kept += 1
        }
        return (dataset + body, kept)
    }

    func translate(
        _ source: String, into target: Target, forceSegments: Bool = false,
        update: (TranslationProgress) -> Void = { _ in }
    ) throws -> TranslationProgress {
        try Task.checkCancellation()
        let doc = try document(source, forceSegments: forceSegments)
        let stop = Set(try tokenize("<|plamo:tag|><|plamo:bos|>"))
        guard stop.count == 2 else { throw TranslationError.load }
        var history: [Pair] = []
        var completed = ""
        var outputCount = 0
        var decodeTime = 0.0
        var lastPairs = 0
        let segmented = doc.sourceCount >= Document.threshold || forceSegments
        func progress(_ part: Int, _ partial: String = "", _ count: Int = 0, _ elapsed: Double = 0)
            -> TranslationProgress
        {
            TranslationProgress(
                text: completed + partial, part: part, total: doc.segments.count,
                sourceTokens: doc.sourceCount,
                outputTokens: outputCount + count, seconds: decodeTime + elapsed, historyCount: lastPairs)
        }
        update(progress(1))
        var pos: Int32 = 0
        func process(_ tokens: ArraySlice<llama_token>) throws {
            try Task.checkCancellation()
            llama_batch_ext_clear(batch)
            for (i, token) in tokens.enumerated() {
                let idx = llama_batch_ext_add_token(batch, 0, token)
                guard idx >= 0, llama_batch_ext_set_pos(batch, idx, &pos),
                    llama_batch_ext_set_output_logits(batch, idx, i == tokens.count - 1)
                else { throw TranslationError.inference }
                pos += 1
            }
            guard llama_process(ctx, LLAMA_PROCESS_TYPE_DECODE, batch) == 0
            else { throw TranslationError.inference }
        }
        for (idx, segment) in doc.segments.enumerated() {
            try Task.checkCancellation()
            if !segment.original.contains(where: { !$0.isWhitespace }) {
                completed += segment.original
                continue
            }
            let reserve = segmented ? min(3072, max(512, segment.tokens.count * 4)) : 0
            let request = try prompt(
                segment, target: target, segmented: segmented, history: history, reserve: reserve)
            lastPairs = request.pairs
            if idx > 0 { update(progress(idx + 1)) }
            pos = 0
            defer {
                // Cancellation can skip sampling, which normally waits for the last decode.
                llama_synchronize(ctx)
                llama_memory_clear(llama_get_memory(ctx), true)
                llama_sampler_reset(sampler)
                llama_batch_ext_clear(batch)
            }
            for start in stride(from: 0, to: request.tokens.count, by: batchSize) {
                try process(request.tokens[start..<min(request.tokens.count, start + batchSize)])
            }
            var bytes = Data()
            var generated: [Int32] = []
            var piece = [CChar](repeating: 0, count: 1024)
            let cap =
                segmented
                ? reserve : min(contextSize - request.tokens.count, max(512, request.tokens.count * 4))
            var done = false
            var started = 0.0
            var lastUpdate = 0.0
            // Sample the first token before timing. N decode steps (including the
            // step to predict the terminal marker) measure N emitted content tokens.
            for _ in 0..<cap {
                try Task.checkCancellation()
                let token = llama_sampler_sample(sampler, ctx, -1)
                let now = ProcessInfo.processInfo.systemUptime
                if stop.contains(token) || llama_vocab_is_eog(vocab, token) {
                    guard let raw = String(data: bytes, encoding: .utf8),
                        raw.contains(where: { !$0.isWhitespace })
                    else { throw TranslationError.noText }
                    decodeTime += now - started
                    outputCount += generated.count
                    if segmented {
                        history.append(Pair(source: segment.tokens, translation: generated))
                        if history.count > 2 { history.removeFirst() }
                    }
                    let text = segment.displayed(raw)
                    if segmented, !completed.isEmpty, completed.last?.isWhitespace == false,
                        text.first?.isWhitespace == false, let last = completed.last, ".!?".contains(last),
                        text.first?.isASCII == true, text.first?.isLetter == true
                    {
                        completed += " "
                    }
                    completed += text
                    done = true
                    break
                }
                if generated.isEmpty {
                    started = now
                    lastUpdate = now
                }
                let count = llama_token_to_piece(vocab, token, &piece, Int32(piece.count), 0, true)
                guard count > 0 else { throw TranslationError.inference }
                piece.withUnsafeBytes { bytes.append(contentsOf: $0.prefix(Int(count))) }
                if now - lastUpdate > 0.12, let part = String(data: bytes, encoding: .utf8) {
                    update(progress(idx + 1, part, generated.count, now - started))
                    lastUpdate = now
                }
                generated.append(token)
                try process([token])
            }
            if !done { throw TranslationError.truncated }
        }
        return progress(doc.segments.count)
    }
}

actor Worker {
    private let queue = DispatchSerialQueue(label: "org.clipbabel.inference", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let idleTimeout: DispatchTimeInterval
    private let makePressureSource: @Sendable (DispatchQueue) -> DispatchSourceProtocol
    private var pressure: DispatchSourceProtocol?
    private var idleTimer: DispatchSourceTimer?
    private var loadedURL: URL?
    private var translator: Translator?
    private var stopped = false

    init(
        idleTimeout: DispatchTimeInterval = .seconds(60),
        makePressureSource: @escaping @Sendable (DispatchQueue) -> DispatchSourceProtocol = {
            DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: $0)
        }
    ) {
        self.idleTimeout = idleTimeout
        self.makePressureSource = makePressureSource
    }

    func shutDown() {
        stopped = true
        unload()
    }

    func unload(_ url: URL) {
        if loadedURL == url { unload() }
    }

    private func unload() {
        idleTimer?.cancel()
        idleTimer = nil
        pressure?.cancel()
        pressure = nil
        translator = nil
        loadedURL = nil
    }

    // Both sources target this actor's serial queue. An event waits for inference
    // to finish, and cancelling a source here prevents stale callbacks on reuse.
    private func unloadOnEvent(_ source: DispatchSourceProtocol) {
        source.setEventHandler { [weak self] in
            self?.assumeIsolated { $0.unload() }
        }
        source.activate()
    }

    private func scheduleUnload() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + idleTimeout)
        idleTimer = timer
        unloadOnEvent(timer)
    }

    func run(
        _ source: String, _ target: Target, modelURL: URL, forceSegments: Bool = false,
        update: @Sendable (TranslationProgress) -> Void
    ) throws -> TranslationProgress {
        try Task.checkCancellation()
        guard !stopped else { throw CancellationError() }
        // A cancelled job may still be unwinding when the user switches models.
        // Release its weights on this actor before allocating the next ones.
        if loadedURL != modelURL {
            unload()
            let monitor = makePressureSource(queue)
            pressure = monitor
            unloadOnEvent(monitor)
            do {
                translator = try Translator(file: modelURL)
                loadedURL = modelURL
            } catch {
                unload()
                throw error
            }
        }
        idleTimer?.cancel()
        defer { scheduleUnload() }
        guard let translator else { throw TranslationError.load }
        try Task.checkCancellation()
        return try translator.translate(source, into: target, forceSegments: forceSegments, update: update)
    }
}
