// The browser's Kindle, without a browser: every page in every look at every hour, then a robot
// that taps, holds and swipes wherever it likes. Anything Tindle trips over fails the test.
// It runs in four parts next to each other; PART=reading runs only that one.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import { demo } from "../public/kindle/demo.js";
import { Bitmap, koreader } from "../public/kindle/koreader.js";
import { Host, Multi, Ptr, all, clock, first, get, toLua } from "../public/kindle/lua.js";
import { code, files, lookCode, looks } from "../public/kindle/tindle.js";

const PARTS = ["pages", "more pages", "reading", "robot"], part = process.env.PART;
if (!part) {
  const all = await Promise.all(PARTS.map((name) => new Promise((done) => { const run = spawn(process.execPath, [fileURLToPath(import.meta.url)], { env: { ...process.env, PART: name }, stdio: "inherit" }); run.on("exit", (code) => done(code)); })));
  process.exit(all.some((code) => code !== 0) ? 1 : 0);
}

// On the Kindle, Tindle draws straight into memory, and one step outside a picture can bring everything
// down much later. Here every step outside, even into the next row, is an error on the spot.
const outside = (p, k) => { const i = p.o + Math.trunc(k), wide = p.a.wide; if (!(i >= 0 && i < p.a.length) || (wide && Math.floor(i / wide) !== Math.floor(p.o / wide))) throw new Error(`outside the picture: ${k} from ${p.o}, of ${wide ? wide + " wide, " : ""}${p.a.length}`); };
const pixels = Object.getPrototypeOf(new Bitmap(1, 1).getPixelP(new Bitmap(1, 1), 0, 0));
for (const proto of [Ptr.prototype, pixels]) { const at = proto.at; proto.at = function (k) { outside(this, k); return at.call(this, k); }; }
Ptr.prototype.write = function (k, v) { outside(this, k); this.a[this.o + Math.trunc(k)] = v; };

assert.throws(() => new Bitmap(4, 4).getPixelP(new Bitmap(4, 4), 0, 1).at(4), /outside/, "the check itself works");

const W = Number(process.env.WIDE ?? 632), H = Math.round((W * 1696) / 1272), later = []; let time = 0;
const step = (ms) => { time += ms; for (;;) { later.sort((a, b) => a.at - b.at || a.n - b.n); if (!later.length || later[0].at > time) return; later.shift().f(); } };
let n = 0, shown = 0, shows = null, open = [], closed = 0; const trouble = [];
const d = demo(), glyph = (px) => { const w = Math.max(2, Math.round(px * 0.5)), h = Math.ceil(px * 1.6); return { w, h, left: 1, base: Math.ceil(px * 1.15), a: new Uint8Array(w * h).fill(90) }; };
const k = koreader({
  ...d, W, H, code, lookCode, sync: () => d.sync(k),
  files: new Map([...Object.entries(files).map(([name, data]) => ["/tindle/app/" + name, { data, at: 1 }]), ...Object.entries(d.files)]),
  draw: { width: (s, _f, px) => s.length * px * 0.5, letters: (_s, _f, px) => glyph(px), svg: (_n, h) => ({ w: h, h, d: new Uint8ClampedArray(h * h * 4).fill(120) }), picture: () => null, manga() {} },
  later: (f, ms) => { const t = { f, at: time + ms, n: n++ }; later.push(t); return t; }, never: (t) => { const i = later.indexOf(t); if (i >= 0) later.splice(i, 1); },
  show: (_bb, { part }) => { shown++; shows?.push(part); }, light() {}, dialog: (x, close) => { open.push({ x, close }); return () => { closed++; open = open.filter((o) => o.x !== x); }; }, restart: () => k.start(), say() {}, trouble: (e) => trouble.push(String(e?.stack ?? e).slice(0, 700)),
});
const quiet = console.error; console.error = (...a) => { trouble.push(a.join(" ").slice(0, 700)); };
const fine = (where) => { const p = k.page(); if (p?.broken) trouble.push("broken page"); if (trouble.length) { quiet(where, "\n" + trouble.join("\n")); process.exit(1); } };

