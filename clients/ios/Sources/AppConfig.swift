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

    /// Martin style served for this encoding. Each encoding has its own coherent
    /// style (the MLT style declares `encoding: "mlt"`; the MVT style omits it),
    /// so the client just selects one instead of adapting a single style.
    var styleId: String {
        switch self {
        case .mvt: return "mvt-style"
        case .mlt: return "mlt-style"
        }
    }

    /// Martin tile source backing this encoding's style. `planet-mlt` transcodes
    /// MVT->MLT on demand; `planet-mvt` serves the source MVT as-is.
    var sourceId: String {
        switch self {
        case .mvt: return "planet-mvt"
        case .mlt: return "planet-mlt"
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

    /// Source layer asserted on by the decode test (matches the www client).
    static let sourceLayer = "water"

    /// Martin's style endpoint for the given encoding, served at `/style/<id>`.
    static func styleURL(for encoding: Encoding) -> URL {
        URL(string: "\(base)/style/\(encoding.styleId)")!
    }

    /// TileJSON endpoint for the encoding's source (Martin serves it at
    /// `/<source-id>`); surfaced as the `tilejson:` header link.
    static func tileJSONURL(for encoding: Encoding) -> URL {
        URL(string: "\(base)/\(encoding.sourceId)")!
    }
}
