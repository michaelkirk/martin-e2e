import XCTest

/// UI tests that drive the real app and assert on-screen content — the iOS
/// analogue of the www Playwright tests, which load the page and read the
/// status bar. Kept in lockstep with `clients/www/tests/decode.spec.ts`:
///
///   1. MVT decodes — status bar reports a feature count
///   2. MLT decodes — status bar reports a feature count
///   3. MLT reports the *same* count as MVT (the transcode is lossless)
///
/// Requires a running Martin reachable at `MARTIN_BASE` (127.0.0.1:3000 by
/// default) — `bin/test-ios` starts it before invoking `xcodebuild test`.
final class DecodeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // The app runs in a separate process and doesn't inherit the test
        // runner's environment, so forward the tileserver base into its launch
        // environment (the scheme sets MARTIN_BASE for the runner).
        if let base = ProcessInfo.processInfo.environment["MARTIN_BASE"] {
            app.launchEnvironment["MARTIN_BASE"] = base
        }
        app.launch()
    }

    // Content-Type Martin returns per encoding (proof of what's on the wire).
    private static let mvtContentType = "application/x-protobuf"
    private static let mltContentType = "application/vnd.maplibre-tile"

    // 1. MVT (the default) decodes, and the tiles really arrive as MVT.
    func testMVTStatusShowsDecodedFeatures() {
        selectEncoding("mvt")
        XCTAssertGreaterThan(waitForDecodedCount(encoding: "MVT"), 0,
                             "expected decoded MVT features, got none")
        let type = waitForTileContentType()
        XCTAssertTrue(type.contains(Self.mvtContentType),
                      "expected MVT tiles (\(Self.mvtContentType)), got \(type)")
    }

    // 2. MLT decodes, and the tiles really arrive as MLT — not MVT in disguise.
    func testMLTStatusShowsDecodedFeatures() {
        selectEncoding("mlt")
        XCTAssertGreaterThan(waitForDecodedCount(encoding: "MLT"), 0,
                             "expected decoded MLT features, got none")
        let type = waitForTileContentType()
        XCTAssertTrue(type.contains(Self.mltContentType),
                      "expected MLT tiles (\(Self.mltContentType)), got \(type)")
    }

    // 3. The MVT -> MLT transcode is lossless as seen on screen.
    func testMLTMatchesMVTFeatureCount() {
        selectEncoding("mvt")
        let mvt = waitForDecodedCount(encoding: "MVT")
        XCTAssertGreaterThan(mvt, 0)

        selectEncoding("mlt")
        let mlt = waitForDecodedCount(encoding: "MLT")

        XCTAssertEqual(mlt, mvt)
    }

    // MARK: - helpers

    private func selectEncoding(_ value: String) {
        let segment = app.buttons[value]
        XCTAssertTrue(segment.waitForExistence(timeout: 10),
                      "encoding control '\(value)' not found")
        if !segment.isSelected { segment.tap() }
    }

    /// Wait for the status bar to report a terminal result for `encoding`, then
    /// parse the feature count out of it.
    ///
    /// The app publishes that result as the status element's accessibility
    /// value: empty while loading, then one line beginning "Test Result:
    /// Success"/"Test Result: Fail" (see `ContentView.statusResult`). So the
    /// wait is a single predicate, and a failure surfaces MapLibre's own reason
    /// — e.g. "MLT parse failed: Missing present value column" — instead of a
    /// bare timeout.
    private func waitForDecodedCount(encoding: String) -> Int {
        let status = app.staticTexts["status"]
        XCTAssertTrue(status.waitForExistence(timeout: 10), "status bar not found")

        // Gate on the encoding too, so a result left over from the previously
        // selected encoding can't satisfy the wait.
        let settled = NSPredicate(format: "value BEGINSWITH %@ AND value CONTAINS %@",
                                  "Test Result:", encoding)
        expectation(for: settled, evaluatedWith: status)
        waitForExpectations(timeout: 30)

        let result = status.value as? String ?? ""
        XCTAssertTrue(result.hasPrefix("Test Result: Success"), result)
        return firstInt(in: result)
    }

    private func firstInt(in text: String) -> Int {
        let digits = text.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits) ?? -1
    }

    /// Wait for the "Received tile Content-Type:" label to report an actual type
    /// (not the "—" placeholder), then return just the type.
    private func waitForTileContentType() -> String {
        let label = app.staticTexts["tileContentType"]
        XCTAssertTrue(label.waitForExistence(timeout: 10), "tile content-type label not found")

        let recorded = NSPredicate(format: "NOT (label ENDSWITH %@)", "—")
        expectation(for: recorded, evaluatedWith: label)
        waitForExpectations(timeout: 30)

        let prefix = "Received tile Content-Type: "
        return label.label.hasPrefix(prefix)
            ? String(label.label.dropFirst(prefix.count))
            : label.label
    }
}
