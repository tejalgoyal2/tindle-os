// The land in colour. Its lines come from the Kindle's own code (kindle/still.js), so the same month
// has the same hills on both. Here it gets colour, weather, and trees that come up when you finish something.
import { extras, isPaper, lines } from "./kindle/still.js";
export { isPaper };
const { floor, max, min, sin, exp, sqrt, PI, cos } = Math;

const dice = (seed) => { let s = (seed * 7919 + 104729) % 2147483647; return () => (s = (s * 48271) % 2147483647) / 2147483647; };
export function shape(o) {
  const { far, weeks } = lines({ ...o, look: o.look ?? "valley" }), at = (a) => (x) => { const i = max(0, min(a.length - 1, x)), n = floor(i); return a[n] + ((a[n + 1] ?? a[n]) - a[n]) * (i - n); };
  return { far: far.map(at), weeks: weeks.map(at) };
}

export const hourOf = (h) => (h < 5 || h >= 20 ? "night" : h < 8 ? "dawn" : h < 17 ? "day" : "dusk");
// Is it light or dark behind the numbers on this hill?
export const isDark = (o, near) => { if (isPaper(o.look)) return o.colours.paper[0] < 90; const [tone, mist] = pair(o, near), [r, g, b] = mix(mist, tone, 0.42); return 0.3 * r + 0.59 * g + 0.11 * b < 122; };
export const moonOf = (ms) => ((((ms / 1000 - 947182440) / 86400 / 29.530588853) % 1) + 1) % 1;
const seasonOf = (m) => (m < 3 || m === 12 ? "winter" : m < 6 ? "spring" : m < 9 ? "summer" : "autumn");

// Sky at the top and at the horizon; what the light does to the hills; the writing in the sky.
const SKY = {
  dawn: ["#7f9fcf", "#ffd8bd", "#e6b4a4", 0.3, "#1c2840"], day: ["#8fbbe0", "#f2f4ee", "#c9d9e2", 0.12, "#16283a"],
  dusk: ["#2f2f63", "#f7a878", "#a8607a", 0.42, "#ffffff"], night: ["#0a1230", "#52659c", "#3a4a80", 0.5, "#ffffff"],
};
// The hills themselves, far and near, and what grows on them.
const LAND = { winter: ["#9db4c6", "#35566f", "#234052"], spring: ["#a5c3ae", "#3f7a5c", "#2c5a45"], summer: ["#93bd94", "#2b6b4a", "#1f4f38"], autumn: ["#d3b08a", "#99532f", "#6b3820"] };
const rgb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16)), mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t), css = (c, a = 1) => `rgb(${c.map((v) => Math.round(v)).join(" ")} / ${a})`;

Object.assign(LAND, { sea: ["#9fc3cf", "#1f5a75", "#17394a"], rooftops: ["#c3b0ab", "#96584a", "#4f3330"], clouds: ["#a9bdd6", "#8fa9c9", "#2d4763"], quilt: ["#c9b3bb", "#8a4f66", "#56314a"],
  terraces: ["#b3cbb0", "#4f7f58", "#2c4a34"], garden: ["#b9c9b0", "#a8a08c", "#55544a"], shapes: ["#dcc3ae", "#b0644c", "#4d4252"] });
const CUT = ["#efe3d3", "#c98f74", "#a9b7a4", "#e3c9a4", "#8fa3ad", "#e8d5c8"].map(rgb); // the papers of Shapes, nearest first
// How a week's hill is coloured: along its edge, and deeper down.
function pair(o, near) {
  const c = o.colours, dark = o.hour === "night" || o.hour === "dusk";
  if (o.look === "clouds") return [mix(c.low, [255, 255, 255], dark ? 0.62 : 0.86), mix(mix(c.low, c.near, dark ? 0.75 : 0.55), c.paper, 0.12 * near)];
  if (o.look === "terraces") return [mix(c.low, mix(c.far, c.near, near ** 0.8), 0.8), mix(c.low, [255, 255, 255], dark ? 0.05 : 0.25)]; // still water, all sky
  if (o.look === "garden") { const sand = mix(mix([246, 241, 231], c.low, dark ? 0.55 : 0.15), c.near, 0.08 * near); return [mix(sand, c.near, 0.22), sand]; }
  if (o.look === "shapes") { const flat = mix(CUT[Math.round((1 - near) * (o.weeks - 1)) % CUT.length], c.low, dark ? 0.45 : 0.12); return [flat, flat]; }
  return [mix(c.far, c.near, near ** 0.8), mix(c.haze, c.paper, near ** 0.6)];
}
export function colours(hour, month, paper, look) {
  const [top, low, cast, much, ink] = SKY[hour], [far, near, tree] = LAND[LAND[look] ? look : seasonOf(month)].map(rgb), c = rgb(cast), p = rgb(paper);
  return { top: rgb(top), low: rgb(low), far: mix(far, c, much + 0.15), near: mix(near, c, much * 0.35), tree: p[0] < 90 ? mix(tree, mix(far, c, 0.2), 0.55) : mix(tree, c, much * 0.2), haze: mix(rgb(low), far, 0.12), paper: p, ink };
}

