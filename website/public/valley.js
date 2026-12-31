// The land in colour. Its lines come from the Kindle's own code (kindle/still.js), so the same month
// has the same hills on both. Here it gets colour and weather.
import { drawn, isPaper, lines } from "./kindle/still.js";
export { isPaper };
const { floor, max, min, sin, sqrt, PI, cos } = Math;

const dice = (seed) => { let s = (seed * 7919 + 104729) % 2147483647; return () => (s = (s * 48271) % 2147483647) / 2147483647; };
export function shape(o) {
  const { far, weeks } = lines({ ...o, look: o.look ?? "valley" }), at = (a) => (x) => { const i = max(0, min(a.length - 1, x)), n = floor(i); return a[n] + ((a[n + 1] ?? a[n]) - a[n]) * (i - n); };
  return { far: far.map(at), weeks: weeks.map(at) };
}

export const hourOf = (h) => (h < 5 || h >= 20 ? "night" : h < 8 ? "dawn" : h < 17 ? "day" : "dusk");
export const moonOf = (ms) => ((((ms / 1000 - 947182440) / 86400 / 29.530588853) % 1) + 1) % 1;
const seasonOf = (m) => (m < 3 || m === 12 ? "winter" : m < 6 ? "spring" : m < 9 ? "summer" : "autumn");

// Printed like a poster: a handful of flat colours, and the Kindle's own ink on top. For every hour the sky in
// three cuts from the top down, the light on the land and how much of it, the ink, and the writing.
const SKY = {
  dawn: [["#f6c9a4", "#fadcb8", "#fdeccb"], "#b98fb0", 0.38, "#2f2a4e", "#2a2747"], day: [["#a9d3de", "#c4e2e4", "#e0eee4"], "#ffffff", 0.08, "#1b2b3c", "#16283a"],
  dusk: [["#d9604a", "#ec8a55", "#f6b56a"], "#7c3b5c", 0.42, "#2b1733", "#240f2c"], night: [["#141c3a", "#1b2750", "#253566"], "#1b2650", 0.62, "#e8e4d2", "#f6f1e0"],
};
// The hills themselves, far and near, and what grows on them.
const LAND = { winter: ["#d3e0e2", "#6d97a6", "#274a5c"], spring: ["#cfe0b8", "#6fa777", "#2c5a45"], summer: ["#c9dc9a", "#4f9463", "#1f4f38"], autumn: ["#f0cf94", "#c8743c", "#6b3820"] };
const rgb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16)), mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t), css = (c, a = 1) => `rgb(${c.map((v) => Math.round(v)).join(" ")} / ${a})`;

export function colours(hour, month, paper) {
  const [cuts, cast, much, line, ink] = SKY[hour], [far, near, tree] = LAND[seasonOf(month)].map(rgb), c = rgb(cast);
  return { cuts: cuts.map(rgb), top: rgb(cuts[0]), low: rgb(cuts[2]), far: mix(far, c, much), near: mix(near, c, much), tree: mix(tree, c, much * 0.6), line: rgb(line), paper: rgb(paper), ink };
}