k.start(); step(3000); fine("start"); assert.ok(shown > 0, "something is on the screen");
if (part === "pages" || part === "more pages") {
for (const look of looks.filter((_, i) => i % 2 === (part === "pages" ? 0 : 1))) {
  k.look(look.id); step(500);
  for (const hour of [2, 6, 12, 18]) {
    const now = new Date(); clock.offset = new Date(now.getFullYear(), now.getMonth(), now.getDate(), hour, 5) - now;
    for (const page of ["home", "shelves", "habits", "words", "puzzles", "sudoku", "camp", "sunmoon", "letters", "twins", "focus", "music", "claude", "more", "pace", "month", "walls"]) { k.go(page); step(400); fine(`${page}, ${look.id}, ${hour}:00`); }
    if (hour === 12) { // every shelf there is, until it's back at the first
      k.go("shelves"); step(400); const labels = new Set(), on = () => { for (const p of get(k.page().it, "planks").a) { const l = get(p, "label"); if (l) labels.add(String(l)); } }; on();
      for (let i = 0; i < 9; i++) { const h = get(k.page().it, "hits").a.find((x) => get(x, "what") === "turn"); if (!h) break; k.gesture("tap", get(h, "x") + get(h, "w") / 2, get(h, "y") + get(h, "h") / 2); step(300); fine(`shelf ${i + 2}, ${look.id}`); if (get(k.page().it, "from") === 1) break; }
      assert.ok(["Books", "To read", "Articles", "Artifacts", "Manga"].filter((l) => [...labels].some((x) => x.includes(l))).length >= 4, "shelves: " + [...labels]);
    }
    if (hour === 12) { const store = get(k.G.require("tindle/store"), "file"); for (const side of [1, 2, 3]) { store.saveSetting(store, "sudoku_side", side); k.go("sudoku"); step(400); fine(`sudoku on side ${side}, ${look.id}`); } store.delSetting(store, "sudoku_side"); }
    k.sleep(); step(200); fine(`asleep, ${look.id}`); k.wake(); step(200);
  }
  const tones = new Set(k.screen.d); assert.ok(tones.size > 4, look.id + " has more than black and white");
}
console.log(`browser Kindle good: every page, ${part}`); process.exit(0);
}
if (part === "reading") {
for (const what of ["calendar", "reading", "screen", "features", "wireless", "storage", "system", "power"]) { k.go("setup", { what }); step(900); fine("setup, " + what); }
// Habits both ways, and a tick that can be taken back.
k.go("habits"); step(300); { const hit = (w) => get(k.page().it, "hits").a.filter((x) => get(x, "what") === w), n = hit("tick").length; assert.ok(n > 14, "boxes to tick"); const tap = (h) => { k.gesture("tap", get(h, "x") + get(h, "w") / 2, get(h, "y") + get(h, "h") / 2); step(300); fine("a tick"); }; const Store = k.G.require("tindle/store"), is = () => get(Store, "isDone")(...get(hit("tick")[13], "arg").a), was = !!first(is()); tap(hit("tick")[13]); assert.notEqual(!!first(is()), was); tap(hit("tick")[13]); assert.equal(!!first(is()), was); tap(hit("view")[1]); assert.equal(hit("tick").length, 0, "the year"); tap(hit("view")[0]); assert.equal(hit("tick").length, n); tap(hit("pace")[0]); assert.equal(k.page().place, "habits"); }
k.change((kinds) => kinds.raw("t").put("new", toLua({ id: "new", text: "From the website", kind: "todo", day: new Date().toISOString().slice(0, 10), at: 1 }))); step(300); fine("a change from outside");
k.go("shelves"); k.syncNow(); step(6000); fine("a sync");

// Inside a manga: looking closer, the bar, and back to the very same page.
const top = () => k.top(), is = (name) => assert.ok(k.page()?.it?.raw?.(name) !== undefined, "expected " + name), press = (what, arg) => { const h = [...get(k.page().it, "hits").a].reverse().find((x) => get(x, "what") === what && (arg === undefined || get(x, "arg") === arg)); assert.ok(h, "nothing to tap: " + what); k.gesture("tap", get(h, "x") + get(h, "w") / 2, get(h, "y") + get(h, "h") / 2 + (get(k.page().it, "lift") ?? 0)); step(400); fine(what); };
const mangas = [...k.files.keys()].filter((f) => f.endsWith(".cbz")).sort(); assert.ok(mangas.length > 1, "there is manga to read");
k.go("home"); step(300); k.open(mangas[0]); step(4000); fine("a manga"); const reading = top(); const page = () => reading.getCurrentPage(); assert.equal(k.page(), undefined, "only the book");
// The page has the whole screen: KOReader's strip for the page number is gone, ours lies on the page.
{
  assert.equal(reading.view.footer_visible, false);
  const ink = (x0, y0, x1, y1) => { let n = 0; for (let y = Math.round(y0); y < y1; y++) for (let x = Math.round(x0); x < x1; x++) if (k.screen.d[y * W + x] < 250) n++; return n; };
  const Line = k.G.require("tindle/line"), corner = () => ink(W * 0.88, 0, W, W * 0.026) > 5, name = () => ink(0, 0, W * 0.4, W * 0.026) > 5, at = () => get(get(reading.view.state, "offset"), "y");
  const line = (yes) => { get(Line, "turn")(k.app, reading, yes); step(400); fine("the line, " + yes); return [name(), corner()]; };
  assert.deepEqual(line(false), [false, true], "without the line only the time, in the corner"); assert.equal(reading.zooming.zoom, 1, "and the page is shown dot for dot"); assert.equal(at(), 0);
  assert.deepEqual(line(true), [true, true], "the line has the name, and the time where it was"); const high = Math.round((42 * W) / 1264); assert.ok(Math.abs(reading.zooming.zoom - (H - high) / H) < 1e-9, "the page fits below it"); assert.equal(at(), high, "and begins there");
  // The time moves on by itself, and only its own spot does.
  shows = []; step(61000); fine("a minute later"); assert.ok(shows.length >= 1 && shows.every((p) => p.y === 0 && p.h < W * 0.04 && p.x > W * 0.7), "one small spot: " + JSON.stringify(shows)); shows = null;
}
k.gesture("hold", W * 0.8, H * 0.7); step(300); fine("looking closer"); is("mapw");
k.gesture("hold_pan", W * 0.6, H * 0.6, undefined, { start_pos: { x: W * 0.8, y: H * 0.7 }, relative: { x: -W * 0.2, y: -H * 0.1 } }); k.gesture("hold_release", W * 0.6, H * 0.6); step(300);
const spot = () => { const s = get(k.page().it, "now"); return [get(s, "x"), get(s, "y")]; }, map = () => { const m = get(k.page().it, "map"); return [get(m, "x"), get(m, "y")]; };
{ const [mx, my] = map(), was = spot(); k.gesture("pan", mx + 20, my + 20, undefined, { start_pos: { x: mx + 60, y: my + 60 }, relative: { x: -40, y: -40 } }); k.gesture("pan_release", mx + 20, my + 20); step(300); assert.notDeepEqual(spot(), was, "the frame moves the view"); }
for (const [x, y] of [[0, 0], [1, 1], [0, 1], [1, 0]]) { k.gesture("swipe", W / 2, H / 2, "west", { end_pos: { x: W / 2 + (x ? -2 : 2) * W, y: H / 2 + (y ? -2 : 2) * H } }); step(300); fine("a corner"); const [sx, sy] = spot(); assert.ok(sx > 0 && sx < 1 && sy > 0 && sy < 1 && sx > 0.5 === !!x && sy > 0.5 === !!y, "to the corner, not over the edge"); }
// A swipe on the small page takes it to another corner, and what you were looking at stays.
{
  const mid = () => { const b = get(k.page().it, "box"); return [get(b, "x") + get(b, "w") / 2, get(b, "y") + get(b, "h") / 2]; }, where = () => { const [x, y] = mid(); return (y < H / 2 ? "n" : "s") + (x < W / 2 ? "w" : "e"); };
  for (const [way, dx, dy, to] of [["north", 0, -1, "nw"], ["east", 1, 0, "ne"], ["southwest", -1, 1, "sw"], ["northeast", 1, -1, "ne"], ["south", 0, 1, "se"], ["west", -1, 0, "sw"]]) {
    const [x, y] = mid(), was = spot(); k.gesture("swipe", x, y, way, { end_pos: { x: x + dx * W * 0.5, y: y + dy * H * 0.4 }, distance: W * 0.5 }); step(300); fine("the map goes " + way); assert.equal(where(), to); assert.deepEqual(spot(), was, "the view stays");
  }
  // The same with a slow finger, which arrives as a drag.
  const [x, y] = mid(), was = spot(), end = { x: x + W * 0.5, y: y - H * 0.5 }; k.gesture("pan", x + 30, y - 30, undefined, { start_pos: { x, y }, relative: { x: 30, y: -30 } }); k.gesture("pan_release", end.x, end.y); step(300); assert.equal(where(), "ne"); assert.deepEqual(spot(), was);
  { const [x, y] = mid(); k.gesture("swipe", x, y, "southwest", { end_pos: { x: x - W * 0.5, y: y + H * 0.5 } }); step(300); }
}
press("step", 1); press("step", 1); press("step", -1); press("map"); k.gesture("tap", W / 2, H / 3); step(300); k.gesture("tap", W / 2, H / 3); step(300); fine("the map comes and goes"); press("close"); assert.equal(top(), reading, "closing is the book again");
const bar = () => { k.gesture("tap", W / 2, H * 0.95); step(400); fine("the reading bar"); };
bar(); press("leaf", 1); assert.equal(page(), 2, "the arrow is one page"); press("leaf", -1); press("leaf", 1); press("light", 6); press("flip", "light"); press("flip", "light");
// The light, from wherever: the blocks, a finger along the edge, and KOReader itself all say the same.
{
  const Light = k.G.require("tindle/light"), level = () => first(get(Light, "get")()), warm = () => first(get(Light, "warmth")()), power = first(k.G.require("device").getPowerDevice()); assert.equal(level(), 6);
  const along = (x, up, part) => { k.gesture("swipe", x, up ? H * 0.8 : H * 0.3, up ? "north" : "south", { distance: H * part }); step(100); fine("along the edge"); };
  along(4, true, 0.2); assert.equal(level(), 8, "a fifth of the way is two levels"); k.gesture("tap", W / 2, H * 0.3); step(300); assert.equal(top(), reading, "a tap beside the bar closes it, whatever lies on top of it");
  along(4, false, 0.31); assert.equal(level(), 5); along(4, false, 1); assert.equal(level(), 0); assert.equal(power.on, false, "off is off"); along(4, true, 0.01); assert.equal(level(), 1, "a short one is one level"); const was = warm(); along(W - 4, true, 0.1); assert.equal(warm(), was + 1, "the right edge is the warmth"); step(3000); assert.equal(top(), reading, "the blocks go away by themselves");
  bar(); assert.equal(get(k.page().it, "hits").a.filter((h) => get(h, "what") === "light").length > 0, true);
}
press("whole"); press("cover"); press("cover"); for (const [w, a] of [["flip", "warmth"], ["zoom", "pagewidth"], ["zoom", "page"], ["ink", 2], ["crisp", 2], ["crisp", 1], ["way", false], ["way", true], ["line", false], ["line", true]]) press(w, a);
press("event", "ShowGotoDialog"); step(300); open.at(-1).close(); bar(); { const h = get(k.page().it, "hits").a.find((x) => get(x, "what") === "goto"); k.gesture("tap", get(h, "x") + get(h, "w") * 0.03, get(k.page().it, "lift") + get(h, "y") + 20); step(300); assert.equal(page(), 3, "right to left: the left end is the last page"); } press("return"); assert.equal(page(), 2, "back to where you were before the jump"); press("whole"); press("clean"); step(600); fine("a clean screen"); assert.equal(top(), reading); bar(); press("whole"); press("zoomin"); step(300); is("mapw"); press("close"); assert.equal(top(), reading); bar();
press("whole"); press("wallpaper"); step(2000); fine("a page kept as wallpaper"); { const kept = [...k.files].filter(([f]) => f.includes("/walls/")); assert.equal(kept.length, 1); assert.deepEqual([kept[0][1].shot.w, kept[0][1].shot.h], [W, H], "as big as the screen"); open.at(-1).close(); } bar();
press("series"); assert.equal(k.page().place, "shelves", "all its chapters"); press("back"); assert.equal(top(), reading, "back is the same book"); assert.equal(page(), 2, "and the same page");
bar(); press("series"); press("read"); assert.equal(top(), reading, "so is its big button"); bar(); press("series"); press("go", "home"); step(1500); fine("home from there"); assert.equal(k.page().place, "home", "the bottom row leaves the book");
k.open(mangas[0]); step(4000); bar(); press("chapter", 1); step(1500); fine("the next chapter"); assert.notEqual(top(), reading); assert.equal(k.page(), undefined, "straight into it"); bar(); press("home"); step(1500); fine("home");
// How pages are drawn, with a pretend store of pages: crisp once, kept under a name of their own, dot for
// dot when they fit, and the next chapter's first page on the screen before KOReader opens it.
{
  const G = k.G, need = (n) => G.require(n), call = (t, n, ...a) => { const r = get(t, n)(...a); return r?.a ?? r; }, loaded = G.package.loaded, one = (v) => (Array.isArray(v) ? v[0] : v);
  const Picture = need("tindle/picture"), Room = need("tindle/room"), kept = new Map(), disk = new Map(); let drawn = 0;
  for (const [zoom, want] of [[1272 / 948, 4 / 3], [1272 / 1264, 1], [1272 / 954, 4 / 3], [1.2, 1.2], [0.99, 0.99], [2, 2]]) assert.equal(one(call(Picture, "snap", zoom)), want, "dot for dot, " + zoom);
  const page = () => { const bb = new Bitmap(W, H); bb.d.fill(255); for (let y = 10; y < H - 10; y++) { bb.d[y * W + 30] = 120; for (let x = 100; x < 140; x++) bb.d[y * W + x] = (x + y) % 2 ? 136 : 153; } return bb; };
  const store = new Host({ size: 1e6, check: (_, key) => kept.get(key) ?? disk.get(key), clear: () => kept.clear(), refreshSnapshot() {}, serialize: () => { for (const [n, t] of kept) disk.set(n, t); }, cache: new Host({ resize_bytes() {}, used_size: () => 0 }) });
  loaded.put("document/doccache", store); loaded.put("document/tilecacheitem", new Host({}));
  const render = (doc, n, rect, zoom, turn, gamma, sat) => { const name = first(get(doc, "getFullPageHash")(doc, n, zoom, turn, gamma, sat)); if (!kept.has(name)) { drawn++; kept.set(name, toLua({})); kept.get(name).put("bb", page()); } return kept.get(name); };
  const was = need("document/document"); loaded.put("document/document", new Host({ renderPage: render }));
  const paper = () => toLua({}); const doc = paper(); doc.put("getFullPageHash", (_d, n, zoom, _t, gamma) => `p${n}|${zoom}|${gamma}`); doc.put("renderPage", render);
  assert.equal(one(call(Picture, "put", doc, 1)), true); assert.equal(one(call(Picture, "put", doc, 1)), true, "twice is once");
  const draw = () => first(get(doc, "renderPage")(doc, 1, undefined, 1, 0, 2, 1)), bb = get(draw(), "bb"), line = bb.d[50 * W + 30], grey = [...bb.d.slice(50 * W + 105, 50 * W + 111)];
  assert.ok(line < 100, "a thin line gets darker: " + line); assert.ok(grey.every((v) => v === 136 || v === 153), "a grey made of dots stays as it was: " + grey);
  const again = get(draw(), "bb"); assert.equal(again.d[50 * W + 30], line, "never twice"); assert.equal(drawn, 1);
  call(Picture, "put", doc, 0); assert.equal(get(draw(), "bb").d[50 * W + 30], 120, "as drawn"); call(Picture, "put", doc, 2); assert.ok(get(draw(), "bb").d[50 * W + 30] <= line, "bold");
  // The next chapter.
  const Prefs = need("tindle/prefs"); call(Prefs, "set", "reading", "manga", "off"); // first without the line on top
  const jobs = need("ffi/util"), run = jobs.runInSubProcess; let said = ""; jobs.runInSubProcess = (f) => { f(1, 5); return new Multi([new Host({ done: true }), 6]); }; jobs.writeToFD = (_fd, text) => { said = text; }; jobs.readAllFromFD = () => said;
  const next = paper(); for (const n of ["getFullPageHash", "renderPage"]) next.put(n, n === "renderPage" ? render : (_d, p, zoom, _t, gamma) => `next${p}|${zoom}|${gamma}`);
  next.put("getPageCount", () => 20); next.put("getNativePageDimensions", () => toLua({ w: W, h: H })); next.put("close", () => {});
  loaded.put("document/documentregistry", new Host({ openDocument: () => next }));
  const ui = toLua({ view: { state: { gamma: 2, saturation: 1 } }, zooming: { zoom_mode: "page", dimen: { w: W, h: H } }, document: { file: mangas[0], render_mode: 0 } });
  call(Room, "ahead", ui, mangas[1], 1); step(3000); fine("getting the next chapter ready"); assert.match(said, /^1 20 next1\|1\|2\|t1$/, "it says which page: " + said);
  for (const [at, want] of [[7, 7], [99, 20]]) { call(Room, "forget"); call(Room, "ahead", ui, mangas[1], 1, at); step(3000); assert.match(said, new RegExp(`^${want} 20 next${want}\\|`), "a chapter you began opens where you were: " + said); }
  call(Room, "forget"); call(Room, "ahead", ui, mangas[1], 1); step(3000);
  k.screen.d.fill(9); let shows = 0; need("device").screen.refreshPartial = () => { shows++; };
  assert.equal(one(call(Room, "show", ui, mangas[0])), false, "not for another chapter"); call(Room, "forget"); call(Room, "ahead", ui, mangas[1], 1); step(3000);
  assert.equal(one(call(Room, "show", ui, mangas[1])), true, "its first page is up"); assert.equal(shows, 1); assert.ok(k.screen.d[50 * W + 30] < 100 && k.screen.d[50 * W + 50] === 255, "that very page");
  assert.equal(one(call(Room, "show", ui, mangas[1])), false, "once");
  // With the line, the page is made to go below it, and one that was made without isn't used any more.
  call(Room, "forget"); call(Room, "ahead", ui, mangas[1], 1); step(3000); call(Prefs, "set", "reading", "manga", "top"); assert.equal(one(call(Room, "show", ui, mangas[1])), false, "made for the other one");
  call(Room, "forget"); call(Room, "ahead", ui, mangas[1], 1); step(3000); assert.match(said, /^1 20 next1\|0\.975/, "it fits below the line"); k.screen.d.fill(9); assert.equal(one(call(Room, "show", ui, mangas[1])), true); assert.ok(k.screen.d.subarray(0, W * 14).some((v) => v < 220 && v !== 9), "with the line above it"); fine("below the line");
  call(Room, "forget"); jobs.runInSubProcess = run; loaded.put("document/document", was); loaded.put("document/doccache", undefined); fine("drawing pages");
}
// The cover of the volume you're in, found by itself: painted pages are soft, pages of ink and dots aren't.
{
  const need = (n) => k.G.require(n), call = (t, n, ...a) => all(get(t, n)(...a)), one = (v) => v[0], Library = need("tindle/library"), Art = need("tindle/art");
  const page = (f) => { const bb = new Bitmap(900, 1200); for (let y = 0; y < 1200; y++) for (let x = 0; x < 900; x++) bb.d[y * 900 + x] = f(x, y); return bb; };
  assert.ok(one(call(Art, "soft", page((x, y) => 60 + ((x + y) / 2100) * 140))) > 0.9, "painted"); assert.ok(one(call(Art, "soft", page((x, y) => ((x >> 1) + (y >> 1)) % 2 ? 255 : 90))) < 0.05, "dots"); assert.equal(one(call(Art, "soft", page((x) => (x % 40 < 20 ? 0 : 255)))), 0, "ink");
  call(Library, "forget"); const s = get(one(call(Library, "scan")), "manga").a.find((m) => get(m, "items").a.length > 12 && get(m, "done") > 4), items = get(s, "items").a, front = () => one(call(Library, "front", s)), now = call(Library, "continue", s)[1];
  assert.ok(now > 4, "somewhere in the middle"); assert.equal(front(), get(items[0], "id"), "no volumes known: the first chapter");
  call(Library, "opens", items[2], true); assert.equal(front(), get(items[2], "id")); call(Library, "opens", items[now - 1], true); assert.equal(front(), get(items[now - 1], "id"), "the newest one up to yours");
  call(Library, "opens", items[now], true); assert.equal(front(), get(items[now - 1], "id"), "not one that's still ahead"); call(Library, "opens", items[now - 1], false); assert.equal(front(), get(items[2], "id"), "you can say it isn't one"); fine("volumes");
}
// The wallpapers: look at the one that was kept, have it always, and let it go again.
{
  const Sleep = k.G.require("tindle/sleep"), walls = () => all(get(Sleep, "walls")())[0].a, id = walls()[0], notes = (w) => get(k.G.require("tindle/store"), "file").readSetting(get(k.G.require("tindle/store"), "file"), w);
  k.go("walls"); step(2000); fine("the wallpapers"); press("wall"); step(300); fine("one of them"); press("key", 1); step(1500); fine("always this one"); assert.equal(first(get(Sleep, "pinned")()), id); assert.ok(get(notes("walls_new"), id), "the website hears of it later");
  press("wall"); step(300); press("key", 2); { const { x, close } = open.at(-1); close(); x.buttons.find((b) => b[0] === "Remove")[1](); } step(1500); fine("removed"); assert.equal(walls().length, 0); assert.equal(first(get(Sleep, "pinned")()), undefined); assert.equal(get(notes("walls_new"), id), undefined, "and never hears of it at all"); assert.equal(k.page().place, "more");
}
// Home is the page you chose, and a day in the month opens on Today.
for (const [page, place] of [["shelves", "shelves"], ["month", "home"], ["home", "home"]]) {
  get(k.G.require("tindle/prefs"), "set")("start", "page", page); k.go("more"); step(300); k.gesture("swipe", W / 2, H - 10, "north"); step(300); fine("home is " + page); assert.equal(k.page().place, place); assert.equal(get(k.page().it, "start"), page);
}
k.go("month"); step(300); { const h = get(k.page().it, "hits").a.filter((x) => get(x, "what") === "day"); assert.ok(h.length >= 28, "a box for every day"); } press("day"); step(300); fine("a day of the month"); assert.equal(get(k.page().it, "start"), "home"); press("month"); step(300); assert.equal(get(k.page().it, "start"), "month"); press("back"); step(300);
// A cover over the whole screen, and back.
k.go("shelves"); step(1500); press("take"); step(1500); fine("a book off the shelf"); press("front"); step(2500); fine("its cover, whole"); is("load"); press("back"); step(400); fine("and back"); k.go("home"); step(300);
// The right time: what the website says about the zone, also when it changes, and an hour by hand.
{
  const need = (n) => k.G.require(n), call = (t, n, ...a) => all(get(need(t), n)(...a))[0], store = get(need("tindle/store"), "file"), at = Math.floor(clock.now() / 1000);
  call("tindle/clock", "learn", toLua({ name: "America/Vancouver", turns: [[at - 1e7, -420]] }), 0); assert.equal(k.env.TZ, "TIN+7:00", "behind the world's clock is a plus here");
  call("tindle/clock", "learn", toLua({ name: "Asia/Kolkata", turns: [[at - 1e7, 330]] }), 3); assert.equal(k.env.TZ, "TIN-5:30");
  call("tindle/clock", "learn", toLua({ name: "Europe/Berlin", turns: [[at - 1e7, 60], [at + 600, 120]] }), 0); assert.equal(k.env.TZ, "TIN-1:00"); step(601e3); clock.offset += 601e3; call("tindle/clock", "set"); assert.equal(k.env.TZ, "TIN-2:00", "summer begins by itself"); clock.offset = 0;
  call("tindle/clock", "move", 60); assert.equal(k.env.TZ, "TIN-2:00", "an hour by hand"); call("tindle/clock", "move", 0); assert.equal(k.env.TZ, "TIN-1:00");
  for (const odd of [undefined, "x", toLua({}), toLua({ turns: [] }), toLua({ turns: ["a", ["b", "c"], [1, 99999]] })]) { call("tindle/clock", "learn", odd, "x"); fine("an odd zone"); }
  store.delSetting(store, "zone"); call("tindle/clock", "set"); assert.equal(k.env.TZ, undefined, "and without any it's the Kindle's own again");
}
// The battery: what an hour awake and a day asleep cost comes out right, whatever kind of reader you are.
{
  const need = (n) => k.G.require(n), call = (n, ...a) => all(get(need("tindle/power"), n)(...a))[0], store = get(need("tindle/store"), "file"), H1 = 3600e3, was = k.battery; let full = 100;
  const note = (what) => { k.battery = Math.round(full); call("note", what); }, live = (days, reads, hour, asleep) => { call("forget"); clock.offset = 0; full = 100; for (let day = 0; day < days; day++) { const up = reads[day % reads.length]; note("awake"); clock.offset += up * H1; full -= up * hour; note("asleep"); clock.offset += (24 - up) * H1; full -= (asleep * (24 - up)) / 24; note("awake"); } };
  const near = (name, want, by) => { const v = get(call("now"), name); assert.ok(Math.abs(v / want - 1) < by, `${name}: ${v}, not ${want}`); };
  call("forget"); clock.offset = 0; assert.equal(get(call("now"), "days"), undefined, "nothing to say yet");
  live(6, [2], 1.5, 1.1); near("days", full / (3 + 1.1 * 22 / 24), 0.08); near("up", 2, 0.02); assert.ok(get(call("now"), "box") > get(call("now"), "days"), "half an hour a day would last longer");
  live(7, [0.3, 0.2, 5, 8, 1, 0.2, 0.3], 3, 0.8); near("hour", 3, 0.08); near("asleep", 0.8, 0.45); near("reading", full / 3, 0.08); // a weekend with a manga, and nothing on the other days
  full = 95; k.charging = true; note("awake"); k.charging = false; near("reading", 95 / 3, 0.08); full = 40; note("awake"); full = 100; clock.offset += H1; const before = get(call("now"), "hour"); note("awake"); assert.ok(Math.abs(get(call("now"), "hour") - before) < 1e-9, "charged while Tindle wasn't looking");
  // A finer number is used when it agrees with the percent, and never when it doesn't.
  { const power = first(k.G.require("device").getPowerDevice()), io = k.G.io, opened = io.open; let now = 0; power.batt_capacity_file = "/sys/bat/capacity"; io.open = (f, m) => /charge_(now|full)$/.test(f) ? toLua({ read: () => (f.endsWith("now") ? now : 1500000), close() {} }) : opened(f, m);
    call("forget"); clock.offset = 0; full = 80; k.battery = 80; now = 1206000; call("note", "awake"); assert.equal(get(first(store.readSetting(store, "power_last")), 5), true); assert.ok(Math.abs(get(first(store.readSetting(store, "power_last")), 2) - 80.4) < 1e-9); now = 700000; call("note", "awake"); assert.equal(get(first(store.readSetting(store, "power_last")), 5), false, "that can't be right"); io.open = opened; delete power.batt_capacity_file; }
  clock.offset = 0; k.battery = was; call("forget"); fine("the battery");
}
// KOReader's other gestures: none of them asks anything, and what they do is the same on a page and in a book.
{
  const Light = k.G.require("tindle/light"), level = () => first(get(Light, "get")()), put = (n) => { get(Light, "set")(n); step(50); };
  const both = (where) => { put(5); k.gesture("multiswipe", 4, H * 0.8, "north", { distance: H * 0.3 }); step(100); fine("a bent finger, " + where); assert.equal(level(), 8, "a bent finger along the edge, " + where); k.gesture("multiswipe", W / 2, H / 2, "north", { distance: 5 }); step(300); fine("there and back, " + where); assert.equal(open.length, 0, "no question about it, " + where); };
  k.go("more"); step(300); both("on a page"); put(5); k.gesture("two_finger_swipe", W / 2, H * 0.7, "north", { distance: H * 0.2 }); step(100); fine("two fingers"); assert.equal(level(), 7);
  k.gesture("swipe", 4, 6, "south", { distance: H * 0.1 }); step(100); assert.equal(level(), 6, "from the very corner it's the light, as in a book"); let seen = shown; k.gesture("swipe", W / 2, H / 2, "southeast", { distance: 60 }); step(300); fine("slanted"); assert.ok(shown > seen, "a short slanted one cleans the screen");
  k.go("month"); step(300); k.gesture("multiswipe", W * 0.7, H / 2, "west", { distance: W / 2 }); step(300); fine("a bent page turn");
  k.open(mangas[0]); step(4000); both("in a manga"); k.gesture("hold", W * 0.6, H * 0.5); step(300); k.gesture("multiswipe", W * 0.6, H * 0.6, "west", { end_pos: { x: W * 0.3, y: H * 0.6 }, distance: W * 0.3 }); step(300); fine("a drag that changed its mind"); k.gesture("hold", W / 2, H / 2); step(300); put(6); k.go("home"); step(300);
}
// Who keeps it awake: KOReader's timer and the Kindle's own hear of it together, and of its end.
{
  const need = (n) => k.G.require(n), share = need("pluginshare"), store = get(need("tindle/store"), "file"); assert.ok(!share.keepalive && !share.pause_auto_suspend); k.battery = 80; k.go("desk"); step(300); assert.ok(share.keepalive && share.pause_auto_suspend, "the desk clock stays awake");
  k.battery = 8; step(61000); assert.ok(!share.keepalive && !share.pause_auto_suspend, "but doesn't empty the battery"); k.charging = true; step(61000); assert.ok(share.keepalive, "plugged in it does again"); k.sleep(); k.wake(); step(61000); fine("a desk clock after a nap"); k.charging = false; k.battery = undefined; k.go("more"); step(300); assert.ok(!share.keepalive && !share.pause_auto_suspend);
}
// Looking for news by itself: every few hours, once a day, a week or a month, or never.
{
  const need = (n) => k.G.require(n), Prefs = need("tindle/prefs"), store = get(need("tindle/store"), "file"), set = (v) => get(Prefs, "set")("sync", "auto", v), Sync = need("tindle/sync"); let last = 0, runs = 0; const [was, ran] = [Sync.last, Sync.run]; Sync.last = () => last; Sync.run = () => { runs++; return false; };
  const looks = (hours) => { store.delSetting(store, "tried"); last = Math.floor(clock.now() / 1000) - hours * 3600; runs = 0; get(App(), "daily")(k.app); step(3000); return runs; }; const App = () => need("tindle/app");
  set(0); assert.equal(looks(500), 0, "never"); set(1); assert.equal(looks(30), 1, "once a day"); assert.equal(looks(0), 0); set(4); assert.equal(looks(5), 1, "every few hours"); assert.equal(looks(2), 0); set(7); assert.equal(looks(24 * 6), 0); assert.equal(looks(24 * 7), 1, "once a week"); set(30); assert.equal(looks(24 * 29), 0); assert.equal(looks(24 * 30), 1, "once a month"); last = 0; store.delSetting(store, "tried"); runs = 0; get(App(), "daily")(k.app); step(3000); assert.equal(runs, 1, "never synced yet"); set(1); Sync.last = was; Sync.run = ran; fine("looking for news");
}
// The desk clock, all ways round, and leaving it from each.
for (let side = 0; side < 4; side++) { k.go("desk"); step(130000); fine("the desk clock, " + side); k.gesture("tap", side % 3 === 0 ? W - 20 : side === 1 ? 20 : W - 20, side % 3 === 0 ? 20 : side === 1 ? 20 : H - 20); step(300); assert.equal(get(k.page().it, "side"), (side + 1) % 3, "it turned"); fine("turned"); k.gesture("tap", W / 2, H / 2); step(300); assert.equal(k.page().place, "more", "and out"); }

// Sudoku, all ways round: every tap lands on the screen where the turned page shows the button, and nothing is drawn outside it.
{
  const need = (n) => k.G.require(n), store = get(need("tindle/store"), "file"), it = () => k.page().it, side = () => get(it(), "side") ?? 0;
  const hits = (what) => get(it(), "hits").a.filter((h) => get(h, "what") === what);
  const screen = (x, y) => (side() === 1 ? [y, get(it(), "W") - 1 - x] : side() === 2 ? [get(it(), "H") - 1 - y, x] : side() === 3 ? [get(it(), "W") - 1 - x, get(it(), "H") - 1 - y] : [x, y]);
  const press = (what, n = 0) => { const h = hits(what)[n]; assert.ok(h, `sudoku, side ${side()}: nothing to tap for ${what}`); const [x, y, w, t] = ["x", "y", "w", "h"].map((key) => get(h, key)); assert.ok(x >= 0 && y >= 0 && x + w <= get(it(), "W") + 1 && y + t <= get(it(), "H") + 1, `${what} is on the page, side ${side()}`); k.gesture("tap", ...screen(x + w / 2, y + t / 2)); step(400); fine(`sudoku, ${what}, side ${side()}`); };
  store.delSetting(store, "sudoku"); store.delSetting(store, "sudoku_side"); k.go("sudoku"); step(300);
  for (const turn of [1, 3, 2, 0]) { // a quarter further round each time
    press("turn"); assert.equal(side(), turn, "the lobby turns"); assert.equal(get(it(), "W") > get(it(), "H"), turn === 1 || turn === 2);
    press("start", 1); assert.equal(hits("cell").length, 81); assert.equal(hits("number").filter((h) => get(h, "arg") > 0).length, 9); assert.ok(hits("go").length >= 5, "the places stay while you play");
    const game = () => get(it(), "game"), empty = Array.from({ length: 81 }, (_, i) => i).find((i) => get(get(game(), "given"), i + 1) === 0), right = get(get(game(), "answer"), empty + 1);
    press("cell", empty); press("number", hits("number").findIndex((h) => get(h, "arg") === right)); assert.equal(get(get(game(), "cells"), empty + 1), right, "the number went in");
    press("hint"); press("hint"); press("leave"); assert.equal(hits("number").length, 0, "asked first"); press("stay"); assert.ok(game(), "and kept");
    press("turn"); press("turn"); press("turn"); press("turn"); assert.equal(side(), turn, "all the way round"); assert.equal(get(get(game(), "cells"), empty + 1), right, "with the game as it was");
    k.sleep(); step(200); k.wake(); step(900); fine("sudoku after a nap, side " + turn); step(61000); fine("sudoku a minute later, side " + turn);
    // Off to the library by the bar, and back: the same game, the same way up.
    press("go", hits("go").findIndex((h) => get(h, "arg") === "shelves")); assert.equal(k.page().place, "shelves"); assert.equal(side(), 0, "only Sudoku turns");
    k.go("sudoku"); step(300); assert.equal(side(), turn); assert.equal(get(get(game(), "cells"), empty + 1), right, "the game waited");
    // A swipe to the right, as you hold it, goes back.
    const [a, b] = screen(get(it(), "W") / 2, get(it(), "H") / 2); k.gesture("swipe", a, b, ["east", "north", "south", "west"][turn]); step(400); fine("swiping back, side " + turn); assert.equal(k.page().it && get(it(), "game"), undefined, "back at the puzzles");
    k.go("sudoku"); step(300); assert.equal(side(), turn, "it remembers which way up"); assert.equal(hits("number").length > 0, true, "and the game waits");
    press("leave"); press("stop"); assert.equal(game(), undefined, "thrown away"); step(61000); fine("the lobby a minute later, side " + turn);
  }
  k.go("desk"); step(300); k.gesture("tap", get(it(), "W") / 2, get(it(), "H") / 2); step(300); fine("after the turning");
}

console.log("browser Kindle good: reading, light, clock and the rest"); process.exit(0);
}