// Trees come from the Kindle's own drawings: black takes the tone, white the light.
const files = new Map(), cut = new Map();
const load = (name) => files.get(name) ?? files.set(name, new Promise((yes) => { const i = new Image(); i.onload = () => yes(i); i.onerror = () => yes(null); i.src = `art/${name}.svg`; })).get(name);
export async function sprite(name, h, tone, light) {
  const key = [name, h, tone, light].join();
  if (cut.has(key)) return cut.get(key);
  const img = await load(name);
  if (!img) return null;
  const c = document.createElement("canvas"), x = c.getContext("2d", { willReadFrequently: true });
  c.height = max(2, Math.round(h)); c.width = max(2, Math.round((h * img.width) / img.height));
  x.drawImage(img, 0, 0, c.width, c.height);
  const d = x.getImageData(0, 0, c.width, c.height);
  for (let i = 0; i < d.data.length; i += 4) { const l = d.data[i] / 255; for (let j = 0; j < 3; j++) d.data[i + j] = tone[j] + (light[j] - tone[j]) * l; }
  x.putImageData(d, 0, 0);
  if (cut.size > 300) cut.clear();
  cut.set(key, c);
  return c;
}
const GROW = ["pine-snow", "pine-snow", "blossom", "blossom", "round", "round", "round", "round", "round", "bare", "bare", "pine-snow"];
export const treeOf = (kind, m) => (kind === "habit" ? (m > 2 && m < 12 ? "pine" : "pine-snow") : kind === "read" ? (m > 2 && m < 5 ? "blossom" : m > 4 && m < 10 ? "round" : "bare") : GROW[m - 1]);
const leaf = (name, c, light) => (name === "blossom" ? [248, 196, 208] : name === "pine-snow" ? [250, 252, 255] : light);

const SEAS = [[-0.35, -0.38, 0.42], [0.12, -0.42, 0.3], [0.42, -0.12, 0.3], [-0.55, 0.05, 0.4], [-0.1, 0.42, 0.34], [0.62, 0.22, 0.2]];