// Paint the land. o: W, H, k, year, month, weeks, first, pitch, hour, season month, sun { x, y, r }.
export function paint(canvas, o) {
  o.look ??= "valley";
  const paper = isPaper(o.look), dpr = min(paper ? 2 : 1.5, devicePixelRatio || 1), c = o.colours;
  const big = { ...o, W: o.W * dpr, H: o.H * dpr, k: o.k * dpr, side: (o.side ?? 0) * dpr, first: o.first * dpr, pitch: o.pitch * dpr }, page = drawn(big);
  const lines = shape(big), small = (line) => (x) => line(x * dpr) / dpr, far = lines.far.map(small), weeks = lines.weeks.map(small); // the very lines the ink follows
  if (paper) { flat(canvas, page, c); return weeks; }
  canvas.width = page.W; canvas.height = page.H;
  const x = canvas.getContext("2d", { willReadFrequently: true }), dark = o.hour === "night" || o.hour === "dusk", roll = dice(o.year * 12 + o.month), ink = css(c.line), k = o.k;
  x.scale(dpr, dpr); x.lineCap = x.lineJoin = "round";
  // The sky, cut from paper: every edge a little unsure of itself.
  c.cuts.forEach((tone, i) => {
    const y = i ? o.first * (i === 1 ? 0.3 : 0.62) : -9, a = roll() * 6, b = roll() * 6;
    x.fillStyle = css(tone); x.beginPath(); x.moveTo(0, o.H); for (let X = 0; X <= o.W + 8; X += 8) x.lineTo(X, y + (i && sin(X / 190 + a) * 13 * k + sin(X / 71 + b) * 5 * k)); x.lineTo(o.W, o.H); x.fill();
  });
  if (o.hour === "night") for (let i = 0; i < 46; i++) { const X = roll() * o.W, Y = roll() ** 1.4 * o.first * 0.72, s = 2 + roll() * 4.5; if (o.sun && (X - o.sun.x) ** 2 + (Y - o.sun.y) ** 2 < (o.sun.r * 1.7) ** 2) continue; if (o.quiet && X > o.quiet[0] && X < o.quiet[2] && Y > o.quiet[1] && Y < o.quiet[3]) continue; x.strokeStyle = css(c.line, 0.75); x.lineWidth = 1.6; x.beginPath(); x.moveTo(X - s, Y); x.lineTo(X + s, Y); x.moveTo(X, Y - s); x.lineTo(X, Y + s); x.stroke(); }
  if (o.sun) {
    const { x: sx, y: sy, r } = o.sun, face = dark ? [252, 240, 208] : o.hour === "dawn" ? [240, 122, 86] : [250, 205, 92];
    const ring = (dx, dy) => { x.beginPath(); for (let a = 0; a <= 64; a++) { const t = a / 64 * 2 * PI, R = r * (1 + sin(t * 3 + 1) * 0.012); x.lineTo(sx + dx + cos(t) * R, sy + dy + sin(t) * R); } x.closePath(); };
    ring(r * 0.07, r * 0.06); x.fillStyle = css(face); x.fill(); // the colour never sits quite inside its line
    if (dark) { // the real moon: what isn't lit is the sky
      const lit = moonOf(Date.now()); x.save(); ring(0, 0); x.clip(); x.fillStyle = css(mix(c.cuts[0], c.line, o.hour === "night" ? 0.12 : -0.0));
      for (let dy = -r; dy <= r; dy += 0.5) { const w = sqrt(max(0, r * r - dy * dy)), e = w * cos(2 * PI * lit); lit < 0.5 ? x.fillRect(sx - w, sy + dy, e + w, 0.6) : x.fillRect(sx - e, sy + dy, w + e, 0.6); }
      x.restore();
    }
    ring(0, 0); x.strokeStyle = ink; x.lineWidth = max(2, r * 0.08); x.stroke();
  }
  // One flat colour for every line of land, the nearest the deepest.
  const all = [...far, ...weeks], land = (i) => mix(c.far, c.near, (i / (all.length - 1)) ** 1.15);
  all.forEach((line, i) => { x.fillStyle = css(i ? land(i) : mix(c.far, c.low, 0.45)); x.beginPath(); x.moveTo(0, o.H + 9); for (let X = 0; X <= o.W + 3; X += 3) x.lineTo(X, line(min(o.W - 1, X))); x.lineTo(o.W, o.H + 9); x.fill(); });
  // Snow stays on the far side of the mountains.
  if (o.cold) { const line = far[0]; x.save(); x.beginPath(); x.moveTo(0, o.H); for (let X = 0; X <= o.W + 3; X += 3) x.lineTo(X, line(min(o.W - 1, X))); x.lineTo(o.W, o.H); x.clip(); x.fillStyle = css(mix([255, 255, 255], c.line, o.hour === "night" ? 0.2 : dark ? 0.12 : 0), dark ? 0.75 : 0.95);
    x.beginPath(); x.moveTo(0, 0); for (let X = 0; X <= o.W + 9; X += 9) x.lineTo(X, o.first - 150 * k * (o.tall ?? 1) + (floor(X / 9) % 2 ? 9 : -7) * k + sin(X / 60) * 9 * k); x.lineTo(o.W, 0); x.fill(); x.restore(); }
  // The ink, exactly where the Kindle puts it.
  const d = x.getImageData(0, 0, page.W, page.H), p = d.data, [R, G, B] = c.line;
  for (let i = 0, j = 0; i < page.tone.length; i++, j += 4) { const v = page.tone[i]; if (v === 255) continue; const a = 1 - v / 255; p[j] += (R - p[j]) * a; p[j + 1] += (G - p[j + 1]) * a; p[j + 2] += (B - p[j + 2]) * a; }
  x.putImageData(d, 0, 0);
  return weeks;
}

