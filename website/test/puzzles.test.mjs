// The small puzzles: every board has exactly one answer (checked by solvers written here, not the
// Kindle's own), games can be played to the end by tapping, and nothing saved can trip them up.
import assert from "node:assert/strict";
import { demo } from "../public/kindle/demo.js";
import { Bitmap, koreader } from "../public/kindle/koreader.js";
import { Ptr, Table, all, clock, first, fromLua, get, toLua } from "../public/kindle/lua.js";
import { code, files, lookCode } from "../public/kindle/tindle.js";

const outside = (p, k) => { const i = p.o + Math.trunc(k), wide = p.a.wide; if (!(i >= 0 && i < p.a.length) || (wide && Math.floor(i / wide) !== Math.floor(p.o / wide))) throw new Error(`outside the picture: ${k} from ${p.o}`); };
const pixels = Object.getPrototypeOf(new Bitmap(1, 1).getPixelP(new Bitmap(1, 1), 0, 0));
for (const proto of [Ptr.prototype, pixels]) { const at = proto.at; proto.at = function (k) { outside(this, k); return at.call(this, k); }; }
Ptr.prototype.write = function (k, v) { outside(this, k); this.a[this.o + Math.trunc(k)] = v; };

const W = Number(process.env.WIDE ?? 632), H = Math.round((W * 1696) / 1272), px = (n) => Math.floor((n * W) / 1264 + 0.5), later = []; let time = 0, n = 0;
const step = (ms = 400) => { time += ms; for (;;) { later.sort((a, b) => a.at - b.at || a.n - b.n); if (!later.length || later[0].at > time) return; later.shift().f(); } };
const trouble = [], open = [], d = demo();
const glyph = (size) => { const w = Math.max(2, Math.round(size * 0.5)), h = Math.ceil(size * 1.6); return { w, h, left: 1, base: Math.ceil(size * 1.15), a: new Uint8Array(w * h).fill(90) }; };
const k = koreader({
  ...d, W, H, code, lookCode, sync: () => [],
  files: new Map([...Object.entries(files).map(([name, data]) => ["/tindle/app/" + name, { data, at: 1 }]), ...Object.entries(d.files)]),
  draw: { width: (s, _f, size) => s.length * size * 0.5, letters: (_s, _f, size) => glyph(size), svg: (_n, h) => ({ w: h, h, d: new Uint8ClampedArray(h * h * 4).fill(120) }), picture: () => null, manga() {} },
  later: (f, ms) => { const t = { f, at: time + ms, n: n++ }; later.push(t); return t; }, never: (t) => { const i = later.indexOf(t); if (i >= 0) later.splice(i, 1); },
  show() {}, light() {}, dialog: (x) => { open.push(x); return () => { const i = open.indexOf(x); if (i >= 0) open.splice(i, 1); }; }, restart() {}, say() {}, trouble: (e) => trouble.push(String(e?.stack ?? e).slice(0, 900)),
});
const shout = console.error; console.error = (...a) => { trouble.push(a.join(" ").slice(0, 900)); };
const fine = (where) => { if (k.page()?.broken) trouble.push("broken page: " + k.page().broken); if (trouble.length) { shout(where, "\n" + trouble.join("\n")); process.exit(1); } };
process.on("exit", (c) => { if (c && trouble.length) shout(trouble.join("\n")); });

k.start(); step(3000); fine("start");
const lib = (name) => k.G.require("tindle/" + name), Store = lib("store"), file = get(Store, "file"), today = () => first(get(Store, "today")());
const it = () => k.page().it, game = () => get(it(), "game"), list = (t) => (t ? [...t.a] : []), plain = (key) => list(get(game(), key));
const hits = (what) => list(get(it(), "hits")).filter((h) => get(h, "what") === what);
const has = (what) => hits(what).length > 0;
const go = (page) => { k.go(page); step(); fine(page); assert.equal(k.page().place, "puzzles"); };
// `press` taps without waiting for the screen, which is how a quick finger goes and keeps this test quick.
let presses = 0;
const press = (what, arg) => {
  const h = hits(what).reverse().find((x) => arg === undefined || get(x, "arg") === arg);
  assert.ok(h, `nothing to tap: ${what} ${arg ?? ""}`);
  k.gesture("tap", get(h, "x") + get(h, "w") / 2, get(h, "y") + get(h, "h") / 2); if (++presses % 8 === 0) step();
};
const tap = (what, arg) => { press(what, arg); step(); fine(`tap ${what} ${arg ?? ""}`); };
// Everything you can press in a puzzle is big enough for a finger.
const roomy = () => { for (const h of list(get(it(), "hits"))) if (!["back", "resume", "power"].includes(get(h, "what"))) assert.ok(get(h, "w") >= px(84) && get(h, "h") >= px(84), `small target: ${get(h, "what")} ${get(h, "w")}x${get(h, "h")}`); };
const stats = (key) => { const s = file.readSetting(file, key + "_stats"), of = (name) => get(s, name); return { solved: (l) => get(of("solved"), l), best: (l) => get(of("best"), l), day: (day) => get(of("days"), day), last: get(s, "last") }; };
const dialog = (yes) => { const x = open.pop(); assert.ok(x, "a question"); x.buttons[yes ? 1 : 0][1]?.(); step(); fine("answering"); };

