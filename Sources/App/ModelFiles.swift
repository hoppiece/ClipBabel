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

    var partial: URL { directory.appendingPathComponent(model.sha256 + ".partial") }

    private static func capacity(_ directory: URL) -> Int64? {
        let values = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    func prepare(available: (URL) -> Int64? = capacity) throws -> (FileHandle, Int64) {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        var location = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? location.setResourceValues(values)
        // An interrupted helper can briefly outlive the app. Never allow two
        // writers to resume the same partial, or follow a substituted link.
        let flags = O_WRONLY | O_CREAT | O_EXLOCK | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC
        let fd = open(partial.path, flags, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1
        else { throw CocoaError(.fileWriteUnknown) }
        if info.st_size > model.size { try output.truncate(atOffset: 0) }
        let offset = Int64(try output.seekToEnd())
        if let free = available(directory), free < model.size - offset {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        return (output, offset)
    }

    func removeAbandonedTransfers() {
        let manager = FileManager.default
        let files = (try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let current = ModelSpec.allCases.map(\.sha256)
        for url in files where url.pathExtension == "partial" {
            let name = url.deletingPathExtension().lastPathComponent
            let obsolete = name.utf8.count == 64 && name.allSatisfy(\.isHexDigit) && !current.contains(name)
            guard obsolete || UUID(uuidString: name) != nil else { continue }
            // Leave partials still in use by a previous version alone.
            let fd = open(url.path, O_WRONLY | O_EXLOCK | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
            guard fd >= 0 else { continue }
            unlink(url.path)
            close(fd)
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