// Looks drawn like a page: their greys, from ink to paper.
function flat(canvas, { W, H, tone }, c) {
  canvas.width = W; canvas.height = H;
  const x = canvas.getContext("2d"), d = x.createImageData(W, H), out = new Uint32Array(d.data.buffer), dark = c.paper[0] < 90, ink = dark ? mix(c.far, [255, 255, 255], 0.35) : mix(c.near, [20, 24, 32], 0.25);
  const map = Uint32Array.from({ length: 256 }, (_, v) => { const [r, g, b] = mix(ink, c.paper, v / 255); return (255 << 24) | (Math.round(b) << 16) | (Math.round(g) << 8) | Math.round(r); });
  for (let i = 0; i < tone.length; i++) out[i] = map[tone[i]];
  x.putImageData(d, 0, 0);
}
// Weather, very lightly: snow, petals, fireflies or leaves. Stops when nobody can see it.
export function weather(canvas, get) {
  const bits = Array.from({ length: 46 }, () => ({ x: Math.random(), y: Math.random(), v: 0.4 + Math.random(), s: Math.random() * 6 }));
  const still = matchMedia("(prefers-reduced-motion: reduce)");
  let last = 0;
  const frame = (now) => {
    requestAnimationFrame(frame);
    const o = get();
    if (!o || document.hidden || still.matches || scrollY > o.H || now - last < 32) return;
    const dt = min(0.1, (now - last) / 1000); last = now;
    if (canvas.width !== o.W || canvas.height !== o.H) { canvas.width = o.W; canvas.height = o.H; }
    const x = canvas.getContext("2d"), season = seasonOf(o.season), night = o.hour === "night" || o.hour === "dusk";
    x.clearRect(0, 0, o.W, o.H);
    const n = min(bits.length, floor(o.W / 26));
    for (let i = 0; i < n; i++) {
      const b = bits[i];
      if (season === "summer") {
        if (!night) continue;
        b.x += sin(now / 900 + b.s * 3) * dt * 0.012; b.y += cos(now / 1100 + b.s * 5) * dt * 0.02;
        const a = max(0, sin(now / 700 + b.s * 9)); x.fillStyle = `rgb(255 236 150 / ${a * 0.85})`; x.beginPath(); x.arc(b.x * o.W, o.first + b.y * (o.H - o.first) * 0.8, 1.8, 0, 7); x.fill();
        continue;
      }
      b.y += dt * b.v * (season === "winter" ? 0.045 : 0.06); b.x += dt * (sin(now / 1400 + b.s) * 0.012 + (season === "winter" ? 0.004 : 0.014));
      if (b.y > 1) { b.y = -0.03; b.x = Math.random(); } if (b.x > 1) b.x -= 1;
      const fade = min(1, (1 - b.y) * 4);
      x.save(); x.translate(b.x * o.W, b.y * o.H * 0.92); x.globalAlpha = fade * (season === "winter" ? 0.85 : 0.75);
      if (season === "winter") { x.fillStyle = "#fff"; x.beginPath(); x.arc(0, 0, 1 + b.v * 1.1, 0, 7); x.fill(); }
      else { x.rotate(now / 900 + b.s); x.fillStyle = season === "spring" ? "#f7bccb" : ["#c9702f", "#a8452a", "#d99a3d"][i % 3]; x.beginPath(); x.ellipse(0, 0, 3.6, 1.9, 0, 0, 7); x.fill(); }
      x.restore();
    }
  };
  requestAnimationFrame(frame);
}
