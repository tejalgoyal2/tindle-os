// Wallpapers the website draws itself: greys only, the top kept calm, and the same seed gives the
// same picture. Everything is measured against the screen, so small and large look alike.
import { page } from "./doodles.js";
const { PI, abs, ceil, cos, floor, hypot, max, min, sin, sqrt } = Math, TAU = 2 * PI;

export const kinds = { pen: "Pen on paper", doodles: "Doodles", walker: "The walker", abstract: "Patterns", nature: "Outside" };
export const prints = [
  { id: "doodles", title: "Bored in class", kind: "doodles" }, { id: "chalk", title: "On the blackboard", kind: "doodles" }, { id: "snacks", title: "Shopping while hungry", kind: "doodles" }, { id: "outside", title: "Out all day", kind: "doodles" }, { id: "space", title: "Up all night", kind: "doodles" },
  { id: "pen", title: "Sketchbook", kind: "pen" }, { id: "pen-people", title: "People on the move", kind: "pen" }, { id: "pen-faces", title: "Every kind of face", kind: "pen" }, { id: "pen-animals", title: "Animals", kind: "pen" },
  { id: "pen-garden", title: "Garden and sea", kind: "pen" }, { id: "pen-kitchen", title: "In the kitchen", kind: "pen" }, { id: "pen-house", title: "Around the house", kind: "pen" }, { id: "pen-odd", title: "Daydreams", kind: "pen" },
  { id: "ridge", title: "Under the moon", kind: "walker" }, { id: "rain", title: "Rain on the way", kind: "walker" }, { id: "bridge", title: "The old bridge", kind: "walker" },
  { id: "snow", title: "First tracks", kind: "walker" }, { id: "rest", title: "A long rest", kind: "walker" },
  { id: "woven", title: "Half woven", kind: "abstract" }, { id: "stones", title: "Five stones", kind: "abstract" }, { id: "cuts", title: "Paper", kind: "abstract" }, { id: "brush", title: "Three strokes", kind: "abstract" }, { id: "leaves", title: "Leaves", kind: "abstract" },
  { id: "bamboo", title: "Bamboo", kind: "nature" }, { id: "heron", title: "Still water", kind: "nature" },
];

const DIVE = [[0, 30, 0.3], [0.16, 30, 0.05], [0.5, 255, 0.1], [0.84, 30, 0.05], [1, 30, 0.3]];
const dice = (seed) => { let s = (seed * 7919 + 104729) % 2147483647; return () => (s = (s * 48271) % 2147483647) / 2147483647; };
const grey = (v, a = 1) => `rgb(${Math.round(v)} ${Math.round(v)} ${Math.round(v)} / ${a})`;
const mix = (a, b, t) => a + (b - a) * t, soft = (t) => { t = min(1, max(0, t)); return t * t * (3 - 2 * t); };

// A line that wanders: pairs of how many waves fit across, and how tall they are.
function wander(roll, waves) { const p = waves.map(([n, tall]) => [n * (0.8 + roll() * 0.4) * TAU, roll() * TAU, tall]); return (t) => p.reduce((y, [n, at, tall]) => y + sin(t * n + at) * tall, 0); }
// A gradient from stops of [where, grey, how solid].
function fade(c, x0, y0, x1, y1, stops) { const g = c.createLinearGradient(x0, y0, x1, y1); for (const [t, v, a] of stops) g.addColorStop(t, grey(v, a)); return g; }
const sky = (c, w, h, stops) => { c.fillStyle = fade(c, 0, 0, 0, h, stops); c.fillRect(0, 0, w, h); };
const mist = (c, w, y, tall, v, a) => { c.fillStyle = fade(c, 0, y - tall, 0, y + tall, [[0, v, 0], [0.5, v, a], [1, v, 0]]); c.fillRect(0, y - tall, w, 2 * tall); };
// Land under a line: dark along its edge, sinking into something lighter.
function land(c, w, h, line, edge, low, deep) { for (let x = 0; x < w; x++) { const y = line(x / w); c.fillStyle = fade(c, 0, y, 0, y + deep, [[0, edge], [0.3, mix(edge, low, 0.42)], [0.65, mix(edge, low, 0.8)], [1, low]]); c.fillRect(x, y, 1.02, h - y); } }
function orb(c, x, y, r, v, glow, much = 0.5) {
  if (glow) { const g = c.createRadialGradient(x, y, r * 0.9, x, y, r * glow); g.addColorStop(0, grey(255, much)); g.addColorStop(0.35, grey(255, much * 0.35)); g.addColorStop(1, grey(255, 0)); c.fillStyle = g; c.fillRect(x - r * glow, y - r * glow, 2 * r * glow, 2 * r * glow); }
  c.fillStyle = grey(v); c.beginPath(); c.arc(x, y, r, 0, TAU); c.fill();
}
const SEAS = [[-0.35, -0.38, 0.42, 0.3], [0.12, -0.42, 0.3, 0.26], [0.42, -0.12, 0.3, 0.26], [-0.55, 0.05, 0.4, 0.22], [-0.1, 0.42, 0.34, 0.16], [0.62, 0.22, 0.2, 0.18]];
function moon(c, x, y, r, v, dim) {
  orb(c, x, y, r, v, 2.6);
  c.save(); c.beginPath(); c.arc(x, y, r, 0, TAU); c.clip();
  for (const [a, b, s, m] of SEAS) for (const [dx, dy, k] of [[0, 0, 1], [0.22, 0.16, 0.62], [-0.2, 0.2, 0.55], [0.06, -0.24, 0.5]]) { // each sea is a few pools run together
    const X = x + (a + dx * s * 2) * r, Y = y + (b + dy * s * 2) * r, g = c.createRadialGradient(X, Y, 0, X, Y, s * k * r); g.addColorStop(0, grey(dim, m * 0.6)); g.addColorStop(0.5, grey(dim, m * 0.34)); g.addColorStop(1, grey(dim, 0)); c.fillStyle = g; c.fillRect(x - r, y - r, 2 * r, 2 * r);
  }
  c.restore();
}

