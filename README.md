# mlt-e2e

End-to-end check that MapLibre clients (web and native) can actually decode MLT
(MapLibre Tiles) produced by [Martin](https://github.com/maplibre/martin)**.

Martin is given a PMTiles archive containing **MVT** tiles and transcodes them
to **MLT** on the fly.

Every component (`martin`, `www`, `ios`) has the same five scripts, and each
does exactly its one job — nothing rebuilds "if needed":

```
bin/build-<foo>             build it
bin/start-<foo>             start it            (assumes build-<foo> has run)
bin/run-<foo>               build-<foo> + start-<foo>
bin/test-<foo>              test it             (assumes build-<foo> has run,
                                                 and the servers are started)
bin/ci-<foo>                build-<foo> + start what it needs + test-<foo>
```

So, in full:

```
bin/build-martin            build the Martin tileserver (cargo, debug)
bin/start-martin            run it
bin/run-martin              build + run it
bin/build-www               build the www app (maplibre-gl from source, see below)
                            + its Playwright/http-server harness
bin/start-www               serve the www app
bin/run-www                 build + serve it
bin/test-www                run the Playwright decode tests
bin/ci-www                  the whole www check, from a fresh checkout
bin/build-ios               build MapLibre Native + the iOS app for the Simulator (macOS)
bin/start-ios               install + launch it in a Simulator (macOS)
bin/run-ios                 build + launch it (macOS)
bin/test-ios                run the iOS Simulator decode test (macOS)
bin/ci-ios                  the whole iOS check (macOS)
bin/run                     build + start tileserver and www app together
                            (Ctrl-C stops both)
bin/ci                      run everything and print a pass/fail report; takes
                            `www` / `ios` to run one half (logs in build/ci/)
bin/edit-ios                generate + open the iOS Xcode project (macOS)
bin/precommit               format the iOS Swift sources (swiftformat)
bin/_lib.sh                 shared helpers: load_env, require_submodules,
                            require_built, start_server, wait_for_url
.env                        central port config (MARTIN_PORT, WWW_PORT)
tileserver/
  vendor/martin/            Martin, pinned as a git submodule (upstream main)
  martin.yaml               two PMTiles sources (planet-mlt transcodes to MLT,
                            planet-mvt stays MVT) + styles/ dir
  data/planet-mvt.pmtiles   MVT fixture, OpenMapTiles schema (input data)
  styles/mlt-style.json     MLT style at /style/mlt-style (source planet-mlt, encoding: mlt)
  styles/mvt-style.json     MVT style at /style/mvt-style (source planet-mvt)
clients/www/
  index.html                minimal MapLibre app (loads Martin's style; MLT/MVT toggle)
  tests/decode.spec.ts      Playwright decode assertions (serves via http-server)
  bin/build-maplibre-gl     build the app's maplibre-gl from source (see below);
                            run by bin/build-www
  vendor/maplibre-gl-js/    MapLibre GL JS, pinned as a git submodule
  vendor/maplibre-tile-spec/  MLT spec + its TS decoder (@maplibre/mlt), pinned
clients/ios/                MapLibre Native (iOS/Swift) client + Simulator decode test (macOS)
  bin/build-maplibre-native build the MapLibre.xcframework the client links against;
                            run by bin/build-ios — a ~1s bazel no-op once warm,
                            but hours from cold (see the note below)
  vendor/maplibre-native/   MapLibre Native, pinned as a git submodule
```

## Quick start

```bash
git submodule update --init --recursive
bin/ci-www          # build the www app + tileserver, run the decode tests
bin/ci              # both halves, with a pass/fail report
bin/run             # just start the servers and poke at the app by hand
```
## The www client is built from source

Like Martin and MapLibre Native, the web client's MapLibre is **not** an npm
release: `clients/www/bin/build-maplibre-gl` builds `maplibre-gl-js` from its
submodule, against the MLT decoder (`@maplibre/mlt`) built from the
`maplibre-tile-spec` submodule, and `index.html` loads the result from
`vendor/maplibre-gl-js/dist/`. So the decode tests exercise those two commits.

```bash
bin/build-www       # after moving either pin (~60s from cold, ~15s warm)
bin/ci-www          # build, start the servers, test
```

Both submodules are checked out as-is; the local decoder is swapped in with a
symlink over maplibre-gl-js's `node_modules/@maplibre/mlt`, so neither checkout
is modified. The build fails if the resulting bundle doesn't actually contain
the submodule's decoder, and the Playwright suite fails if the page loads
maplibre-gl from anywhere but `vendor/`.

To move a pin:

```bash
git -C clients/www/vendor/maplibre-gl-js fetch origin && \
  git -C clients/www/vendor/maplibre-gl-js checkout <sha>
bin/ci-www
git add clients/www/vendor/maplibre-gl-js
```

## MapLibre Native rebuild cost

`bin/build-ios` rebuilds the XCFramework every run, and that's cheap *only* while
bazel's cache is warm. Measured on an M-series Mac, `//platform/ios:MapLibre.dynamic`:

| bazel state | no-op rebuild |
| --- | --- |
| server live, action cache warm | 0.5s (+0.7s to unzip the 124MB XCFramework) |
| server exited, actions invalidated | ~8.5min (re-executes ~1800 of 2372 actions) |
| no cache at all (fresh machine, cold CI) | hours |

CI therefore caches bazel's disk cache (`~/.cache/bazel-disk`, configured via
`~/.bazelrc` in the workflow) rather than the built XCFramework: caching the
product would be pointless now that the build always runs.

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
