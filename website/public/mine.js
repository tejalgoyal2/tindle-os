// The Kindle page: what the Kindle says about itself, then how it looks, reads and sleeps. What you
// pick shows on the copy next to it right away, and on the real one with its next sync.
import { kindle, looks } from "./kindle/screen.js";
import { mirror, readerOf, SAMPLE } from "./kindle/mirror.js";
import { get, set as put, toLua } from "./kindle/lua.js";
import { features, picks as choose } from "./features.js";
import { make } from "./app.js";
import { wallpapers } from "./walls.js";
import { stats } from "./stats.js";

const $ = (q, from = document) => from.querySelector(q);
const YES = [["Yes", true], ["No", false]];
// Setting, what it's called, the choices, and what a Kindle does until you choose.
const READING = [
  ["size", "Text size for new books", [["Small", 20], ["Medium", 22], ["Large", 27], ["Huge", 33]], 22], ["lines", "Room between lines", [["Tight", 90], ["Normal", 100], ["Airy", 120]], 100], ["margins", "Margins", [["Narrow", 10], ["Normal", 20], ["Wide", 50], ["Very wide", 70]], 10],
  ["footer", "Page number at the bottom", YES, true], ["dark", "Darker text", [["Off", 0], ["A little", 1], ["More", 2], ["Most", 3]], 0], ["sides", "Tap to go forward", [["Right side", "normal"], ["Left side", "swapped"]], "normal"], ["clean", "Clean the screen every", [["page", 1], ["6 pages", 6], ["12 pages", 12], ["30 pages", 30]], 6], ["words", "Keep the words I look up", YES, false],
];
const SLEEP = [
  ["show", "Show", [["A bit of everything", "mix"], ["My month", "month"], ["Wallpapers", "walls"], ["A line I marked", "line"], ["My book", "cover"]], "mix"], ["after", "Fall asleep after", [["5 min", 300], ["10 min", 600], ["15 min", 900], ["30 min", 1800], ["1 hour", 3600]], 900], ["own", "Show Tindle while asleep", YES, true],
];
const PARTS = ["calendar", "reading", "sleep", "manga", "features", "light", "clock", "focus"];
const MANGA = [["style", "Show each series as", [["Boxes", "box"], ["Covers", "cover"], ["Spines", "spines"]], "box"], ["view", "Chapters show as", [["List", "list"], ["Covers", "covers"], ["Numbers", "numbers"]], "list"],
  ["rtl", "Pages turn", [["Right to left", true], ["Left to right", false]], true]];
let state, k = null, making = null, showing = "home", known = "";
const plain = (name) => { const { at: _, ...s } = state.book.s.get(name) ?? {}; return s; };

function show(what) {
  showing = what;
  if (!k) return;
  if (k.asleep) k.wake();
  if (what === "sleep") k.sleep(); else if (what === "book") k.open(SAMPLE); else k.go(what);
  if (what === "shelves") toManga();
}
// A full bookcase starts with your books, so turn to the shelf the manga are on.
function toManga() {
  try {
    const it = k.page()?.it, at = it && get(it, "planks")?.a.findIndex((p) => get(p, "label") === "Manga");
    if (at > 0) { put(it, "from", at + 1); k.change(() => {}); }
  } catch (e) { console.warn("manga shelf:", e); }
}
// The copy hears about a choice the way the real one does: as a settings record.
function tell() {
  if (!k) return;
  // Tags, and series that turn their own way, have a record each.
  const each = [...state.book.s.keys()].filter((n) => /^(tag|way):/.test(n)).sort();
  const s = [...PARTS, ...each].map((n) => [n, state.book.s.get(n)]).filter(([, v]) => v), now = JSON.stringify(s);
  if (now === known) return;
  known = now;
  for (const l of looks) k.files.set(`/koreader/tindle/looks/${l.id}/look.lua`, { data: "", at: 1 });
  for (const [name, v] of readerOf(plain("reading"))) k.G.G_reader_settings.data.put(name, v);
  k.change((kinds) => { for (const [n, v] of s) kinds.raw("s").put(toLua(n), toLua(v)); });
}
function set(name, field, value, what) { state.put("s:" + name, { ...plain(name), [field]: value }); tell(); show(what); }

