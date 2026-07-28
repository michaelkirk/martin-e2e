import { expect, test, type Page } from '@playwright/test';

// The www client hardcodes its config (tileserver base, style, source layer)
// except `encoding`, which is set via the `?encoding=` query param (or the
// radios in-app). The page is served by http-server (Playwright's baseURL);
// Martin is at localhost:3000.

// Tile decode state surfaced by the www client. Encoding-neutral: the same
// shape is populated for both MLT and MVT (mirrors window.__tileState).
type TileState = {
  ready: boolean;
  error: string | null;
  encoding: string;
  features: number | null;
  tileContentType: string | null;
};

// Content-Type Martin returns per encoding — proof of what's actually on the wire.
const MVT_CONTENT_TYPE = 'application/x-protobuf';
const MLT_CONTENT_TYPE = 'application/vnd.maplibre-tile';

/** Load the www client at a given encoding (via `?encoding=`), return the result. */
async function loadAndDecode(page: Page, encoding: 'mlt' | 'mvt'): Promise<TileState> {
  await page.goto(`/?encoding=${encoding}`);
  // Resolve once the map is ready OR reports an error, so an error fails the test
  // immediately instead of waiting out the timeout. Gate on the encoding too, so
  // we never read a stale state from a prior render.
  await page.waitForFunction(
    (enc) => {
      const s = (window as any).__tileState;
      return s?.encoding === enc && (s.ready === true || s.error != null);
    },
    encoding,
    { timeout: 30_000 },
  );
  return page.evaluate(() => (window as any).__tileState as TileState);
}

test('the app runs maplibre-gl built from the submodule', async ({ page }) => {
  await page.goto('/?encoding=mvt');
  // Guards against the app silently falling back to a published maplibre-gl:
  // everything below is only meaningful if it's the pinned submodule's code.
  // (clients/www/bin/build-maplibre-gl makes the matching check on the MLT
  // decoder, which is bundled into this file rather than fetched separately.)
  const scripts = await page.evaluate(() =>
    performance.getEntriesByType('resource').map((e) => e.name),
  );
  expect(scripts.filter((u) => u.includes('maplibre-gl.mjs'))).toEqual([
    expect.stringContaining('/vendor/maplibre-gl-js/dist/maplibre-gl.mjs'),
  ]);
});

test('MVT: MapLibre decodes Martin MVT tiles', async ({ page }) => {
  const state = await loadAndDecode(page, 'mvt');

  expect(state.error, `map reported an error: ${state.error}`).toBeNull();
  expect(state.encoding).toBe('mvt');
  expect(state.features ?? 0).toBeGreaterThan(0);
  // The tiles must actually arrive as MVT.
  expect(state.tileContentType).toContain(MVT_CONTENT_TYPE);

  await page.screenshot({ path: 'test-results/mvt.png', fullPage: true });
});

test('MapLibre decodes Martin MLT tiles', async ({ page }) => {
  const state = await loadAndDecode(page, 'mlt');

  expect(state.error, `map reported an error: ${state.error}`).toBeNull();
  expect(state.encoding).toBe('mlt');
  // A non-zero feature count proves the MLT bytes were decoded into real
  // features by MapLibre's own MLT pipeline.
  expect(state.features ?? 0).toBeGreaterThan(0);
  // The tiles must actually arrive as MLT, not MVT in disguise.
  expect(state.tileContentType).toContain(MLT_CONTENT_TYPE);

  await page.screenshot({ path: 'test-results/mlt.png', fullPage: true });
});

test('MLT decodes to the same features as MVT', async ({ page }) => {
  const mvt = await loadAndDecode(page, 'mvt');
  expect(mvt.error, `MVT map reported an error: ${mvt.error}`).toBeNull();
  expect(mvt.features ?? 0).toBeGreaterThan(0);

  const mlt = await loadAndDecode(page, 'mlt');
  expect(mlt.error, `MLT map reported an error: ${mlt.error}`).toBeNull();

  // The MVT -> MLT transcode must be lossless as seen by the client.
  expect(mlt.features).toBe(mvt.features);
});
