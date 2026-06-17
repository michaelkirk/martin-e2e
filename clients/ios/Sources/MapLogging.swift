import Foundation
import MapLibre

/// Bridges MapLibre Native's internal log stream to the app. Two jobs:
///
///  1. **Raise the SDK's logging verbosity** so decode/render problems show up
///     on the console (and in `xcodebuild test` output) while debugging.
///  2. **Capture error-level messages.** MapLibre GL JS surfaces tile/parse
///     failures through `map.on('error')`; the iOS SDK has no equivalent
///     delegate callback — a failed decode just renders an empty map, and the
///     *only* signal is what it writes to the log. Without this, a broken MLT
///     decode is indistinguishable from a legitimately empty tile: both look
///     like "decoded 0 features". Catching the log lets the UI say "error: …".
final class MapLogSink {
    static let shared = MapLogSink()

    private let lock = NSLock()
    private var _lastError: String?

    /// Most recent error-/fault-level log message since the last `reset()`, or
    /// nil if MapLibre hasn't logged an error. Thread-safe: written from
    /// MapLibre's logging threads, read from the main thread.
    var lastError: String? {
        lock.lock(); defer { lock.unlock() }
        return _lastError
    }

    /// Install on MapLibre's logging. Call once at launch, before any map.
    static func install(level: MLNLoggingLevel = .verbose) {
        let config = MLNLoggingConfiguration.shared
        config.loggingLevel = level
        config.handler = { level, _, _, message in
            let text = message ?? ""
            // Mirror everything to the console — this is the verbose firehose.
            print("[MapLibre] \(text)")
            if level == .error || level == .fault {
                shared.set(error: text)
            }
        }
    }

    /// Clear the captured error — call when (re)loading for a new encoding so a
    /// stale error from the previous load doesn't bleed into the next.
    func reset() {
        lock.lock(); _lastError = nil; lock.unlock()
    }

    private func set(error: String) {
        lock.lock()
        // Keep the first error of a load (matches the www client's
        // `error = error || msg`); later cascading errors are usually noise.
        _lastError = _lastError ?? error
        lock.unlock()
    }
}
