import AppKit
import SwiftUI

struct SettingsPane: View {
    @ObservedObject var library: ModelLibrary
    @ObservedObject var prefs: Preferences
    private var ui: InterfaceStrings { prefs.ui }

    var body: some View {
        Form {
            Section(ui[.general]) {
                Picker(ui[.appLanguage], selection: $prefs.language) {
                    Text(ui[.systemLanguage]).tag(InterfaceLanguage.system)
                    Text(verbatim: "日本語").tag(InterfaceLanguage.ja)
                    Text(verbatim: "English").tag(InterfaceLanguage.en)
                }
                Toggle(ui[.alwaysOnTop], isOn: $prefs.floatWindow)
                Picker(ui[.characterLimit], selection: $prefs.limit) {
                    ForEach(Preferences.limits, id: \.self) { n in
                        Text(ui.count(.characters, n)).tag(n)
                    }
                }
            }
            Section(ui[.clipboard]) {
                Toggle(ui[.onOpen], isOn: $prefs.onOpen)
                Toggle(ui[.onCopy], isOn: $prefs.onCopy)
                Text(ui[prefs.onCopy ? .copyNote : .clipboardNote])
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if library.ready {
                ModelOptions(library: library, extra: library.experimental, ui: ui)
            }
        }
        .formStyle(.grouped).toggleStyle(.switch)
        .frame(width: 436, height: library.ready ? 500 : 354)
        .environment(\.locale, ui.locale)
    }
}

private struct ModelOptions: View {
    @ObservedObject var library: ModelLibrary
    @ObservedObject var extra: ModelStore
    let ui: InterfaceStrings
    @State private var confirming = false