const picks = (name, [field, title, choices, otherwise], what) =>
  choose(title, choices, plain(name)[field] ?? otherwise, (v) => set(name, field, v, what), `${name}.${field}`);
// An hour of the day, written the way the Kindle's clock is set.
const hours = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => { const h = from + i; return [plain("clock").h24 === false ? `${h % 12 || 12} ${h < 12 ? "am" : "pm"}` : `${String(h).padStart(2, "0")}:00`, h]; });
function drawLight() {
  const on = (plain("light").evening ?? 0) > 0;
  $("#lights").replaceChildren(...[picks("light", ["evening", "Warmth in the evening", [["Off", 0], ...[2, 4, 6, 8, 10].map((n) => [String(n), n])], 0], "home"),
    on && picks("light", ["from", "From", hours(17, 23), 20], "home"), on && picks("light", ["till", "Till", hours(5, 9), 7], "home"),
    picks("clock", ["h24", "Clock", [["24-hour", true], ["12-hour", false]], true], "home")].filter(Boolean));
}

// The small pictures of the looks, with your own month in them.
async function pictures(data) {
  const p = await kindle(document.createElement("div"), { ...data, wide: 240, still: true }), made = new Map();
  for (const l of looks) {
    p.look(l.id); await new Promise((r) => setTimeout(r, 120));
    const c = document.createElement("canvas"), s = p.canvas; c.width = s.width; c.height = Math.round(s.width * 0.82); c.getContext("2d").drawImage(s, 0, 0); made.set(l.id, c);
  }
  return made;
}
let shots = new Map();
function drawLooks() {
  const { look = "valley", trees } = plain("calendar"), here = looks.find((l) => l.id === look) ?? looks[0];
  $("#faces").replaceChildren(...looks.map((l) => { const b = make("button", { type: "button", onclick: () => set("calendar", "look", l.id, "home") }, shots.get(l.id) ?? make("i"), l.title); b.dataset.f = "look." + l.id; b.setAttribute("aria-pressed", l === here); return b; }));
  $("#face-says").textContent = here.says;
  $("#with-trees").checked = trees === true; $("#with-trees").closest("label").hidden = here.id !== "valley";
}

async function start() {
  const data = await mirror(state);
  k = await kindle($("#mirror"), { ...data, label: "A copy of your Kindle. Tap it." });
  known = ""; tell(); show(showing);
  shots = await pictures(await mirror(state)); drawLooks();
}

export const mine = {
  draw() {
    const { kindle: paired } = state.about, late = PARTS.some((n) => (state.book.s.get(n)?.at ?? 0) * 1000 > (paired?.seen ?? 0));
    stats.draw(state);
    features.draw();
    $("#carry").textContent = !paired ? "Once a Kindle is connected, it follows what you pick here." : late ? "Your Kindle hasn't heard about your latest change yet. On it: More, then Sync." : "Your Kindle has all of these settings.";
    drawLooks();
    $("#reads").replaceChildren(...READING.map((f) => picks("reading", f, "book")));
    $("#sleeps").replaceChildren(...SLEEP.map((f) => picks("sleep", f, "sleep")));
    $("#mangas").replaceChildren(...MANGA.map((f) => picks("manga", f, "shelves")));
    drawLight();
    wallpapers.draw();
    making ??= start().catch((e) => { console.error(e); $("#mirror").textContent = "The copy couldn't be drawn. Everything on the right still works."; });
    tell();
  },
  // Your things may have changed on another page: make a new copy next time.
  forget() { wallpapers.forget(); if (making) { making = null; k = null; $("#mirror").replaceChildren(); } },
  start(s) {
    state = s;
    wallpapers.start(s, { shown: () => show("sleep") });
    features.start(s, { shown: () => show("home") });
    $("#with-trees").onchange = (e) => set("calendar", "trees", e.target.checked, "home");
    for (const [id, what] of [["#look-part", "home"], ["#read-part", "book"], ["#sleep-part", "sleep"], ["#manga-part", "shelves"], ["#on-part", "home"]]) $(id + " h2").onclick = () => show(what);
  },
};
