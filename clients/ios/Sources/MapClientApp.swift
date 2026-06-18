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
        // Raise MapLibre's log verbosity and capture error-level messages, so a
        // failed decode surfaces as a real error instead of an empty map. Must
        // be configured before any map is created.
        MapLogSink.install()
        // Observe the Content-Type of MapLibre's tile responses.
        TileInspectorURLProtocol.install()

        // Hack to add encoding: mlt to Martin's tilejson response while we wait to fix a bug in
        // MLN.
        TileJSONURLProtocol.install()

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