// Solvers of our own ------------------------------------------------------------------------
const bits = (v) => { let c = 0; for (; v; v &= v - 1) c++; return c; };
function campAnswers(size, trees, need) { // row by row: which cells of each row hold a tent
  const rows = [];
  for (let r = 0; r < size; r++) {
    let taken = 0; for (let c = 0; c < size; c++) if (trees[r * size + c]) taken |= 1 << c;
    rows.push([]); for (let m = 0; m < 1 << size; m++) if (!(m & taken) && !(m & (m << 1)) && bits(m) === need[r]) rows[r].push(m);
  }
  const chosen = [], left = need.slice(size); let found = 0;
  const near = (r, c) => [[r - 1, c], [r + 1, c], [r, c - 1], [r, c + 1]].filter(([y, x]) => y >= 0 && y < size && x >= 0 && x < size);
  const served = (r) => { for (let c = 0; c < size; c++) if (trees[r * size + c] && !near(r, c).some(([y, x]) => (chosen[y] >> x) & 1)) return false; return true; };
  const matched = () => {
    const owner = new Map();
    const give = (t, seen) => near(Math.floor(t / size), t % size).some(([y, x]) => { const j = y * size + x; if (!((chosen[y] >> x) & 1) || seen.has(j)) return false; seen.add(j); if (!owner.has(j) || give(owner.get(j), seen)) { owner.set(j, t); return true; } return false; });
    const all = trees.flatMap((t, i) => (t ? [i] : []));
    return all.every((t) => give(t, new Set())) && owner.size === chosen.reduce((s, m) => s + bits(m), 0);
  };
  const walk = (r) => {
    if (found > 1) return;
    if (r === size) { if (left.every((v) => v === 0) && served(size - 1) && matched()) found++; return; }
    if (left.some((v) => v > Math.ceil((size - r) / 2))) return;
    const above = r ? chosen[r - 1] : 0;
    for (const m of rows[r]) {
      if (m & (above | (above << 1) | (above >> 1))) continue;
      let ok = true; for (let c = 0; c < size; c++) if ((m >> c) & 1 && !left[c]) ok = false;
      if (!ok) continue;
      chosen[r] = m; for (let c = 0; c < size; c++) left[c] -= (m >> c) & 1;
      if (!r || served(r - 1)) walk(r + 1);
      for (let c = 0; c < size; c++) left[c] += (m >> c) & 1; chosen[r] = 0;
    }
  };
  walk(0);
  return found;
}
function skyAnswers(size, given) { // row by row, each column having to stay the start of some good column
  const good = []; for (let m = 0; m < 1 << size; m++) if (bits(m) === size / 2 && ![...Array(size - 2)].some((_, i) => [0, 7].includes((m >> i) & 7))) good.push(m);
  const fits = (at) => good.filter((m) => [...Array(size).keys()].every((i) => !given[at(i)] || ((m >> i) & 1) === (given[at(i)] === 1 ? 1 : 0)));
  const rows = [...Array(size).keys()].map((r) => fits((c) => r * size + c));
  const starts = [...Array(size).keys()].map((c) => { const s = new Set(); for (const m of fits((r) => r * size + c)) for (let r = 1; r <= size; r++) s.add(`${r},${m & ((1 << r) - 1)}`); return s; });
  const col = Array(size).fill(0); let found = 0;
  const walk = (r) => {
    if (found > 1) return;
    if (r === size) { found++; return; }
    for (const m of rows[r]) {
      let ok = true; for (let c = 0; c < size; c++) if (!starts[c].has(`${r + 1},${col[c] | (((m >> c) & 1) << r)}`)) { ok = false; break; }
      if (!ok) continue;
      for (let c = 0; c < size; c++) col[c] |= ((m >> c) & 1) << r;
      walk(r + 1);
      for (let c = 0; c < size; c++) col[c] &= ~(1 << r);
    }
  };
  walk(0);
  return found;
}

