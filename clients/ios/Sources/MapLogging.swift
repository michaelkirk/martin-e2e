import Foundation
import MapLibre

/// Bridges MapLibre Native's internal log stream to the app. Two jobs:
///
///  1. **Raise the SDK's logging verbosity** so decode/render problems show up
///     on the console (and in `xcodebuild test` output) while debugging.
///  2. **Capture decode-failure messages.** MapLibre GL JS surfaces tile/parse
///     failures through `map.on('error')`; the iOS SDK has no equivalent
///     delegate callback — a failed decode just renders an empty map, and the
///     *only* signal is what it writes to the log. Without this, a broken MLT
///     decode is indistinguishable from a legitimately empty tile: both look
///     like "decoded 0 features". Catching the log lets the UI say "error: …".
///     Note these failures are logged at *warning* severity, not error/fault —
///     see `isDecodeFailure(level:message:)`.
final class MapLogSink {
    static let shared = MapLogSink()

    private let lock = NSLock()
    private var _lastError: String?

    /// First captured decode-failure message since the last `reset()`, or nil
    /// if MapLibre hasn't logged one (see `isDecodeFailure(level:message:)`).
    /// Thread-safe: written from MapLibre's logging threads, read from the main
    /// thread.
    var lastError: String? {
        lock.lock(); defer { lock.unlock() }
        return _lastError
    }

    /// Install on MapLibre's logging. Call once at launch, before any map.
    static func install(level: MLNLoggingLevel = .verbose) {
        let config = MLNLoggingConfiguration.shared
        config.loggingLevel = level
        config.handler = { level, _, _, message in
            // Mirror everything to the console — this is the verbose firehose.
            print("[MapLibre] \(message)")
            if isDecodeFailure(level: level, message: message) {
                shared.set(error: message)
            }
        }
    }

    /// Whether a log record is a tile-decode failure worth surfacing in the UI.
    ///
    /// Crucially, MapLibre Native logs a failed tile parse (e.g. a broken MLT
    /// decode) at **warning** severity tagged `Event::ParseTile` — *not*
    /// error/fault. Verified against the SDK binary: the parse-failure call site
    /// passes severity 2 (`EventSeverity::Warning`) and event 4
    /// (`Event::ParseTile`) to `mbgl::Log::record`. So filtering on
    /// `.error`/`.fault` alone silently drops exactly the messages we exist to
    /// catch, leaving the UI to report a misleading "decoded 0 features".
    ///
    /// We still treat any error/fault as a failure, and additionally pick up
    /// `ParseTile` warnings — matched on the `[event]:ParseTile` marker the SDK
    /// formats into every record (and which is already present in `message`).
    /// The rest of the warning-level firehose is ignored so a benign
    /// glyph/sprite warning can't win the "first error of a load" race and mask
    /// the real decode error.
    private static func isDecodeFailure(level: MLNLoggingLevel, message: String) -> Bool {
        if level == .error || level == .fault { return true }
        return level == .warning && message.contains("[event]:ParseTile")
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