// The traveller, the same one who walks the calendar. Drawn 110 tall with his feet at 0, 0.
const BODY = "M29 82L24 108L33 108L37 86zM38 82L46 108L55 107L47 80zM33 27C22 34 15 58 13 84C24 90 42 90 53 83C52 70 50 58 47 48L59 53L60 47L46 34C43 29 38 26 33 27zM17 40C8 42 4 52 6 64C8 70 15 70 19 66z";
const HAT = "M5 27C16 21 24 12 33 4C43 11 52 19 63 24C48 32 20 34 5 27z", LIT = "M5 27C16 21 24 12 33 4C36 12 32 22 24 29C16 30 10 29 5 27z", STICK = "M58 16L61 108M60 47L64 54";
// Sitting down, knees up, the stick laid against his shoulder.
const SAT = "M33 48C23 53 15 74 12 107L46 107L49 92L57 81L66 98L64 107L80 107C83 104 81 101 77 100L72 98L64 74C62 69 56 68 52 71L50 60C49 54 46 50 43 48zM15 62C6 64 1 75 3 88C4 96 11 98 16 95z", SAT_STICK = "M86 30L70 106";
function person(c, x, y, tall, tone, { flip, lean = 0, sits, alpha = 1 } = {}) {
  c.save(); c.translate(x, y); c.rotate(lean); c.scale((tall / 110) * (flip ? -1 : 1), tall / 110); c.translate(-36, -107.5);
  c.fillStyle = c.strokeStyle = grey(tone, alpha); c.lineCap = "round"; c.lineWidth = 3.2;
  c.stroke(new Path2D(sits ? SAT_STICK : STICK)); c.fill(new Path2D(sits ? SAT : BODY));
  if (sits) c.translate(4, 21);
  c.fill(new Path2D(HAT)); c.fillStyle = grey(255, 0.3 * alpha); c.fill(new Path2D(LIT));
  c.restore();
}

// Growing things.
function pine(c, roll, x, y, tall, tone, snow) {
  const X = (v) => x + v * tall, Y = (v) => y - tall + v * tall, tiers = [[0.25, 0.15, 0.07], [0.47, 0.235, 0.12], [0.71, 0.315, 0.2], [0.87, 0.3, 0.02]].map(([low, out, back]) => [low, out * (0.9 + roll() * 0.2), out * (0.9 + roll() * 0.2), back]);
  c.fillStyle = grey(tone); c.fillRect(X(-0.025), Y(0.85), 0.05 * tall, 0.16 * tall);
  c.beginPath(); c.moveTo(x, Y(0)); let at = 0, high = 0;
  for (const [low, , out, back] of tiers) { c.quadraticCurveTo(X(at + (out - at) * 0.3), Y(mix(high, low, 0.62)), X(out), Y(low)); c.quadraticCurveTo(X((out + back) / 2), Y(low + 0.015), X(back), Y(low - 0.005)); at = back; high = low; }
  c.lineTo(X(-0.02), Y(0.88)); let last = null;
  for (const [low, out, , back] of [...tiers].reverse()) { if (last) c.lineTo(X(-back), Y(low - 0.005)); c.quadraticCurveTo(X(-(out + back) / 2), Y(low + 0.015), X(-out), Y(low)); const up = tiers[tiers.findIndex((t) => t[0] === low) - 1], to = up ? up[3] : 0, top = up ? up[0] : 0; c.quadraticCurveTo(X(-(to + (out - to) * 0.3)), Y(mix(top, low, 0.62)), X(-to), Y(top)); last = low; }
  c.closePath(); c.fill();
  if (snow) { c.strokeStyle = grey(snow); c.lineCap = "round"; c.lineWidth = tall * 0.035; for (const [low, a, b] of tiers) for (const o of [-a, b]) { c.beginPath(); c.moveTo(X(o * 0.42), Y(low - 0.12)); c.quadraticCurveTo(X(o * 0.6), Y(low - 0.05), X(o * 0.93), Y(low - 0.012)); c.stroke(); } }
}
// A bare tree: every branch splits into two or three thinner ones.
function branch(c, roll, x, y, dir, long, wide, left) {
  const bend = (roll() - 0.5) * 0.5, X = x + cos(dir) * long, Y = y + sin(dir) * long;
  c.lineWidth = wide; c.beginPath(); c.moveTo(x, y); c.quadraticCurveTo(x + cos(dir + bend) * long * 0.55, y + sin(dir + bend) * long * 0.55, X, Y); c.stroke();
  if (left) for (let i = 0, n = 2 + (roll() < 0.35); i < n; i++) branch(c, roll, X, Y, dir + (i - (n - 1) / 2) * (0.62 + roll() * 0.3) + (roll() - 0.5) * 0.3, long * (0.62 + roll() * 0.2), wide * 0.6, left - 1);
}
function grass(c, roll, x, y, tall, tone, lean, u) { c.strokeStyle = grey(tone); c.lineCap = "round"; c.lineWidth = max(0.5, u * (0.7 + roll() * 0.8)); c.beginPath(); c.moveTo(x, y + u); c.quadraticCurveTo(x + lean * tall * 0.2, y - tall * 0.7, x + lean * tall, y - tall); c.stroke(); }
// A long thin leaf from x, y.
function blade(c, x, y, dir, long, wide, sag = 0.12) {
  const X = x + cos(dir) * long, Y = y + sin(dir) * long + long * sag, nx = -sin(dir) * wide, ny = cos(dir) * wide, mx = x + cos(dir) * long * 0.4, my = y + sin(dir) * long * 0.4;
  c.beginPath(); c.moveTo(x, y); c.quadraticCurveTo(mx + nx, my + ny, X, Y); c.quadraticCurveTo(mx - nx, my - ny, x, y); c.fill();
}
// The same shape a few times over, a little further each time: a soft shadow without a filter.
function shaded(c, path, v, u, much = 0.05, far = 1) {
  for (let i = 9; i > 0; i--) { c.save(); c.translate(-0.5 * i * u * far, 0.95 * i * u * far); c.fillStyle = grey(20, much); path(c); c.fill(); c.restore(); }
  c.fillStyle = typeof v === "number" ? grey(v) : v; path(c); c.fill();
}

