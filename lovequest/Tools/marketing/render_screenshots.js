// Renders App Store screenshots from screens.html with the preinstalled Playwright.
// Usage: node Tools/marketing/render_screenshots.js   (run from lovequest/)
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');
const root = path.resolve(__dirname, '..', '..');
const page_ = 'file://' + path.join(__dirname, 'screens.html');
const order = ['welcome', 'stage', 'library', 'prompt', 'reveal', 'remote', 'days', 'private'];
// CSS viewport x scale = Apple's accepted pixel size
const targets = [
  { dir: 'iphone-6.9in_1320x2868', d: 'phone', w: 440, h: 956, scale: 3, phoneScale: 0.84 },
  { dir: 'iphone-6.3in_1206x2622', d: 'phone', w: 402, h: 874, scale: 3, phoneScale: 0.76 },
  { dir: 'iphone-6.5in_1284x2778', d: 'phone', w: 428, h: 926, scale: 3, phoneScale: 0.81 },
  { dir: 'ipad-13in_2064x2752', d: 'tablet', w: 1032, h: 1376, scale: 2, phoneScale: 0.86 },
];
(async () => {
  const browser = await chromium.launch();
  for (const t of targets) {
    const out = path.join(root, 'Marketing', 'screenshots', t.dir);
    fs.mkdirSync(out, { recursive: true });
    const page = await browser.newPage({ viewport: { width: t.w, height: t.h }, deviceScaleFactor: t.scale });
    for (const [i, s] of order.entries()) {
      await page.goto(`${page_}?s=${s}&d=${t.d}`);
      await page.evaluate(() => document.fonts.ready);
      await page.evaluate(k => { const el = document.querySelector('#root > div:nth-child(2)'); el.style.transform = `scale(${k})`; }, t.phoneScale);
      await page.waitForTimeout(150);
      const file = path.join(out, `${String(i + 1).padStart(2, '0')}-${s}.jpg`);
      await page.screenshot({ path: file, type: 'jpeg', quality: 92 });
    }
    await page.close();
  }
  await browser.close();
  console.log('done');
})();
