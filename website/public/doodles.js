// A page full of doodles. The big ones go down first and the rest find a place between them, wherever there's still
// room for their own outline, until nothing fits any more. The drawings are Matita's (see doodle-set.js).
import { doodles, themes } from "./doodle-set.js";

const { PI, abs, ceil, cos, floor, max, min, round, sin } = Math, TAU = 2 * PI;
const grey = (v) => `rgb(${round(v)} ${round(v)} ${round(v)})`;
// The page is 283 squares tall, to see what's taken, and as many wide as its shape asks for.
const B = 283, across = (w, h) => round(B * w / h);
const shape = {};
const outline = (name) => (shape[name] ??= doodles[name][0].split("M").filter(Boolean).map((l) => l.replace("Z", "").split("L").map((p) => { const [x, y] = p.split(" "); return [x - 12, y - 12]; })));

// The squares a doodle covers, `size` squares wide and turned by `turn`: rows of [y, from, to].
function covers(name, size, turn) {
  const k = size / 24, c = cos(turn) * k, s = sin(turn) * k, loops = outline(name).map((l) => l.map(([x, y]) => [x * c - y * s, x * s + y * c])), rows = [], reach = ceil(size * 0.8);
  for (let y = -reach; y <= reach; y++) {
    const at = [];
    for (const l of loops) for (let i = 0; i < l.length; i++) { const p = l[i], q = l[(i + 1) % l.length]; if ((p[1] <= y + 0.5) !== (q[1] <= y + 0.5)) at.push(p[0] + (y + 0.5 - p[1]) / (q[1] - p[1]) * (q[0] - p[0])); }
    at.sort((a, b) => a - b);
    for (let i = 0; i + 1 < at.length; i += 2) rows.push([y, floor(at[i]), ceil(at[i + 1])]);
  }
  return rows;
}

const kept = new Map();
function layout(theme, seed, roll, A) {
  const key = [theme, seed, A].join();
  if (kept.has(key)) return kept.get(key);
  const taken = new Uint8Array(A * B), out = [];
  const free = (rows, x, y) => { let seen = 0; for (const [r, from, to] of rows) { const Y = y + r; if (Y < 0 || Y >= B) continue; for (let X = max(0, x + from); X < min(A, x + to); X++) { if (taken[Y * A + X]) return false; seen++; } } return seen > 0; };
  const take = (rows, x, y, air) => { for (const [r, from, to] of rows) for (let Y = max(0, y + r - air); Y <= min(B - 1, y + r + air); Y++) taken.fill(1, Y * A + min(A, max(0, x + from - air)), Y * A + min(A, max(0, x + to + air))); };
  // The walker goes in before anybody else, so there's always one to look for.
  const hide = { walker: true, x: floor(A * (0.12 + roll() * 0.76)), y: floor(B * (0.3 + roll() * 0.55)), size: 30, turn: (roll() - 0.5) * 0.3, flip: roll() < 0.5 };
  take(Array.from({ length: 34 }, (_, i) => [i - 17, -11, 12]), hide.x, hide.y, 2); out.push(hide);
  let deck = [];
  const names = themes[theme].split(" "), next = () => { if (!deck.length) deck = names.map((n) => [roll(), n]).sort((a, b) => a[0] - b[0]).map((n) => n[1]); return deck.pop(); };
  const lots = (names.length > 40 ? 1 : 0.8) * A / 212, more = A / 212; // fewer to choose from: the same one comes back less
  for (const [size, tries, most] of [[62, 60, 4 * more], [48, 160, 9 * lots], [38, 260, 999], [30, 420, 999], [23, 700, 999], [17, 1100, 999]]) for (let i = 0, n = 0; i < tries * more && n < most; i++) {
    const name = next(), turn = (roll() - 0.5) * 0.9, rows = covers(name, size * (0.92 + roll() * 0.16), turn);
    let put = false;
    for (let j = 0; j < 14 && !put; j++) {
      const x = floor(roll() * A), y = floor(roll() * B);
      if (!free(rows, x, y)) continue;
      take(rows, x, y, 3); out.push({ name, x, y, size, turn, tone: roll() }); put = true; n++;
    }
    if (!put) deck.unshift(name);
  }
  // What's left is for the small things a pen does by itself.
  for (const r of [5, 3.5, 2.5]) for (let i = 0; i < 2600 * more; i++) {
    const x = floor(roll() * A), y = floor(roll() * B), R = ceil(r), rows = Array.from({ length: 2 * R + 1 }, (_, j) => [j - R, -R, R + 1]);
    if (free(rows, x, y)) { take(rows, x, y, 3); out.push({ mark: floor(roll() * 6), x, y, r, turn: roll() * TAU }); }
  }
  kept.set(key, out);
  if (kept.size > 12) kept.delete(kept.keys().next().value);
  return out;
}

