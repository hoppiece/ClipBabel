import AppKit
import SwiftUI

@MainActor
final class Workspace: ObservableObject {
    @Published private(set) var source = ""
    @Published private(set) var output = ""
    // A draft may display an older result, but it must never be offered as the current output.
    @Published private(set) var previousOutput = ""
    var displayedOutput: String { output.isEmpty ? previousOutput : output }
    var completedOutput: String { busy ? previousOutput : displayedOutput }

    @Published var target: Target = .automatic {
        didSet {
            guard target != oldValue else { return }
            if busy || !output.isEmpty {
                translate()
            } else if error != nil && !overLimit {
                resetResult()
            }
        }
    }
    @Published private(set) var busy = false { didSet { if oldValue != busy { activity?(busy) } } }
    @Published private(set) var error: UIKey?
    @Published private(set) var copied = false
    @Published private(set) var elapsed: TimeInterval?
    @Published private(set) var fewerParagraphs = false
    @Published private(set) var metrics: TranslationProgress?
    let prefs: Preferences
    let worker: Worker
    @Published private(set) var modelURL: URL
    var activity: ((Bool) -> Void)?

    init(prefs: Preferences, worker: Worker, modelURL: URL) {
        self.prefs = prefs
        self.worker = worker
        self.modelURL = modelURL
    }

    private var job: Task<Void, Never>?
    private var notification: Task<Void, Never>?
    private var generation = UUID()

    // The worker reports source and segment counts before it decodes any output.
    var preparing: Bool { busy && output.isEmpty }
    @Published private var delayedRequest: UUID?
    var showPreparationNote: Bool { preparing && delayedRequest == generation }

    private func checkPreparationDelay(for id: UUID) async {
        try? await Task.sleep(for: .seconds(2))
        if generation == id && preparing { delayedRequest = id }
    }

    var hasText: Bool { !source.isEmpty }
    var canTranslate: Bool { source.contains { !$0.isWhitespace } }
    var canSubmit: Bool { !busy && output.isEmpty && error == nil && canTranslate }

    func switchModel(to url: URL) {
        let redo = busy || !output.isEmpty || (error != nil && !overLimit)
        modelURL = url
        if redo { translate() }
    }

    private var overLimit: Bool { error == .tooLong || error == .tooLongMax }

    func recheckLimit() {
        if !InputGate.accepts(source, limit: prefs.limit) {
            resetResult()
            error = prefs.limitNote
        } else if overLimit {
            error = nil
        }
    }

    func edit(_ text: String, previous: String) {
        source = text
        resetResult(previous: canTranslate ? previous : "")
    }

    func resetResult(previous: String = "") {
        previousOutput = previous
        generation = UUID()
        job?.cancel()
        job = nil
        notification?.cancel()
        busy = false
        output = ""
        error = nil
        copied = false
        elapsed = nil
        metrics = nil
        fewerParagraphs = false
    }

    func clear() {
        resetResult()
        source = ""
    }

    func accept(_ incoming: String) {
        source = incoming
        translate()
    }

    func translate(forceSegments: Bool = false) {
        resetResult(previous: completedOutput)
        guard canTranslate else {
            error = .empty
            return
        }
        recheckLimit()
        guard !overLimit else { return }
        busy = true
        let id = generation
        let start = ProcessInfo.processInfo.systemUptime
        job = Task { [source, target, worker, modelURL] in
            async let _ = checkPreparationDelay(for: id)
            do {
                let result = try await worker.run(
                    source, target, modelURL: modelURL, forceSegments: forceSegments
                ) { part in
                    Task { @MainActor in
                        guard self.generation == id, self.busy else { return }
                        if let old = self.metrics,
                            part.part < old.part || part.outputTokens < old.outputTokens
                        {
                            return
                        }
                        self.metrics = part
                        self.output = part.text
                    }
                }
                guard generation == id else { return }
                metrics = result
                output = result.text
                if result.total == 1 && !forceSegments {
                    func paragraphs(_ s: String) -> Int {
                        s.split(whereSeparator: { $0.isNewline }).filter {
                            $0.contains(where: { !$0.isWhitespace })
                        }.count
                    }
                    fewerParagraphs = paragraphs(result.text) < paragraphs(source)
                }
                elapsed = ProcessInfo.processInfo.systemUptime - start
            } catch {
                guard generation == id else { return }
                output = ""
                self.error = (error as? TranslationError)?.key ?? .inference
            }
            previousOutput = ""
            busy = false
            job = nil
        }
    }

    func copyResult(to board: NSPasteboard = .general) {
        guard !busy, !output.isEmpty else { return }
        copied = LocalClipboard.write(output, to: board)
        notification?.cancel()
        notification = Task {
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { copied = false }
        }
    }
}

