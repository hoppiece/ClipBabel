import Combine
import Foundation

// Reading the terms is a browser action. Launch and consent checks stay offline.
enum ModelConsent {
    static func receipt(for model: ModelSpec) -> String {
        "plamo-community-license/1/\(model.sha256)"
    }

    static func accepts(_ saved: String?, for current: String) -> Bool {
        if saved == current { return true }
        // The first release hashed the bundled terms with this specific model.
        // Accept that exact pair until the model or the consent version changes.
        return current
            == "plamo-community-license/1/1ffd9073afcc70e35ccc942428aa2b73d7aa2b9ea779bf504b775369e0276c13"
            && saved == "262b7aa32e6e25d71eb8163cde3e55bba1fee8ee528aaac16430951634f606d5"
    }
}

@MainActor
final class ModelStore: ObservableObject {
    enum Phase: Equatable {
        case consent, downloading, verifying, ready
        case failed(UIKey)
    }
    var receiptKey: String {
        files.model == .twoB ? "modelLicenseReceipt" : "modelLicenseReceipt.8B"
    }
    var receipt: String { ModelConsent.receipt(for: files.model) }
    let files: ModelFiles
    @Published private(set) var phase = Phase.consent
    @Published private(set) var progress = 0.0
    @Published var agreed = false
    var didVerify: (() -> Void)?
    var ready: Bool { phase == .ready }
    var canDownload: Bool {
        guard agreed else { return false }
        switch phase {
        case .consent, .failed: return true
        default: return false
        }
    }

    private let defaults: UserDefaults
    private var generation = UUID()
    private var connection: NSXPCConnection?
    private var file: FileHandle?
    private var monitor: Task<Void, Never>?
    private var verifier: Task<Bool, Never>?

    init(files: ModelFiles = .standard, defaults: UserDefaults = .standard) {
        self.files = files
        self.defaults = defaults
    }

    // Startup never contacts the service. No receipt means no inference.
    func checkInstallation() {
        guard phase == .consent else { return }
        guard ModelConsent.accepts(defaults.string(forKey: receiptKey), for: receipt),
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
            let (handle, offset) = try files.prepare()
            file = handle
            let path = files.partial
            let size = files.model.size
            progress = Double(offset) / Double(size)
            if offset == size {
                verify(path, installing: true)
                return
            }
            let service = NSXPCConnection(serviceName: ModelSpec.service)
            connection = service
            service.remoteObjectInterface = NSXPCInterface(with: ModelDownload.self)
            let failed: @Sendable () -> Void = { [weak self] in
                Task { @MainActor in self?.completed(id, .networkError) }
            }
            service.invalidationHandler = failed
            service.interruptionHandler = failed
            service.resume()
            guard let remote = service.remoteObjectProxyWithErrorHandler({ _ in failed() }) as? ModelDownload
            else {
                completed(id, .networkError)
                return
            }
            remote.fetch(modelID: files.model.rawValue, to: handle) { [weak self] result in
                Task { @MainActor in self?.completed(id, result) }
            }
            monitor = Task { [weak self] in
                while !Task.isCancelled, self?.generation == id {
                    let bytes = max(0, ModelFiles.byteCount(path))
                    self?.progress = min(1, Double(bytes) / Double(size))
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        } catch let error as POSIXError where error.code.rawValue == EWOULDBLOCK {
            fail(.downloadBusy)
        } catch { fail(.storageError) }
    }

    private func completed(_ id: UUID, _ result: TransferResult) {
        guard generation == id, phase == .downloading else { return }
        disconnect()
        switch result {
        case .success: verify(files.partial, installing: true)
        case .storageError: fail(.storageError)
        case .networkError: fail(.downloadError)
        }
    }

    private func verify(_ url: URL, installing: Bool) {
        phase = .verifying
        let id = generation
        let check = Task { [files] in
            await ModelVerifier.shared.verify(url, model: files.model)
        }
        verifier = check
        Task { [weak self] in
            let valid = await check.value
            guard let self, generation == id else { return }
            verifier = nil
            guard valid else {
                fail(.integrityError)
                didVerify?()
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
                closeFile()
                defaults.set(receipt, forKey: receiptKey)
            }
            phase = .ready
            didVerify?()
        }
    }

    private func disconnect() {
        monitor?.cancel()
        monitor = nil
        connection?.invalidationHandler = nil
        connection?.interruptionHandler = nil
        connection?.invalidate()
        connection = nil
    }

    // Keep the exclusive lock through verification and installation.
    private func closeFile() {
        try? file?.close()
        file = nil
    }

    private func reset(discard: Bool = false) {
        generation = UUID()
        verifier?.cancel()
        verifier = nil
        disconnect()
        if discard, file != nil { try? FileManager.default.removeItem(at: files.partial) }
        closeFile()
        progress = 0
    }

    private func fail(_ error: UIKey) {
        reset(discard: error == .integrityError)
        phase = .failed(error)
    }

    func suspend() {
        guard !ready else { return }
        reset()
        agreed = false
        phase = .consent
    }

    func cancel() {
        guard !ready else { return }
        reset(discard: true)
        agreed = false
        phase = .consent
    }
}

// Keep 2B available even if an optional download or verification fails.
@MainActor
final class ModelLibrary: ObservableObject {
    let standard: ModelStore
    let experimental: ModelStore
    private let defaults: UserDefaults
    private let selectionKey = "translationModel"
    @Published private(set) var selected: ModelSpec = .twoB
    @Published private(set) var ready = false
    var didSelect: ((URL) -> Void)?

    init(directory: URL = ModelFiles.standard.directory, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        standard = ModelStore(files: ModelFiles(directory: directory), defaults: defaults)
        experimental = ModelStore(files: ModelFiles(directory: directory, model: .eightB), defaults: defaults)
        standard.didVerify = { [weak self] in self?.restoreSelection() }
        experimental.didVerify = { [weak self] in
            guard let self, !ready else { return }
            select(experimental.ready ? .eightB : .twoB)
        }
    }

    func start() {
        standard.files.removeAbandonedTransfers()
        standard.checkInstallation()
    }

    private func restoreSelection() {
        guard standard.ready else { return }
        if defaults.integer(forKey: selectionKey) == ModelSpec.eightB.rawValue {
            experimental.checkInstallation()
            if experimental.phase == .verifying { return }
        }
        select(.twoB)
    }

    func select(_ model: ModelSpec) {
        let store = model == .twoB ? standard : experimental
        guard standard.ready, store.ready, !ready || selected != model else { return }
        selected = model
        defaults.set(model.rawValue, forKey: selectionKey)
        ready = true
        didSelect?(store.files.installed)
    }
}
