import Foundation

/// Tile encoding the client asks Martin for. Mirrors the www client's
/// `encoding` query param (`mvt` / `mlt`).
enum Encoding: String, CaseIterable, Identifiable {
    case mvt
    case mlt

    var id: String {
        rawValue
    }

    /// Martin serves MVT by default and only transcodes to MLT when the tile
    /// request asks for `application/vnd.maplibre-tile`. MapLibre Native (like
    /// MapLibre GL JS) doesn't add this header on its own, so the client injects
    /// it on tile requests — see `TileInspectorURLProtocol`. 
    var tileAcceptHeader: String? {
        switch self {
        case .mlt: return "application/vnd.maplibre-tile"
        case .mvt: return nil
        }
    }
}

/// Central configuration for the iOS client.
enum AppConfig {
    /// Martin tileserver base URL.
    ///
    /// Defaults to the host loopback as seen from the iOS Simulator
    /// (`127.0.0.1`). Override at launch with the `MARTIN_BASE` environment
    /// variable — `bin/test-ios` sets it, and on a physical device you'd point
    /// it at your Mac's LAN IP (Martin already listens on 0.0.0.0).
    static var base: String {
        ProcessInfo.processInfo.environment["MARTIN_BASE"] ?? "http://127.0.0.1:3000"
    }

    /// Martin style id, served at `/style/<id>`. Distinct from the vector
    /// *source* id ("planet"): the style is "my-style".
    static let styleId = "my-style"

    /// Source layer asserted on by the decode test (matches the www client).
    static let sourceLayer = "water"

    /// Martin's style endpoint. The served style declares `encoding: "mlt"`;
    /// `StyleLoader` strips that for MVT mode (mirroring the www client).
    static var martinStyleURL: URL {
        URL(string: "\(base)/style/\(styleId)")!
    }
}
