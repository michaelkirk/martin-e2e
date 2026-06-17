@testable import MapClient
import MapLibre
import XCTest

/// iOS decode checks — kept in lockstep with `clients/www/tests/decode.spec.ts`
/// so both clients assert the same three things against the same Martin:
///
///   1. MVT decodes to real features
///   2. MLT decodes to real features
///   3. MLT decodes to the *same* features as MVT (the transcode is lossless)
///
/// Requires a running Martin reachable at `MARTIN_BASE` (127.0.0.1:3000 by
/// default) — `bin/test-ios` starts it before invoking `xcodebuild test`.
@MainActor
final class DecodeTests: XCTestCase {
    /// 1. Baseline: plain MVT must decode and render.
    func testMVTDecodesFeatures() throws {
        let result = try decode(encoding: .mvt)
        XCTAssertNil(result.error, "map reported an error: \(result.error ?? "nil")")
        XCTAssertGreaterThan(result.features, 0, "expected decoded MVT features, got none")
    }

    /// 2. MLT must decode into real features via MapLibre Native's MLT pipeline.
    func testMLTDecodesFeatures() throws {
        let result = try decode(encoding: .mlt)
        XCTAssertNil(result.error, "map reported an error: \(result.error ?? "nil")")
        XCTAssertGreaterThan(result.features, 0, "expected decoded MLT features, got none")
    }

    /// 3. The MVT -> MLT transcode must be lossless as seen by the client.
    func testMLTDecodesSameFeaturesAsMVT() throws {
        let mvt = try decode(encoding: .mvt)
        XCTAssertNil(mvt.error, "MVT map reported an error: \(mvt.error ?? "nil")")
        XCTAssertGreaterThan(mvt.features, 0)

        let mlt = try decode(encoding: .mlt)
        XCTAssertNil(mlt.error, "MLT map reported an error: \(mlt.error ?? "nil")")

        XCTAssertEqual(mlt.features, mvt.features)
    }

    // MARK: - helpers

    /// Load the client's adapted style for an encoding, render it, and return the
    /// decode result — the iOS analogue of decode.spec.ts's `loadAndDecode`.
    private func decode(encoding: Encoding) throws -> (error: String?, features: Int) {
        let styleURL = try loadStyle(encoding: encoding)

        let mapView = MLNMapView(frame: CGRect(x: 0, y: 0, width: 512, height: 512))
        let waiter = RenderWaiter()
        mapView.delegate = waiter
        mapView.setCenter(CLLocationCoordinate2D(latitude: 20, longitude: 0),
                          zoomLevel: 1, animated: false)
        mapView.styleURL = styleURL

        // Keep the view in a window so it actually renders tiles.
        let window = UIWindow(frame: mapView.bounds)
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(mapView)
        window.makeKeyAndVisible()

        wait(for: [waiter.finished], timeout: 30)

        if let error = waiter.loadError { return (error, 0) }
        return (nil, featureCount(mapView))
    }

    /// Features decoded into the configured source layer (matches the www
    /// client's `querySourceFeatures(source, { sourceLayer })`).
    private func featureCount(_ mapView: MLNMapView) -> Int {
        guard let source = mapView.style?.source(withIdentifier: AppConfig.styleId)
            as? MLNVectorTileSource else { return 0 }
        return source.features(sourceLayerIdentifiers: [AppConfig.sourceLayer],
                               predicate: nil).count
    }

    /// Bridge the app's async `StyleLoader` into the synchronous test flow.
    private func loadStyle(encoding: Encoding) throws -> URL {
        let semaphore = DispatchSemaphore(value: 0)
        var outcome: Result<URL, Error>!
        Task {
            do { outcome = try .success(await StyleLoader.localStyleURL(encoding: encoding)) }
            catch { outcome = .failure(error) }
            semaphore.signal()
        }
        semaphore.wait()
        return try outcome.get()
    }
}

/// Fulfils an expectation on first full render or load failure.
private final class RenderWaiter: NSObject, MLNMapViewDelegate {
    let finished = XCTestExpectation(description: "map finished rendering or failed")
    var loadError: String?
    private var done = false

    func mapViewDidFailLoadingMap(_: MLNMapView, withError error: Error) {
        loadError = error.localizedDescription
        fulfilOnce()
    }

    func mapView(_: MLNMapView, didFinishRenderingMap fullyRendered: Bool) {
        if fullyRendered { fulfilOnce() }
    }

    private func fulfilOnce() {
        guard !done else { return }
        done = true
        finished.fulfill()
    }
}
