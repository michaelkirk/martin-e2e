# clients/ios — MapLibre Native MLT client

iOS counterpart to [`clients/www`](../www): a minimal SwiftUI app that loads
Martin's `planet` style and decodes the **MLT** tiles it serves, rendered with
**MapLibre Native** (the `MapLibre` iOS SDK) instead of MapLibre GL JS.

> **Heads up:** this was scaffolded on Linux and has **not** been compiled or
> run — that needs a Mac with Xcode. Treat the version pins and any
> `TODO(mac)` comments as things to verify there.

## Layout

```
project.yml         XcodeGen spec — the source of truth (the .xcodeproj is generated + git-ignored)
Info.plist          app Info.plist (allows plain-HTTP loopback to Martin via NSAllowsLocalNetworking)
Sources/
  MapClientApp.swift  @main SwiftUI entry point
  ContentView.swift   encoding toggle + status row above the map
  MapLibreView.swift  UIViewRepresentable wrapping MLNMapView; reports decode status
  MapModel.swift      observable zoom/status state + zoom controls
  StyleLoader.swift   fetches Martin's style, strips `encoding` for MVT
  AppConfig.swift     tileserver base URL (127.0.0.1:3000), style id, source layer
UITests/
  DecodeUITests.swift  XCUITest that drives the app + asserts the status bar
                       (the iOS analogue of decode.spec.ts)
```

## Prerequisites (macOS)

```bash
brew install xcodegen        # generates the .xcodeproj from project.yml
# Xcode (with an iOS Simulator runtime) installed
```

## Edit in Xcode

```bash
bin/edit-ios                 # xcodegen generate + open MapClient.xcodeproj
```

Make sure Martin is running and reachable at `http://127.0.0.1:3000`:

```bash
bin/start-martin
```

The iOS Simulator reaches the host loopback directly, so `127.0.0.1` works. On a
**physical device**, set `MARTIN_BASE` to your Mac's LAN IP (Martin already
listens on `0.0.0.0`).

## Build / run in the Simulator

```bash
bin/build-ios                # builds MapLibre Native, then compile check (xcodebuild build)
bin/start-ios                # build + install + launch in a Simulator
```

`bin/start-ios` builds and installs the app, then launches it pointed at Martin
via `MARTIN_BASE`. Both `bin/start-ios` and `bin/test-ios` use whatever
simulator is currently booted (opening the Simulator app boots Xcode's default
device if none is). To use a specific device, open the Simulator app and pick
one before running.

## Run the decode test in the Simulator

```bash
bin/test-ios                 # starts Martin, generates the project, runs xcodebuild test
```

This mirrors `bin/test-www`: it boots the tileserver, then runs `DecodeUITests`
in an iOS Simulator. Like the www Playwright tests, these drive the *real app* —
tapping the encoding control and asserting the on-screen status bar — rather
than re-implementing the decode pipeline.

## Notes / TODO(mac)

- **MapLibre version:** `project.yml` pins
  `maplibre-gl-native-distribution` to `from: 6.27.0` (the release with MLT
  decode support). Confirm on a Mac that it decodes Martin's tiles — the same
  lesson as the www client needing a newer maplibre-gl.
