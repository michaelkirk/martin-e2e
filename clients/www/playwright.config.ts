import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { defineConfig, devices } from '@playwright/test';

// Ports are centralized in the repo-root .env (the single source of truth; see
// that file). Precedence: an explicit env var (e.g. set by bin/test-www) wins,
// then .env, then the hard-coded fallback. bin/start-www reads the same .env, so
// the page under test is served on the port this config points at.
function envFromDotenv(key: string): string | undefined {
  const root = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
  try {
    for (const line of readFileSync(resolve(root, '.env'), 'utf8').split('\n')) {
      const m = line.replace(/#.*$/, '').match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$/);
      if (m && m[1] === key) return m[2];
    }
  } catch {
    /* no .env: fall through to the caller's default */
  }
  return undefined;
}

const WWW_PORT = Number(process.env.WWW_PORT || envFromDotenv('WWW_PORT') || 8081);

// Both servers — the www client (the page under test) and the Martin tileserver
// — are expected to already be running: bin/test-www checks for them, and
// bin/ci-www starts them. Nothing here builds or launches anything.
export default defineConfig({
  testDir: './tests',
  fullyParallel: false,
  forbidOnly: !!process.env.CI,
  retries: 0,
  reporter: [['list'], ['html', { open: 'never' }]],
  use: {
    baseURL: `http://localhost:${WWW_PORT}`,
    trace: 'on-first-retry',
    screenshot: 'only-on-failure',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
});
