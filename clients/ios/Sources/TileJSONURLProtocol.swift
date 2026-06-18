import Foundation
import MapLibre

/// Works around a MapLibre Native quirk: MLN ignores the `encoding: "mlt"` field
/// on the *style* source and reads the vector encoding only from the source's
/// **TileJSON**. Martin's TileJSON doesn't advertise it, so MLN would decode the
/// MLT tiles as MVT (0 features / garbage). This protocol intercepts the MLT
/// source's TileJSON response and injects a top-level `"encoding": "mlt"` so MLN
/// decodes it correctly.
///
/// MapLibre GL JS honors the style's source `encoding`, so the www client needs
/// no such workaround — this is iOS-only. Registered on MapLibre's own session
/// (see `install`), alongside `TileInspectorURLProtocol`; the two match disjoint
/// paths (TileJSON vs `/{z}/{x}/{y}` tiles), so only one ever handles a request.
final class TileJSONURLProtocol: URLProtocol, URLSessionDataDelegate {
    private static let handledKey = "TileJSONHandled"
    private var session: URLSession?
    private var dataTask: URLSessionDataTask?
    private var response: URLResponse?
    private var body = Data()

    /// Install on MapLibre's network stack. Call once at launch, before any map.
    static func install() {
        let config = MLNNetworkConfiguration.sharedManager.sessionConfiguration ?? .default
        var classes = config.protocolClasses ?? []
        classes.insert(TileJSONURLProtocol.self, at: 0)
        config.protocolClasses = classes
        MLNNetworkConfiguration.sharedManager.sessionConfiguration = config
    }

    override class func canInit(with request: URLRequest) -> Bool {
        // Avoid recursing into the request we re-issue ourselves.
        guard property(forKey: handledKey, in: request) == nil else { return false }
        return isMLTTileJSON(request.url)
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

    /// The MLT source's TileJSON endpoint (`/planet-mlt`), as opposed to its
    /// tiles (`/planet-mlt/{z}/{x}/{y}`) — only the TileJSON needs the field.
    private static func isMLTTileJSON(_ url: URL?) -> Bool {
        guard let path = url?.path else { return false }
        return path.hasSuffix("/\(Encoding.mlt.sourceId)")
    }

    // MARK: - URLSessionDataDelegate (buffer the body, then deliver a modified one)

    func urlSession(_: URLSession, dataTask _: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        self.response = response
        completionHandler(.allow)
    }

    func urlSession(_: URLSession, dataTask _: URLSessionDataTask, didReceive data: Data) {
        body.append(data)
    }

    func urlSession(_: URLSession, task _: URLSessionTask, didCompleteWithError error: Error?) {
        defer { session?.finishTasksAndInvalidate() }
        if let error {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        // Only rewrite a successful JSON object; anything else passes through
        // untouched so failures surface normally.
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let patched = Self.injectEncoding(into: body) else {
            if let response { client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed) }
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        // Build a fresh response so Content-Length matches and any
        // Content-Encoding (the body URLSession already decompressed) is dropped.
        let out = HTTPURLResponse(
            url: http.url ?? request.url!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json",
                           "Content-Length": String(patched.count)]
        )!
        client?.urlProtocol(self, didReceive: out, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: patched)
        client?.urlProtocolDidFinishLoading(self)
    }

    /// Add the top-level `encoding: "mlt"` MLN needs. Returns nil if the body
    /// isn't the JSON object we expect, so the caller passes it through as-is.
    private static func injectEncoding(into data: Data) -> Data? {
        guard var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }
        json["encoding"] = Encoding.mlt.rawValue
        return try? JSONSerialization.data(withJSONObject: json)
    }
}
