import MapLibre
import SwiftUI

/// SwiftUI wrapper around MapLibre Native's `MLNMapView`.
///
/// Loads a (local, already-adapted) style URL and reports load/decode status
/// and the current zoom back through `MapModel`.
struct MapLibreView: UIViewRepresentable {
    let styleURL: URL
    /// The tile encoding this map view serves. A fresh `MapLibreView` is built
    /// per encoding (see `ContentView`), so the value is fixed for the view's
    /// lifetime and used to negotiate the matching tile `Accept` header.
    let encoding: Encoding
    @ObservedObject var model: MapModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeUIView(context: Context) -> MLNMapView {
        let mapView = MLNMapView(frame: .zero)
        mapView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        mapView.delegate = context.coordinator
        // Match the www client's initial camera (whole world, zoom 1).
        mapView.setCenter(CLLocationCoordinate2D(latitude: 20, longitude: 0),
                          zoomLevel: 1, animated: false)
        // Point the tile request path at this encoding before the style loads,
        // so the matching Accept header is injected from the first tile fetch
        // (MapLibre Native won't add it on its own).
        TileInspectorURLProtocol.requestedEncoding = encoding
        mapView.styleURL = styleURL
        model.mapView = mapView
        return mapView
    }

    func updateUIView(_: MLNMapView, context _: Context) {
        // The map view's identity is tied to `styleURL` (via `.id` in
        // ContentView), so switching encoding rebuilds the view through
        // makeUIView rather than mutating it here — nothing to update in place.
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        let model: MapModel
        init(model: MapModel) {
            self.model = model
        }

        func mapView(_: MLNMapView, didFinishLoading _: MLNStyle) {
            DispatchQueue.main.async { self.model.status = .loading }
        }

        func mapViewDidFailLoadingMap(_: MLNMapView, withError error: Error) {
            DispatchQueue.main.async { self.model.status = .error(error.localizedDescription) }
        }

        func mapViewDidFinishRenderingMap(_ mapView: MLNMapView, fullyRendered: Bool) {
            print("mapView didFinishRenderingMap fullyRendered=\(fullyRendered)")
            guard fullyRendered, case .loading = model.status else { return }
            // Count decoded features as proof the tiles were decoded — analogous
            // to the www client's feature count.
            let features = mapView.visibleFeatures(
                in: mapView.bounds,
                styleLayerIdentifiers: nil
            )
            // A failed MLT decode renders an *empty* map but raises no delegate
            // error — MapLibre Native only logs it (unlike GL JS's
            // `map.on('error')`). So when nothing decoded, prefer a logged error
            // over the misleading "decoded 0 features". A non-empty map means the
            // decode worked, so stray error logs (glyphs, sprites) are ignored.
            if features.isEmpty, let error = MapLogSink.shared.lastError {
                DispatchQueue.main.async { self.model.status = .error(error) }
                return
            }
            DispatchQueue.main.async { self.model.status = .ready(featureCount: features.count) }
        }

        func mapViewRegionIsChanging(_ mapView: MLNMapView) {
            let zoom = mapView.zoomLevel
            DispatchQueue.main.async { self.model.zoom = zoom }
        }

        func mapView(_ mapView: MLNMapView, regionDidChangeAnimated _: Bool) {
            let zoom = mapView.zoomLevel
            DispatchQueue.main.async { self.model.zoom = zoom }
        }
    }
}