// Boards -------------------------------------------------------------------------------------
k.G.math.randomseed(20260101);
const Camp = lib("camp"), Sunmoon = lib("sunmoon"), Twins = lib("twins"), Letters = lib("letters"), times = [];
const timed = (name, count, make, check) => {
  let total = 0, most = 0;
  for (let i = 0; i < count; i++) { const from = performance.now(), made = all(make()), took = performance.now() - from; total += took; most = Math.max(most, took); check(made); }
  times.push(`${name} ${(total / count).toFixed(1)} ms (worst ${most.toFixed(0)})`);
  return total / count;
};
for (const [size, tents, count] of [[7, 10, 40], [9, 16, 40], [10, 20, 10]]) {
  const usual = timed(`campsite ${size}`, count, () => get(Camp, "build")(size, tents), ([answer, trees, need]) => {
    const camp = list(answer), wood = list(trees), want = list(need), at = camp.flatMap((v, i) => (v ? [i] : []));
    assert.equal(at.length, wood.filter(Boolean).length); assert.ok(at.length >= tents - 3, "hardly fewer tents than asked: " + at.length);
    for (let r = 0; r < size; r++) { assert.equal(at.filter((i) => Math.floor(i / size) === r).length, want[r]); assert.equal(at.filter((i) => i % size === r).length, want[size + r]); }
    for (const a of at) for (const b of at) if (a !== b) assert.ok(Math.abs((a % size) - (b % size)) > 1 || Math.abs(Math.floor(a / size) - Math.floor(b / size)) > 1, "tents touch");
    assert.equal(campAnswers(size, wood, want), 1, `one answer, ${size}`);
  });
  assert.ok(usual < 150, "quick enough: " + usual);
}
for (const [size, extra, count] of [[6, 4, 40], [8, 4, 40], [10, 0, 10]]) {
  const usual = timed(`day and night ${size}`, count, () => get(Sunmoon, "build")(size, extra), ([given, answer]) => {
    const some = list(given), full = list(answer);
    assert.ok(some.every((v, i) => !v || v === full[i])); assert.equal(skyAnswers(size, full), 1, "the answer keeps the rules"); assert.equal(skyAnswers(size, some), 1, `one answer, ${size}`);
  });
  assert.ok(usual < 150, "quick enough: " + usual);
}
assert.equal(campAnswers(3, [0, 1, 0, 0, 0, 0, 0, 0, 0], [1, 0, 0, 1, 0, 0]), 1, "the checker counts");
assert.equal(campAnswers(3, [0, 1, 0, 0, 0, 0, 0, 0, 0], [1, 0, 0, 1, 0, 1]), 0);
assert.equal(skyAnswers(4, Array(16).fill(0)) , 2, "and stops at two");

// How letters are marked, by a second reckoning.
const marks = (word, guess) => list(first(get(Letters, "marks")(word, guess)));
const reckon = (word, guess) => { const out = [...guess].map((c, i) => (word[i] === c ? 3 : 1)), left = [...word].filter((_, i) => out[i] !== 3); [...guess].forEach((c, i) => { const at = left.indexOf(c); if (out[i] !== 3 && at >= 0) { out[i] = 2; left.splice(at, 1); } }); return out; };
for (const [word, guess, want] of [["sleep", "eerie", [2, 2, 1, 1, 1]], ["eerie", "sleep", [1, 1, 2, 2, 1]], ["abbey", "bobby", [2, 1, 3, 1, 3]], ["crane", "eerie", [1, 1, 2, 1, 3]], ["sleep", "sleep", [3, 3, 3, 3, 3]], ["apple", "ppppp", [1, 3, 3, 1, 1]]]) assert.deepEqual(marks(word, guess), want, `${guess} at ${word}`);
const words = JSON.parse(Buffer.from(files["data/letters.json"], "latin1").toString()).words;
assert.ok(words.length >= 650, "plenty of words"); assert.equal(new Set(words.map((w) => w[0])).size, words.length, "each once");
for (const [w, means] of words) assert.ok(/^[a-z]{5}$/.test(w) && means.split(" ").length <= 8 && !/[!\u2014]/.test(means), "a good entry: " + w);
for (let i = 0; i < 400; i++) { const a = words[(i * 37) % words.length][0], b = words[(i * 101 + 7) % words.length][0]; assert.deepEqual(marks(a, b), reckon(a, b)); }
fine("letters");

