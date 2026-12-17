import Foundation

// Only a model ID crosses XPC. Both sides use the same pinned metadata.
enum ModelSpec: Int, CaseIterable, Sendable {
    case twoB = 2
    case eightB = 8

    static let service = (Bundle.main.bundleIdentifier ?? "org.clipbabel.ClipBabel") + ".ModelDownload"
    var label: String { "\(rawValue)B" }
    var name: String { "PLaMo 3 Translate \(label)" }
    var filename: String { "plamo-3-translate-\(rawValue)b-Q4_K_M.gguf" }
    var revision: String {
        switch self {
        case .twoB: return "784723518cc5a92bdca184a79b4b9934c9543b2d"
        case .eightB: return "ac627e5679d01c716bddea731fa310a1b57f1d43"
        }
    }
    var size: Int64 {
        #if CLIPBABEL_TESTING
            return self == .twoB ? 262_144 : 524_288
        #else
            return self == .twoB ? 1_807_203_040 : 5_280_445_728
        #endif
    }
    var sha256: String {
        #if CLIPBABEL_TESTING
            switch self {
            case .twoB: return "c744ab86f4b3c77542f58c19b3b4494064b707a4a75407e14d20d22187247610"
            case .eightB: return "f2ef0c01acb89864e58b587242b42eef059629fb8ba4f8ec074566960a3b9c8b"
            }
        #else
            switch self {
            case .twoB: return "1ffd9073afcc70e35ccc942428aa2b73d7aa2b9ea779bf504b775369e0276c13"
            case .eightB: return "94e5d3f91b421f7c8900ddaac27b11a19f7441426c954bbb25a2fd60a1640187"
            }
        #endif
    }
    var url: URL {
        let repo = "https://huggingface.co/pfnet/plamo-3-translate-\(rawValue)b-GGUF"
        return URL(string: "\(repo)/resolve/\(revision)/\(filename)?download=true")!
    }

    static func allows(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased(),
            url.user == nil, url.password == nil, url.port == nil || url.port == 443
        else { return false }
        return host == "huggingface.co" || host.hasSuffix(".huggingface.co") || host.hasSuffix(".hf.co")
    }
}

@objc enum TransferResult: Int {
    case networkError, storageError, success
}

@objc(ClipBabelModelDownload)
protocol ModelDownload {
    func fetch(modelID: Int, to file: FileHandle, reply: @escaping (TransferResult) -> Void)
}
