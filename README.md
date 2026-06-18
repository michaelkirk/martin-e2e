# mlt-e2e

End-to-end check that a **MapLibre web client can actually decode MLT
(MapLibre Tiles) produced by [Martin](https://github.com/maplibre/martin)**.

Martin is given a PMTiles archive containing **MVT** tiles and transcodes them
to **MLT** on the fly. Martin also serves the **map styles**; per the encoding
toggle the MapLibre GL JS page loads `/style/mlt-style` (whose source declares
`encoding: "mlt"`) or `/style/mvt-style`, and we assert — both visually and via
Playwright — that the tiles decode into real features.

Ports are configured in one place: [`.env`](.env) (`MARTIN_PORT`, `WWW_PORT`).

```
bin/start                   start tileserver + www app together (Ctrl-C stops both)
bin/start-martin            build + run the Martin tileserver
bin/start-www               build + serve the www app
bin/test-www                start tileserver, run the Playwright tests
bin/edit-ios                generate + open the iOS Xcode project (macOS)
bin/build-ios               build the iOS app for the Simulator (compile check, macOS)
bin/start-ios               build + install + launch the iOS app in a Simulator (macOS)
bin/test-ios                start tileserver, run the iOS Simulator decode test (macOS)
bin/precommit               format the iOS Swift sources (swiftformat)
.env                        central port config (MARTIN_PORT, WWW_PORT)
tileserver/
  martin/                   Martin, pinned as a git submodule (upstream main)
  martin.yaml               two PMTiles sources (planet-mlt transcodes to MLT,
                            planet-mvt stays MVT) + styles/ dir
  data/planet-mvt.pmtiles   MVT fixture, OpenMapTiles schema (input data)
  styles/mlt-style.json     MLT style at /style/mlt-style (source planet-mlt, encoding: mlt)
  styles/mvt-style.json     MVT style at /style/mvt-style (source planet-mvt)
clients/www/
  index.html                minimal MapLibre app (loads Martin's style; MLT/MVT toggle)
  tests/decode.spec.ts      Playwright decode assertions (serves via http-server)
clients/ios/                MapLibre Native (iOS/Swift) client + Simulator decode test (macOS)
```

## Quick start

```bash
git submodule update --init --recursive   # fetch Martin
# spins up tileserver and runs UI tests
bin/test-www
```

`bin/test-www` builds Martin, starts it, then runs the Playwright tests (which
start the www client and drive a real headless Chromium MapLibre map).

## Inspect it by hand

```bash
# both servers in one terminal (Ctrl-C stops both)
bin/start

# …or run them separately:
bin/start-martin   # tileserver
bin/start-www      # www client
```

## Gotchas

Running list of non-obvious things when wiring the clients to Martin:

- **MLT requires an `Accept` header.** Martin serves MVT and only transcodes to
  MLT for requests with `Accept: application/vnd.maplibre-tile`. MapLibre adds
  it on neither platform — the www client does it in `transformRequest`, the iOS
  client in `TileInspectorURLProtocol`.
- **iOS reads the source `encoding` only from the TileJSON, not the style.**
  MapLibre GL JS honors `encoding: "mlt"` on the style source; MapLibre Native
  ignores it there and reads `vectorEncoding` only from the TileJSON the source's
  `url` points at. Each style therefore references its source by
  `url` so a TileJSON is actually fetched. But **Martin's TileJSON does not
  advertise `encoding`** (verified — it's built from the PMTiles metadata), so
  the iOS client must add `encoding: "mlt"` to that TileJSON response itself,
  otherwise it silently decodes MLT bytes as MVT (0 features / decode error).
- **iOS decode failures are silent.** A failed decode renders an empty map with
  no error callback (unlike GL JS's `map.on('error')`); the only signal is
  MapLibre's log. We raise log verbosity and surface error-level logs via
  `MapLogSink`.
- **`convert_to_mlt` needs `allow_shared_dict: false`** (in `martin.yaml`), else
  maplibre-gl fails with "Currently only optional string fields are implemented
  for a struct."

## Updating Martin

```bash
git -C tileserver/martin fetch origin
git -C tileserver/martin checkout <commit-or-branch>
git add tileserver/martin && git commit -m "bump martin"
```
