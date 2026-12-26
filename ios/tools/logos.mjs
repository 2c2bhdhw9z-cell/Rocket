// Every service's logo, drawn the same way for the app's white tiles.
//   node ios/tools/logos.mjs          draws tools/logos/<service>.svg or .png into Assets › ConnectorLogos
//   node ios/tools/logos.mjs --check  lists what Fly.io offers today that has no logo here yet
// A service's file is named by Fly.io's key for it (or Rocket's own, for the AI services in worker/src/sprite.ts). Use the
// mark from the service's own site, on nothing: no box behind it, no name beside it, in the colours it has on white.
// Needs Playwright with Chromium.
import { mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
const here = dirname(fileURLToPath(import.meta.url)), from = join(here, 'logos'), to = join(here, '../Rocket/Resources/Assets.xcassets/ConnectorLogos');
const files = readdirSync(from).filter(f => /\.(svg|png)$/.test(f)).sort(), key = f => f.replace(/\.\w+$/, '');

if (process.argv.includes('--check')) {
  const page = await (await fetch('https://fly.io/sprites/ecosystem/')).text();
  const offered = new Set([...page.matchAll(/data-provider-mark="([^"]+)"/g)].map(m => m[1])), have = new Set(files.map(key));
  const missing = [...offered].filter(k => !have.has(k));
  console.log(offered.size ? `${offered.size} services, ${missing.length ? 'no logo for: ' + missing.join(', ') : 'all with a logo'}` : 'Could not read the list');
  process.exit(offered.size && !missing.length ? 0 : 1);
}

const { chromium } = createRequire(import.meta.url)('playwright');
const browser = await chromium.launch(), page = await browser.newPage();
rmSync(to, { recursive: true, force: true });
mkdirSync(to, { recursive: true });
const json = (dir, o) => writeFileSync(join(dir, 'Contents.json'), JSON.stringify({ ...o, info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
json(to, {});
for (const f of files) {
  const drawn = await page.evaluate(async ({ svg, png }) => {
    const img = new Image();
    if (svg) { // its size spelled out, or browsers make one up
      const e = new DOMParser().parseFromString(svg, 'image/svg+xml').documentElement;
      const [, , w, h] = (e.getAttribute('viewBox') ?? `0 0 ${parseFloat(e.getAttribute('width'))} ${parseFloat(e.getAttribute('height'))}`).trim().split(/[\s,]+/).map(Number), k = 1000 / Math.max(w, h);
      e.setAttribute('width', w * k); e.setAttribute('height', h * k); e.removeAttribute('style');
      if (!e.getAttribute('viewBox')) e.setAttribute('viewBox', `0 0 ${w} ${h}`);
      img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(new XMLSerializer().serializeToString(e));
    } else img.src = 'data:image/png;base64,' + png;
    await img.decode();
    const canvas = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d', { willReadFrequently: true }); g.imageSmoothingQuality = 'high'; return [c, g]; };
    // Where the ink is (not empty, not white) and how much of that box it fills.
    const S = 600, k = S / Math.max(img.naturalWidth, img.naturalHeight), w = Math.max(1, Math.round(img.naturalWidth * k)), h = Math.max(1, Math.round(img.naturalHeight * k));
    const [, g] = canvas(w, h); g.drawImage(img, 0, 0, w, h);
    const d = g.getImageData(0, 0, w, h).data; let x0 = w, y0 = h, x1 = -1, y1 = -1, n = 0;
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = (y * w + x) * 4; if (d[i + 3] > 24 && Math.min(d[i], d[i + 1], d[i + 2]) < 246) { n++; if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; } }
    const bw = x1 - x0 + 1, bh = y1 - y0 + 1, fill = n / (bw * bh);
    // The same visual size for all: by area, a little smaller when solid, and never wider than the tile allows.
    const side = 0.6 - 0.07 * Math.min(1, Math.max(0, (fill - 0.45) / 0.45)), scale = Math.min(side / Math.sqrt(bw * bh), 0.7 / Math.max(bw, bh));
    const at = px => { const [c, q] = canvas(px, px), s = scale * px; q.drawImage(img, px / 2 - (x0 + bw / 2) * s, px / 2 - (y0 + bh / 2) * s, w * s, h * s); return c.toDataURL('image/png').split(',')[1]; };
    return { two: at(144), three: at(216) };
  }, f.endsWith('.svg') ? { svg: readFileSync(join(from, f), 'utf8') } : { png: readFileSync(join(from, f)).toString('base64') });
  const dir = join(to, `cx-${key(f)}.imageset`); mkdirSync(dir);
  writeFileSync(join(dir, `${key(f)}@2x.png`), Buffer.from(drawn.two, 'base64'));
  writeFileSync(join(dir, `${key(f)}@3x.png`), Buffer.from(drawn.three, 'base64'));
  json(dir, { images: [{ idiom: 'universal', scale: '1x' }, { filename: `${key(f)}@2x.png`, idiom: 'universal', scale: '2x' }, { filename: `${key(f)}@3x.png`, idiom: 'universal', scale: '3x' }], properties: { 'template-rendering-intent': 'original' } });
}
await browser.close();
console.log(files.length, 'logos');
