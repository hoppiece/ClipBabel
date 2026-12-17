import Foundation

// These bytes exist only in the isolated test helper, which has no network rights.
final class FixtureProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let spec = ModelSpec.allCases.first(where: { $0.url == request.url }),
            request.httpMethod == "GET",
            request.httpBody == nil, request.httpBodyStream == nil
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let data = Data(repeating: spec == .twoB ? 42 : 83, count: Int(spec.size))
        let response = HTTPURLResponse(
            url: spec.url, statusCode: 200, httpVersion: nil,
            headerFields: ["Content-Length": String(data.count)])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
