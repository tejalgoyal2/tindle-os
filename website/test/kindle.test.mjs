// The browser's Kindle, without a browser: every page in every look at every hour, then a robot
// that taps, holds and swipes wherever it likes. Anything Tindle trips over fails the test.
import assert from "node:assert/strict";
import { demo } from "../public/kindle/demo.js";
import { Bitmap, koreader } from "../public/kindle/koreader.js";
import { Host, Multi, Ptr, all, clock, first, get, toLua } from "../public/kindle/lua.js";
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
    for (const page of ["home", "shelves", "habits", "words", "sudoku", "focus", "music", "claude", "more", "pace", "month", "walls"]) { k.go(page); step(400); fine(`${page}, ${look.id}, ${hour}:00`); }
    k.sleep(); step(200); fine(`asleep, ${look.id}`); k.wake(); step(200);
  }
  const tones = new Set(k.screen.d); assert.ok(tones.size > 4 || look.id === "quilt", look.id + " has more than black and white");
}
clock.offset = 0;
for (const what of ["calendar", "reading", "screen", "features", "wireless", "storage", "system", "power"]) { k.go("setup", { what }); step(900); fine("setup, " + what); }
// Habits both ways, and a tick that can be taken back.
k.go("habits"); step(300); { const hit = (w) => get(k.page().it, "hits").a.filter((x) => get(x, "what") === w), n = hit("tick").length; assert.ok(n > 14, "boxes to tick"); const tap = (h) => { k.gesture("tap", get(h, "x") + get(h, "w") / 2, get(h, "y") + get(h, "h") / 2); step(300); fine("a tick"); }; const Store = k.G.require("tindle/store"), is = () => get(Store, "isDone")(...get(hit("tick")[13], "arg").a), was = !!first(is()); tap(hit("tick")[13]); assert.notEqual(!!first(is()), was); tap(hit("tick")[13]); assert.equal(!!first(is()), was); tap(hit("view")[1]); assert.equal(hit("tick").length, 0, "the year"); tap(hit("view")[0]); assert.equal(hit("tick").length, n); tap(hit("pace")[0]); assert.equal(k.page().place, "habits"); }
k.change((kinds) => kinds.raw("t").put("new", toLua({ id: "new", text: "From the website", kind: "todo", day: new Date().toISOString().slice(0, 10), at: 1 }))); step(300); fine("a change from outside");
k.go("shelves"); k.syncNow(); step(6000); fine("a sync");