let seed = Number(process.env.SEED ?? 7); const roll = () => (seed = (seed * 48271) % 2147483647) / 2147483647, seen = new Set(), until = Date.now() + 1000 * Number(process.env.SECONDS ?? 12);
let taps = 0;
for (; Date.now() < until || taps < 300; taps++) {
  if (open.length && roll() < 0.8) { const { x, close } = open.at(-1), b = x.buttons?.[Math.floor(roll() * (x.buttons.length || 1))]; if (x.fields) x.values = () => x.fields.map((f) => (roll() < 0.5 ? f.text ?? "" : "Water the cat")); if (b) { if (!b[3]) close(); b[1]?.(); } else close(); }
  else {
    const hits = k.hits(), h = hits[Math.floor(roll() * hits.length)], r = roll();
    const [x, y] = h && r < 0.75 ? [h.x + roll() * h.w, h.y + roll() * h.h] : [roll() * W, roll() * H];
    if (r < 0.86) k.gesture("tap", x, y); else if (r < 0.88) { const e = { x: roll() * W, y: roll() * H }; k.gesture("pan", e.x, e.y, undefined, { start_pos: { x, y }, relative: { x: e.x - x, y: e.y - y } }); if (roll() < 0.8) k.gesture("pan_release", e.x, e.y); } else if (r < 0.89) k.gesture(roll() < 0.5 ? "spread" : "pinch", x, y); else if (r < 0.92) k.gesture("hold", x, y); else if (r < 0.985) k.gesture("swipe", x, y, ["north", "south", "east", "west"][Math.floor(roll() * 4)]); else if (r < 0.993) k.sleep(); else k.look(looks[Math.floor(roll() * looks.length)].id);
  }
  step(60 + roll() * 900); const p = k.page()?.place; if (p) seen.add(p); fine(`robot, tap ${taps}, on ${p}`);
}
console.error = quiet;
assert.ok(seen.size >= 6, "the robot got around: " + [...seen]);
console.log(`browser Kindle good: ${looks.length} looks, ${taps} robot taps over ${[...seen].join(", ")}`);
process.exit(0);
