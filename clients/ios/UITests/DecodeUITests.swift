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

    // 1. MVT (the default) decodes and the status bar reports a feature count.
    func testMVTStatusShowsDecodedFeatures() {
        selectEncoding("mvt")
        XCTAssertGreaterThan(waitForDecodedCount(encoding: "MVT"), 0,
                             "expected decoded MVT features, got none")
    }

    // 2. MLT decodes and the status bar reports a feature count.
    func testMLTStatusShowsDecodedFeatures() {
        selectEncoding("mlt")
        XCTAssertGreaterThan(waitForDecodedCount(encoding: "MLT"), 0,
                             "expected decoded MLT features, got none")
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

    /// Wait for the status bar to report a successful decode for `encoding`,
    /// then parse the feature count out of its text.
    private func waitForDecodedCount(encoding: String) -> Int {
        let status = app.staticTexts["status"]
        XCTAssertTrue(status.waitForExistence(timeout: 10), "status bar not found")

        // e.g. "ok — decoded 1234 MVT 'water' features"
        let decoded = NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@",
                                  "ok — decoded", encoding)
        expectation(for: decoded, evaluatedWith: status)
        waitForExpectations(timeout: 30)

        return firstInt(in: status.label)
    }

    private func firstInt(in text: String) -> Int {
        let digits = text.drop { !$0.isNumber }.prefix { $0.isNumber }
        return Int(digits) ?? -1
    }
}
