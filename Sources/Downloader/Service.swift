import Foundation

// The service owns a single request and receives a model ID and a write-only descriptor.
// All request state, including cancellation, is confined to the delegate queue.
private final class Transfer: NSObject, ModelDownload, URLSessionDataDelegate, @unchecked Sendable {
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()
    private var output: FileHandle?
    private var session: URLSession?
    private var completion: ((TransferResult) -> Void)?
    private var finished = false
    private var bytes: Int64 = 0
    private var expectedSize: Int64 = 0

    func fetch(modelID: Int, to file: FileHandle, reply: @escaping (TransferResult) -> Void) {
        queue.addOperation { [self] in
            guard !finished, session == nil, let model = ModelSpec(rawValue: modelID) else {
                reply(.networkError)
                return
            }
            expectedSize = model.size
            output = file
            completion = reply
            do {
                bytes = Int64(try file.seekToEnd())
            } catch {
                finish(.storageError)
                return
            }
            guard bytes < expectedSize else {
                finish(.storageError)
                return
            }
            let config = URLSessionConfiguration.ephemeral
            config.httpShouldSetCookies = false
            config.httpCookieStorage = nil
            config.urlCredentialStorage = nil
            config.urlCache = nil
            config.timeoutIntervalForRequest = 60
            // Keep the default seven-day resource timeout for slow links.
            #if CLIPBABEL_TESTING
                config.protocolClasses = [FixtureProtocol.self]
            #endif
            let client = URLSession(configuration: config, delegate: self, delegateQueue: queue)
            session = client
            client.dataTask(with: request(for: model.url)).resume()
        }
    }

    func cancel() { queue.addOperation { self.finish(.networkError) } }

    private func finish(_ result: TransferResult) {
        guard !finished else { return }
        finished = true
        session?.invalidateAndCancel()
        session = nil
        var status = result
        do { try output?.close() } catch { status = .storageError }
        output = nil
        completion?(status)
        completion = nil
    }

    // Rebuild only these headers on approved redirects. The URL pins a
    // revision and the app checks the entire file against its SHA-256.
    private func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        if bytes > 0 {
            request.setValue("bytes=\(bytes)-", forHTTPHeaderField: "Range")
        }
        return request
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let url = request.url, ModelSpec.allows(url) else {
            completionHandler(nil)
            return
        }
        completionHandler(self.request(for: url))
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard !finished, let http = response as? HTTPURLResponse,
            let url = http.url, ModelSpec.allows(url), let output,
            (http.value(forHTTPHeaderField: "Content-Encoding") ?? "identity").lowercased() == "identity"
        else {
            completionHandler(.cancel)
            return
        }
        let length = response.expectedContentLength
        let range = http.value(forHTTPHeaderField: "Content-Range")
        switch http.statusCode {
        case 206
        where bytes > 0 && range == "bytes \(bytes)-\(expectedSize - 1)/\(expectedSize)"
            && (length == -1 || length == expectedSize - bytes):
            break
        case 200 where range == nil && (length == -1 || length == expectedSize):
            // Servers may ignore Range and send the full representation.
            if bytes > 0 {
                do {
                    try output.truncate(atOffset: 0)
                    try output.seek(toOffset: 0)
                    bytes = 0
                } catch {
                    completionHandler(.cancel)
                    finish(.storageError)
                    return
                }
            }
        default:
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard !finished, let output else { return }
        bytes += Int64(data.count)
        guard bytes <= expectedSize else {
            finish(.networkError)
            return
        }
        do { try output.write(contentsOf: data) } catch { finish(.storageError) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        finish(error == nil && bytes == expectedSize ? .success : .networkError)
    }
}

@main
private final class Service: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // Restrict this app-scoped service to the sandboxed host. Ad hoc
        // signatures cannot establish a publisher identity.
        #if CLIPBABEL_TESTING
            let host = "org.clipbabel.ClipBabelTests"
        #else
            let host = "org.clipbabel.ClipBabel"
        #endif
        connection.setCodeSigningRequirement(
            "identifier \"\(host)\" and entitlement[\"com.apple.security.app-sandbox\"] exists")
        let transfer = Transfer()
        connection.exportedInterface = NSXPCInterface(with: ModelDownload.self)
        connection.exportedObject = transfer
        connection.invalidationHandler = { transfer.cancel() }
        connection.interruptionHandler = { transfer.cancel() }
        connection.resume()
        return true
    }

    static func main() {
        let delegate = Service()
        let listener = NSXPCListener.service()
        listener.delegate = delegate
        withExtendedLifetime(delegate) { listener.resume() }
    }
}