// Inside a manga: looking closer, the bar, and back to the very same page.
const top = () => k.UI.getTopmostVisibleWidget(), is = (name) => assert.ok(k.page()?.it?.raw?.(name) !== undefined, "expected " + name), press = (what, arg) => { const h = [...get(k.page().it, "hits").a].reverse().find((x) => get(x, "what") === what && (arg === undefined || get(x, "arg") === arg)); assert.ok(h, "nothing to tap: " + what); k.gesture("tap", get(h, "x") + get(h, "w") / 2, get(h, "y") + get(h, "h") / 2 + (get(k.page().it, "lift") ?? 0)); step(400); fine(what); };
const mangas = [...k.files.keys()].filter((f) => f.endsWith(".cbz")).sort(); assert.ok(mangas.length > 1, "there is manga to read");
k.go("home"); step(300); k.open(mangas[0]); step(4000); fine("a manga"); const reading = top(); const page = () => reading.getCurrentPage(); assert.equal(k.page(), undefined, "only the book");
// The page has the whole screen: KOReader's strip for the page number is gone, ours lies on the page.
{
  assert.equal(reading.zooming.zoom, 1, "a page made for the screen isn't shrunk"); assert.equal(reading.view.footer_visible, false);
  const ink = (x0, y0, x1, y1) => { let n = 0; for (let y = Math.round(y0); y < y1; y++) for (let x = Math.round(x0); x < x1; x++) if (k.screen.d[y * W + x] < 250) n++; return n; };
  const line = (v) => { get(k.G.require("tindle/prefs"), "set")("reading", "manga", v); k.UI.setDirty(k.UI, reading, "full"); step(400); fine("the line, " + v); return [ink(0, 0, W, W * 0.033), ink(W * 0.8, H - W * 0.026, W, H)].map((n) => n > 5); };
  assert.deepEqual(line("off"), [false, false], "nothing on the page"); assert.deepEqual(line("small"), [false, true], "the time and the page in the corner"); assert.deepEqual(line("top"), [true, false], "one line, on top");
}
k.gesture("hold", W * 0.8, H * 0.7); step(300); fine("looking closer"); is("mapw");
k.gesture("hold_pan", W * 0.6, H * 0.6, undefined, { start_pos: { x: W * 0.8, y: H * 0.7 }, relative: { x: -W * 0.2, y: -H * 0.1 } }); k.gesture("hold_release", W * 0.6, H * 0.6); step(300);
const spot = () => { const s = get(k.page().it, "now"); return [get(s, "x"), get(s, "y")]; }, map = () => { const m = get(k.page().it, "map"); return [get(m, "x"), get(m, "y")]; };
{ const [mx, my] = map(), was = spot(); k.gesture("pan", mx + 20, my + 20, undefined, { start_pos: { x: mx + 60, y: my + 60 }, relative: { x: -40, y: -40 } }); k.gesture("pan_release", mx + 20, my + 20); step(300); assert.notDeepEqual(spot(), was, "the frame moves the view"); }
for (const [x, y] of [[0, 0], [1, 1], [0, 1], [1, 0]]) { k.gesture("swipe", W / 2, H / 2, "west", { end_pos: { x: W / 2 + (x ? -2 : 2) * W, y: H / 2 + (y ? -2 : 2) * H } }); step(300); fine("a corner"); const [sx, sy] = spot(); assert.ok(sx > 0 && sx < 1 && sy > 0 && sy < 1 && sx > 0.5 === !!x && sy > 0.5 === !!y, "to the corner, not over the edge"); }
press("step", 1); press("step", 1); press("step", -1); press("map"); k.gesture("tap", W / 2, H / 3); step(300); k.gesture("tap", W / 2, H / 3); step(300); fine("the map comes and goes"); press("close"); assert.equal(top(), reading, "closing is the book again");
const bar = () => { k.gesture("tap", W / 2, H * 0.95); step(400); fine("the reading bar"); };
bar(); press("leaf", 1); assert.equal(page(), 2, "the arrow is one page"); press("leaf", -1); press("leaf", 1); press("light", 6); press("flip", "light"); press("flip", "light"); press("whole"); press("cover"); press("cover"); for (const [w, a] of [["flip", "warmth"], ["zoom", "pagewidth"], ["zoom", "page"], ["ink", 2], ["crisp", 2], ["crisp", 1], ["way", false], ["way", true]]) press(w, a);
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
  const jobs = need("ffi/util"), run = jobs.runInSubProcess; let said = ""; jobs.runInSubProcess = (f) => { f(1, 5); return new Multi([new Host({ done: true }), 6]); }; jobs.writeToFD = (_fd, text) => { said = text; }; jobs.readAllFromFD = () => said;
  const next = paper(); for (const n of ["getFullPageHash", "renderPage"]) next.put(n, n === "renderPage" ? render : (_d, p, zoom, _t, gamma) => `next${p}|${zoom}|${gamma}`);
  next.put("getPageCount", () => 20); next.put("getNativePageDimensions", () => toLua({ w: W, h: H })); next.put("close", () => {});
  loaded.put("document/documentregistry", new Host({ openDocument: () => next }));
  const ui = toLua({ view: { state: { gamma: 2, saturation: 1 } }, zooming: { zoom_mode: "page", dimen: { w: W, h: H } }, document: { file: mangas[0], render_mode: 0 } });
  call(Room, "ahead", ui, mangas[1], 1, () => {}); step(3000); fine("getting the next chapter ready"); assert.match(said, /^1 20 next1\|1\|2\|t1$/, "it says which page: " + said);
  k.screen.d.fill(9); let shows = 0; need("device").screen.refreshPartial = () => { shows++; };
  assert.equal(one(call(Room, "show", ui, mangas[0])), false, "not for another chapter"); call(Room, "forget"); call(Room, "ahead", ui, mangas[1], 1, () => {}); step(3000);
  assert.equal(one(call(Room, "show", ui, mangas[1])), true, "its first page is up"); assert.equal(shows, 1); assert.ok(k.screen.d[50 * W + 30] < 100 && k.screen.d[50 * W + 50] === 255, "that very page");
  assert.equal(one(call(Room, "show", ui, mangas[1])), false, "once"); call(Room, "forget"); jobs.runInSubProcess = run; loaded.put("document/document", was); loaded.put("document/doccache", undefined); fine("drawing pages");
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
// The desk clock, all ways round, and leaving it from each.
for (let side = 0; side < 4; side++) { k.go("desk"); step(130000); fine("the desk clock, " + side); k.gesture("tap", side % 3 === 0 ? W - 20 : side === 1 ? 20 : W - 20, side % 3 === 0 ? 20 : side === 1 ? 20 : H - 20); step(300); assert.equal(get(k.page().it, "side"), (side + 1) % 3, "it turned"); fine("turned"); k.gesture("tap", W / 2, H / 2); step(300); assert.equal(k.page().place, "more", "and out"); }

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
