// Pictures for an e-ink screen: 16 greys, placed so the eye blends them, in a small file.

// rgba pixels in, one number 0-15 per pixel out.
export function toGreys(rgba, w, h, { contrast = 0, light = 0, levels = true } = {}) {
  const n = w * h, g = new Float32Array(n), hist = new Uint32Array(256);
  for (let i = 0; i < n; i++) {
    const a = rgba[i * 4 + 3] / 255, y = 0.2126 * rgba[i * 4] + 0.7152 * rgba[i * 4 + 1] + 0.0722 * rgba[i * 4 + 2];
    g[i] = y * a + 255 * (1 - a);
    hist[Math.round(g[i])]++;
  }
  // Stretch so the darkest hundredth is black and the lightest is white; e-ink needs the range.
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
  const table = Float32Array.from({ length: 1024 }, (_, i) => curve(i / 1023) * 15);
  for (let i = 0; i < n; i++) g[i] = table[Math.min(1023, Math.max(0, Math.round(((g[i] - lo) / (hi - lo)) * 1023)))];
  // Pass each pixel's rounding error on to its neighbours, turning at every row so no streaks form.
  const out = new Uint8Array(n);
  for (let y = 0; y < h; y++) {
    const d = y % 2 ? -1 : 1;
    for (let c = 0, x = d > 0 ? 0 : w - 1; c < w; c++, x += d) {
      const i = y * w + x, v = Math.min(15, Math.max(0, Math.round(g[i]))), e = g[i] - v, ahead = x + d >= 0 && x + d < w, behind = x - d >= 0 && x - d < w;
      out[i] = v;
      if (ahead) g[i + d] += e * 7 / 16;
      if (y + 1 < h) { if (behind) g[i + w - d] += e * 3 / 16; g[i + w] += e * 5 / 16; if (ahead) g[i + w + d] += e / 16; }
    }
  }
  return out;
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
