import SwiftUI

struct Setup: View {
    @ObservedObject var model: ModelStore
    @ObservedObject var prefs: Preferences
    let settings: () -> Void
    let quit: () -> Void
    private var ui: InterfaceStrings { prefs.ui }

    var body: some View {
        if model.ready || (model.phase == .verifying && !model.agreed) {
            ProgressView(ui[.verifying]).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            consentView
        }
    }

    private var consentView: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ui[.setup]).font(.title2.bold())
                    Text(model.files.model.name + "  ·  Q4_K_M  ·  1.81 GB").foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: settings) { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless).accessibilityLabel(ui[.settings]).help(ui[.settings])
            }
            Text(ui[.setupDetail]).fixedSize(horizontal: false, vertical: true)
            Link(destination: ui.modelLicenseURL) {
                HStack(spacing: 4) {
                    Text(ui[.licenseTitle])
                    Image(systemName: "arrow.up.right").imageScale(.small)
                }
            }
            Spacer(minLength: 0)
            if case .failed(let key) = model.phase {
                Label(ui[key], systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            switch model.phase {
            case .downloading:
                ProgressView(value: model.progress)
                HStack {
                    Text(ui[.downloading])
                    Text(model.progress, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    Spacer()
                    Button(ui[.cancel], action: model.cancel).keyboardShortcut(.cancelAction)
                }
            case .verifying, .ready:
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(ui[.verifying])
                }
            case .consent, .failed:
                Toggle(ui[.enableWatching], isOn: $prefs.onCopy).toggleStyle(.checkbox)
                Toggle(ui[.acceptLicense], isOn: $model.agreed)
                    .toggleStyle(.checkbox)
                HStack {
                    Text("Built with PLaMo").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(ui[.quitShort], action: quit).keyboardShortcut(.cancelAction)
                    Button(ui[.download], action: model.download)
                        .keyboardShortcut(.defaultAction).disabled(!model.canDownload)
                }
            }
        }
        .padding(24)
        .environment(\.locale, ui.locale)
    }
}