// Plain text on both sides. Keep the macOS Writing Tools, automatic suggestions,
// spelling, link previews and smart substitutions out of the translation path.
final class LocalTextView: NSTextView {
    var ui = InterfaceStrings.forLanguage(.system) {
        didSet { if oldValue.code != ui.code { needsDisplay = true } }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        // The bound source can still be empty while an IME displays marked text.
        guard isEditable, string.isEmpty else { return }
        var attributes = typingAttributes
        attributes[.foregroundColor] = NSColor.placeholderTextColor
        (ui[.typeHere] as NSString).draw(at: textContainerOrigin, withAttributes: attributes)
    }

    var board: NSPasteboard = .general
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard isEditable else { return }
        window?.initialFirstResponder = self
    }

    override func copy(_ sender: Any?) {
        let range = selectedRange()
        guard isSelectable, range.length > 0 else { return }
        _ = LocalClipboard.write((string as NSString).substring(with: range), to: board)
    }
    override func cut(_ sender: Any?) {
        guard isEditable, selectedRange().length > 0 else { return }
        copy(sender)
        delete(sender)
    }
    override func paste(_ sender: Any?) {
        // A user-initiated paste is allowed even when programmatic reads are denied.
        guard isEditable, let bytes = board.data(forType: .string) else { return }
        guard bytes.count <= InputGate.maxBytes else {
            (delegate as? TextPane.Coordinator)?.onTooLong()
            return
        }
        if let text = String(data: bytes, encoding: .utf8) {
            insertText(text, replacementRange: selectedRange())
        }
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        if isEditable { menu.addItem(withTitle: ui[.cut], action: #selector(cut(_:)), keyEquivalent: "x") }
        menu.addItem(withTitle: ui[.copy], action: #selector(copy(_:)), keyEquivalent: "c")
        if isEditable {
            menu.addItem(withTitle: ui[.paste], action: #selector(paste(_:)), keyEquivalent: "v")
        }
        menu.addItem(withTitle: ui[.selectAll], action: #selector(selectAll(_:)), keyEquivalent: "a")
        return menu
    }
}

struct TextPane: NSViewRepresentable {
    let content: String
    let label: String
    let ui: InterfaceStrings
    var isPreview = false
    var fittingHeightLimit: CGFloat? = nil

    var editor: TranslationHub?
    var onTooLong: () -> Void = {}

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        weak var editor: TranslationHub?
        var onTooLong: () -> Void = {}

        weak var input: NSTextView?
        private var composing = false

        func observeEdits(in view: NSTextView) {
            input = view
            // AppKit can undo text storage edits without sending textDidChange.
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(historyChanged(_:)), name: name, object: nil)
            }
            for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(keyWindowChanged(_:)), name: name, object: nil)
            }
        }

        // Focus and IME composition affect the Translate command without changing the draft.
        @objc private func keyWindowChanged(_ note: Notification) {
            guard let window = note.object as? NSWindow, window === input?.window else { return }
            editor?.objectWillChange.send()
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let input, composing != input.hasMarkedText() else { return }
            composing = input.hasMarkedText()
            editor?.objectWillChange.send()
        }

        @objc private func historyChanged(_ note: Notification) {
            guard let input, let manager = note.object as? UndoManager, manager === input.undoManager else {
                return
            }
            commit(input)
        }

        func textView(_ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?)
            -> Bool
        {
            guard let editor, let replacementString else { return true }
            guard
                InputGate.canReplace(
                    view.string, range: range, with: replacementString, limit: editor.prefs.limit)
            else {
                onTooLong()
                return false
            }
            return true
        }

        func textDidChange(_ notification: Notification) {
            if let view = notification.object as? NSTextView { commit(view) }
        }

        func commit(_ view: NSTextView) {
            guard let editor, !view.hasMarkedText(), editor.windowState.source != view.string else { return }
            editor.edit(view.string)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        guard let limit = fittingHeightLimit, let width = proposal.width, width.isFinite, width > 0,
            let view = nsView.documentView as? LocalTextView
        else { return nil }
        // Measure only the beginning of a long translation during streaming.
        // The complete string stays in the selectable, scrollable text view.
        let sample = String(decoding: content.utf8.prefix(8192), as: UTF8.self)
        let bounds = (sample as NSString).boundingRect(
            with: CGSize(width: width, height: limit),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: view.typingAttributes)
        let height = ceil(bounds.height) + 2 * view.textContainerInset.height
        return CGSize(width: width, height: min(proposal.height ?? height, height))
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let view = LocalTextView(frame: .zero)
        view.isEditable = editor != nil
        view.isSelectable = true
        view.allowsUndo = view.isEditable
        view.isRichText = false
        view.importsGraphics = false
        view.usesFindBar = false
        view.writingToolsBehavior = .none
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.inlinePredictionType = .no
        view.enabledTextCheckingTypes = 0
        view.smartInsertDeleteEnabled = false
        view.usesFontPanel = false
        view.drawsBackground = false
        view.textColor = .labelColor
        view.font = .systemFont(ofSize: 16)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        view.defaultParagraphStyle = paragraph
        view.typingAttributes = [
            .font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        view.textContainerInset = NSSize(width: 0, height: 3)
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isHorizontallyResizable = false
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        if let editor {
            editor.input = view
            context.coordinator.observeEdits(in: view)
            view.board = editor.board
            view.delegate = context.coordinator
        }
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? LocalTextView else { return }
        view.ui = ui
        if !view.isEditable { view.isSelectable = !isPreview }
        view.setAccessibilityLabel(label)
        context.coordinator.editor = editor
        context.coordinator.onTooLong = onTooLong
        guard !view.hasMarkedText() else { return }
        if view.string != content {
            if view.isEditable {
                // Only a replacement from outside the text view starts a new undo history.
                view.breakUndoCoalescing()
                view.undoManager?.removeAllActions()
                view.string = content
                view.setSelectedRange(NSRange(location: 0, length: 0))
                view.scrollToBeginningOfDocument(nil)
                return
            }
            let frame = scroll.contentView.bounds
            let atEnd = frame.maxY >= view.bounds.maxY - 8
            let prior = view.string
            let appending = !prior.isEmpty && content.hasPrefix(prior)
            let oldSelection = view.selectedRange()
            if appending {
                let extra = String(content.dropFirst(prior.count))
                view.textStorage?.append(NSAttributedString(string: extra, attributes: view.typingAttributes))
                if NSMaxRange(oldSelection) <= view.string.utf16.count { view.setSelectedRange(oldSelection) }
                if atEnd && oldSelection.length == 0 { view.scrollToEndOfDocument(nil) }
            } else {
                view.string = content
                view.scrollToBeginningOfDocument(nil)
            }
        }
    }
}

enum MemoryUsage {
    static var current: String {
        var vm = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size)
        let capacity = Int(count)
        let status = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: capacity) { pointer in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), pointer, &count)
            }
        }
        guard status == KERN_SUCCESS else { return "—" }
        let mib = Double(vm.resident_size) / 1_048_576
        return mib >= 1024 ? String(format: "%.2f GiB", mib / 1024) : String(format: "%.0f MiB", mib)
    }
}

