// Pictures for an e-ink screen: 16 greys, placed so the eye blends them, in a small file.

// How light every pixel is, 0 to 255, on white paper where the picture is see-through.
export function lightness(rgba, n) {
  const g = new Float32Array(n);
  for (let i = 0; i < n; i++) { const a = rgba[i * 4 + 3] / 255; g[i] = (0.2126 * rgba[i * 4] + 0.7152 * rgba[i * 4 + 1] + 0.0722 * rgba[i * 4 + 2]) * a + 255 * (1 - a); }
  return g;
}

// Where the picture itself is, without the empty border of a scan: { x, y, w, h, tone }. A border is as
// light as the corners all along, but for a few specks, and never more than a fifth of a side.
export function edges(g, w, h) {
  const all = { x: 0, y: 0, w, h, tone: 255 }, c = [];
  for (const [cx, cy] of [[0, 0], [w - 6, 0], [0, h - 6], [w - 6, h - 6]]) { let s = 0; for (let y = 0; y < 6; y++) for (let x = 0; x < 6; x++) s += g[(cy + y) * w + cx + x]; c.push(s / 36); }
  if (w < 40 || h < 40 || !c.every(Number.isFinite)) return all;
  const tone = c.reduce((p, q) => p + q) / 4;
  if (c.some((v) => Math.abs(v - tone) > 14)) return all;
  const empty = (from, step, n) => { let odd = 0; for (let i = 0; i < n; i += 2) if (Math.abs(g[from + i * step] - tone) > 40) odd++; return odd * 2 <= n * 0.006; };
  let l = 0, r = w - 1, t = 0, b = h - 1;
  while (l < w / 5 && empty(l, w, h)) l++;
  while (w - 1 - r < w / 5 && empty(r, w, h)) r--;
  while (t < h / 5 && empty(t * w, 1, w)) t++;
  while (h - 1 - b < h / 5 && empty(b * w, 1, w)) b--;
  const air = Math.round(Math.min(w, h) * 0.006); // a hair of it stays
  l = Math.max(0, l - air); t = Math.max(0, t - air); r = Math.min(w - 1, r + air); b = Math.min(h - 1, b + air);
  return { x: l, y: t, w: r - l + 1, h: b - t + 1, tone };
}

// The same without that last hair, for a picture that goes up to the edge of the screen.
export function inside(box, w, h) {
  const air = Math.round(Math.min(w, h) * 0.006) + 1, l = box.x ? air : 0, t = box.y ? air : 0, r = box.x + box.w < w ? air : 0, b = box.y + box.h < h ? air : 0;
  return { x: box.x + l, y: box.y + t, w: box.w - l - r, h: box.h - t - b };
}

// A piece of the picture at another size, as sharp as it gets (Lanczos): each new pixel is a weighted
// sum of the ones around the place it came from.
export function resize(g, w, h, box, W, H) {
  const weights = (from, size, n, most) => {
    const k = size / n, reach = 3 * Math.max(1, k), out = [];
    for (let i = 0; i < n; i++) {
      const at = from + (i + 0.5) * k - 0.5, first = Math.max(0, Math.ceil(at - reach)), last = Math.min(most - 1, Math.floor(at + reach)), list = new Float32Array(Math.max(1, last - first + 1));
      let sum = 0;
      for (let j = first; j <= last; j++) { const d = (j - at) / Math.max(1, k), p = Math.PI * d; sum += list[j - first] = Math.abs(d) < 1e-6 ? 1 : Math.abs(d) >= 3 ? 0 : (3 * Math.sin(p) * Math.sin(p / 3)) / (p * p); }
      if (sum) for (let j = 0; j < list.length; j++) list[j] /= sum; else list[0] = 1;
      out.push([Math.min(first, most - 1), list]);
    }
    return out;
  };
  const across = weights(box.x, box.w, W, w), down = weights(box.y, box.h, H, h), y0 = down[0][0], y1 = Math.min(h, down[H - 1][0] + down[H - 1][1].length);
  const mid = new Float32Array(W * (y1 - y0)), out = new Float32Array(W * H);
  for (let y = y0; y < y1; y++) for (let x = 0; x < W; x++) { const [f, l] = across[x]; let s = 0; for (let j = 0, i = y * w + f; j < l.length; j++, i++) s += g[i] * l[j]; mid[(y - y0) * W + x] = s; }
  for (let y = 0; y < H; y++) { const [f, l] = down[y]; for (let j = 0; j < l.length; j++) { const q = l[j], from = (f - y0 + j) * W; for (let x = 0; x < W; x++) out[y * W + x] += mid[from + x] * q; } }
  for (let i = 0; i < out.length; i++) out[i] = out[i] < 0 ? 0 : out[i] > 255 ? 255 : out[i];
  return out;
}

