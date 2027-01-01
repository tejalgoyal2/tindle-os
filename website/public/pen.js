// Pages of a sketchbook: black pen on white paper, no greys, made to be looked at and copied. The drawings come from
// people who gave them away (see pen-set.js); this lays out a page and inks it.
import set from "./pen-set.js";

const { PI, abs, ceil, floor, hypot, max, min, round } = Math;
const INK = "#000", PAPER = "#fff";

// Steps from point to point, the way source maps write them.
const LETTERS = new Map([..."ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"].map((c, i) => [c, i]));
function points(text) {
  const out = []; let n = 0, shift = 0, at = [0, 0], i = 0;
  for (const c of text) {
    const v = LETTERS.get(c); n |= (v & 31) << shift;
    if (v & 32) { shift += 5; continue; }
    at[i] += n & 1 ? -(n >> 1) : n >> 1; n = shift = 0;
    if (i) out.push([at[0], at[1]]);
    i ^= 1;
  }
  return out;
}
const lines = (text, x = 0, y = 0) => text.split(" ").filter(Boolean).map((part) => ({ kind: part[0], rings: part.slice(1).split(",").map((r) => points(r).map(([a, b]) => [a + x, b + y])) }));
function whole(parts) {
  const box = [1e9, 1e9, -1e9, -1e9];
  for (const { rings } of parts) for (const r of rings) for (const [x, y] of r) { box[0] = min(box[0], x); box[1] = min(box[1], y); box[2] = max(box[2], x); box[3] = max(box[3], y); }
  return { parts, box };
}
const known = new Map();
const once = (key, make) => { if (!known.has(key)) known.set(key, whole(make())); return known.get(key); };

// Somebody who never was: a head of hair, a face and something to wear.
const pick = (o, roll) => { const k = Object.keys(o); return k[floor(roll() * k.length)]; };
const HEAD = [225, 0], FACE = [384, 186];
function character(roll) {
  const { hair, face, bust } = set.parts, h = pick(hair, roll), f = pick(face, roll), b = roll() < 0.72 ? pick(bust, roll) : null;
  return whole([...(b ? lines(bust[b]) : []), ...lines(hair[h], ...HEAD), ...lines(face[f], ...FACE)]);
}

// A pen stroke: it wanders less than the hand that made it, leans in after the start and lifts off at the end.
function stroke(c, pts, k, X, Y, pen) {
  let p = pts;
  for (let n = 0; n < 2 && p.length > 2; n++) { const q = [p[0]]; for (let i = 0; i + 1 < p.length; i++) { const [a, b] = [p[i], p[i + 1]]; if (i) q.push([a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25]); if (i + 2 < p.length) q.push([a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75]); } q.push(p.at(-1)); p = q; }
  const far = [0]; for (let i = 1; i < p.length; i++) far.push(far[i - 1] + hypot(p[i][0] - p[i - 1][0], p[i][1] - p[i - 1][1]) * k);
  const all = far.at(-1);
  for (let i = 1; i < p.length; i++) {
    const at = (far[i] + far[i - 1]) / 2, lift = min(1, 0.62 + 0.38 * min(at / (pen * 2.5), (all - at) / (pen * 4)));
    c.lineWidth = pen * (all < pen * 3 ? 1 : max(0.5, lift)); c.beginPath(); c.moveTo(X + p[i - 1][0] * k, Y + p[i - 1][1] * k); c.lineTo(X + p[i][0] * k, Y + p[i][1] * k); c.stroke();
  }
}
function put(c, d, x, y, size, pen) {
  const [l, t, r, b] = d.box, k = size / max(r - l, b - t), X = x - (l + r) / 2 * k, Y = y - (t + b) / 2 * k;
  for (const { kind, rings } of d.parts) {
    if (kind === "s") { c.strokeStyle = INK; for (const p of rings) stroke(c, p, k, X, Y, pen); continue; }
    c.fillStyle = kind === "w" ? PAPER : INK; c.beginPath();
    for (const p of rings) { p.forEach(([a, e], i) => (i ? c.lineTo(X + a * k, Y + e * k) : c.moveTo(X + a * k, Y + e * k))); c.closePath(); }
    c.fill("evenodd");
  }
}

