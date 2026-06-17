import MapLibre
import SwiftUI

/// Entry point for the MLT iOS client.
///
/// Counterpart to `clients/www`: a minimal MapLibre app that loads Martin's
/// style and decodes the MLT (or MVT) tiles it serves. Here the renderer is
/// MapLibre Native (the `MapLibre` SDK) instead of MapLibre GL JS.
@main
struct MapClientApp: App {
    init() {
        // Observe the Content-Type of MapLibre's tile responses.
        TileInspectorURLProtocol.install()
        // Disable the ambient tile cache so every load actually hits the network
        // (otherwise cached tiles would hide the real Content-Type). This is a
        // verification harness, not a production app.
        MLNOfflineStorage.shared.setMaximumAmbientCacheSize(0, withCompletionHandler: { _ in })
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
