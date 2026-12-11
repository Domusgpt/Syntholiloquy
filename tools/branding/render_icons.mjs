// Renders the Syntholiloquy brand mark (assets/branding/source/*.svg) into every
// raster size the Web (PWA/favicon) and Android (legacy + adaptive) exports need.
// Usage: node tools/branding/render_icons.mjs   (needs Playwright + Chromium)
import { createRequire } from 'node:module';
import { readFileSync, mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const srcDir = join(root, 'assets', 'branding', 'source');
const outDir = join(root, 'assets', 'branding');
mkdirSync(outDir, { recursive: true });

const markSvg = readFileSync(join(srcDir, 'mark.svg'), 'utf8');
const markInner = markSvg.replace(/^[\s\S]*?<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '');

const BG = `
  <defs>
    <radialGradient id="bgv" cx="0.35" cy="0.3" r="0.9">
      <stop offset="0" stop-color="#1B1240"/><stop offset="0.55" stop-color="#0B0A24"/><stop offset="1" stop-color="#05040F"/>
    </radialGradient>
    <radialGradient id="bgt" cx="0.82" cy="0.78" r="0.45">
      <stop offset="0" stop-color="#0E4A5A" stop-opacity="0.65"/><stop offset="1" stop-color="#0E4A5A" stop-opacity="0"/>
    </radialGradient>
  </defs>`;

// kind: full (rounded tile + mark), bg (square background only),
//       fg (mark only, inset to the adaptive-icon safe zone), mono (white mark, safe zone)
function svgFor(kind) {
  const open = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="100%" height="100%">';
  const tile = (rx) => `${BG}<rect width="512" height="512" rx="${rx}" fill="url(#bgv)"/><rect width="512" height="512" rx="${rx}" fill="url(#bgt)"/>`;
  // Adaptive icons: only a centred 66dp-of-108dp circle is guaranteed unclipped;
  // 0.70 keeps the farthest point of the mark (the bubble tail) inside it.
  const safe = (inner) => `<g transform="translate(256 256) scale(0.70) translate(-256 -256)">${inner}</g>`;
  switch (kind) {
    case 'full': return `${open}${tile(112)}<g transform="translate(256 256) scale(0.9) translate(-256 -256)">${markInner}</g></svg>`;
    case 'square': return `${open}${tile(0)}<g transform="translate(256 256) scale(0.9) translate(-256 -256)">${markInner}</g></svg>`;
    case 'bg': return `${open}${tile(0)}</svg>`;
    case 'fg': return `${open}${safe(markInner)}</svg>`;
    case 'mono': {
      const white = markInner
        .replace(/stroke="url\(#[a-z]+\)"/g, 'stroke="#FFFFFF"')
        .replace(/filter="url\(#[a-z]+\)"/g, '');
      return `${open}${safe(white)}</svg>`;
    }
  }
  throw new Error(kind);
}

const targets = [
  ['icon_512.png', 'full', 512],
  ['icon_192.png', 'full', 192],
  ['icon_180.png', 'square', 180], // apple-touch: iOS rounds corners itself
  ['icon_144.png', 'full', 144],
  ['favicon_32.png', 'full', 32],
  ['android_adaptive_bg_432.png', 'bg', 432],
  ['android_adaptive_fg_432.png', 'fg', 432],
  ['android_adaptive_mono_432.png', 'mono', 432],
];

const browser = await chromium.launch();
const page = await browser.newPage({ deviceScaleFactor: 1 });
for (const [name, kind, size] of targets) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(`<!doctype html><html><body style="margin:0;background:transparent">
    <div style="width:${size}px;height:${size}px">${svgFor(kind)}</div></body></html>`);
  await page.screenshot({ path: join(outDir, name), omitBackground: true, clip: { x: 0, y: 0, width: size, height: size } });
  console.log('wrote', name);
}
// Social preview card (Open Graph / Twitter), served next to index.html.
const fontUrl = (f) => 'data:font/ttf;base64,' + readFileSync(join(root, 'assets', 'fonts', f)).toString('base64');
const ogDir = join(root, 'platform', 'web', 'static');
mkdirSync(ogDir, { recursive: true });
await page.setViewportSize({ width: 1200, height: 630 });
await page.setContent(`<!doctype html><html><head><style>
  @font-face { font-family: CP; src: url('${fontUrl('ChakraPetch-Bold.ttf')}'); }
  @font-face { font-family: SM; src: url('${fontUrl('SpaceMono-Bold.ttf')}'); }
  body { margin: 0; width: 1200px; height: 630px; overflow: hidden;
    background: radial-gradient(60% 80% at 15% 40%, rgba(110,60,220,.28), transparent 70%),
                radial-gradient(50% 70% at 90% 75%, rgba(14,120,140,.30), transparent 70%), #07061A;
    display: flex; align-items: center; gap: 56px; padding: 0 72px; box-sizing: border-box; color: #E6F7FF; }
  .mark { width: 300px; height: 300px; flex: none; filter: drop-shadow(0 0 30px rgba(26,235,255,.25)); }
  h1 { font: 700 64px/1 CP; letter-spacing: .1em; margin: 0 0 22px;
    background: linear-gradient(90deg,#1AEBFF,#8A5CFF 55%,#FF3DB8); -webkit-background-clip: text; color: transparent; }
  p { font: 700 22px/1.5 SM; color: #A9B6DA; margin: 0; letter-spacing: .04em; }
  .pill { display: inline-block; margin-top: 28px; font: 700 18px SM; letter-spacing: .12em; color: #9FEFFF;
    padding: 10px 18px; border-radius: 999px; box-shadow: inset 0 0 0 2px rgba(26,235,255,.35); }
</style></head><body>
  <div class="mark"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="300" height="300">${markInner}</svg></div>
  <div><h1>SYNTHOLILOQUY</h1><p>Gesture synth · drum machine<br>step sequencer · launch pads</p>
  <span class="pill">PLAY IN BROWSER · ANDROID APP</span></div>
</body></html>`);
await page.evaluate(() => document.fonts.ready);
await page.waitForTimeout(150);
await page.screenshot({ path: join(ogDir, 'og-card.png') });
console.log('wrote platform/web/static/og-card.png');

await browser.close();
