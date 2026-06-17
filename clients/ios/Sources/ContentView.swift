import SwiftUI

/// Top-level screen: an encoding toggle + status row above the map, with the
/// zoom level and zoom controls overlaid on the map (mirroring the www debug
/// UI).
struct ContentView: View {
    @StateObject private var model = MapModel()
    @State private var encoding: Encoding = .mvt
    @State private var styleURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("encoding").font(.subheadline)
                Picker("encoding", selection: $encoding) {
                    ForEach(Encoding.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            statusRow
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
                MapLibreView(styleURL: styleURL, model: model)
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

    @ViewBuilder private var statusRow: some View {
        switch model.status {
        case .loading:
            Text("loading…").font(.system(.footnote, design: .monospaced))
        case let .ready(count):
            Text("ok — decoded \(count) \(encoding.rawValue.uppercased()) '\(AppConfig.sourceLayer)' features")
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(.green)
        case let .error(message):
            Text("error: \(message)")
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(.red)
        }
    }

    private func loadStyle() async {
        model.status = .loading
        do {
            styleURL = try await StyleLoader.localStyleURL(encoding: encoding)
        } catch {
            model.status = .error(error.localizedDescription)
        }
    }
}
