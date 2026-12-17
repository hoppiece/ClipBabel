import CryptoKit
import Foundation

extension Digest {
    fileprivate var hex: String { map { String(format: "%02x", $0) }.joined() }
}

// Keep blocking file I/O off the cooperative pool without detaching cancellation.
actor ModelVerifier {
    static let shared = ModelVerifier()
    private let queue = DispatchSerialQueue(label: "org.clipbabel.verification", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    func verify(_ file: URL, model: ModelSpec) -> Bool {
        ModelFiles.verify(file, model: model)
    }
}

struct ModelFiles: Sendable {
    let directory: URL
    let model: ModelSpec

    init(directory: URL, model: ModelSpec = .twoB) {
        self.directory = directory
        self.model = model
    }

    var installed: URL { directory.appendingPathComponent(model.filename) }
    static let standard = ModelFiles(
        directory: URL.applicationSupportDirectory
            .appendingPathComponent("ClipBabel/Models", isDirectory: true))

    func prepare() throws -> (URL, FileHandle) {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        var location = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? location.setResourceValues(values)
        let path = directory.appendingPathComponent(UUID().uuidString + ".partial")
        guard manager.createFile(atPath: path.path, contents: nil, attributes: [.posixPermissions: 0o600])
        else { throw CocoaError(.fileWriteUnknown) }
        do { return (path, try FileHandle(forWritingTo: path)) } catch {
            try? manager.removeItem(at: path)
            throw error
        }
    }

    func removeAbandonedTransfers() {
        let manager = FileManager.default
        let files = (try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for url in files
        where url.pathExtension == "partial"
            && UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil
        {
            try? manager.removeItem(at: url)
        }
    }

    static func byteCount(_ url: URL) -> Int64 {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.int64Value ?? -1
    }

    static func verify(_ file: URL, model: ModelSpec = .twoB) -> Bool {
        guard byteCount(file) == model.size,
            (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
            let stream = try? FileHandle(forReadingFrom: file)
        else { return false }
        defer { try? stream.close() }
        var digest = SHA256()
        do {
            while !Task.isCancelled {
                // FileHandle autoreleases each chunk. Drain it before reading the next.
                let chunk = try autoreleasepool { try stream.read(upToCount: 4 * 1024 * 1024) }
                guard let chunk, !chunk.isEmpty else { return digest.finalize().hex == model.sha256 }
                digest.update(data: chunk)
            }
        } catch { return false }
        return false
    }

    // The verified partial and final paths are in the same directory.
    func install(_ file: URL) throws {
        let manager = FileManager.default
        if manager.fileExists(atPath: installed.path) {
            _ = try manager.replaceItemAt(installed, withItemAt: file)
        } else {
            try manager.moveItem(at: file, to: installed)
        }
    }
}
