import MapLibre
import SwiftUI

/// Shared state between SwiftUI and the MapLibre map view: current zoom level,
/// decode status, and zoom controls that drive the underlying `MLNMapView`.
final class MapModel: ObservableObject {
    @Published var zoom: Double = 1
    @Published var status: MapStatus = .loading

    /// Set by `MapLibreView` once the map view exists, so the on-map controls
    /// can drive it.
    weak var mapView: MLNMapView?

    func zoomIn() {
        setZoom(zoom + 1)
    }

    func zoomOut() {
        setZoom(zoom - 1)
    }

    private func setZoom(_ level: Double) {
        mapView?.setZoomLevel(level, animated: true)
    }
}

/// Decode status surfaced to the UI (and, in tests, asserted on).
enum MapStatus: Equatable {
    case loading
    case ready(featureCount: Int)
    case error(String)
}
