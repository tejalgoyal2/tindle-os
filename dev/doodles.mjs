// Turns pencil icons from Matita (https://github.com/matita-dev/icons, MIT) into doodles for Tindle OS: the lines as
// its hand draws them, and the outline of the whole thing, so a doodle can cover what's behind it and be shaded.
//   node dev/doodles.mjs FOLDER     FOLDER is a copy of that project
// Writes website/public/doodle-set.js (for the wallpapers) and the drawings of the looks that use them.
import { readFileSync, writeFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { resolve } from "node:path";

const from = process.argv[2];
if (!from) { console.error("node dev/doodles.mjs FOLDER"); process.exit(1); }
const { drawIcon } = await import(pathToFileURL(resolve(from, "src/sketchify.js")));
const notice = readFileSync(resolve(from, "LICENSE"), "utf8").trim();
const lists = JSON.parse(readFileSync(new URL("./doodles.json", import.meta.url), "utf8"));
const n = (v) => String(Math.round(v * 100) / 100);

// A path as points. The icons only use M, L, Q, C and Z, and l for a dot.
function points(d) {
  const out = []; let line, x = 0, y = 0;
  for (const [, c, rest] of d.matchAll(/([a-zA-Z])([^a-zA-Z]*)/g)) {
    const v = (rest.match(/-?\d*\.?\d+(?:e-?\d+)?/g) ?? []).map(Number);
    if (c === "M") { line = [[(x = v[0]), (y = v[1])]]; out.push(line); for (let i = 2; i < v.length; i += 2) line.push([(x = v[i]), (y = v[i + 1])]); }
    else if (c === "L") for (let i = 0; i < v.length; i += 2) line.push([(x = v[i]), (y = v[i + 1])]);
    else if (c === "l") for (let i = 0; i < v.length; i += 2) line.push([(x += v[i]), (y += v[i + 1])]);
    else if (c === "Q") for (let i = 0; i < v.length; i += 4) { const [a, b, e, f] = v.slice(i, i + 4), X = x, Y = y; for (let s = 1; s <= 10; s++) { const t = s / 10, u = 1 - t; line.push([u * u * X + 2 * u * t * a + t * t * e, u * u * Y + 2 * u * t * b + t * t * f]); } x = e; y = f; }
    else if (c === "C") for (let i = 0; i < v.length; i += 6) { const [a, b, e, f, g, h] = v.slice(i, i + 6), X = x, Y = y; for (let s = 1; s <= 12; s++) { const t = s / 12, u = 1 - t; line.push([u ** 3 * X + 3 * u * u * t * a + 3 * u * t * t * e + t ** 3 * g, u ** 3 * Y + 3 * u * u * t * b + 3 * u * t * t * f + t ** 3 * h]); } x = g; y = h; }
    else if (/z/i.test(c)) line.push(line[0]);
    else throw new Error("a path with " + c);
  }
  return out;
}

// Everything the lines go around: paint them on a grid, let the outside in, and walk along what stays dry.
const G = 8, SIDE = 32 * G; // eight cells to a unit, four units of air on every side
function outline(paths, wide) {
  const ink = new Uint8Array(SIDE * SIDE), r = wide / 2 * G;
  for (const { d, w } of paths) for (const line of points(d)) for (let i = 0; i < line.length; i++) {
    const [x0, y0] = line[Math.max(0, i - 1)], [x1, y1] = line[i], steps = Math.max(1, Math.ceil(Math.hypot(x1 - x0, y1 - y0) * G)), R = r * w;
    for (let s = 0; s <= steps; s++) {
      const X = (x0 + (x1 - x0) * s / steps + 4) * G, Y = (y0 + (y1 - y0) * s / steps + 4) * G;
      for (let y = Math.floor(Y - R); y <= Y + R; y++) for (let x = Math.floor(X - R); x <= X + R; x++) if (x >= 0 && y >= 0 && x < SIDE && y < SIDE && (x + 0.5 - X) ** 2 + (y + 0.5 - Y) ** 2 <= R * R) ink[y * SIDE + x] = 1;
    }
  }
  // A gap where two pencil lines don't quite meet is still closed: grow, flood, shrink back.
  const grow = (a, k, v) => { let b = a; for (let i = 0; i < k; i++) { const c = b.slice(); for (let y = 1; y < SIDE - 1; y++) for (let x = 1; x < SIDE - 1; x++) { const at = y * SIDE + x; if (b[at] !== v && (b[at - 1] === v || b[at + 1] === v || b[at - SIDE] === v || b[at + SIDE] === v)) c[at] = v; } b = c; } return b; };
  const thick = grow(ink, 3, 1), out = new Uint8Array(SIDE * SIDE), stack = [0];
  while (stack.length) { const at = stack.pop(); if (out[at] || thick[at]) continue; out[at] = 1; const x = at % SIDE, y = (at - x) / SIDE; if (x) stack.push(at - 1); if (x < SIDE - 1) stack.push(at + 1); if (y) stack.push(at - SIDE); if (y < SIDE - 1) stack.push(at + SIDE); }
  const body = grow(out.map((v) => 1 - v), 4, 0);
  for (let i = 0; i < ink.length; i++) if (ink[i]) body[i] = 1;
  // Walk every edge between inside and outside.
  const next = new Map(), at = (x, y) => x >= 0 && y >= 0 && x < SIDE && y < SIDE && body[y * SIDE + x], key = (x, y) => y * 1000 + x, put = (a, b, c, d) => { const k = key(a, b); next.set(k, [...(next.get(k) ?? []), [c, d]]); };
  for (let y = 0; y < SIDE; y++) for (let x = 0; x < SIDE; x++) if (at(x, y)) { if (!at(x, y - 1)) put(x, y, x + 1, y); if (!at(x + 1, y)) put(x + 1, y, x + 1, y + 1); if (!at(x, y + 1)) put(x + 1, y + 1, x, y + 1); if (!at(x - 1, y)) put(x, y + 1, x, y); }
  const loops = [];
  while (next.size) {
    const k = next.keys().next().value; let p = [k % 1000, Math.floor(k / 1000)]; const loop = [];
    for (;;) { const c = next.get(key(...p)); if (!c) break; loop.push(p); const q = c.pop(); if (!c.length) next.delete(key(...p)); p = q; }
    const area = Math.abs(loop.reduce((s, a, i) => { const b = loop[(i + 1) % loop.length]; return s + a[0] * b[1] - b[0] * a[1]; }, 0)) / 2;
    if (area > 1.2 * G * G) loops.push(loop);
  }
  // Fewer points, no stairs.
  const thin = (p, e) => { if (p.length < 3) return p; const [a, b] = [p[0], p.at(-1)], L = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; let far = 0, m = 0; for (let i = 1; i < p.length - 1; i++) { const d = L === 1 && a[0] === b[0] ? Math.hypot(p[i][0] - a[0], p[i][1] - a[1]) : Math.abs((b[0] - a[0]) * (a[1] - p[i][1]) - (a[0] - p[i][0]) * (b[1] - a[1])) / L; if (d > far) [far, m] = [d, i]; } return far > e ? [...thin(p.slice(0, m + 1), e).slice(0, -1), ...thin(p.slice(m), e)] : [a, b]; };
  return loops.map((l) => { const h = Math.floor(l.length / 2), p = [...thin(l.slice(0, h + 1), 0.9).slice(0, -1), ...thin([...l.slice(h), l[0]], 0.9).slice(0, -1)]; return "M" + p.map(([x, y]) => n(x / G - 4) + " " + n(y / G - 4)).join("L") + "Z"; }).join("");
}

function doodle(name, seed = 0) {
  const { ink, dot } = drawIcon(name, { seed }), lines = ink.map(([d, w]) => ({ d, w }));
  if (dot) lines.push({ d: dot, w: 1.55 });
  return { lines, body: outline(lines, 1.6) };
}

const all = [...new Set(Object.values(lists.walls).flatMap((s) => s.split(" ")))], set = {};
for (const name of all) { const { lines, body } = doodle(name); set[name] = [body, ...lines.map(({ d, w }) => [d, w])]; }
writeFileSync(new URL("../website/public/doodle-set.js", import.meta.url), `/* Written by dev/doodles.mjs. The drawings come from Matita, https://github.com/matita-dev/icons:\n\n${notice}\n*/\n// name: [outline of the whole, [line, how thick], ...], on a square of 24\nexport const doodles = {\n${Object.entries(set).map(([k, v]) => `${JSON.stringify(k)}:${JSON.stringify(v)}`).join(",\n")}\n};\nexport const themes = ${JSON.stringify(lists.walls, null, 1)};\n`);

// In a look's drawing, black is the tone asked for and white the light one. Two units of air, so nothing is cut off.
for (const [look, names] of Object.entries(lists.looks)) for (const name of names.split(" ")) {
  const { lines, body } = doodle(name, 1);
  writeFileSync(new URL(`../looks/${look}/${name}.svg`, import.meta.url), `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-1 -1 26 26" width="26" height="26"><path d="${body}" fill="#fff"/><g fill="none" stroke="#000" stroke-linecap="round" stroke-linejoin="round">${lines.map(({ d, w }) => `<path d="${d}" stroke-width="${n(1.5 * w)}"/>`).join("")}</g></svg>\n`);
}
console.log(all.length + " doodles");
