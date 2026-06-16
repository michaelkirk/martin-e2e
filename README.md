# mlt-e2e

End-to-end check that a **MapLibre web client can actually decode MLT
(MapLibre Tiles) produced by [Martin](https://github.com/maplibre/martin)**.

Martin is given a PMTiles archive containing **MVT** tiles and transcodes them
to **MLT** on the fly. A minimal MapLibre GL JS page loads that source with
`encoding: "mlt"` and we assert — both visually and via Playwright — that the
tiles decode into real features.

```
bin/start-martin            build + run Martin on :3000
bin/start-www               build + serve the www app on :8081
bin/test-www                start tileserver, run the Playwright tests
tileserver/
  martin/                   Martin, pinned as a git submodule (upstream main)
  martin.yaml               serves the PMTiles source, convert_to_mlt: auto
  data/planet.pmtiles       MVT fixture, OpenMapTiles schema (input data)
clients/www/
  index.html                minimal MapLibre app (MLT/MVT toggle)
  tests/decode.spec.ts      Playwright decode assertions (serves via http-server)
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
# terminal 1 — tileserver on :3000
bin/start-martin

# terminal 2 — www client on :8081
bin/start-www
```

Then open <http://localhost:8081/?encoding=mlt> and use the **encoding** dropdown
to flip between `mlt` and `mvt` — both should render identically. The status bar
shows the decoded feature count (and any decode error).

Useful query params: `base` (tileserver URL), `source`, `sourceLayer`,
`encoding`.

## Updating Martin

```bash
git -C tileserver/martin fetch origin
git -C tileserver/martin checkout <commit-or-branch>
git add tileserver/martin && git commit -m "bump martin"
```