// Paint the land. o: W, H, k, year, month, weeks, first, pitch, hour, season month, sun { x, y, r }.
export function paint(canvas, o) {
  o.look ??= "valley";
  const dpr = min(2, devicePixelRatio || 1), c = o.colours, x = canvas.getContext("2d"), { far, weeks } = shape(o);
  const big = () => extras({ ...o, W: o.W * dpr, H: o.H * dpr, k: o.k * dpr, side: (o.side ?? 0) * dpr, first: o.first * dpr, pitch: o.pitch * dpr });
  if (isPaper(o.look)) { flat(canvas, big(), c); return weeks; }
  const dark = o.hour === "night" || o.hour === "dusk";
  canvas.width = Math.round(o.W * dpr); canvas.height = Math.round(o.H * dpr);
  x.scale(dpr, dpr);
  const sky = x.createLinearGradient(0, 0, 0, o.first + 40 * o.k);
  for (let i = 0; i <= 8; i++) sky.addColorStop(i / 8, css(mix(c.top, c.low, (i / 8) ** 1.25)));
  x.fillStyle = sky; x.fillRect(0, 0, o.W, o.H);
  if (o.hour === "night") {
    const roll = dice(o.year * 372 + o.month * 31);
    for (let i = 0; i < 160; i++) { const b = roll(); x.fillStyle = `rgb(255 255 255 / ${0.25 + b * 0.7})`; x.beginPath(); x.arc(roll() * o.W, roll() ** 1.6 * o.first * 0.75, 0.5 + b * 0.9, 0, 7); x.fill(); }
  }
  if (o.sun) {
    const { x: sx, y: sy, r } = o.sun, glow = x.createRadialGradient(sx, sy, r * 0.8, sx, sy, r * 7), warm = o.hour === "day" ? "255 252 238" : o.hour === "night" ? "214 224 255" : "255 224 190";
    glow.addColorStop(0, `rgb(${warm} / .6)`); glow.addColorStop(0.25, `rgb(${warm} / .22)`); glow.addColorStop(1, `rgb(${warm} / 0)`);
    x.fillStyle = glow; x.fillRect(0, 0, o.W, o.H);
    x.fillStyle = dark ? "#fbf6e6" : "#fffdf2"; x.beginPath(); x.arc(sx, sy, r, 0, 7); x.fill();
    if (dark) {
      x.save(); x.beginPath(); x.arc(sx, sy, r, 0, 7); x.clip();
      for (const [a, b, s] of SEAS) { const g = x.createRadialGradient(sx + a * r, sy + b * r, 0, sx + a * r, sy + b * r, s * r); g.addColorStop(0, "rgb(150 150 165 / .4)"); g.addColorStop(1, "rgb(150 150 165 / 0)"); x.fillStyle = g; x.fillRect(sx - r, sy - r, 2 * r, 2 * r); }
      const lit = moonOf(Date.now()); // the side in shadow, line by line
      x.fillStyle = css(mix(c.top, [255, 255, 255], 0.1), 0.92);
      for (let dy = -r; dy <= r; dy += 0.5) { const w = sqrt(max(0, r * r - dy * dy)), e = w * cos(2 * PI * lit); lit < 0.5 ? x.fillRect(sx - w, sy + dy, e + w, 0.55) : x.fillRect(sx - e, sy + dy, w + e, 0.55); }
      x.restore();
    }
  }
  const hill = (line, tone, mist, sink, stop, snow, foam) => {
    const deep = max(8, Math.ceil(stop)), strip = document.createElement("canvas"); strip.width = 1; strip.height = deep;
    const s = strip.getContext("2d");
    for (let d = 0; d < deep; d++) { const e = d * sink, g = 0.55 * exp(-e) + 0.45 * exp(-e * e * 0.28); let v = mix(mist, tone, g); if (snow && d < snow) v = mix(v, dark ? mix(c.low, [255, 255, 255], 0.45) : [255, 255, 255], (dark ? 0.6 : 0.75) * (1 - d / snow)); if (foam && d < foam) v = mix(v, [255, 255, 255], 0.8); s.fillStyle = css(v); s.fillRect(0, d, 1, 1); }
    const step = 1 / dpr;
    for (let X = 0; X < o.W; X += step) { const y = line(X); x.drawImage(strip, 0, 0, 1, deep, X, y, step + 0.05, deep); }
  };
  const k = o.k;
  hill(far[0], mix(c.haze, c.far, 0.5), mix(c.haze, c.low, 0.6), 1 / (120 * k), 330 * k * (o.tall ?? 1) + 60, o.cold && 46 * k);
  hill(far[1], mix(c.haze, c.far, 0.85), c.haze, 1 / (90 * k), 260 * k * (o.tall ?? 1) + 60);
  weeks.forEach((line, i) => { const near = o.weeks > 1 ? i / (o.weeks - 1) : 1, last = i === o.weeks - 1, [tone, mist] = pair(o, near); hill(line, tone, last && o.look !== "clouds" ? c.paper : mist, 1 / ((46 + 6 * near) * k), last ? o.H : o.pitch + 60 * k, 0, o.look === "sea" ? (3 + 3 * near) * k : 0); });
  over(canvas, big(), o);
  const melt = x.createLinearGradient(0, o.H - 60 * k, 0, o.H); melt.addColorStop(0, css(c.paper, 0)); melt.addColorStop(1, css(c.paper));
  x.fillStyle = melt; x.fillRect(0, o.H - 60 * k, o.W, 60 * k + 1);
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
// Chimneys and the like, laid over the painted hills.
function over(canvas, e, o) {
  if (!e?.cover) return;
  const c = document.createElement("canvas"), x = c.getContext("2d"), d = x.createImageData(e.W, e.H), dark = o.hour === "night" || o.hour === "dusk", light = o.look === "rooftops" ? o.colours.far : mix([255, 255, 255], o.colours.low, dark ? 0.5 : 0.2); // chimneys stay the roof's colour
  c.width = e.W; c.height = e.H;
  for (let i = 0; i < e.tone.length; i++) if (e.cover[i]) { const t = mix(o.colours.tree, light, e.tone[i] / 255), j = i * 4; d.data[j] = t[0]; d.data[j + 1] = t[1]; d.data[j + 2] = t[2]; d.data[j + 3] = e.cover[i]; }
  x.putImageData(d, 0, 0);
  const to = canvas.getContext("2d"); to.save(); to.setTransform(1, 0, 0, 1, 0, 0); to.drawImage(c, 0, 0); to.restore();
}

// What stands on the hills: [{ name, x, y, h, near, flip, id }]. `fresh` ones come up from the ground.
export async function plant(canvas, o, things, fresh) {
  const dpr = min(2, devicePixelRatio || 1), still = matchMedia("(prefers-reduced-motion: reduce)").matches, turn = (canvas.turn = (canvas.turn ?? 0) + 1), c = o.colours;
  const ready = await Promise.all(things.map(async (t) => ({ ...t, art: await sprite(t.name, Math.round(t.h * dpr), t.self ? [22, 26, 34] : mix(mix(c.far, c.tree, 0.55), c.tree, t.near), leaf(t.name, c, mix(c.paper, c.far, 0.25))) })));
  if (canvas.turn !== turn) return;
  canvas.width = Math.round(o.W * dpr); canvas.height = Math.round(o.H * dpr);
  const x = canvas.getContext("2d"), start = performance.now();
  const frame = (now) => {
    if (canvas.turn !== turn) return;
    x.clearRect(0, 0, canvas.width, canvas.height);
    let moving = false;
    for (const t of ready) {
      if (!t.art) continue;
      let s = 1;
      if (fresh?.has(t.id) && !still) { const p = min(1, (now - start) / 700); s = 1 + 2.4 * (p - 1) ** 3 + 1.4 * (p - 1) ** 2; if (p < 1) moving = true; }
      const w = t.art.width * s, h = t.art.height * s;
      if (t.lamp) { const g = x.createRadialGradient(t.x * dpr, (t.y - t.h * 0.42) * dpr, 0, t.x * dpr, (t.y - t.h * 0.42) * dpr, t.h * 1.3 * dpr); g.addColorStop(0, "rgb(255 214 130 / .75)"); g.addColorStop(1, "rgb(255 196 110 / 0)"); x.fillStyle = g; x.fillRect(0, 0, canvas.width, canvas.height); }
      if (t.name === "rooftops-cat") { // the one lit window, in the house under the cat
        const night = o.hour === "night" || o.hour === "dusk";
        x.save(); x.fillStyle = night ? "#ffe0a0" : css(mix(c.paper, c.far, 0.15)); if (night) { x.shadowColor = "#ffc870"; x.shadowBlur = t.h * 0.4 * dpr; }
        x.beginPath(); x.roundRect((t.x + t.h * 0.04) * dpr, (t.y + t.h * 0.4) * dpr, t.h * 0.26 * dpr, t.h * 0.36 * dpr, t.h * 0.09 * dpr); x.fill(); x.restore();
      }
      x.save(); x.translate(t.x * dpr, t.y * dpr); if (t.flip) x.scale(-1, 1); x.drawImage(t.art, -w / 2, -h, w, h); x.restore();
      if (t.lamp) { x.fillStyle = "#ffe9b0"; x.beginPath(); x.roundRect((t.x + t.h * 0.32) * dpr, (t.y - t.h * 0.47) * dpr, t.h * 0.15 * dpr, t.h * 0.2 * dpr, 3 * dpr); x.fill(); }
    }
    if (moving) requestAnimationFrame(frame);
  };
  frame(start);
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
