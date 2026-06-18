import Foundation
import MapLibre

/// A `URLProtocol` sitting on MapLibre Native's tile request path. It does two
/// things, both because MapLibre Native has no per-request hook like the www
/// client's `transformRequest`:
///
/// 1. **Injects the MLT `Accept` header.** Martin serves MVT unless the request
///    asks for `application/vnd.maplibre-tile`, and MapLibre Native won't add
///    that on its own — so without this, every tile would arrive as MVT no
///    matter which encoding is selected. Mirrors `clients/www/index.html`.
/// 2. **Observes the response `Content-Type`** and reports it to `TileInspector`,
///    so the UI (and UI tests) can verify whether MapLibre is *actually*
///    fetching MLT versus MVT — the bytes on the wire, not the style's claim.
///
/// Registered on MapLibre's own session configuration via `MLNNetworkConfiguration`
/// so it sees the SDK's tile requests (not just app-level ones).
final class TileInspectorURLProtocol: URLProtocol, URLSessionDataDelegate {
    private static let handledKey = "TileInspectorHandled"
    private var session: URLSession?
    private var dataTask: URLSessionDataTask?

    /// The tile encoding the app currently wants. Set by `MapLibreView` as each
    /// map view is built (one per encoding); read in `startLoading` to inject the
    /// matching `Accept` header. This is the iOS counterpart to the www client
    /// choosing the encoding in its `transformRequest`.
    static var requestedEncoding: Encoding = .mvt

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

        if let accept = Self.requestedEncoding.tileAcceptHeader {
            mutable.setValue(accept, forHTTPHeaderField: "Accept")
        }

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

    /// Matches either source's tile path: `/planet-mlt/{z}/{x}/{y}` or
    /// `/planet-mvt/{z}/{x}/{y}`.
    private static func isTileRequest(_ url: URL?) -> Bool {
        guard let path = url?.path else { return false }
        return path.range(of: #"/planet-(?:mlt|mvt)/\d+/\d+/\d+"#, options: .regularExpression) != nil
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
