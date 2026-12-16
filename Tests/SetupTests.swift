import Foundation

@main
struct SetupTests {
    @MainActor static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let files = ModelFiles(directory: directory)
        let suite = "test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        func check(_ value: Bool, _ description: String) {
            print(value ? "PASS" : "FAIL", description)
            if !value { exit(1) }
        }
        func wait(_ model: ModelStore) async {
            for _ in 0..<400 where model.phase == .downloading || model.phase == .verifying {
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        for language in [InterfaceLanguage.en, .ja] {
            let ui = InterfaceStrings.forLanguage(language)
            check(
                UIKey.allCases.allSatisfy { !ui[$0].isEmpty && ui[$0] != $0.rawValue },
                "All labels present in " + ui.code)
        }
        check(
            ModelSpec.allows(ModelSpec.url) && ModelSpec.allows(URL(string: "https://us.aws.cdn.hf.co/x")!)
                && !ModelSpec.allows(URL(string: "https://not-hf.co.example.com/x")!)
                && !ModelSpec.allows(URL(string: "http://huggingface.co/x")!), "HTTPS redirect policy")
        let broken = ModelStore(files: files, license: nil, defaults: defaults)
        broken.checkInstallation()
        broken.agreed = true
        broken.download()
        check(!broken.canDownload && broken.phase == .failed(.licenseMissing), "License text required")
        let store = ModelStore(files: files, defaults: defaults)
        store.checkInstallation()
        store.download()
        check(
            store.phase == .consent && !store.canDownload
                && !FileManager.default.fileExists(atPath: directory.path), "No transfer before agreement")
        store.agreed = true
        store.download()
        store.cancel()
        try await Task.sleep(for: .milliseconds(300))
        check(
            store.phase == .consent && !store.agreed && defaults.string(forKey: ModelStore.receiptKey) == nil,
            "Cancel clears consent and ignores late callbacks")
        let partials = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        check(partials.isEmpty, "Partial file removed")
        store.agreed = true
        store.download()
        await wait(store)
        print("Transfer state", store.phase)
        check(store.ready && ModelFiles.verify(files.installed), "Offline XPC transfer and verified install")
        let again = ModelStore(files: files, defaults: defaults)
        again.checkInstallation()
        await wait(again)
        check(again.ready, "Verified installation works on relaunch")
        defaults.set("old", forKey: ModelStore.receiptKey)
        let changed = ModelStore(files: files, defaults: defaults)
        changed.checkInstallation()
        check(changed.phase == .consent, "Changed license requires consent")
        defaults.set(store.license!.receipt, forKey: ModelStore.receiptKey)
        try Data(repeating: 7, count: Int(ModelSpec.size)).write(to: files.installed)
        let corrupt = ModelStore(files: files, defaults: defaults)
        corrupt.checkInstallation()
        await wait(corrupt)
        check(corrupt.phase == .failed(.integrityError) && !corrupt.canDownload, "Reject incorrect hash")
        corrupt.agreed = true
        corrupt.download()
        await wait(corrupt)
        check(corrupt.ready && ModelFiles.verify(files.installed), "Replace a damaged model")
        try FileManager.default.removeItem(at: files.installed)
        let missing = ModelStore(files: files, defaults: defaults)
        missing.checkInstallation()
        check(missing.phase == .consent && !missing.agreed, "Missing model never auto-downloads")
    }
}
