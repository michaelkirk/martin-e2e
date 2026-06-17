import MapLibre
import SwiftUI

/// SwiftUI wrapper around MapLibre Native's `MLNMapView`.
///
/// Loads a (local, already-adapted) style URL and reports load/decode status
/// and the current zoom back through `MapModel`.
struct MapLibreView: UIViewRepresentable {
    let styleURL: URL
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
        mapView.styleURL = styleURL
        context.coordinator.appliedStyleURL = styleURL
        model.mapView = mapView
        return mapView
    }

    func updateUIView(_ mapView: MLNMapView, context: Context) {
        // Only reload when the desired style actually changed. We compare against
        // the URL we last applied — NOT mapView.styleURL, which MapLibre returns
        // in a normalized form, so that comparison would never match and we'd
        // reload (and reset status to .loading) on every SwiftUI update.
        guard context.coordinator.appliedStyleURL != styleURL else { return }
        context.coordinator.appliedStyleURL = styleURL
        mapView.styleURL = styleURL
        DispatchQueue.main.async { self.model.status = .loading }
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        let model: MapModel
        var appliedStyleURL: URL?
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
