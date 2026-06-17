import SwiftUI

/// Entry point for the MLT iOS client.
///
/// Counterpart to `clients/www`: a minimal MapLibre app that loads Martin's
/// style and decodes the MLT (or MVT) tiles it serves. Here the renderer is
/// MapLibre Native (the `MapLibre` SDK) instead of MapLibre GL JS.
@main
struct MapClientApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