// Playing ------------------------------------------------------------------------------------
// A habit that ticks itself when a puzzle is solved.
const habit = get(Store, "add")("Puzzle a day", "habit", today(), toLua({ auto: "puzzle" })), ticked = () => first(get(Store, "isDone")(get(habit, "id"), today()));
for (const key of ["camp", "sunmoon", "twins", "letters"]) { file.saveSetting(file, key, undefined); file.saveSetting(file, key + "_stats", undefined); }
go("puzzles"); assert.equal(hits("open").length, 5); roomy();
for (const page of ["sudoku", "camp", "sunmoon", "letters", "twins"]) { go("puzzles"); tap("open", page); assert.equal(k.page().place, "puzzles"); if (page !== "sudoku") { assert.ok(has("start")); roomy(); tap("back"); assert.equal(hits("open").length, 5, "back to the puzzles"); } }

const solveCamp = () => { const answer = plain("answer"), cells = plain("cells"); for (let i = 0; i < answer.length; i++) if (answer[i]) for (let v = cells[i]; v % 3 !== 1; v++) press("cell", i + 1); else if (cells[i] === 1) press("cell", i + 1); };
const solveSky = () => { const answer = plain("answer"), cells = plain("cells"), given = plain("given"); for (let i = 0; i < answer.length; i++) if (!given[i]) for (let v = cells[i]; v !== answer[i]; v = (v + 1) % 3) press("cell", i + 1); };
const solveTwins = () => { const face = plain("face"), found = plain("found"); if (plain("up").length) { k.gesture("tap", W / 2, px(30)); step(); } for (let a = 0; a < face.length; a++) if (!found[a]) { const b = face.indexOf(face[a], a + 1); found[b] = 1; press("card", a + 1); press("card", b + 1); } };
const type = (word) => { for (const c of word) press("type", c); tap("enter"); };
const solveLetters = () => type(get(game(), "word"));
const SOLVE = Object.fromEntries(Object.entries({ camp: solveCamp, sunmoon: solveSky, twins: solveTwins, letters: solveLetters }).map(([key, solve]) => [key, () => { solve(); step(); fine("solving " + key); }]));
const BOARD = { camp: "cell", sunmoon: "cell", twins: "card", letters: "type" };

for (const key of ["camp", "sunmoon", "twins", "letters"]) {
  go(key);
  const levels = key === "letters" ? [1] : [1, 2, 3];
  for (const level of levels) {
    tap("start", level); assert.ok(has(BOARD[key]) && has("leave"), key + " is on"); roomy();
    SOLVE[key]();
    assert.equal(get(game(), "done"), true, key + " solved"); assert.ok(has("start") && !has("leave"), "back in the lobby");
    assert.equal(stats(key).solved(level), 1); assert.ok(stats(key).best(level) >= 0);
  }
  assert.ok(ticked(), "the habit is ticked");
  // Today's, two days in a row.
  for (const day of [0, 1]) {
    clock.offset = day * 864e5; go(key);
    tap("start", 0); assert.equal(get(game(), "daily"), today());
    const made = () => JSON.stringify(fromLua(game()), ["word", "given", "trees", "face"]), was = made();
    tap("leave"); dialog(false); assert.ok(game(), "not thrown away"); tap("leave"); dialog(true); assert.equal(game(), undefined); assert.ok(has("start"));
    tap("start", 0); assert.equal(made(), was, "the same all day");
    SOLVE[key](); assert.equal(stats(key).day(today()), true);
  }
  if (key === "letters") { assert.equal(stats(key).last, today()); assert.equal(hits("start").length, 1, "one word a day"); }
  assert.equal(first(get(lib("puzzle"), "streak")(get(file.readSetting(file, key + "_stats"), "days"), today())), 2);
  go("puzzles"); clock.offset = 0;
}

