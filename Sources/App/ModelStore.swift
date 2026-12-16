import Combine
import Foundation

@MainActor
final class ModelStore: ObservableObject {
    enum Phase: Equatable {
        case consent, downloading, verifying, ready
        case failed(UIKey)
    }
    static let receiptKey = "modelLicenseReceipt"
    let license: LicenseText?
    let files: ModelFiles
    @Published private(set) var phase = Phase.consent
    @Published private(set) var progress = 0.0
    @Published var agreed = false
    var didBecomeReady: (() -> Void)?
    var ready: Bool { phase == .ready }
    var canDownload: Bool {
        guard license != nil, agreed else { return false }
        switch phase {
        case .consent, .failed: return true
        default: return false
        }
    }

    private let defaults: UserDefaults
    private var generation = UUID()
    private var connection: NSXPCConnection?
    private var file: FileHandle?
    private var temporaryURL: URL?
    private var monitor: Task<Void, Never>?
    private var verifier: Task<Bool, Never>?

    init(
        files: ModelFiles = .standard, license: LicenseText? = LicenseText(),
        defaults: UserDefaults = .standard
    ) {
        self.files = files
        self.license = license
        self.defaults = defaults
    }

    // Startup never contacts the service. No receipt means no inference.
    func checkInstallation() {
        guard phase == .consent else { return }
        files.removeAbandonedTransfers()
        guard let license else {
            phase = .failed(.licenseMissing)
            return
        }
        guard defaults.string(forKey: Self.receiptKey) == license.receipt,
            FileManager.default.fileExists(atPath: files.installed.path)
        else { return }
        verify(files.installed, installing: false)
    }

    // This is the only call site that starts the network-enabled helper.
    func download() {
        guard canDownload else { return }
        let id = UUID()
        generation = id
        progress = 0
        phase = .downloading
        do {
            let (path, handle) = try files.prepare()
            temporaryURL = path
            file = handle
            let service = NSXPCConnection(serviceName: ModelSpec.service)
            connection = service
            service.remoteObjectInterface = NSXPCInterface(with: ModelDownload.self)
            let failed: @Sendable () -> Void = { [weak self] in
                Task { @MainActor in self?.completed(id, success: false) }
            }
            service.invalidationHandler = failed
            service.interruptionHandler = failed
            service.resume()
            guard let remote = service.remoteObjectProxyWithErrorHandler({ _ in failed() }) as? ModelDownload
            else {
                completed(id, success: false)
                return
            }
            remote.fetch(to: handle) { [weak self] ok in
                Task { @MainActor in self?.completed(id, success: ok) }
            }
            monitor = Task { [weak self] in
                while !Task.isCancelled, self?.generation == id {
                    let bytes = max(0, ModelFiles.byteCount(path))
                    self?.progress = min(1, Double(bytes) / Double(ModelSpec.size))
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        } catch { fail(.storageError) }
    }

    private func completed(_ id: UUID, success: Bool) {
        guard generation == id, phase == .downloading else { return }
        disconnect()
        guard success, let url = temporaryURL else {
            fail(.downloadError)
            return
        }
        verify(url, installing: true)
    }

    private func verify(_ url: URL, installing: Bool) {
        phase = .verifying
        let id = generation
        let check = Task.detached(priority: .userInitiated) { ModelFiles.verify(url) }
        verifier = check
        Task { [weak self] in
            let valid = await check.value
            guard let self, generation == id, let license else { return }
            verifier = nil
            guard valid else {
                fail(.integrityError)
                return
            }
            if installing {
                guard agreed else {
                    cancel()
                    return
                }
                do { try files.install(url) } catch {
                    fail(.storageError)
                    return
                }
                temporaryURL = nil
                defaults.set(license.receipt, forKey: Self.receiptKey)
            }
            phase = .ready
            didBecomeReady?()
        }
    }

    private func disconnect() {
        monitor?.cancel()
        monitor = nil
        connection?.invalidationHandler = nil
        connection?.interruptionHandler = nil
        connection?.invalidate()
        connection = nil
        try? file?.close()
        file = nil
    }

    private func reset() {
        generation = UUID()
        verifier?.cancel()
        verifier = nil
        disconnect()
        if let temporaryURL { try? FileManager.default.removeItem(at: temporaryURL) }
        temporaryURL = nil
        progress = 0
    }

    private func fail(_ error: UIKey) {
        reset()
        phase = .failed(error)
    }

    func cancel() {
        guard !ready else { return }
        reset()
        agreed = false
        phase = .consent
    }
}
