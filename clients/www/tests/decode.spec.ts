import { expect, test, type Page } from '@playwright/test';

// Base URL of the running Martin tileserver (started by bin/test-www).
const MARTIN_URL = process.env.MARTIN_URL || 'http://localhost:3000';
const STYLE = process.env.MARTIN_STYLE || 'my-style';
const SOURCE_LAYER = process.env.MARTIN_SOURCE_LAYER || 'water';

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

/** Load the www client with a given encoding and return the decode result. */
async function loadAndDecode(page: Page, encoding: 'mlt' | 'mvt'): Promise<TileState> {
  const url =
    `/?base=${encodeURIComponent(MARTIN_URL)}` +
    `&style=${encodeURIComponent(STYLE)}` +
    `&sourceLayer=${encodeURIComponent(SOURCE_LAYER)}` +
    `&encoding=${encoding}`;
  await page.goto(url);
  // Resolve as soon as the map is ready OR reports an error, so an error status
  // fails the test immediately instead of waiting out the timeout.
  await page.waitForFunction(
    () => {
      const s = (window as any).__tileState;
      return s?.ready === true || s?.error != null;
    },
    null,
    { timeout: 30_000 },
  );
  return page.evaluate(() => (window as any).__tileState as TileState);
}

// Baseline: plain MVT vector tiles must decode and render. This is the control
// case and is expected to PASS.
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