    var body: some View {
        Section(ui[.models]) {
            if extra.ready {
                Picker(ui[.activeModel], selection: Binding(get: { library.selected }, set: library.select)) {
                    Text("2B").tag(ModelSpec.twoB)
                    Text(ui[.experimental]).tag(ModelSpec.eightB)
                }
            } else {
                LabeledContent(ui[.activeModel], value: "2B")
                switch extra.phase {
                case .downloading:
                    HStack {
                        Text("8B")
                        ProgressView(value: extra.progress)
                        Text(extra.progress, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                        Button(ui[.cancel], action: extra.cancel)
                    }
                case .verifying:
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("8B · " + ui[.verifying])
                    }
                default:
                    HStack {
                        Text(ui[.experimental])
                        Text(ui.modelSize(extra.files.model)).foregroundStyle(.secondary)
                        Spacer()
                        Button(ui[.addModel]) { confirming = true }
                    }
                    if case .failed(let key) = extra.phase {
                        Text(ui[key]).foregroundStyle(.red).font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .onAppear { extra.checkInstallation() }
        .sheet(isPresented: $confirming) {
            ModelConfirmation(model: extra, ui: ui) { confirming = false }
        }
    }
}

struct ModelConfirmation: View {
    @ObservedObject var model: ModelStore
    let ui: InterfaceStrings
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PLaMo 3 Translate " + ui[.experimental]).font(.title2.bold())
            Text(ui.format(.modelNote, ui.modelSize(model.files.model)))
                .fixedSize(horizontal: false, vertical: true)
            Link(ui[.licenseTitle] + " ↗", destination: ui.modelLicenseURL)
            Toggle(ui[.acceptLicense], isOn: $model.agreed).toggleStyle(.checkbox)
            HStack {
                Spacer()
                Button(ui[.cancel]) {
                    model.agreed = false
                    close()
                }.keyboardShortcut(.cancelAction)
                Button(ui[.download]) {
                    model.download()
                    close()
                }
                .keyboardShortcut(.defaultAction).disabled(!model.canDownload)
            }
        }
        .padding(24).frame(width: 418)
        .environment(\.locale, ui.locale)
    }
}

struct QuickPanel: View {
    @ObservedObject var hub: TranslationHub
    let screenHeight: CGFloat
    let show: () -> Void
    let settings: () -> Void
    var close: () -> Void = {}
    let quit: () -> Void

    var body: some View {
        QuickContent(
            hub: hub, state: hub.clip, prefs: hub.prefs, screenHeight: screenHeight,
            show: show, settings: settings, close: close, quit: quit)
    }
}

private struct QuickContent: View {
    @ObservedObject var hub: TranslationHub
    @ObservedObject var state: Workspace
    @ObservedObject var prefs: Preferences
    let screenHeight: CGFloat
    // Keep the controls stable for the first two lines. Leave room for the menu
    // bar, the popover arrow and the bottom of the display on smaller screens.
    private let minimumHeight: CGFloat = 252
    private var maximumHeight: CGFloat { max(minimumHeight, min(600, floor(screenHeight * 0.75))) }
    private var ui: InterfaceStrings { prefs.ui }
    let show: () -> Void
    let settings: () -> Void
    var close: () -> Void = {}
    let quit: () -> Void

    private var valid: Bool { !hub.reading && hub.message == nil && state.hasText }
    private var titlebar: some View {
        HStack(spacing: 12) {
            Picker(ui[.target], selection: $state.target) {
                ForEach(Target.allCases) { Text(ui[$0.title]).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).frame(width: 216).controlSize(.small).help(ui[.autoHint])
            Spacer()
            Button {
                hub.read(.refresh)
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .disabled(hub.reading).help(ui[.refresh]).accessibilityLabel(ui[.refresh])
            Button(action: settings) { Image(systemName: "gearshape") }
                .help(ui[.settings]).accessibilityLabel(ui[.settings])
            Menu {
                Button(ui[.showWindow]) { show() }
                Divider()
                Button(ui[.quit], action: quit)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(ui[.more])
        }.buttonStyle(.borderless).padding(.horizontal, 16).frame(height: 48)
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.source.prefix(300)).font(.callout).foregroundStyle(.secondary)
                .lineLimit(2).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            HStack(spacing: 8) {
                Text(ui[.translation]).font(.headline)
                if state.busy {
                    ProgressView().controlSize(.small)
                    if state.preparing {
                        Text(ui[.preparing]).font(.caption).foregroundStyle(.secondary)
                    } else if let metrics = state.metrics, metrics.total > 1 {
                        Text("\(metrics.part) / \(metrics.total)").monospacedDigit().font(.caption)
                    }
                    Spacer()
                    Button(ui[.stop]) { state.resetResult() }.controlSize(.small).keyboardShortcut(
                        .cancelAction)
                } else {
                    Spacer()
                }
                HStack(spacing: 10) {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Label(MemoryUsage.current, systemImage: "memorychip").help(ui[.memory])
                    }
                    if let speed = state.metrics?.speed {
                        Text(String(format: "%.1f tok/s", speed))
                    }
                }.monospacedDigit().font(.caption).foregroundStyle(.secondary)
            }.frame(height: 22)
            if let error = state.error {
                Text(ui.notice(error, limit: prefs.limit)).foregroundStyle(.secondary)
                Button(ui[.retry]) { state.translate() }
                Spacer()
            } else if state.showPreparationNote {
                Text(ui[.preparationNote]).font(.callout).foregroundStyle(.secondary)
            } else if !state.busy && state.output.isEmpty {
                Button(ui[.again]) { state.translate() }
                Spacer()
            } else {
                if state.fewerParagraphs {
                    Button(ui[.byParagraph]) { state.translate(forceSegments: true) }
                        .buttonStyle(.link).font(.caption).help(ui[.fewerLines])
                }
                TextPane(
                    content: state.output, label: ui[.translation], ui: ui, fittingHeightLimit: maximumHeight)
            }
        }.padding(.horizontal, 16).padding(.vertical, 12)
    }

    var body: some View {
        VStack(spacing: 0) {
            titlebar
            Divider()
            Group {
                if hub.reading {
                    ProgressView(ui[.loading]).controlSize(.small)
                } else if valid {
                    result
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "doc.on.clipboard").font(.title2).foregroundStyle(.secondary)
                        Text(ui.notice(hub.emptyMessage, limit: prefs.limit))
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        if hub.limitExceeded {
                            Button(ui[.openSettings], action: settings).buttonStyle(.borderedProminent)
                        } else {
                            Button(ui[.translateClipboard]) { hub.read(.refresh) }.buttonStyle(
                                .borderedProminent)
                        }
                    }.padding(24)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: valid ? .top : .center).background(
                Color(nsColor: .textBackgroundColor))
            Divider()
            HStack {
                Button {
                    if valid { hub.showClipboard() }
                    show()
                } label: {
                    Label(valid ? ui[.openWindow] : ui[.showWindow], systemImage: "macwindow")
                }.buttonStyle(.borderless)
                Spacer()
                Button {
                    state.copyResult(to: hub.board)
                    if state.copied { close() }
                } label: {
                    Label(
                        state.copied ? ui[.copied] : ui[.copyTranslation],
                        systemImage: state.copied ? "checkmark" : "doc.on.doc")
                }.buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction).help(ui.shortcut(.copyAndClose, "↩"))
                    .disabled(!valid || state.busy || state.output.isEmpty)
            }.frame(height: 48).padding(.horizontal, 16)
        }
        .frame(width: 384)
        .frame(minHeight: minimumHeight, maxHeight: maximumHeight)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.locale, ui.locale)
    }
}

