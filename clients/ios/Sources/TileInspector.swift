import Foundation

/// Records the `Content-Type` of the most recent vector-tile response, so the
/// UI (and the UI tests) can verify whether MapLibre is *actually* fetching MLT
/// (`application/vnd.maplibre-tile`) versus MVT (`application/x-protobuf`).
///
/// The style declaring `encoding: "mlt"` is not proof on its own — only the
/// bytes on the wire are.
final class TileInspector: ObservableObject {
    static let shared = TileInspector()

    /// Content-Type of the last tile response, or nil before any tile loads.
    @Published private(set) var tileContentType: String?

    func reset() {
        DispatchQueue.main.async { self.tileContentType = nil }
    }

    func record(contentType: String?) {
        DispatchQueue.main.async { self.tileContentType = contentType }
    }
}
