import SwiftUI

/// Top-level screen: an encoding toggle + status row above the map, with the
/// zoom level and zoom controls overlaid on the map (mirroring the www debug
/// UI).
struct ContentView: View {
    @StateObject private var model = MapModel()
    @ObservedObject private var inspector = TileInspector.shared
    @State private var encoding: Encoding = .mvt
    @State private var styleURL: URL?
    @State private var tileJSONURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("style:").font(.subheadline)
                    Link(AppConfig.martinStyleURL.absoluteString,
                         destination: AppConfig.martinStyleURL)
                        .font(.system(.subheadline, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .accessibilityIdentifier("style")
                    Spacer()
                }
                HStack(spacing: 6) {
                    Text("tilejson:").font(.subheadline)
                    // Parsed from the fetched style's source `url` (see loadStyle),
                    // mirroring the www client's header link.
                    if let tileJSONURL {
                        Link(tileJSONURL.absoluteString, destination: tileJSONURL)
                            .font(.system(.subheadline, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityIdentifier("tilejson")
                    } else {
                        Text("—")
                            .font(.system(.subheadline, design: .monospaced))
                            .accessibilityIdentifier("tilejson")
                    }
                    Spacer()
                }
                HStack(spacing: 12) {
                    Text("encoding").font(.subheadline)
                    Picker("encoding", selection: $encoding) {
                        ForEach(Encoding.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .accessibilityIdentifier("encoding")
                    Spacer()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Text(statusText)
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(statusColor)
                .accessibilityIdentifier("status")
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemBackground))

            Text("Received tile Content-Type: \(inspector.tileContentType ?? "—")")
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(.secondary)
                .accessibilityIdentifier("tileContentType")
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemBackground))

            mapArea
        }
        // Reloads whenever the encoding changes (and once on first appear).
        .task(id: encoding) { await loadStyle() }
    }

    private var mapArea: some View {
        ZStack(alignment: .bottomTrailing) {
            if let styleURL {
                // `.id(encoding)` ties the map view's identity to the encoding,
                // so switching encoding tears down the old MLNMapView and builds
                // a fresh one — guaranteeing every tile in the viewport is
                // re-downloaded for the new encoding rather than reusing what the
                // previous map already had.
                MapLibreView(styleURL: styleURL, model: model)
                    .id(encoding)
                    .ignoresSafeArea(edges: .bottom)
            } else {
                Color(.systemBackground)
            }
            zoomControls.padding(16)
        }
    }

    private var zoomControls: some View {
        VStack(spacing: 8) {
            Text(String(format: "z%.2f", model.zoom))
                .font(.system(.caption, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.thinMaterial, in: Capsule())

            VStack(spacing: 0) {
                Button(action: model.zoomIn) { glyph("plus") }
                Divider().frame(width: 44)
                Button(action: model.zoomOut) { glyph("minus") }
            }
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary))
        }
    }

    private func glyph(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 18, weight: .medium))
            .frame(width: 44, height: 44)
    }

    private var statusText: String {
        switch model.status {
        case .loading:
            return "loading…"
        case let .ready(count):
            return "ok — decoded \(count) \(encoding.rawValue.uppercased()) '\(AppConfig.sourceLayer)' features"
        case let .error(message):
            return "error: \(message)"
        }
    }

    private var statusColor: Color {
        switch model.status {
        case .loading: return .primary
        case .ready: return .green
        case .error: return .red
        }
    }

    private func loadStyle() async {
        // Drop the current style so the `if let styleURL` map view is removed
        // before the new one is built. Together with `.id(encoding)` this tears
        // the old MLNMapView down and stands a fresh one up for the new encoding,
        // which (with the ambient cache disabled in MapClientApp) re-downloads
        // every tile in the viewport rather than reusing the previous map's.
        styleURL = nil

        model.status = .loading
        // Clear the last observed Content-Type so the label reflects the tiles
        // fetched for the newly selected encoding.
        inspector.reset()
        // Discard any decode error captured while the previous encoding loaded.
        MapLogSink.shared.reset()
        // Tell the tile request path which encoding to negotiate, so it injects
        // the matching Accept header (MapLibre Native won't on its own). Set
        // before the map starts fetching tiles for this encoding.
        TileInspectorURLProtocol.requestedEncoding = encoding
        do {
            let loaded = try await StyleLoader.load(encoding: encoding)
            styleURL = loaded.fileURL
            tileJSONURL = loaded.tileJSONURL
        } catch {
            model.status = .error(error.localizedDescription)
        }
    }
}