struct MemoryReadout: View {
    let ui: InterfaceStrings

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let value = MemoryUsage.current
            Label(value, systemImage: "memorychip")
                .accessibilityLabel(ui[.memory]).accessibilityValue(value)
        }
    }
}

struct TranslationWindow: View {
    @ObservedObject var hub: TranslationHub
    let settings: () -> Void

    var body: some View {
        WindowContent(state: hub.windowState, prefs: hub.prefs, hub: hub, settings: settings)
    }
}

private struct WindowContent: View {
    @ObservedObject var state: Workspace
    @ObservedObject var prefs: Preferences
    @ObservedObject var hub: TranslationHub
    let settings: () -> Void
    @State private var rejectedInput = false

    private var ui: InterfaceStrings { prefs.ui }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Text(ui[.target]).foregroundStyle(.secondary)
            Picker(ui[.target], selection: $state.target) {
                ForEach(Target.allCases) { Text(ui[$0.title]).tag($0) }
            }
            .labelsHidden().pickerStyle(.segmented).frame(maxWidth: 232)
            .help(ui[.autoHint])
            Spacer(minLength: 2)
            Button(action: settings) { Image(systemName: "gearshape") }
                .buttonStyle(.borderless).help(ui.shortcut(.settings, "⌘,")).accessibilityLabel(ui[.settings])
        }.padding(.horizontal, 16).frame(height: 44)
    }

    private var original: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(ui[.source]).font(.headline)
                let count = state.metrics.map { " · " + ui.count(.tokens, $0.sourceTokens) } ?? ""
                Text(ui.count(.characters, state.source.count) + count)
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                    .help(ui[.counts])
                Spacer(minLength: 0)
                if !hub.showingDraft && hub.draft.hasText {
                    Button(ui[.draft], action: hub.showDraft).buttonStyle(.link)
                }
                if hub.reading {
                    ProgressView().controlSize(.small)
                } else {
                    Button {
                        hub.showClipboard()
                        hub.read(.refresh)
                    } label: {
                        if state.hasText || hub.draft.hasText {
                            Image(systemName: "doc.on.clipboard")
                        } else {
                            Label(ui[.translateClipboard], systemImage: "doc.on.clipboard")
                        }
                    }
                    .buttonStyle(.borderless).help(ui[.translateClipboard]).accessibilityLabel(
                        ui[.translateClipboard])
                }
                Button(action: hub.clearWindow) { Image(systemName: "xmark.circle") }
                    .buttonStyle(.borderless).help(ui[.clear]).accessibilityLabel(ui[.clear])
                    .disabled(!state.hasText && (hub.showingDraft || hub.message == nil))
            }.frame(height: 28)
            TextPane(
                content: state.source, label: ui[.source], ui: ui, editor: hub,
                onTooLong: { rejectedInput = true }
            )
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .alert(ui.notice(prefs.limitNote, limit: prefs.limit), isPresented: $rejectedInput) {
            Button(ui[.close], role: .cancel) {}
        }
    }

    private var translated: some View {
        let preview = state.output.isEmpty && !state.previousOutput.isEmpty
        let label = ui[preview ? .previousTranslation : .translation]
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(label).font(.headline)
                if state.busy, !state.preparing, let m = state.metrics, m.total > 1 {
                    ProgressView(value: Double(m.part - 1), total: Double(m.total)).frame(width: 84)
                    Text("\(m.part) / \(m.total)").font(.caption).monospacedDigit().foregroundStyle(
                        .secondary)
                } else if state.busy {
                    ProgressView().controlSize(.small)
                    Text(ui[state.preparing ? .preparing : .translating]).font(.caption)
                        .foregroundStyle(.secondary)
                } else if let m = state.metrics, m.total > 1 && state.error == nil {
                    Text(ui.count(.segments, m.total)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if state.busy {
                    Button(ui[.stop]) { state.resetResult() }.keyboardShortcut(.cancelAction)
                } else if state.output.isEmpty && state.error == nil {
                    Button(ui[.translate], action: hub.submit)
                        .keyboardShortcut(
                            hub.canSubmitCommand ? KeyboardShortcut(.return, modifiers: .command) : nil
                        )
                        .buttonStyle(.borderedProminent).disabled(!hub.canSubmit)
                } else {
                    Button {
                        state.copyResult(to: hub.board)
                    } label: {
                        Label(
                            state.copied ? ui[.copied] : ui[.copy],
                            systemImage: state.copied ? "checkmark" : "doc.on.doc")
                    }
                    .help(ui[.copyTranslation])
                    .disabled(state.output.isEmpty)
                }
            }.frame(height: 28)
            if state.fewerParagraphs {
                HStack {
                    Text(ui[.fewerLines]).foregroundStyle(.secondary)
                    Button(ui[.byParagraph]) { state.translate(forceSegments: true) }
                }.font(.callout)
            }
            if state.showPreparationNote {
                Text(ui[.preparationNote]).font(.callout).foregroundStyle(.secondary)
            }
            ZStack(alignment: .topLeading) {
                TextPane(content: state.displayedOutput, label: label, ui: ui, isPreview: preview)
                    .opacity(preview ? 0.55 : 1)
                if !hub.showingDraft, let message = hub.message {
                    Text(ui.notice(message, limit: prefs.limit)).foregroundStyle(.secondary)
                        .padding(.top, 4)
                } else if let issue = state.error {
                    HStack(alignment: .firstTextBaseline) {
                        Label(ui.notice(issue, limit: prefs.limit), systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                        if state.hasText { Button(ui[.retry]) { state.translate() } }
                    }.padding(.top, 4)
                }
            }
        }.padding(.horizontal, 20).padding(.vertical, 12)
    }

    private var status: some View {
        HStack(spacing: 12) {
            let model = ModelSpec.allCases.first { $0.filename == state.modelURL.lastPathComponent }
            Label(ui[.local] + " · " + (model?.label ?? ""), systemImage: "lock")
            if prefs.onCopy {
                ViewThatFits(in: .horizontal) {
                    Label(ui[.onCopy], systemImage: "doc.on.clipboard").fixedSize()
                    Image(systemName: "doc.on.clipboard")
                }.help(ui[.onCopy])
            }
            Spacer(minLength: 2)
            if let elapsed = state.elapsed, let m = state.metrics {
                Text(ui.format(.seconds, elapsed)).help(
                    ui.format(.outputCount, ui.count(.tokens, m.outputTokens)))
            }
            MemoryReadout(ui: ui)
            Text((state.metrics?.speed.map { String(format: "%.1f", $0) } ?? "—") + " tok/s")
                .help(ui[.speed])
        }
        .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
        .lineLimit(1).padding(.horizontal, 16).frame(height: 29)
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            VStack(spacing: 0) {
                original
                Divider()
                translated
            }.background(Color(nsColor: .textBackgroundColor))
            Divider()
            status
        }
        .frame(minWidth: 480, minHeight: 375)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.locale, ui.locale)
    }
}
