// The browser's Kindle, without a browser: every page in every look at every hour, then a robot
// that taps, holds and swipes wherever it likes. Anything Tindle trips over fails the test.
import assert from "node:assert/strict";
import { demo } from "../public/kindle/demo.js";
import { Bitmap, koreader } from "../public/kindle/koreader.js";
import { Ptr, clock, toLua } from "../public/kindle/lua.js";
import { code, files, lookCode, looks } from "../public/kindle/tindle.js";

// On the Kindle, Tindle draws straight into memory, and one step outside a picture can bring everything
// down much later. Here every step outside, even into the next row, is an error on the spot.
const outside = (p, k) => { const i = p.o + Math.trunc(k), wide = p.a.wide; if (!(i >= 0 && i < p.a.length) || (wide && Math.floor(i / wide) !== Math.floor(p.o / wide))) throw new Error(`outside the picture: ${k} from ${p.o}, of ${wide ? wide + " wide, " : ""}${p.a.length}`); };
const pixels = Object.getPrototypeOf(new Bitmap(1, 1).getPixelP(new Bitmap(1, 1), 0, 0));
for (const proto of [Ptr.prototype, pixels]) { const at = proto.at; proto.at = function (k) { outside(this, k); return at.call(this, k); }; }
Ptr.prototype.write = function (k, v) { outside(this, k); this.a[this.o + Math.trunc(k)] = v; };

assert.throws(() => new Bitmap(4, 4).getPixelP(new Bitmap(4, 4), 0, 1).at(4), /outside/, "the check itself works");

const W = Number(process.env.WIDE ?? 632), H = Math.round((W * 1696) / 1272), later = []; let time = 0;
const step = (ms) => { time += ms; for (;;) { later.sort((a, b) => a.at - b.at || a.n - b.n); if (!later.length || later[0].at > time) return; later.shift().f(); } };
let n = 0, shown = 0, open = [], closed = 0; const trouble = [];
const d = demo(), glyph = (px) => { const w = Math.max(2, Math.round(px * 0.5)), h = Math.ceil(px * 1.6); return { w, h, left: 1, base: Math.ceil(px * 1.15), a: new Uint8Array(w * h).fill(90) }; };
const k = koreader({
  ...d, W, H, code, lookCode, sync: () => d.sync(k),
  files: new Map([...Object.entries(files).map(([name, data]) => ["/tindle/app/" + name, { data, at: 1 }]), ...Object.entries(d.files)]),
  draw: { width: (s, _f, px) => s.length * px * 0.5, letters: (_s, _f, px) => glyph(px), svg: (_n, h) => ({ w: h, h, d: new Uint8ClampedArray(h * h * 4).fill(120) }), picture: () => null, manga() {} },
  later: (f, ms) => { const t = { f, at: time + ms, n: n++ }; later.push(t); return t; }, never: (t) => { const i = later.indexOf(t); if (i >= 0) later.splice(i, 1); },
  show: () => { shown++; }, light() {}, dialog: (x, close) => { open.push({ x, close }); return () => { closed++; open = open.filter((o) => o.x !== x); }; }, restart: () => k.start(), say() {}, trouble: (e) => trouble.push(String(e?.stack ?? e).slice(0, 700)),
});
const quiet = console.error; console.error = (...a) => { trouble.push(a.join(" ").slice(0, 700)); };
const fine = (where) => { const p = k.page(); if (p?.broken) trouble.push("broken page"); if (trouble.length) { quiet(where, "\n" + trouble.join("\n")); process.exit(1); } };

k.start(); step(3000); fine("start"); assert.ok(shown > 0, "something is on the screen");
for (const look of looks) {
  k.look(look.id); step(500);
  for (const hour of [2, 6, 12, 18]) {
    const now = new Date(); clock.offset = new Date(now.getFullYear(), now.getMonth(), now.getDate(), hour, 5) - now;
    for (const page of ["home", "shelves", "habits", "words", "sudoku", "focus", "music", "claude", "more", "pace"]) { k.go(page); step(400); fine(`${page}, ${look.id}, ${hour}:00`); }
    k.sleep(); step(200); fine(`asleep, ${look.id}`); k.wake(); step(200);
  }
  const tones = new Set(k.screen.d); assert.ok(tones.size > 4 || look.id === "quilt", look.id + " has more than black and white");
}
clock.offset = 0;
for (const what of ["calendar", "reading", "screen", "features", "wireless", "storage", "system", "power"]) { k.go("setup", { what }); step(900); fine("setup, " + what); }
k.change((kinds) => kinds.raw("t").put("new", toLua({ id: "new", text: "From the website", kind: "todo", day: new Date().toISOString().slice(0, 10), at: 1 }))); step(300); fine("a change from outside");
k.go("shelves"); k.syncNow(); step(6000); fine("a sync");

let seed = Number(process.env.SEED ?? 7); const roll = () => (seed = (seed * 48271) % 2147483647) / 2147483647, seen = new Set(), until = Date.now() + 1000 * Number(process.env.SECONDS ?? 12);
let taps = 0;
for (; Date.now() < until || taps < 300; taps++) {
  if (open.length && roll() < 0.8) { const { x, close } = open.at(-1), b = x.buttons?.[Math.floor(roll() * (x.buttons.length || 1))]; if (x.fields) x.values = () => x.fields.map((f) => (roll() < 0.5 ? f.text ?? "" : "Water the cat")); if (b) { if (!b[3]) close(); b[1]?.(); } else close(); }
  else {
    const hits = k.hits(), h = hits[Math.floor(roll() * hits.length)], r = roll();
    const [x, y] = h && r < 0.75 ? [h.x + roll() * h.w, h.y + roll() * h.h] : [roll() * W, roll() * H];
    if (r < 0.86) k.gesture("tap", x, y); else if (r < 0.92) k.gesture("hold", x, y); else if (r < 0.985) k.gesture("swipe", x, y, ["north", "south", "east", "west"][Math.floor(roll() * 4)]); else if (r < 0.993) k.sleep(); else k.look(looks[Math.floor(roll() * looks.length)].id);
  }
  step(60 + roll() * 900); const p = k.page()?.place; if (p) seen.add(p); fine(`robot, tap ${taps}, on ${p}`);
}
console.error = quiet;
assert.ok(seen.size >= 6, "the robot got around: " + [...seen]);
console.log(`browser Kindle good: ${looks.length} looks, ${taps} robot taps over ${[...seen].join(", ")}`);
process.exit(0);