function mark(c, kind, r) {
  c.beginPath();
  if (kind === 0) { c.moveTo(-r, 0); c.lineTo(r, 0); c.moveTo(0, -r); c.lineTo(0, r); }
  else if (kind === 1) { c.ellipse(0, 0, r * 0.75, r * 0.68, 0, 0.3, TAU + 0.1); }
  else if (kind === 2) { c.moveTo(-r, r * 0.3); c.quadraticCurveTo(-r * 0.5, -r, 0, 0); c.quadraticCurveTo(r * 0.5, r, r, -r * 0.3); }
  else if (kind === 3) { for (let i = 0; i < 3; i++) { const a = i * PI / 3; c.moveTo(-r * cos(a), -r * sin(a)); c.lineTo(r * cos(a), r * sin(a)); } }
  else { const d = kind === 4 ? r * 0.35 : r * 0.24; c.ellipse(0, 0, d, d, 0, 0, TAU); c.fill(); return; }
  c.stroke();
}

// `dark` turns the page over: chalk on black. `walker(tall, tone, flip)` draws the traveller, standing at 0, 0.
export function page(c, w, h, theme, seed, roll, dark, walker) {
  const A = across(w, h), ink = dark ? 255 : 17, paper = dark ? 17 : 255, k = w / A, shades = dark ? [51, 68, 85] : [221, 204, 187], path = page.paths ??= {};
  c.fillStyle = grey(paper); c.fillRect(0, 0, w, h);
  c.lineCap = c.lineJoin = "round";
  const all = layout(theme, seed, roll, A);
  for (const d of all) {
    c.save(); c.translate(d.x * k, d.y * h / B); c.rotate(d.turn);
    c.strokeStyle = c.fillStyle = grey(ink);
    if (d.walker) { c.translate(0, d.size / 2 * k); walker(d.size * k, ink, d.flip); }
    else if (d.name) {
      const s = d.size / 24 * k, [body, ...lines] = (path[d.name] ??= doodles[d.name].map((l, i) => (i ? [new Path2D(l[0]), l[1]] : new Path2D(l)))), full = d.tone > 0.86; // now and then one is all ink
      c.scale(s, s); c.translate(-12, -12);
      if (full) { c.fill(body); c.lineWidth = 0.9; c.stroke(body); c.strokeStyle = grey(paper); }
      else if (d.tone > 0.2) { c.save(); c.translate(0.9, 0.8); c.fillStyle = grey(shades[floor(d.tone * 97) % 3]); c.fill(body); c.restore(); }
      const pen = min(1.75, max(1.05, 55 / d.size)) * (full ? 0.72 : 1); // the same pen for big and small, more or less
      for (const [line, thick] of lines) { c.lineWidth = pen * thick; c.stroke(line); }
    } else { c.lineWidth = 1.05 * k; mark(c, d.mark, d.r * k); }
    c.restore();
  }
  const { x, y, size } = all[0]; // where the walker is hiding, for who asks
  return { x: x * k, y: y * h / B, r: size / 2 * k };
}
