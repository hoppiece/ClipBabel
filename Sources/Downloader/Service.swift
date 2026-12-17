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
    private var completion: ((Bool) -> Void)?
    private var finished = false
    private var bytes: Int64 = 0
    private var expectedSize: Int64 = 0

    func fetch(modelID: Int, to file: FileHandle, reply: @escaping (Bool) -> Void) {
        queue.addOperation { [self] in
            guard !finished, session == nil, let model = ModelSpec(rawValue: modelID) else {
                reply(false)
                return
            }
            expectedSize = model.size
            output = file
            completion = reply
            let config = URLSessionConfiguration.ephemeral
            config.httpShouldSetCookies = false
            config.httpCookieStorage = nil
            config.urlCredentialStorage = nil
            config.urlCache = nil
            config.timeoutIntervalForRequest = 60
            config.timeoutIntervalForResource = 7200
            #if CLIPBABEL_TESTING
                config.protocolClasses = [FixtureProtocol.self]
            #endif
            let client = URLSession(configuration: config, delegate: self, delegateQueue: queue)
            session = client
            client.dataTask(with: model.url).resume()
        }
    }

    func cancel() { queue.addOperation { self.finish(false) } }

    private func finish(_ success: Bool) {
        guard !finished else { return }
        finished = true
        session?.invalidateAndCancel()
        session = nil
        var ok = success
        do { try output?.close() } catch { ok = false }
        output = nil
        completion?(ok)
        completion = nil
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
        completionHandler(URLRequest(url: url))
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        let length = response.expectedContentLength
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
            let url = http.url, ModelSpec.allows(url),
            length == -1 || length == expectedSize
        else {
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard !finished, let output else { return }
        bytes += Int64(data.count)
        guard bytes <= expectedSize else {
            finish(false)
            return
        }
        do { try output.write(contentsOf: data) } catch { finish(false) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        finish(error == nil && bytes == expectedSize)
    }
}

@main
private final class Service: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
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