// What goes on a page, in the order it's put down: what, how big on a page 283 tall, and how many at most.
const PAGES = {
  everything: [["people", 100, 1], ["people", 80, 1], ["face", 62, 2], ["animals", 46, 4], ["odd", 44, 3], ["garden", 42, 3], ["house", 42, 3], ["kitchen", 38, 3], ["*", 36, 10], ["*", 29, 16], ["*", 23, 30]],
  people: [["people", 104, 3], ["people", 88, 4], ["people", 74, 5], ["people", 60, 6], ["people", 46, 8]],
  faces: [["face", 82, 3], ["face", 68, 5], ["face", 56, 8], ["face", 45, 12], ["face", 35, 20]],
  animals: [["animals", 54, 5], ["animals", 46, 10], ["animals", 38, 16], ["animals", 31, 24], ["animals", 25, 30]],
  garden: [["garden", 54, 5], ["garden", 45, 10], ["garden", 37, 16], ["garden", 30, 24], ["garden", 24, 30]],
  kitchen: [["kitchen", 50, 5], ["kitchen", 42, 10], ["kitchen", 35, 16], ["kitchen", 29, 24], ["kitchen", 23, 30]],
  house: [["house", 52, 5], ["house", 44, 10], ["house", 36, 16], ["house", 29, 24], ["house", 23, 30]],
  odd: [["odd", 56, 5], ["odd", 46, 10], ["odd", 37, 16], ["odd", 30, 24], ["odd", 24, 30]],
};
const THINGS = Object.keys(set.things);
const shuffled = (list, roll) => list.map((x) => [roll(), x]).sort((a, b) => a[0] - b[0]).map((x) => x[1]);
// Every kind of thing has its turn before one comes again, and then it's another drawing of it. What found no room
// goes back under the pile.
function dealer(roll) {
  const decks = new Map(), used = new Set();
  const next = (key, list) => { if (!decks.get(key)?.length) decks.set(key, shuffled(list, roll)); return decks.get(key).pop(); };
  const one = (key, list) => { const left = list.map((_, i) => i).filter((i) => !used.has(key + i)); return next(key, left.length ? left : list.map((_, i) => i)); };
  return (what) => {
    if (what === "face") return { d: character(roll), placed() {}, back() {} };
    const theme = what === "*" ? next("*", THINGS) : what, kind = theme === "people" ? "" : next(theme, Object.keys(set.things[theme])), list = theme === "people" ? set.people : set.things[theme][kind], key = theme + "/" + kind, i = one(key, list);
    return { d: once(key + i, () => lines(list[i])), placed: () => used.add(key + i), back: () => { decks.get(key).unshift(i); if (kind) decks.get(theme).unshift(kind); } };
  };
}

const TALL = 283, AIR = 3;
const kept = new Map();
function layout(page, seed, roll, wide) {
  const key = [page, seed, wide].join();
  if (kept.has(key)) return kept.get(key);
  const taken = new Uint8Array(wide * TALL), out = [], from = dealer(roll), more = wide / 212;
  // The squares it covers: in every row from its first line to its last, so nothing ends up inside anything.
  const covers = (d, size) => {
    const [l, t, r, b] = d.box, k = size / max(r - l, b - t), rows = new Map(), mx = (l + r) / 2, my = (t + b) / 2;
    for (const { rings } of d.parts) for (const p of rings) {
      let was = null;
      for (const [x, y] of p) { const X = (x - mx) * k, Y = (y - my) * k, n = was ? max(1, ceil(hypot(X - was[0], Y - was[1]))) : 1; for (let i = 1; i <= n; i++) { const px = was ? was[0] + (X - was[0]) * i / n : X, py = round(was ? was[1] + (Y - was[1]) * i / n : Y), row = rows.get(py); if (row) { row[0] = min(row[0], px); row[1] = max(row[1], px); } else rows.set(py, [px, px]); } was = [X, Y]; }
    }
    return [...rows].map(([y, [a, z]]) => [y, floor(a), ceil(z) + 1]);
  };
  const free = (rows, x, y) => { for (const [r, a, z] of rows) { const Y = y + r; if (Y < 4 || Y >= TALL - 4 || x + a < 4 || x + z > wide - 4) return false; for (let X = x + a; X < x + z; X++) if (taken[Y * wide + X]) return false; } return true; };
  const take = (rows, x, y) => { for (const [r, a, z] of rows) for (let Y = max(0, ceil(y + r - AIR)); Y <= min(TALL - 1, y + r + AIR); Y++) taken.fill(1, Y * wide + max(0, floor(x + a - AIR)), Y * wide + min(wide, ceil(x + z + AIR))); };
  for (const [what, size, most] of PAGES[page]) for (let n = 0, tries = 0; n < ceil(most * more) && tries < most * more * 4 + 6; tries++) {
    const { d, placed, back } = from(what), s = size * (0.93 + roll() * 0.14), rows = covers(d, s);
    let j = 0;
    for (; j < 120; j++) { const x = floor(roll() * wide), y = floor(roll() * TALL); if (free(rows, x, y)) { take(rows, x, y); out.push({ d, x, y, size: s }); placed(); n++; break; } }
    if (j === 120) back();
  }
  kept.set(key, out);
  if (kept.size > 12) kept.delete(kept.keys().next().value);
  return out;
}

export function sketches(c, w, h, page, seed, roll) {
  const wide = round(TALL * w / h), k = h / TALL, pen = w / 1272 * 6;
  for (let i = 0; i < page.length + page.charCodeAt(0) % 7; i++) roll(); // so the same number isn't the same page everywhere
  c.fillStyle = PAPER; c.fillRect(0, 0, w, h); c.lineCap = c.lineJoin = "round";
  for (const { d, x, y, size } of layout(page, seed, roll, wide)) put(c, d, x * k, y * k, size * k, pen * min(1.1, max(0.68, size / 46)));
}