// Undo, and a game that waits.
for (const key of ["camp", "sunmoon"]) {
  go(key); tap("start", 2);
  const free = hits("cell").map((h) => get(h, "arg")), fresh = plain("cells").join();
  for (const i of free.slice(0, 5)) tap("cell", i);
  const after = plain("cells").join(); assert.notEqual(after, fresh);
  for (let i = 0; i < 5; i++) tap("undo");
  assert.equal(plain("cells").join(), fresh, "undone"); assert.equal(plain("past").length, 0); tap("undo");
  for (let i = 0; i < 45; i++) tap("cell", free[0]);
  assert.equal(plain("past").length, 40, "only so far back");
  const kept = plain("cells").join(); go("home" === key ? key : "puzzles"); k.go("home"); step(); go(key);
  assert.equal(plain("cells").join(), kept, "it waited"); assert.ok(has("cell"));
  // As it comes back from disk.
  file.saveSetting(file, key, toLua(fromLua(game()))); go(key); assert.equal(plain("cells").join(), kept, "restored");
}
for (const key of ["twins", "letters"]) {
  go(key); tap("start", 1);
  if (key === "twins") tap("card", 3); else { type("about"); tap("type", "c"); }
  const was = JSON.stringify(fromLua(game()), ["face", "up", "tries", "typing", "word"]); k.go("home"); step(); go(key);
  file.saveSetting(file, key, toLua(fromLua(game()))); go(key);
  assert.equal(JSON.stringify(fromLua(game()), ["face", "up", "tries", "typing", "word"]), was, key + " restored");
}

// Grass, and hints that are never wrong.
go("camp"); tap("leave"); dialog(true); tap("start", 1);
{ const answer = plain("answer"); answer.forEach((v, i) => v && tap("cell", i + 1)); }
assert.equal(get(game(), "done"), true, "the tents alone are enough");
tap("start", 1); tap("grass");
{ const need = plain("need"), size = 7, cells = plain("cells"); cells.forEach((v, i) => assert.equal(v, plain("trees")[i] ? 0 : need[Math.floor(i / size)] === 0 || need[size + (i % size)] === 0 ? 2 : 0)); }
let hinted = 0; const said = new Set(), ask = (what) => { get(it(), "tapped")(it(), what); if (++presses % 6 === 0) { step(); fine(what); } };
for (const key of ["camp", "sunmoon"]) for (const level of [1, 2, 3]) {
  go(key); if (game() && !get(game(), "done")) { tap("leave"); dialog(true); }
  tap("start", level);
  // A mistake is pointed out first, and cleared.
  const i = key === "camp" ? plain("answer").findIndex((v, at) => !v && !plain("trees")[at]) : plain("given").findIndex((v) => !v);
  for (let t = key === "camp" || plain("answer")[i] === 2 ? 1 : 2; t > 0; t--) tap("cell", i + 1);
  tap("hint"); assert.equal(get(get(it(), "hint"), "wrong"), true); assert.equal(get(get(it(), "hint"), "at"), i + 1); roomy(); tap("apply"); assert.equal(plain("cells")[i], 0);
  for (let guard = 0; !get(game(), "done"); guard++) {
    assert.ok(guard < 120, "hints get there");
    ask("hint");
    const h = get(it(), "hint"), at = get(h, "at") - 1, value = get(h, "value"), truth = plain("answer")[at];
    assert.ok(!get(h, "wrong"), "nothing is wrong"); assert.equal(value, key === "camp" ? (truth ? 1 : 2) : truth, `a true hint: ${get(h, "text")}`);
    assert.notEqual(plain("cells")[at], value); said.add(get(h, "text").replace(/\d+/g, "")); hinted++;
    ask("apply");
  }
  step(); fine("hinted to the end");
}
assert.ok(![...said].some((s) => s.includes("!") || s.includes("\u2014")));
// From half-done boards too, asked directly.
for (const [name, Page] of [["camp", Camp], ["sunmoon", Sunmoon]]) for (let round = 0; round < 60; round++) {
  go(name); if (!game() || get(game(), "done") || round % 6 === 0) { if (game() && !get(game(), "done")) { tap("leave"); dialog(true); } tap("start", 1 + (round % 3)); }
  const answer = plain("answer"), given = name === "sunmoon" ? plain("given") : plain("trees");
  game().put("cells", toLua(answer.map((v, i) => (name === "sunmoon" ? (given[i] || (k.G.math.random() < (round % 6) / 6 ? v : 0)) : given[i] || k.G.math.random() >= (round % 6) / 6 ? 0 : v ? 1 : 2))));
  for (let guard = 0; guard < 8; guard++) {
    const h = first(get(Page, "think")(it())); if (!h) break;
    const at = get(h, "at") - 1; assert.equal(get(h, "value"), name === "camp" ? (answer[at] ? 1 : 2) : answer[at], `a true hint: ${get(h, "text")}`);
    game().raw("cells").put(at + 1, get(h, "value")); hinted++;
  }
}

