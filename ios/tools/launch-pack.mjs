// Packs the launch's scenery for the app: node launch-pack.mjs <folder with scene.js and its files> <app Resources/Launch folder>
// Every .bin is a plain box of numbers, squeezed with raw deflate (Apple calls it zlib). LaunchScene.swift knows their sizes.
import { readFileSync, writeFileSync } from 'node:fs';
import { inflateSync, deflateRawSync } from 'node:zlib';
const [from, to] = process.argv.slice(2), meta = JSON.parse(readFileSync(`${from}/world.json`)), js = readFileSync(`${from}/scene.js`, 'utf8');
function rows(name) { // the numbers inside a PNG, exactly as saved
  const b = readFileSync(`${from}/${name}.png`); let p = 8, w = 0, h = 0, ch = 1; const parts = [];
  while (p < b.length) { const n = b.readUInt32BE(p), k = b.toString('latin1', p + 4, p + 8); if (k === 'IHDR') { w = b.readUInt32BE(p + 8); h = b.readUInt32BE(p + 12); ch = { 0: 1, 2: 3 }[b[p + 17]]; } if (k === 'IDAT') parts.push(b.subarray(p + 8, p + 8 + n)); p += n + 12; }
  const raw = inflateSync(Buffer.concat(parts)), s = w * ch, out = Buffer.alloc(s * h); for (let y = 0; y < h; y++) { const f = raw[y * (s + 1)];
    for (let x = 0; x < s; x++) { const a = x < ch ? 0 : out[y * s + x - ch], b = y ? out[(y - 1) * s + x] : 0, c = y && x >= ch ? out[(y - 1) * s + x - ch] : 0, e = a + b - c, A = Math.abs(e - a), B = Math.abs(e - b), C = Math.abs(e - c);
      out[y * s + x] = raw[y * (s + 1) + 1 + x] + [0, a, b, a + b >> 1, A <= B && A <= C ? a : B <= C ? b : c][f]; } }
  return out;
}
// a coarse map of where clouds can be, so rays leap over clear air
function coarse(d, [X, Z, Y]) { const S = 8, x = Math.ceil(X / S), z = Math.ceil(Z / S), y = Math.ceil(Y / S), o = Buffer.alloc(x * y * z); for (let k = 0; k < Y; k++) for (let j = 0; j < Z; j++) { const q = (k * Z + j) * X * 2; for (let i = 0; i < X; i++) if (d[q + i * 2]) for (const K of [k - 1, k + 1]) for (const J of [j - 1, j + 1]) for (const I of [i - 1, i + 1]) { const a = I >> 3, b = J >> 3, c = K >> 3; if (a >= 0 && b >= 0 && c >= 0 && a < x && b < z && c < y) o[(c * z + b) * x + a] = 255; } } return o; }
const rgba = d => { const o = Buffer.alloc(d.length / 3 * 4, 255); for (let i = 0, j = 0; i < d.length; i += 3, j += 4) { o[j] = d[i]; o[j + 1] = d[i + 1]; o[j + 2] = d[i + 2]; } return o; };
const half = v => { const f = new Float32Array([v]), x = new Uint32Array(f.buffer)[0]; let e = (x >> 23 & 255) - 112, m = x & 0x7fffff; if (e >= 31) return 0x7bff; if (e <= 0) { if (e < -10) return 0; m |= 0x800000; return m >> 14 - e; } return e << 10 | m >> 13; };
const cut = name => { const i = js.indexOf(`function ${name}() {`), j = js.indexOf('\nfunction ', i + 1), k = js.indexOf('\nself.', i + 1); return Function('return ' + js.slice(i, j < 0 ? k : Math.min(j, k)).split('\n// ')[0])()(); };
const near = rows('near'), far = rows('far'), air = cut('sunlight'), stars = cut('stars');
const files = { near, far, 'near-map': coarse(near, meta.near), 'far-map': coarse(far, meta.far), noise: rows('noise'), ground: rgba(rows('ground')), layer: rgba(rows('layer')), word: rows('word'), air: Buffer.from(Uint16Array.from(air, half).buffer), stars: Buffer.from(stars.buffer) };
for (const [n, d] of Object.entries(files)) { const z = deflateRawSync(d, { level: 9 }); writeFileSync(`${to}/launch-${n}.bin`, z); console.log(n, d.length, '->', z.length); }
