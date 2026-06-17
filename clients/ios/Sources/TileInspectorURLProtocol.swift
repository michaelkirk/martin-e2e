import Foundation
import MapLibre

/// A `URLProtocol` that observes MapLibre Native's tile responses, reports their
/// `Content-Type` to `TileInspector`, and forwards the response unchanged.
///
/// Registered on MapLibre's own session configuration via `MLNNetworkConfiguration`
/// so it sees the SDK's tile requests (not just app-level ones).
final class TileInspectorURLProtocol: URLProtocol, URLSessionDataDelegate {
    private static let handledKey = "TileInspectorHandled"
    private var session: URLSession?
    private var dataTask: URLSessionDataTask?

    /// Install on MapLibre's network stack. Call once at launch, before any map.
    static func install() {
        let config = MLNNetworkConfiguration.sharedManager.sessionConfiguration ?? .default
        var classes = config.protocolClasses ?? []
        classes.insert(TileInspectorURLProtocol.self, at: 0)
        config.protocolClasses = classes
        MLNNetworkConfiguration.sharedManager.sessionConfiguration = config
    }

    override class func canInit(with request: URLRequest) -> Bool {
        // Avoid recursing into the request we re-issue ourselves.
        guard property(forKey: handledKey, in: request) == nil else { return false }
        return isTileRequest(request.url)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let mutable = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        Self.setProperty(true, forKey: Self.handledKey, in: mutable)

        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        self.session = session
        dataTask = session.dataTask(with: mutable as URLRequest)
        dataTask?.resume()
    }

    override func stopLoading() {
        dataTask?.cancel()
        session?.invalidateAndCancel()
    }

    /// Matches Martin's tile path, e.g. `/planet/{z}/{x}/{y}`.
    private static func isTileRequest(_ url: URL?) -> Bool {
        guard let path = url?.path else { return false }
        return path.range(of: #"^/[^/]+/\d+/\d+/\d+"#, options: .regularExpression) != nil
    }

    // MARK: - URLSessionDataDelegate (forward response + body to MapLibre)

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let http = response as? HTTPURLResponse {
            let type = http.value(forHTTPHeaderField: "Content-Type")
            print("tile \(dataTask.originalRequest?.url?.path ?? "?") -> Content-Type: \(type ?? "nil")")
            TileInspector.shared.record(contentType: type)
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        client?.urlProtocol(self, didLoad: data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            client?.urlProtocol(self, didFailWithError: error)
        } else {
            client?.urlProtocolDidFinishLoading(self)
        }
        self.session?.finishTasksAndInvalidate()
    }
}
