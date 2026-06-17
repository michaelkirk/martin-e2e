# mlt-e2e

End-to-end check that a **MapLibre web client can actually decode MLT
(MapLibre Tiles) produced by [Martin](https://github.com/maplibre/martin)**.

Martin is given a PMTiles archive containing **MVT** tiles and transcodes them
to **MLT** on the fly. Martin also serves the **map style**; the MapLibre GL JS
page just loads `/style/planet` (whose source declares `encoding: "mlt"`) and we
assert — both visually and via Playwright — that the tiles decode into real
features.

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
  martin.yaml               serves the PMTiles source + style, convert_to_mlt: auto
  data/planet.pmtiles       MVT fixture, OpenMapTiles schema (input data)
  styles/planet.json        map style served at /style/planet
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

Each script prints the URL it's listening on (ports come from [`.env`](.env)).
Open the www app's `/?encoding=mlt` and use the **encoding** dropdown to flip
between `mlt` and `mvt` — both should render identically. The status bar shows
the decoded feature count (and any decode error).

Useful query params: `base` (tileserver URL), `style` (Martin style id),
`sourceLayer`, `encoding`.

## Updating Martin

```bash
git -C tileserver/martin fetch origin
git -C tileserver/martin checkout <commit-or-branch>
git add tileserver/martin && git commit -m "bump martin"
```