const draws = {
  // A long ridge, a very large moon, and somebody halfway across it.
  ridge(c, w, h, roll, u) {
    sky(c, w, h, [[0, 66], [0.45, 122], [0.75, 168]]);
    for (let i = 0; i < 70; i++) { c.fillStyle = grey(255, 0.15 + roll() * 0.4); c.beginPath(); c.arc(roll() * w, roll() ** 1.3 * h * 0.5, u * (0.5 + roll() * 0.7), 0, TAU); c.fill(); }
    const mx = w * mix(0.5, 0.6, roll()), r = w * 0.33, far = wander(roll, [[1.2, 0.018], [3, 0.008], [9, 0.002]]), top = wander(roll, [[0.7, 0.014], [2.2, 0.005], [11, 0.0012]]);
    moon(c, mx, h * 0.51, r, 240, 120);
    land(c, w, h, (t) => h * (0.715 + far(t)), 138, 176, h * 0.12);
    const line = (t) => h * (0.775 - 0.05 * t + top(t));
    land(c, w, h, line, 34, 88, h * 0.3);
    for (let i = 0; i < 190; i++) { const t = roll(); grass(c, roll, t * w, line(t), h * (0.004 + roll() ** 3 * 0.022), 34, 0.5 + roll() * 0.5, u); }
    const at = mx / w - 0.02; person(c, at * w, line(at) + u * 2, h * 0.118, 24);
    const last = wander(roll, [[1.1, 0.012], [4, 0.004], [13, 0.0015]]);
    land(c, w, h, (t) => h * (0.9 + 0.035 * t + last(t)), 28, 44, h * 0.12);
  },
  // Leaning into the rain on a wet road.
  rain(c, w, h, roll, u) {
    sky(c, w, h, [[0, 176], [0.4, 202], [0.68, 226], [1, 200]]);
    const a = wander(roll, [[1.4, 0.03], [3.7, 0.012], [17, 0.002]]), b = wander(roll, [[1.1, 0.02], [5, 0.006]]);
    land(c, w, h, (t) => h * (0.55 + a(t)), 184, 224, h * 0.14);
    land(c, w, h, (t) => h * (0.64 + b(t)), 164, 222, h * 0.1);
    for (let i = 0; i < 9; i++) { const t = i < 5 ? roll() * 0.3 : 0.72 + roll() * 0.28; pine(c, roll, t * w, h * (0.735 + roll() * 0.01), h * (0.1 + roll() * 0.1), 142 + roll() * 26); }
    mist(c, w, h * 0.735, h * 0.05, 226, 0.95);
    // The road, wet: it holds the light, and whoever is on it.
    const y = h * 0.8, x = w * mix(0.4, 0.5, roll());
    c.fillStyle = fade(c, 0, h * 0.745, 0, h, [[0, 214, 0], [0.12, 206], [0.4, 184], [1, 128]]); c.fillRect(0, h * 0.745, w, h * 0.26);
    c.save(); c.translate(0, 2 * y); c.scale(1, -1); person(c, x, y, h * 0.2, 60, { lean: 0.1, alpha: 0.34 }); c.restore();
    for (let i = 0; i < 60; i++) { const Y = h * (0.77 + roll() * 0.22), long = w * (0.04 + roll() * 0.16); c.fillStyle = grey(roll() < 0.6 ? 226 : 120, 0.2 + roll() * 0.25); c.beginPath(); c.ellipse(roll() * w, Y, long, u * (0.5 + ((Y / h - 0.77) / 0.22) * 1.3), 0, 0, TAU); c.fill(); }
    person(c, x, y + u, h * 0.2, 30, { lean: 0.1 });
    c.lineCap = "round";
    for (let i = 0; i < 420; i++) { const near = roll(), X = roll() * w * 1.2, Y = roll() * h * 1.05 - h * 0.05, long = h * (0.018 + near * 0.05), calm = 0.35 + 0.65 * soft((Y / h - 0.15) / 0.35); c.strokeStyle = grey(near > 0.5 ? 250 : 96, (0.12 + near * 0.3) * calm); c.lineWidth = u * (0.5 + near * 0.8); c.beginPath(); c.moveTo(X, Y); c.lineTo(X - long * 0.26, Y + long); c.stroke(); }
    c.strokeStyle = grey(244, 0.6); c.lineWidth = u * 0.8;
    for (let i = 0; i < 26; i++) { const d = roll(), X = roll() * w, Y = h * (0.79 + d * 0.2); c.beginPath(); c.ellipse(X, Y, u * (3 + d * 7), u * (1 + d * 2), 0, PI * 1.05, PI * 1.95); c.stroke(); }
  },
  // One arch over still water, and its other half underneath.
  bridge(c, w, h, roll, u) {
    sky(c, w, h, [[0, 188], [0.35, 214], [0.62, 240], [1, 214]]);
    orb(c, w * mix(0.24, 0.32, roll()), h * 0.41, w * 0.085, 252, 4, 0.7);
    for (const [y, tall, edge, n] of [[0.6, 0.2, 200, 2.1], [0.63, 0.13, 176, 2.9]]) {
      const at = roll(), rough = wander(roll, [[7, 0.006], [19, 0.0025]]);
      land(c, w, h, (t) => { const s = abs((((t * n + at) % 1) + 1) % 1 - 0.5) * 2; return h * (y - tall * (1 - s) ** 1.5 * (0.6 + 0.4 * sin(floor(t * n + at) * 2.4 + at * 9)) + rough(t)); }, edge, 238, h * 0.13);
    }
    mist(c, w, h * 0.65, h * 0.055, 242, 1);
    const water = h * 0.735, cx = w * 0.5, span = w * 0.4, rise = h * 0.085, deck = (x) => water - h * 0.022 - rise * (1 - ((x - cx) / span) ** 2);
    c.fillStyle = fade(c, 0, h * 0.68, 0, h, [[0, 240, 0], [0.18, 232], [0.6, 208], [1, 166]]); c.fillRect(0, h * 0.68, w, h * 0.32);
    const walker = cx + span * mix(-0.1, 0.16, roll());
    const whole = (tone, a) => {
      c.strokeStyle = c.fillStyle = grey(tone, a); c.lineCap = "round"; c.lineJoin = "round";
      c.beginPath(); for (let i = 0; i <= 40; i++) { const x = cx - span * 1.04 + (i / 40) * span * 2.08; c.lineTo(x, deck(x)); }
      for (let i = 40; i >= 0; i--) { const x = cx - span * 1.04 + (i / 40) * span * 2.08; c.lineTo(x, deck(x) + h * (0.011 + 0.012 * ((x - cx) / span) ** 2)); } c.closePath(); c.fill();
      c.lineWidth = u * 2.6; c.beginPath(); for (let i = 0; i <= 40; i++) { const x = cx - span + (i / 40) * span * 2; c.lineTo(x, deck(x) - h * 0.03); } c.stroke();
      for (let i = 0; i <= 10; i++) { const x = cx - span + (i / 10) * span * 2, end = i % 5 === 0; c.lineWidth = u * (end ? 4 : 2); c.beginPath(); c.moveTo(x, deck(x)); c.lineTo(x, deck(x) - h * (end ? 0.039 : 0.03)); c.stroke(); }
      for (const s of [-0.52, 0.52]) { const x = cx + s * span; c.lineWidth = u * 5; c.beginPath(); c.moveTo(x, deck(x)); c.lineTo(x + s * u * 5, water); c.stroke(); c.lineWidth = u * 2.4; c.beginPath(); c.moveTo(x - s * span * 0.24, deck(x - s * span * 0.24) + u * 4); c.lineTo(x + s * u * 2, water - h * 0.022); c.stroke(); }
    };
    c.save(); c.translate(0, 2 * water); c.scale(1, -1); person(c, walker, deck(walker), h * 0.115, 90, { alpha: 0.3 }); whole(96, 0.3); c.restore();
    for (let i = 0; i < 46; i++) { const d = roll(), Y = water + h * (0.012 + d * 0.24), long = w * (0.05 + roll() * 0.2); c.fillStyle = grey(236 - 26 * d, 0.55); c.beginPath(); c.ellipse(roll() * w, Y, long, u * (0.7 + d * 1.2), 0, 0, TAU); c.fill(); }
    person(c, walker, deck(walker) + u, h * 0.115, 26);
    whole(40, 1);
    // The banks, with a few reeds.
    for (const s of [0, 1]) {
      const rough = wander(roll, [[3, 0.006], [9, 0.003]]);
      c.fillStyle = grey(52); c.beginPath(); c.moveTo(s * w, h * 0.7);
      for (let i = 0; i <= 24; i++) { const t = i / 24, x = s ? w - t * w * 0.17 : t * w * 0.17; c.lineTo(x, h * (0.7 + 0.04 * t ** 1.6 + rough(t) * (1 - t))); } c.lineTo(s * w, h * 0.744); c.closePath(); c.fill();
      for (let i = 0; i < 26; i++) { const t = roll() * 0.17; grass(c, roll, s ? w - t * w : t * w, h * 0.735, h * (0.02 + roll() * 0.05), 46, (s ? -1 : 1) * (0.1 + roll() * 0.4), u * 1.2); }
    }
  },
  // Nobody has been here yet this morning.
  snow(c, w, h, roll, u) {
    sky(c, w, h, [[0, 128], [0.4, 172], [0.62, 206]]);
    const a = wander(roll, [[1.3, 0.024], [3.3, 0.01], [15, 0.002]]), b = wander(roll, [[0.9, 0.02], [2.4, 0.007]]);
    land(c, w, h, (t) => h * (0.53 + a(t)), 176, 222, h * 0.13);
    const mid = (t) => h * (0.62 - 0.03 * t + b(t)); land(c, w, h, mid, 226, 246, h * 0.09);
    for (let i = 0; i < 13; i++) { const t = i < 7 ? roll() * 0.4 : 0.62 + roll() * 0.4, tall = h * (0.05 + roll() * 0.07); pine(c, roll, t * w, mid(min(1, t)) + h * 0.006, tall, 112 + roll() * 30, 238); }
    const f = wander(roll, [[0.6, 0.012], [1.7, 0.005]]), front = (t) => h * (0.7 - 0.02 * t + f(t)); land(c, w, h, front, 214, 250, h * 0.12);
    const near = wander(roll, [[0.8, 0.014], [2, 0.004]]); land(c, w, h, (t) => h * (0.87 + 0.05 * t + near(t)), 222, 252, h * 0.1);
    // His way here, from under your feet to where he is now.
    const goal = [w * mix(0.5, 0.62, roll()), h * 0.735], from = [w * 0.16, h * 1.02], way = (t) => { const s = 1 - (1 - t) ** 1.7; return [mix(from[0], goal[0], s) + sin(s * 4.4) * w * 0.12 * (1 - s), mix(from[1], goal[1], s)]; };
    for (let i = 0; i < 40; i++) {
      const t = (i / 40) ** 0.9, [x, y] = way(t), [X, Y] = way(t + 0.01), k = mix(1, 0.2, 1 - (1 - t) ** 1.7), d = Math.atan2(Y - y, X - x), side = (i % 2 ? 1 : -1) * w * 0.017 * k;
      c.save(); c.translate(x - sin(d) * side, y + cos(d) * side * 0.6); c.rotate(d * 0.8); c.fillStyle = grey(150, 0.85); c.beginPath(); c.ellipse(0, 0, w * 0.017 * k, w * 0.0075 * k, 0, 0, TAU); c.fill(); c.fillStyle = grey(116, 0.5); c.beginPath(); c.ellipse(-w * 0.002 * k, -w * 0.0018 * k, w * 0.012 * k, w * 0.0042 * k, 0, 0, TAU); c.fill(); c.restore();
    }
    c.fillStyle = grey(150, 0.35); c.beginPath(); c.ellipse(goal[0] - w * 0.035, goal[1], w * 0.055, h * 0.004, 0, 0, TAU); c.fill();
    person(c, ...goal, h * 0.125, 30);
    c.strokeStyle = grey(58); c.lineCap = "round"; branch(c, roll, w * 0.905, h * 0.812, -PI / 2 - 0.08, h * 0.085, u * 7, 5);
    c.fillStyle = grey(190, 0.6); c.beginPath(); c.ellipse(w * 0.875, h * 0.811, w * 0.05, h * 0.0035, 0, 0, TAU); c.fill(); c.fillStyle = grey(250); c.beginPath(); c.ellipse(w * 0.906, h * 0.8155, w * 0.026, h * 0.008, 0, 0, TAU); c.fill();
    for (let i = 0; i < 170; i++) { const d = roll(), y = roll(); c.fillStyle = grey(255, (0.45 + d * 0.5) * (0.4 + 0.6 * soft(y / 0.4))); c.beginPath(); c.arc(roll() * w, y * h, u * (0.7 + d ** 3 * 3.4), 0, TAU); c.fill(); }
  },
  // An old pine, a lot of view, and nowhere to be.
  rest(c, w, h, roll, u) {
    sky(c, w, h, [[0, 196], [0.4, 222], [0.7, 246], [1, 236]]);
    orb(c, w * 0.27, h * 0.44, w * 0.075, 254, 4, 0.7);
    const a = wander(roll, [[1.5, 0.028], [4, 0.01], [21, 0.0018]]), b = wander(roll, [[1.2, 0.018], [5, 0.005]]);
    land(c, w, h, (t) => h * (0.6 + a(t)), 196, 240, h * 0.12); land(c, w, h, (t) => h * (0.67 + b(t)), 170, 238, h * 0.09);
    mist(c, w, h * 0.735, h * 0.035, 246, 0.9);
    const f = wander(roll, [[0.8, 0.006], [3, 0.002]]), hill = (t) => h * (0.83 - 0.075 * soft((t - 0.1) / 0.75) + f(t));
    land(c, w, h, hill, 66, 176, h * 0.26);
    for (let i = 0; i < 150; i++) { const t = roll(); grass(c, roll, t * w, hill(t), h * (0.004 + roll() ** 3 * 0.014), 66, 0.2 + roll() * 0.5, u); }
    // The trunk leans out over the drop; the needles lie on it like clouds.
    const bx = w * 0.8, by = hill(0.8) + h * 0.006, P = [[bx, by - w * 0.03], [bx + w * 0.05, by - h * 0.13], [bx - w * 0.07, by - h * 0.2], [bx - w * 0.05, by - h * 0.335]];
    const at = (t) => [0, 1].map((i) => (1 - t) ** 3 * P[0][i] + 3 * (1 - t) ** 2 * t * P[1][i] + 3 * (1 - t) * t * t * P[2][i] + t ** 3 * P[3][i]);
    c.strokeStyle = c.fillStyle = grey(50); c.lineCap = "round";
    for (let i = 0; i <= 90; i++) { const t = i / 90, [x, y] = at(t); c.beginPath(); c.arc(x, y, w * mix(0.023, 0.007, t ** 0.8), 0, TAU); c.fill(); }
    c.beginPath(); c.moveTo(bx - w * 0.06, by + h * 0.004); c.quadraticCurveTo(bx - w * 0.018, by - h * 0.004, bx - w * 0.016, by - h * 0.03); c.lineTo(bx + w * 0.03, by - h * 0.03); c.quadraticCurveTo(bx + w * 0.026, by - h * 0.004, bx + w * 0.07, by); c.closePath(); c.fill();
    for (const [t, dx, dy, wide] of [[0.44, -0.25, 0.012, 0.17], [0.6, 0.12, -0.012, 0.14], [0.74, -0.15, -0.022, 0.16], [0.88, 0.08, -0.03, 0.15], [1, -0.06, -0.034, 0.13]]) {
      const [x, y] = at(t), X = x + dx * w, Y = y + dy * h; c.lineWidth = u * 5; c.strokeStyle = grey(50); c.beginPath(); c.moveTo(x, y); c.quadraticCurveTo(mix(x, X, 0.4), y - h * 0.006, X, Y); c.stroke();
      const puffs = Array.from({ length: 9 }, (_, i) => { const s = (i / 8) * 2 - 1, r = (0.024 + 0.036 * sqrt(1 - s * s * 0.96)) * (0.8 + roll() * 0.4); return [X + s * wide * w * 0.9, Y - r * w * 0.42, r * w]; });
      const cloud = () => { c.beginPath(); for (const [px, py, r] of puffs) { c.moveTo(px + r * 1.1, py); c.ellipse(px, py, r * 1.1, r * 0.86, 0, 0, TAU); } };
      c.save(); c.beginPath(); c.rect(0, 0, w, Y + h * 0.006); c.clip(); cloud(); c.fillStyle = fade(c, 0, Y - w * 0.075, 0, Y + h * 0.006, [[0, 122], [0.45, 84], [1, 46]]); c.fill(); c.restore();
      c.strokeStyle = grey(50); c.lineWidth = max(0.5, u); for (let i = 0; i < 26; i++) { const s = roll() * 2 - 1; c.beginPath(); c.moveTo(X + s * wide * w * 0.95, Y + h * 0.004); c.lineTo(X + s * wide * w * 0.95 + (roll() - 0.5) * u * 6, Y + h * (0.007 + roll() * 0.007)); c.stroke(); }
    }
    person(c, w * 0.57, hill(0.57) + h * 0.003, h * 0.13, 26, { flip: true, sits: true });
  },
  // Cloth on the loom: the threads hang ready at the top, and the weaving has come this far.
  woven(c, w, h, roll, u) {
    sky(c, w, h, [[0, 232], [1, 206]]);
    const n = 9, gap = w / n, wide = gap * 0.82, start = h * 0.4, rows = ceil((h - start) / gap) + 1, warp = Array.from({ length: n }, () => 206 + roll() * 34), weft = Array.from({ length: rows }, () => [104, 126, 150, 172, 194, 214][floor(roll() * 6)]);
    for (let i = 1; i < rows; i++) if (abs(weft[i] - weft[i - 1]) < 20) weft[i] = weft[i] > 150 ? weft[i] - 50 : weft[i] + 48;
    const tie = (x, y, W, H, v, across) => { // a piece of band, round like a ribbon that dives under at both ends
      c.fillStyle = grey(v); c.fillRect(x, y, W, H);
      c.fillStyle = across ? fade(c, x, 0, x + W, 0, DIVE) : fade(c, 0, y, 0, y + H, DIVE); c.fillRect(x, y, W, H);
      c.fillStyle = grey(0, 0.07); for (let i = 1; i < 5; i++) across ? c.fillRect(x, y + (H * i) / 5, W, max(0.5, u * 0.7)) : c.fillRect(x + (W * i) / 5, y, max(0.5, u * 0.7), H);
    };
    for (let i = 0; i < n; i++) { // threads still waiting
      const x = i * gap + (gap - wide) / 2, g = fade(c, 0, 0, 0, start + gap, [[0, warp[i], 0.35], [0.6, warp[i], 0.8], [1, warp[i], 1]]);
      c.fillStyle = grey(60, 0.05); c.fillRect(x - u * 3, 0, wide, start + gap); c.fillStyle = grey(236); c.fillRect(x, 0, wide, start + gap); c.fillStyle = g; c.fillRect(x, 0, wide, start + gap);
      c.fillStyle = grey(0, 0.05); for (let j = 1; j < 5; j++) c.fillRect(x + (wide * j) / 5, 0, max(0.5, u * 0.7), start + gap);
    }
    c.fillStyle = grey(134); c.fillRect(0, start + gap / 2, w, h);
    for (let j = 0; j < rows; j++) for (let i = 0; i < n; i++) {
      const x = i * gap + (gap - wide) / 2, y = start + gap / 2 + j * gap + (gap - wide) / 2, over = (gap - wide) / 2 + wide * 0.02;
      if ((i + j) % 2) { tie(x, y - over, wide, wide + 2 * over, warp[i], false); } else tie(x - over, y, wide + 2 * over, wide, weft[j], true);
    }
    c.fillStyle = fade(c, 0, start + gap * 0.1, 0, start + gap * 0.62, [[0, 0, 0], [1, 0, 0.16]]); c.fillRect(0, start, w, gap * 0.6);
  },
  // Balanced, for now. Each is shaded like the hills are: dark on top, gone at the foot.
  stones(c, w, h, roll, u) {
    const line = h * 0.83; let y = line, x = w * 0.5;
    sky(c, w, h, [[0, 214], [0.5, 234], [1, 246]]);
    const back = wander(roll, [[0.9, 0.02], [2.3, 0.008]]); land(c, w, h, (t) => h * (0.7 + back(t)), 206, 240, h * 0.1);
    for (let i = 0; i < 30; i++) { const t = i / 29; c.fillStyle = grey(60, 0.02); c.beginPath(); c.ellipse(x + w * 0.02, line, w * (0.2 + t * 0.17), h * (0.004 + t * 0.014), 0, 0, TAU); c.fill(); }
    [[0.25, 0.44, 62, 206], [0.17, 0.6, 128, 232], [0.2, 0.34, 84, 214], [0.105, 0.62, 146, 238], [0.062, 0.78, 58, 196]].forEach(([wide, flat, top, foot], i) => {
      const a = w * wide * (0.94 + roll() * 0.12), b = a * flat, tilt = (roll() - 0.5) * 0.12, p = [roll() * TAU, roll() * TAU, roll() * TAU]; x += (i ? (roll() - 0.5) * 0.05 : 0) * w; const Y = y - b * 0.98;
      c.beginPath(); for (let j = 0; j <= 120; j++) { const t = (j / 120) * TAU, C = cos(t), S = sin(t), m = (abs(C) ** 2.35 + abs(S) ** 2.35) ** (-1 / 2.35) * (1 + 0.05 * sin(t + p[0]) + 0.035 * sin(2 * t + p[1]) + 0.012 * sin(5 * t + p[2])); c.lineTo(x + (C * cos(tilt) * a - S * sin(tilt) * b) * m, Y + (S * b + C * sin(tilt) * a) * m); } c.closePath();
      c.fillStyle = fade(c, x - a * 0.12, Y - b * 1.05, x + a * 0.12, Y + b * 1.05, [[0, top], [0.3, mix(top, foot, 0.45)], [0.7, mix(top, foot, 0.85)], [1, foot]]); c.fill();
      c.save(); c.clip();
      if (i === 1 || i === 2) for (const o of [0, 0.2]) { c.strokeStyle = grey(i === 1 ? 250 : 232, o ? 0.4 : 0.8); c.lineWidth = u * (o ? 1.4 : 4); c.beginPath(); c.moveTo(x - a * 1.1, Y - b * (0.3 - o)); c.bezierCurveTo(x - a * 0.4, Y + b * (0.1 + o), x + a * 0.3, Y - b * (0.35 - o), x + a * 1.1, Y + b * (0.05 + o)); c.stroke(); }
      if (i) { c.fillStyle = fade(c, 0, Y + b * 0.6, 0, Y + b, [[0, 60, 0], [1, 60, 0.22]]); c.fillRect(x - a * 1.2, Y, a * 2.4, b * 1.2); }
      c.restore(); y = Y - b * 0.95;
    });
    mist(c, w, line + h * 0.012, h * 0.035, 246, 0.75);
  },
  // A few simple shapes, cut out and let go of.
  cuts(c, w, h, roll, u) {
    sky(c, w, h, [[0, 238], [1, 222]]);
    const disc = (x, y, r) => (k) => { k.beginPath(); k.arc(x, y, r, 0, TAU); }, half = (x, y, r, d) => (k) => { k.beginPath(); k.arc(x, y, r, d, d + PI); k.closePath(); };
    const slab = (x, y, a, b, d) => (k) => { k.beginPath(); for (const [i, j] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) k.lineTo(x + (cos(d) * a * i - sin(d) * b * j) / 2, y + (sin(d) * a * i + cos(d) * b * j) / 2); k.closePath(); };
    const bow = (x, y, r, t, d, much) => (k) => { k.beginPath(); k.arc(x, y, r, d, d + much); k.arc(x, y, r - t, d + much, d, true); k.closePath(); };
    const j = (n) => (roll() - 0.5) * n;
    const all = [
      [disc(w * (0.7 + j(0.06)), h * (0.47 + j(0.02)), w * 0.17), 250], [slab(w * 0.2, h * (0.6 + j(0.02)), w * 0.62, h * 0.09, -0.12 + j(0.08)), 204], [bow(w * 0.62, h * (0.72 + j(0.01)), w * 0.36, w * 0.1, PI + j(0.2), PI), 164],
      [half(w * (0.24 + j(0.04)), h * 0.755, w * 0.23, PI + 0.06 + j(0.1)), 132], [disc(w * (0.61 + j(0.03)), h * (0.7 + j(0.01)), w * 0.1), 92], [slab(w * 0.74, h * (0.83 + j(0.01)), w * 0.8, h * 0.075, 0.07 + j(0.06)), 226],
      [half(w * (0.8 + j(0.04)), h * (0.795 + j(0.01)), w * 0.13, PI + 0.07), 176], [slab(w * 0.26, h * (0.9 + j(0.01)), w * 0.78, h * 0.11, -0.05 + j(0.05)), 166], [half(w * (0.56 + j(0.04)), h * 1.0, w * 0.26, PI + j(0.08)), 244], [bow(w * 0.12, h * 1.0, w * 0.2, w * 0.055, PI, PI), 108],
    ];
    for (const [path, v] of all) shaded(c, path, v, u, 0.028, 1.15);
    shaded(c, disc(w * (0.27 + j(0.08)), h * (0.36 + j(0.02)), w * 0.026), 96, u, 0.02);
  },
  // A wide, dry brush and three breaths: a hill, a nearer hill, the ground.
  brush(c, w, h, roll, u) {
    sky(c, w, h, [[0, 240], [1, 230]]);
    const stroke = (x0, x1, way, tall, tone) => {
      const n = 170, sway = wander(roll, [[1.3, 0.006], [3, 0.0025]]);
      for (let i = 0; i < n; i++) {
        const s = (i / (n - 1)) * 2 - 1, ink = roll(), load = 0.5 + 0.5 * sin(s * 7 + tone), end = 1 - 0.05 * s * s - (roll() ** 2) * 0.3 * (1.3 - load), start = 0.014 * s * s + roll() * 0.012; let dry = false, down = false;
        c.strokeStyle = grey(mix(tone, 228, (1 - ink) * 0.34 + 0.16 * (1 - load) + 0.1 * abs(s) ** 3)); c.lineCap = "round"; c.lineWidth = (tall / n) * (1.5 + roll() * 1.8);
        c.beginPath();
        for (let k = 0; k <= 110; k++) {
          const t = mix(start, end, k / 110), press = 0.9 + 0.1 * sin(t * 5 + 0.6), Y = (way(t) + sway(t)) * h + s * tall * 0.5 * press + sin(t * 33 + i) * u * 0.2, thin = soft((t - 0.3) / 0.7) * (1.25 - load);
          if (roll() < (dry ? 0.34 - 0.24 * thin : 0.004 + 0.13 * thin * (1.1 - ink))) dry = !dry;
          if (dry) down = false; else if (down) c.lineTo(mix(x0, x1, t), Y); else { c.moveTo(mix(x0, x1, t), Y); down = true; }
        }
        c.stroke();
      }
    };
    const top = mix(0.4, 0.5, roll());
    stroke(w * 0.1, w * 1.03, (t) => 0.6 - 0.15 * sin(PI * t ** (0.7 / (1.2 - top))) ** 1.6, h * 0.07, 172);
    stroke(w * 0.92, w * -0.03, (t) => 0.715 - 0.075 * sin(PI * t ** 0.8) ** 1.5, h * 0.095, 112);
    stroke(w * 0.07, w * 0.97, (t) => 0.86 - 0.018 * sin(PI * t), h * 0.12, 56);
    for (let i = 0; i < 14; i++) { const t = roll(); c.fillStyle = grey(70, 0.75); c.beginPath(); c.arc(w * (0.62 + t * 0.34), h * (0.935 + roll() * 0.04), u * (0.6 + roll() ** 3 * 3.6), 0, TAU); c.fill(); }
  },
  // One leaf to a square, thinning out towards the top.
  leaves(c, w, h, roll, u) {
    sky(c, w, h, [[0, 238], [1, 226]]);
    const n = 6, s = w / n, rows = ceil(h / s), off = h - rows * s, tones = [92, 118, 142, 166, 188, 206];
    for (let j = 0; j < rows; j++) for (let i = 0; i < n; i++) {
      const cy = off + (j + 0.5) * s, here = soft((cy / h - 0.24) / 0.34), a = roll(), v = tones[floor(roll() * tones.length)], turn = floor(roll() * 4), lean = (roll() - 0.5) * 0.12, r = s * 0.4;
      c.save(); c.translate((i + 0.5) * s, cy); c.rotate((turn * PI) / 2 + lean);
      const leaf = () => { c.beginPath(); c.moveTo(-r, r); c.bezierCurveTo(-r * 1.02, -r * 0.34, -r * 0.32, -r * 1.02, r, -r); c.bezierCurveTo(r * 1.02, r * 0.34, r * 0.32, r * 1.02, -r, r); c.closePath(); };
      leaf();
      if (a < here) {
        c.fillStyle = grey(mix(232, v, 0.35 + 0.65 * here)); c.fill();
        c.save(); c.clip(); c.fillStyle = grey(255, 0.16); c.beginPath(); c.moveTo(-r, r); c.lineTo(r, -r); c.lineTo(-r, -r); c.fill(); c.restore();
        c.strokeStyle = grey(236, 0.9);
      } else { c.strokeStyle = grey(200, 0.25 + 0.75 * here + 0.3 * (cy / h)); c.lineWidth = u * 1.3; c.stroke(); }
      c.lineCap = "round"; c.lineWidth = u * 1.5; c.beginPath(); c.moveTo(-r * 1.16, r * 1.16); c.quadraticCurveTo(r * 0.05, -r * 0.05 + lean * r * 2, r * 0.62, -r * 0.62); c.stroke();
      c.lineWidth = u; for (const t of [-0.42, -0.08, 0.26]) { c.beginPath(); c.moveTo(r * t, -r * t); c.lineTo(r * (t + 0.04), -r * (t + 0.42)); c.moveTo(r * t, -r * t); c.lineTo(r * (t + 0.42), -r * (t + 0.04)); c.stroke(); }
      c.restore();
    }
  },
  // Stems in the fog, near ones and far ones.
  bamboo(c, w, h, roll, u) {
    sky(c, w, h, [[0, 214], [0.5, 238], [1, 216]]);
    const stem = (x, wide, tone, lean) => {
      let y = h * 1.02, long = h * (0.1 + roll() * 0.03); const at = (Y) => x + lean * (h - Y) + sin(Y / h * 2 + x) * w * 0.006;
      while (y > -h * 0.05) {
        const top = y - long, a = at(y), b = at(top), g = c.createLinearGradient(a - wide, 0, a + wide, 0); g.addColorStop(0, grey(tone - 14)); g.addColorStop(0.35, grey(min(250, tone + 34))); g.addColorStop(1, grey(max(0, tone - 26)));
        c.fillStyle = g; c.beginPath(); c.moveTo(a - wide * 1.12, y); c.quadraticCurveTo(a - wide * 0.86, y - long * 0.12, (a + b) / 2 - wide * 0.92, y - long / 2); c.quadraticCurveTo(b - wide * 0.86, top + long * 0.12, b - wide * 1.1, top + u * 1.6); c.lineTo(b + wide * 1.1, top + u * 1.6); c.quadraticCurveTo(b + wide * 0.86, top + long * 0.12, (a + b) / 2 + wide * 0.92, y - long / 2); c.quadraticCurveTo(a + wide * 0.86, y - long * 0.12, a + wide * 1.12, y); c.closePath(); c.fill();
        c.fillStyle = grey(max(0, tone - 50)); c.beginPath(); c.ellipse(b, top + u * 0.8, wide * 1.12, max(u * 0.7, wide * 0.1), 0, 0, TAU); c.fill();
        y = top; long *= 1.03;
      }
      return at;
    };
    const spray = (x, y, size, tone, s) => { c.strokeStyle = c.fillStyle = grey(tone); c.lineCap = "round"; c.lineWidth = u * 1.6; const X = x + s * size * 0.9, Y = y - size * 0.16; c.beginPath(); c.moveTo(x, y); c.quadraticCurveTo(x + s * size * 0.5, y - size * 0.28, X, Y); c.stroke(); for (let i = 0; i < 7; i++) { const t = 0.35 + (i / 6) * 0.65; blade(c, mix(x, X, t), mix(y, Y, t) - size * 0.05 * sin(t * PI), (s > 0 ? 0 : PI) + s * (0.1 + (i % 3) * 0.42 + roll() * 0.2), size * (0.5 + roll() * 0.35), size * 0.055); } };
    for (let i = 0; i < 9; i++) stem(w * (i / 9 + roll() * 0.08), w * (0.008 + roll() * 0.006), 208, (roll() - 0.5) * 0.05);
    mist(c, w, h * 0.55, h * 0.4, 240, 0.55);
    const mid = []; for (const x of [0.07, 0.24, 0.74, 0.9]) mid.push(stem(w * (x + roll() * 0.05), w * (0.014 + roll() * 0.005), 164, (roll() - 0.5) * 0.05));
    mid.forEach((at, i) => spray(at(h * (0.5 + i * 0.07)), h * (0.5 + i * 0.07), w * 0.2, 150, i < 2 ? 1 : -1));
    mist(c, w, h * 0.72, h * 0.34, 240, 0.5);
    const a = stem(w * mix(0.12, 0.17, roll()), w * 0.031, 92, 0.012), b = stem(w * mix(0.82, 0.88, roll()), w * 0.024, 112, -0.02);
    spray(a(h * 0.56), h * 0.56, w * 0.34, 56, 1); spray(a(h * 0.77), h * 0.77, w * 0.26, 62, 1); spray(b(h * 0.66), h * 0.66, w * 0.29, 66, -1); spray(b(h * 0.42), h * 0.42, w * 0.2, 104, -1);
    mist(c, w, h * 1.0, h * 0.16, 238, 0.85);
  },
  // Somebody with even more patience.
  heron(c, w, h, roll, u) {
    const line = h * 0.62; sky(c, w, h, [[0, 178], [0.4, 214], [0.62, 240]]);
    const sx = w * mix(0.6, 0.7, roll()), sy = h * 0.47, a = wander(roll, [[1.7, 0.012], [4.6, 0.006], [23, 0.0016]]);
    orb(c, sx, sy, w * 0.12, 253, 3.4, 0.6);
    land(c, w, h, (t) => h * (0.595 + a(t)), 186, 232, h * 0.05);
    c.fillStyle = fade(c, 0, line, 0, h, [[0, 236], [0.35, 214], [1, 142]]); c.fillRect(0, line, w, h - line);
    for (let i = 0; i < 26; i++) { const t = i / 25; c.fillStyle = grey(255, 0.75 * (1 - t)); c.beginPath(); c.ellipse(sx + (roll() - 0.5) * w * 0.05, line + h * (0.012 + t * 0.2), w * (0.12 - 0.05 * t) * (0.5 + roll() * 0.6), u * (1 + t * 1.6), 0, 0, TAU); c.fill(); }
    for (let i = 0; i < 40; i++) { const d = roll(); c.fillStyle = grey(d < 0.4 ? 244 : 120, 0.22); c.beginPath(); c.ellipse(roll() * w, line + h * (0.02 + d * 0.35), w * (0.04 + roll() * 0.14), u * (0.6 + d * 1.3), 0, 0, TAU); c.fill(); }
    const bird = (tone, alpha) => {
      c.fillStyle = c.strokeStyle = grey(tone, alpha); c.lineCap = "round"; c.lineJoin = "round";
      c.fill(new Path2D("M20 66C34 48 58 46 74 58C80 63 82 70 78 76C62 88 40 88 26 92C16 95 6 98 0 104C4 90 10 78 20 66z")); // body and tail
      c.fill(new Path2D("M66 58C78 54 84 46 80 36C76 26 70 20 76 10C79 4 88 3 93 8L124 17L92 16C86 15 84 18 86 24C90 34 96 46 88 60C84 68 76 74 70 74z")); // neck and beak
      c.lineWidth = 2.2; c.stroke(new Path2D("M80 8C70 2 62 4 54 2"));
      c.lineWidth = 2.6; c.stroke(new Path2D("M48 84L50 120L46 160M62 80L70 100L58 118"));
    };
    const k = (h * 0.24) / 160, X = w * mix(0.26, 0.34, roll()), Y = h * 0.83;
    c.save(); c.translate(X, Y); c.scale(k, -k * 0.8); c.translate(-46, -158); bird(70, 0.3); c.restore();
    for (let i = 0; i < 12; i++) { c.fillStyle = grey(206, 0.6); c.beginPath(); c.ellipse(X + (roll() - 0.3) * w * 0.2, Y + h * (0.02 + roll() * 0.14), w * (0.03 + roll() * 0.08), u * 1.4, 0, 0, TAU); c.fill(); }
    c.save(); c.translate(X, Y); c.scale(k, k); c.translate(-46, -158); bird(40, 1); c.restore();
    c.strokeStyle = grey(236, 0.8); c.lineWidth = u * 1.2; for (const r of [1, 1.8]) { c.beginPath(); c.ellipse(X, Y, w * 0.03 * r, w * 0.007 * r, 0, 0, TAU); c.stroke(); }
    // Reeds, close by.
    for (let i = 0; i < 44; i++) {
      const t = roll(), x = w * (0.7 + t * 0.34), tall = h * (0.1 + roll() * 0.2) * (0.5 + t * 0.6), lean = -0.05 - roll() * 0.28, tone = 40 + roll() * 40; c.fillStyle = grey(tone);
      blade(c, x, h * 1.01, -PI / 2 + lean, tall, u * (2 + roll() * 2.4), 0.02 + roll() * 0.08);
      if (i % 9 === 0) { c.strokeStyle = grey(tone); c.lineWidth = u * 1.6; const T = tall * 1.3; c.beginPath(); c.moveTo(x, h * 1.01); c.quadraticCurveTo(x, h - T * 0.6, x - T * 0.09, h - T); c.stroke(); c.lineWidth = u * 7; c.lineCap = "round"; c.beginPath(); c.moveTo(x - T * 0.09, h - T); c.lineTo(x - T * 0.075, h - T + h * 0.036); c.stroke(); }
    }
  },
};

for (const [id, theme, dark] of [["doodles", "all"], ["chalk", "all", true], ["snacks", "snacks"], ["outside", "outside"], ["space", "night", true]]) draws[id] = (c, w, h, roll, u, seed) => page(c, w, h, theme, seed, roll, dark, (tall, tone, flip) => person(c, 0, 0, tall, tone, { flip }));

// Pen on white paper. These bring a lot of drawings along, so they're fetched only by someone who looks at them.
export async function pens() {
  const { sketches } = await import("./pen.js");
  for (const [id, page] of [["pen", "everything"], ...["people", "faces", "animals", "garden", "kitchen", "house", "odd"].map((p) => ["pen-" + p, p])]) draws[id] = (c, w, h, roll, u, seed) => sketches(c, w, h, page, seed, roll);
}

// Paint one over the whole canvas. An id nobody knows gives the first.
export function draw(c, w, h, id, seed = 1) {
  c.save();
  c.globalAlpha = 1; c.lineJoin = "round"; c.lineCap = "butt";
  const found = (draws[id] ?? draws.ridge)(c, w, h, dice(1 + (abs(floor(seed)) % 1e6)), w / 632, seed);
  c.restore();
  return found;
}
