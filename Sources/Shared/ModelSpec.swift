import Foundation

// The client cannot specify a URL, headers, query, or request body.
enum ModelSpec {
    static let service = (Bundle.main.bundleIdentifier ?? "org.clipbabel.ClipBabel") + ".ModelDownload"
    static let name = "PLaMo 3 Translate 2B"
    static let revision = "784723518cc5a92bdca184a79b4b9934c9543b2d"
    static let filename = "plamo-3-translate-2b-Q4_K_M.gguf"
    #if CLIPBABEL_TESTING
        static let size: Int64 = 262_144
        static let sha256 = "c744ab86f4b3c77542f58c19b3b4494064b707a4a75407e14d20d22187247610"
    #else
        static let size: Int64 = 1_807_203_040
        static let sha256 = "1ffd9073afcc70e35ccc942428aa2b73d7aa2b9ea779bf504b775369e0276c13"
    #endif
    static let url = URL(
        string:
            "https://huggingface.co/pfnet/plamo-3-translate-2b-GGUF/resolve/\(revision)/\(filename)?download=true"
    )!

    static func allows(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host?.lowercased(),
            url.user == nil, url.password == nil, url.port == nil || url.port == 443
        else { return false }
        return host == "huggingface.co" || host.hasSuffix(".huggingface.co") || host.hasSuffix(".hf.co")
    }
}

@objc(ClipBabelModelDownload)
protocol ModelDownload {
    func fetch(to file: FileHandle, reply: @escaping (Bool) -> Void)
}
