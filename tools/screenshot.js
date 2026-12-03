// Screenshot of the sample device health report for the README.
// Usage: node tools/screenshot.js   (needs the playwright package and Chromium)
const path = require('path');
const { chromium } = require('playwright');

(async () => {
  const root = path.resolve(__dirname, '..');
  const page_url = 'file://' + path.join(root, 'docs/images/device-health-report.html');
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1100, height: 900 }, deviceScaleFactor: 2 });
  await page.goto(page_url);
  await page.screenshot({ path: path.join(root, 'docs/images/device-health-report.png'), fullPage: true });
  await browser.close();
})();