@MainActor final class StatusAnimation {
    private weak var button: NSStatusBarButton?
    private var timer: Timer?
    private var phase = 0
    private var busyState: Bool?
    private var observer: NSObjectProtocol?
    private static let resting: NSImage = {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ClipMark.draw(on: ctx, in: CGRect(origin: .zero, size: size), style: .menu)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = InterfaceStrings.appName
        return image
    }()
    private lazy var frames = (0..<16).map(Self.frame)
    private var ui: InterfaceStrings
    init(_ button: NSStatusBarButton, ui: InterfaceStrings) {
        self.ui = ui
        self.button = button
        setBusy(false)
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.busyState == true else { return }
                self.busyState = nil
                self.setBusy(true)
            }
        }
    }
    static func frame(_ n: Int) -> NSImage {
        let image = NSImage(size: .init(width: 20, height: 20), flipped: false) { _ in
            let ink = NSColor.black
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ClipMark.drawBusyClip(on: ctx, in: CGRect(x: 3, y: 3, width: 14, height: 14))
            let circle = NSBezierPath(ovalIn: NSRect(x: 1.5, y: 1.5, width: 17, height: 17))
            circle.lineWidth = 1.5
            ink.withAlphaComponent(0.24).setStroke()
            circle.stroke()
            let arc = NSBezierPath()
            let start = 90.0 - Double(n) * 22.5
            arc.appendArc(
                withCenter: .init(x: 10, y: 10), radius: 8.5, startAngle: start, endAngle: start + 118)
            arc.lineWidth = 1.8
            arc.lineCapStyle = .round
            ink.setStroke()
            arc.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
    func updateLanguage(_ ui: InterfaceStrings) {
        self.ui = ui
        updateLabels()
    }
    private func updateLabels() {
        let name = InterfaceStrings.appName
        let text = busyState == true ? name + " · " + ui[.translating] : name
        button?.toolTip = text
        button?.setAccessibilityLabel(text)
        if busyState == true {
            for frame in frames { frame.accessibilityDescription = text }
        }
    }
    func setBusy(_ busy: Bool) {
        guard busyState != busy else { return }
        busyState = busy
        timer?.invalidate()
        timer = nil
        updateLabels()
        guard busy else {
            button?.image = Self.resting
            return
        }
        phase = 0
        button?.image = frames[0]
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let tick = Timer(timeInterval: 1.0 / 16, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.phase = (self.phase + 1) % self.frames.count
                self.button?.image = self.frames[self.phase]
            }
        }
        RunLoop.main.add(tick, forMode: .common)
        timer = tick
    }
    deinit {
        timer?.invalidate()
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }
}
