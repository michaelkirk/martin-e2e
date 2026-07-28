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
                HStack(spacing: 6) {
                    Text("style:").font(.subheadline)
                    Link(AppConfig.styleURL(for: encoding).absoluteString,
                         destination: AppConfig.styleURL(for: encoding))
                        .font(.system(.subheadline, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .accessibilityIdentifier("style")
                    Spacer()
                }
                HStack(spacing: 6) {
                    Text("tilejson:").font(.subheadline)
                    // Martin's TileJSON endpoint for the current encoding's source
                    // (see applyEncoding), mirroring the www client's header link.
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
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Text(statusText)
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(statusColor)
                .accessibilityIdentifier("status")
                .accessibilityValue(statusResult)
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
        // Selects the encoding's style whenever it changes (and on first appear).
        .task(id: encoding) { applyEncoding() }
    }

    private var mapArea: some View {
        ZStack(alignment: .bottomTrailing) {
            if let styleURL {
                // Identity is keyed on the loaded style, NOT the raw properties:
                // changing a property only triggers `updateUIView`, which reuses
                // the same MLNMapView. Changing `.id` is what makes SwiftUI tear
                // the map down and re-run `makeUIView` for the new encoding,
                // re-downloading every tile in the viewport. Keyed on `styleURL`
                // (which changes only once the new style has loaded) rather than
                // `encoding` (which flips on tap, before the style is ready).
                MapLibreView(styleURL: styleURL, encoding: encoding, model: model)
                    .id(styleURL)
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

    /// Machine-readable mirror of `statusText`, exposed as the status element's
    /// accessibility *value* (the label stays human-facing). Empty while the
    /// load is still in flight, so a UI test can wait for the single keyword
    /// "Test Result:" and then read one string that says both which encoding it
    /// belongs to and why it failed — no polling for one of several prefixes.
    /// The failure text is MapLibre's own, e.g. "MLT parse failed: Missing
    /// present value column" (see `MapLogSink`).
    private var statusResult: String {
        let enc = encoding.rawValue.uppercased()
        switch model.status {
        case .loading:
            return ""
        case let .ready(count):
            return "Test Result: Success — \(enc) decoded \(count) '\(AppConfig.sourceLayer)' features"
        case let .error(message):
            return "Test Result: Fail — \(enc) \(message)"
        }
    }

    private var statusColor: Color {
        switch model.status {
        case .loading: return .primary
        case .ready: return .green
        case .error: return .red
        }
    }

    private func applyEncoding() {
        model.status = .loading
        // Clear the last observed Content-Type so the label reflects the tiles
        // fetched for the newly selected encoding.
        inspector.reset()
        // Discard any decode error captured while the previous encoding loaded.
        MapLogSink.shared.reset()
        // Point the map at this encoding's coherent style (served by Martin — no
        // client-side adaptation). Assigning `styleURL` after the resets above
        // defers the `.id(styleURL)` rebuild until they've run, so the new map's
        // freshly observed tiles aren't cleared out from under it.
        styleURL = AppConfig.styleURL(for: encoding)
        tileJSONURL = AppConfig.tileJSONURL(for: encoding)
    }
}
