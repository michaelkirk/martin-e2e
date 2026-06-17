import Foundation

/// Fetches Martin's style and adapts it to the chosen tile encoding, mirroring
/// the www client:
///
/// - **MVT:** delete the vector source's `encoding` so MapLibre requests plain
///   MVT (Martin serves MVT unless the MLT `Accept` header is present).
/// - **MLT:** leave the style as served (it declares `encoding: "mlt"`).
///
/// The adapted style is written to a temp file and its URL returned, since
/// MapLibre Native loads styles from a URL. Martin already expands the source's
/// `tiles` URL to absolute, so it resolves correctly from a `file://` style.
enum StyleLoader {
    enum Failure: LocalizedError {
        case http(Int)

        var errorDescription: String? {
            switch self {
            case let .http(code):
                return "GET \(AppConfig.martinStyleURL.absoluteString) -> HTTP \(code)"
            }
        }
    }

    static func localStyleURL(encoding: Encoding) async throws -> URL {
        let (data, response) = try await URLSession.shared.data(from: AppConfig.martinStyleURL)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw Failure.http(http.statusCode)
        }

        var style = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        if encoding == .mvt, var sources = style["sources"] as? [String: Any] {
            for (id, value) in sources {
                guard var source = value as? [String: Any],
                      source["type"] as? String == "vector" else { continue }
                source.removeValue(forKey: "encoding")
                sources[id] = source
            }
            style["sources"] = sources
        }

        let out = try JSONSerialization.data(withJSONObject: style)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("style-\(encoding.rawValue).json")
        try out.write(to: url, options: .atomic)
        return url
    }
}
