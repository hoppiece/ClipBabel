import Foundation

// These bytes exist only in the isolated test helper, which has no network rights.
final class FixtureProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let cdn = URL(string: "https://fixture.hf.co/model")!
        guard let url = request.url,
            let spec = url == cdn ? .twoB : ModelSpec.allCases.first(where: { $0.url == url }),
            request.httpMethod == "GET",
            request.httpBody == nil, request.httpBodyStream == nil
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        // SetupTests seeds different prefix lengths to request each response
        // without adding test controls to the XPC interface.
        var offset = 0
        if let range = request.value(forHTTPHeaderField: "Range") {
            guard let start = Int(range.dropFirst(6).dropLast()), 0 < start, start < spec.size,
                range == "bytes=\(start)-"
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            offset = start
        }
        if url == spec.url && offset == 1 {
            let redirect = HTTPURLResponse(
                url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": cdn.absoluteString])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: cdn), redirectResponse: redirect)
            return
        }
        if offset == 3 { offset = 0 }  // Range ignored.
        let size = Int(spec.size)
        var headers = ["Content-Length": String(size - offset)]
        if offset > 0 {
            let start = offset == 2 ? 0 : offset  // Mismatched range.
            headers["Content-Range"] = "bytes \(start)-\(size - 1)/\(size)"
        }
        let response = HTTPURLResponse(
            url: url, statusCode: offset == 0 ? 200 : 206, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let end = offset == 1 ? size / 2 : size  // Interrupted transfer.
        let data = Data(repeating: spec == .twoB ? 42 : 83, count: end - offset)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