// Pairs: two that differ stay open until the next tap, wherever it is.
go("twins"); if (!get(game(), "done")) { tap("leave"); dialog(true); } tap("start", 3);
{
  const face = plain("face"), b = face.findIndex((f) => f !== face[0]), c = face.findIndex((f, i) => i !== 0 && i !== b);
  tap("card", 1); assert.deepEqual(plain("up"), [1]); tap("card", 1); assert.deepEqual(plain("up"), [1]); tap("card", b + 1); assert.deepEqual(plain("up"), [1, b + 1]); assert.equal(get(game(), "turns"), 1);
  step(20000); assert.deepEqual(plain("up"), [1, b + 1], "nothing moves by itself");
  k.gesture("tap", W / 2, px(30)); step(); assert.deepEqual(plain("up"), [], "a tap anywhere");
  tap("card", 1); tap("card", b + 1); tap("card", 1); assert.deepEqual(plain("up"), [], "an open one only closes");
  tap("card", 1); tap("card", b + 1); tap("card", c + 1); assert.deepEqual(plain("up"), [c + 1], "a closed one opens");
  assert.equal(get(game(), "turns"), 3);
}

// Five letters: too short, erasing, and six wrong ones.
go("letters"); if (!get(game(), "done")) { tap("leave"); dialog(true); } tap("start", 1);
{
  const word = get(game(), "word"), wrong = word === "about" ? "crane" : "about", before = stats("letters").solved(1);
  tap("type", "a"); tap("enter"); assert.ok(get(it(), "said")); tap("erase"); assert.equal(get(it(), "said"), undefined); tap("erase"); assert.equal(get(game(), "typing"), "");
  for (const c of "eeeee") tap("type", c); tap("type", "e"); assert.equal(get(game(), "typing"), "eeeee"); tap("enter"); roomy();
  for (let i = 0; i < 5; i++) type(wrong);
  assert.equal(get(game(), "done"), true); assert.equal(plain("tries").length, 6); assert.equal(stats("letters").solved(1), before, "a miss isn't counted"); assert.ok(has("start"));
}

// Whatever got saved, no page minds.
const junk = [5, "x", true, {}, { level: 1 }, { level: 9, spent: 0, last: 0, past: [] }];
for (const key of ["camp", "sunmoon", "twins", "letters"]) {
  go(key); if (game() && !get(game(), "done")) { tap("leave"); dialog(true); } tap("start", key === "letters" ? 1 : 2);
  if (key === "twins") tap("card", 1); else if (key === "letters") type("about"); else tap("cell", get(hits("cell")[0], "arg"));
  const good = fromLua(game()), field = { camp: "cells", sunmoon: "cells", twins: "face", letters: "word" }[key];
  const broken = [...junk, { ...good, level: "1" }, { ...good, spent: "much" }, { ...good, past: 3 }, { ...good, [field]: undefined }, { ...good, [field]: [1, 2] }];
  if (key === "camp" || key === "sunmoon") broken.push({ ...good, cells: good.cells.map(() => 7) }, { ...good, cells: good.cells.map(() => "a") }, { ...good, past: [[1]] }, { ...good, answer: 1 });
  if (key === "twins") broken.push({ ...good, up: [99] }, { ...good, up: [1, 1] }, { ...good, face: good.face.map(() => 1) }, { ...good, found: [1] }, { ...good, turns: "?" });
  if (key === "letters") broken.push({ ...good, word: "no" }, { ...good, tries: [1] }, { ...good, typing: "toolong" }, { ...good, tries: Array(9).fill("about") });
  for (const bad of broken) {
    file.saveSetting(file, key, toLua(bad)); go(key);
    assert.equal(game(), undefined, `no game from ${JSON.stringify(bad).slice(0, 80)}`); assert.ok(has("start"));
  }
  for (const bad of ["x", 4, {}, { solved: "a", best: 2, days: false }, { solved: { 1: "lots" }, best: { 1: "no" }, days: {} }]) {
    file.saveSetting(file, key + "_stats", toLua(bad)); file.saveSetting(file, key, undefined); go(key); tap("start", 1); SOLVE[key](); assert.equal(get(game(), "done"), true);
  }
}
file.saveSetting(file, "sudoku", "junk"); file.saveSetting(file, "sudoku_stats", toLua({ days: 3 })); go("puzzles");

// And at any hour, at the real size of the screen too, a swipe goes where it should.
go("camp"); tap("start", 3); k.gesture("swipe", W / 2, H / 2, "east"); step(); fine("swipe back"); assert.equal(hits("open").length, 5);

console.error = shout;
console.log(`puzzles good: ${hinted} hints, all true. ${times.join(", ")}`);
process.exit(0);
