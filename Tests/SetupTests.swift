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
                ui.modelLicenseURL.absoluteString
                    == "https://plamo.preferredai.jp/info/plamo-community-license-\(language.rawValue)",
                "PFN license link in " + ui.code)
            check(
                UIKey.allCases.allSatisfy { !ui[$0].isEmpty && ui[$0] != $0.rawValue },
                "All labels present in " + ui.code)
        }
        check(
            ModelSpec.allCases.allSatisfy { ModelSpec.allows($0.url) }
                && ModelSpec.allows(URL(string: "https://us.aws.cdn.hf.co/x")!)
                && !ModelSpec.allows(URL(string: "https://not-hf.co.example.com/x")!)
                && !ModelSpec.allows(URL(string: "http://huggingface.co/x")!), "HTTPS redirect policy")
        let previous = "262b7aa32e6e25d71eb8163cde3e55bba1fee8ee528aaac16430951634f606d5"
        let original =
            "plamo-community-license/1/1ffd9073afcc70e35ccc942428aa2b73d7aa2b9ea779bf504b775369e0276c13"
        check(
            ModelConsent.accepts(previous, for: original)
                && !ModelConsent.accepts(previous, for: original + "-different")
                && !ModelConsent.accepts(nil, for: original),
            "Only the matching legacy model carries over consent")
        check(
            Bundle.main.url(forResource: "PLaMo-en", withExtension: "txt", subdirectory: "Licenses") == nil
                && Bundle.main.url(forResource: "PLaMo-ja", withExtension: "txt", subdirectory: "Licenses")
                    == nil,
            "No bundled copies of the model terms")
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
            store.phase == .consent && !store.agreed && defaults.string(forKey: store.receiptKey) == nil,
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
        defaults.set("old", forKey: store.receiptKey)
        let changed = ModelStore(files: files, defaults: defaults)
        changed.checkInstallation()
        check(changed.phase == .consent, "Unrecognized receipt requires consent")
        defaults.set(store.receipt, forKey: store.receiptKey)
        try Data(repeating: 7, count: Int(ModelSpec.twoB.size)).write(to: files.installed)
        let corrupt = ModelStore(files: files, defaults: defaults)
        corrupt.checkInstallation()
        await wait(corrupt)
        check(corrupt.phase == .failed(.integrityError) && !corrupt.canDownload, "Reject incorrect hash")
        corrupt.agreed = true
        corrupt.download()
        await wait(corrupt)
        check(corrupt.ready && ModelFiles.verify(files.installed), "Replace a damaged model")
        let library = ModelLibrary(directory: directory, defaults: defaults)
        library.start()
        await wait(library.standard)
        let extra = library.experimental
        extra.checkInstallation()
        extra.download()
        library.select(.eightB)
        check(
            library.ready && library.selected == .twoB && extra.phase == .consent,
            "2B is the default and its receipt cannot enable 8B")
        extra.agreed = true
        extra.download()
        extra.cancel()
        check(
            !extra.agreed && library.standard.ready && library.selected == .twoB,
            "Cancelling 8B leaves 2B available")
        extra.agreed = true
        extra.download()
        await wait(extra)
        check(
            extra.ready && ModelFiles.verify(extra.files.installed, model: .eightB)
                && !ModelFiles.verify(extra.files.installed) && ModelFiles.verify(files.installed)
                && library.selected == .twoB, "Verified 8B remains optional alongside 2B")
        library.select(.eightB)
        let reopened = ModelLibrary(directory: directory, defaults: defaults)
        reopened.start()
        await wait(reopened.standard)
        await wait(reopened.experimental)
        check(reopened.ready && reopened.selected == .eightB, "Restore a verified 8B selection")
        reopened.select(.twoB)
        check(reopened.selected == .twoB, "Switch back to 2B")
        reopened.select(.eightB)
        try Data(repeating: 7, count: Int(ModelSpec.eightB.size)).write(to: extra.files.installed)
        let fallback = ModelLibrary(directory: directory, defaults: defaults)
        fallback.start()
        await wait(fallback.standard)
        await wait(fallback.experimental)
        check(
            fallback.ready && fallback.selected == .twoB
                && fallback.experimental.phase == .failed(.integrityError),
            "Damaged 8B falls back to 2B without downloading")
        try FileManager.default.removeItem(at: files.installed)
        let missing = ModelStore(files: files, defaults: defaults)
        missing.checkInstallation()
        check(missing.phase == .consent && !missing.agreed, "Missing model never auto-downloads")
    }
}
