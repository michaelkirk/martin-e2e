import { defineConfig, devices } from '@playwright/test';

const WWW_PORT = Number(process.env.WWW_PORT || 8081);

// The www client (the page under test) is started automatically by Playwright.
// The Martin tileserver is expected to already be running (see bin/test-www);
// its base URL is passed to the page via MARTIN_URL.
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
  webServer: {
    command: '../../bin/start-www',
    url: `http://localhost:${WWW_PORT}`,
    reuseExistingServer: !process.env.CI,
    stdout: 'pipe',
    stderr: 'pipe',
  },
});