// Stretch so the darkest hundredth is black and the lightest is white, since e-ink needs the range;
// then lighter or darker, and more or less contrast. Out: 0 to `top`.
export function tones(g, { contrast = 0, light = 0, levels = true, top = 15 } = {}) {
  const n = g.length, hist = new Uint32Array(256);
  for (let i = 0; i < n; i++) hist[Math.round(g[i])]++;
  let lo = 0, hi = 255;
  if (levels) {
    for (let sum = 0; lo < 100 && (sum += hist[lo]) < n * 0.01; ) lo++;
    for (let sum = 0; hi > 155 && (sum += hist[hi]) < n * 0.01; ) hi--;
  }
  const k = contrast * 6, curve = (x) => {
    x = Math.min(1, Math.max(0, x)) ** (2 ** -light);
    if (k < 0.01) return x;
    const s = (t) => 1 / (1 + Math.exp(-k * (t - 0.5)));
    return (s(x) - s(0)) / (s(1) - s(0));
  };
  const table = Float32Array.from({ length: 1024 }, (_, i) => curve(i / 1023) * top), out = new Float32Array(n);
  for (let i = 0; i < n; i++) out[i] = table[Math.min(1023, Math.max(0, Math.round(((g[i] - lo) / (hi - lo)) * 1023)))];
  return out;
}

// Sixteen greys. Each pixel's rounding error goes on to its neighbours, turning at every row so no
// streaks form. What is black or white already stays clean: no stray dots in a sky or on paper.
function dither(g, w, h) {
  const out = new Uint8Array(w * h), was = g.slice();
  for (let y = 0; y < h; y++) {
    const d = y % 2 ? -1 : 1;
    for (let c = 0, x = d > 0 ? 0 : w - 1; c < w; c++, x += d) {
      const i = y * w + x, clean = was[i] >= 14.65 ? 15 : was[i] <= 0.35 ? 0 : -1, v = clean < 0 ? Math.min(15, Math.max(0, Math.round(g[i]))) : clean, e = clean < 0 ? g[i] - v : 0, ahead = x + d >= 0 && x + d < w, behind = x - d >= 0 && x - d < w;
      out[i] = v;
      if (ahead) g[i + d] += e * 7 / 16;
      if (y + 1 < h) { if (behind) g[i + w - d] += e * 3 / 16; g[i + w] += e * 5 / 16; if (ahead) g[i + w + d] += e / 16; }
    }
  }
  return out;
}

// rgba pixels in, one number 0-15 per pixel out.
export const toGreys = (rgba, w, h, how) => dither(tones(lightness(rgba, w * h), how), w, h);

// A picture made for one screen: every pixel of the answer is one pixel of the Kindle's, so nothing
// scales it again over there. `fill` covers the whole screen, at `zoom` and centred on `at`; otherwise
// all of it shows. Either way without the empty border it came with, unless `trim` is off.
export function fitted(g, w, h, W, H, { fill = true, zoom = 1, at = { x: 0.5, y: 0.5 }, trim = true, ...how } = {}) {
  const box = trim ? edges(g, w, h) : { x: 0, y: 0, w, h, tone: 255 };
  if (fill) {
    const { x, y, w: iw, h: ih } = inside(box, w, h), k = Math.max(W / iw, H / ih) * zoom, bw = W / k, bh = H / k;
    return dither(tones(resize(g, w, h, { x: x + (iw - bw) * at.x, y: y + (ih - bh) * at.y, w: bw, h: bh }, W, H), how), W, H);
  }
  const k = Math.min(W / box.w, H / box.h), iw = Math.max(1, Math.round(box.w * k)), ih = Math.max(1, Math.round(box.h * k));
  const small = resize(g, w, h, box, iw, ih), page = new Float32Array(W * H).fill(box.tone), left = (W - iw) >> 1, top = (H - ih) >> 1;
  for (let y = 0; y < ih; y++) page.set(small.subarray(y * iw, (y + 1) * iw), (top + y) * W + left);
  return dither(tones(page, how), W, H);
}

const CRC = Uint32Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n; });

// A PNG with four bits a pixel: a quarter of what a browser would write.
export async function png(greys, w, h) {
  const row = Math.ceil(w / 2) + 1, raw = new Uint8Array(row * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) raw[y * row + 1 + (x >> 1)] |= greys[y * w + x] << (x & 1 ? 0 : 4);
  const data = new Uint8Array(await new Response(new Blob([raw]).stream().pipeThrough(new CompressionStream("deflate"))).arrayBuffer());
  const chunk = (type, body) => {
    const b = new Uint8Array(12 + body.length), v = new DataView(b.buffer);
    v.setUint32(0, body.length); b.set(new TextEncoder().encode(type), 4); b.set(body, 8);
    let c = -1;
    for (let i = 4; i < 8 + body.length; i++) c = CRC[(c ^ b[i]) & 255] ^ (c >>> 8);
    v.setUint32(8 + body.length, ~c >>> 0);
    return b;
  };
  const head = new Uint8Array(13), v = new DataView(head.buffer);
  v.setUint32(0, w); v.setUint32(4, h); head[8] = 4;
  return new Blob([new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head), chunk("IDAT", data), chunk("IEND", new Uint8Array())], { type: "image/png" });
}
