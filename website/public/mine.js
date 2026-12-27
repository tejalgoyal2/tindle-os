// The Kindle page. On the left what your Kindle looks like, on the right one card with how it's doing
// and the settings, folded, each saying what it's set to. What you pick shows in the picture right away
// and on the real one with its next sync.
import { kindle, looks } from "./kindle/screen.js";
import { mirror, ownOf, readerOf, SAMPLE } from "./kindle/mirror.js";
import { get, toLua } from "./kindle/lua.js";
import { features, picks as choose, choice } from "./features.js";
import { make } from "./app.js";
import { wallpapers } from "./walls.js";
import { stats } from "./stats.js";

const $ = (q, from = document) => from.querySelector(q);
const YES = [["On", true], ["Off", false]];
const SHOWN = [["A line on top", "top"], ["Time and page", "small"], ["Nothing", "off"]];
// Setting, what it's called, the choices, and what a Kindle does until you choose.
const READING = [
  ["size", "Text", [["Small", 20], ["Medium", 22], ["Large", 27], ["Huge", 33]], 22], ["lines", "Lines", [["Tight", 90], ["Normal", 100], ["Airy", 120]], 100], ["margins", "Margins", [["Narrow", 10], ["Normal", 20], ["Wide", 50], ["Very wide", 70]], 10],
  ["books", "Books show", SHOWN, "top"], ["manga", "Manga show", SHOWN, "top"],
];
const RARE = [
  ["dark", "Darker text", [["Off", 0], ["A little", 1], ["More", 2], ["Most", 3]], 0], ["sides", "Next page in books", [["Tap right", "normal"], ["Tap left", "swapped"]], "normal"],
  ["words", "Save words I look up", YES, false],
];
const SHOW = [["Surprise me", "mix"], ["Wallpapers", "walls"], ["My month", "month"], ["A line I marked", "line"], ["Cover of my book", "cover"]];
const AFTER = [["5 min", 300], ["10 min", 600], ["15 min", 900], ["30 min", 1800], ["1 hour", 3600]];
const CLEAN = [["page", 1], ["6 pages", 6], ["12 pages", 12], ["30 pages", 30]];
const MANGA = [["style", "On the shelf", [["Boxes", "box"], ["Covers", "cover"], ["Spines", "spines"]], "box"], ["view", "Chapters", [["List", "list"], ["Covers", "covers"], ["Numbers", "numbers"]], "list"],
  ["rtl", "Pages turn", [["Right to left", true], ["Left to right", false]], true]];
const HOMES = [["Today", "home"], ["The whole month", "month"], ["Library", "shelves"]];
const PARTS = ["calendar", "reading", "sleep", "manga", "features", "light", "clock", "focus", "start"];
const VIEWS = [["Today", "home"], ["Month", "month"], ["Library", "shelves"], ["Reading", "book"], ["Asleep", "sleep"]];
const GROUPS = { "look-part": "home", "read-part": "book", "sleep-part": "sleep", "wall-part": "sleep", "on-part": "home" };
let state, k = null, turn = 0, showing = "home", over = false, known = "", made = "";
const plain = (name) => { const { at: _, ...s } = state.book.s.get(name) ?? {}; return s; };
const named = (list, v) => list.find((c) => c[1] === v)?.[0];

function drawViews() { $("#views").replaceChildren(...VIEWS.map(([text, v]) => { const b = make("button", { type: "button", textContent: text, onclick: () => show(v) }); b.dataset.f = "see." + v; b.setAttribute("aria-pressed", !over && showing === v); return b; })); }
function show(what) {
  wallpapers.hide(); over = false; showing = what; drawViews();
  if (!k) return;
  if (k.asleep) k.wake();
  if (what === "sleep") k.sleep(); else if (what === "book") k.open(SAMPLE); else if (what === "manga") k.open([...k.files.keys()].find((f) => /\/Tindle\/Manga\/.+\.\w+$/.test(f)) ?? SAMPLE); else k.go(what);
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
  const own = get(k.G.require("tindle/store"), "file"); for (const [name, v] of ownOf(state.book.s)) get(own, "saveSetting")(own, name, v);
  k.change((kinds) => { for (const [n, v] of s) kinds.raw("s").put(toLua(n), toLua(v)); });
}
function set(name, field, value, what) { state.put("s:" + name, { ...plain(name), [field]: value }); tell(); show(what); }

const picks = (name, [field, title, choices, otherwise], what) => choose(title, choices, plain(name)[field] ?? otherwise, (v) => set(name, field, v, what), `${name}.${field}`);
const pull = (name, [field, title, choices, otherwise], what) => choice(title, choices, plain(name)[field] ?? otherwise, (v) => set(name, field, v, what), `${name}.${field}`);
// An hour of the day, written the way the Kindle's clock is set.
const hours = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => { const h = from + i; return [plain("clock").h24 === false ? `${h % 12 || 12} ${h < 12 ? "am" : "pm"}` : `${String(h).padStart(2, "0")}:00`, h]; });
function drawSleep() {
  const now = plain("sleep"), on = (plain("light").evening ?? 0) > 0;
  $("#sleeps").replaceChildren(...[
    choose("While asleep, show", SHOW, now.own === false ? null : now.show ?? "mix", (v) => { state.put("s:sleep", { ...now, show: v, own: true }); tell(); show("sleep"); }, "sleep.show"),
    pull("sleep", ["after", "Fall asleep after", AFTER, 900], "home"),
    choose("Warmer in the evening", [["Off", 0], ...[2, 4, 6, 8, 10].map((n) => [String(n), n])], plain("light").evening ?? 0, (v) => set("light", "evening", v, "home"), "light.evening"),
    on && make("div", { className: "pair" }, pull("light", ["from", "From", hours(17, 23), 20], "home"), pull("light", ["till", "Until", hours(5, 9), 7], "home")),
    pull("reading", ["clean", "Clean the screen every", CLEAN, 6], "book"),
    pull("clock", ["h24", "Clock", [["24-hour", true], ["12-hour", false]], true], "home")].filter(Boolean));
}

// The small pictures of the looks, with your own month in them.
let shots = new Map();
async function pictures(data, mine) {
  const p = await kindle(document.createElement("div"), { ...data, wide: 240, still: true }), all = new Map();
  for (const l of looks) {
    if (mine !== turn) return;
    p.look(l.id); await new Promise((r) => setTimeout(r, 60));
    const c = document.createElement("canvas"), s = p.canvas; c.width = s.width; c.height = Math.round(s.width * 0.86); c.getContext("2d").drawImage(s, 0, 0); all.set(l.id, c);
  }
  shots = all; drawLooks();
}
function drawLooks() {
  const { look = "valley", trees } = plain("calendar"), here = looks.find((l) => l.id === look) ?? looks[0];
  const all = [...looks.filter((l) => !l.own), ...looks.filter((l) => l.own)], face = (l) => { const b = make("button", { type: "button", onclick: () => set("calendar", "look", l.id, "home") }, shots.get(l.id) ?? make("i"), l.title); b.dataset.f = "look." + l.id; b.setAttribute("aria-pressed", l === here); return b; };
  // The five newest, and yours if it's another one; the rest are one press away.
  $("#faces").replaceChildren(...all.filter((l, i) => i < 5 || l === here).map(face));
  $("#faces-more div").replaceChildren(...all.filter((l, i) => i >= 5 && l !== here).map(face));
  $("#face-says").textContent = here.says;
  $("#with-trees").checked = trees === true; $("#with-trees").closest("label").hidden = here.id !== "valley";
}

// Everything the copy is made of besides the settings: when that changes, a new copy is made behind the
// old one and takes its place.
const stuff = () => JSON.stringify([state.about.pictures?.map((p) => p.id), state.about.covers?.length, [...state.book.b].filter(([, b]) => !b.gone).length, state.about.device?.reading, state.today, [...state.book.t].length, [...state.book.m].length, [...state.book.e].length]);
async function start() {
  const mine = ++turn, now = stuff();
  made = now;
  try {
    const data = await mirror(state);
    if (mine !== turn) return;
    const box = make("div"), next = await kindle(box, { ...data, still: true, wide: $("#mirror").clientWidth || 400 });
    if (mine !== turn) return;
    next.canvas.tabIndex = -1; k = next; known = "";
    tell(); if (!over) { const what = showing; show(what); }
    $("#mirror").replaceChildren(box); $("#drawing").hidden = true;
    await new Promise((r) => setTimeout(r, 200));
    if (mine === turn && !shots.size) await pictures(await mirror(state), mine);
  } catch (e) {
    console.error(e);
    if (mine === turn && !k) $("#drawing").textContent = "The picture couldn't be drawn. Everything else still works.";
  }
}

function drawSays() {
  const r = plain("reading"), s = plain("sleep"), evening = plain("light").evening ?? 0, look = plain("calendar").look ?? "valley", device = state.about.device ?? {};
  const says = { "look-part": looks.find((l) => l.id === look)?.title ?? "", "read-part": `${named(READING[0][2], r.size ?? 22) ?? "Your own"} text`, "sleep-part": [named(SHOW, s.show ?? "mix"), evening > 0 && "warmer evenings"].filter(Boolean).join(", "), "wall-part": wallpapers.says(), "on-part": features.says(), "detail-part": device.build ? `Version ${device.build}` : "" };
  for (const [id, text] of Object.entries(says)) $(`#${id} > summary span`).textContent = text;
}
// How manga stand on the shelf: asked on the Library page, where they are.
export const drawManga = () => $("#mangas").replaceChildren(...MANGA.map((f) => picks("manga", f, "shelves")));

export const mine = {
  draw() {
    const { kindle: paired, pictures: walls = [] } = state.about, seen = paired?.seen ?? 0;
    const late = PARTS.some((n) => (state.book.s.get(n)?.at ?? 0) * 1000 > seen) || walls.some((p) => p.at > seen);
    stats.draw(state);
    $("#carry").textContent = !paired ? "Connect a Kindle and it follows what you pick here." : late ? "Your latest changes reach the Kindle with its next sync." : "Your Kindle is up to date.";
    features.draw(); drawLooks(); drawSleep(); wallpapers.draw(); drawViews(); drawSays();
    $("#opens").replaceChildren(choose("Home opens", HOMES, plain("start").page ?? "home", (v) => set("start", "page", v, v), "start.page"));
    $("#reads").replaceChildren(...READING.map((f) => picks("reading", f, f[0] === "manga" ? "manga" : "book")));
    $("#reads-more").replaceChildren(...RARE.map((f) => picks("reading", f, "book")));
    if (stuff() !== made) start(); else tell();
  },
  start(s) {
    state = s;
    wallpapers.start(s, { shown: (yes) => { over = yes; drawViews(); if (!yes) show(showing); } });
    features.start(s, { shown: () => { tell(); show("home"); } });
    $("#with-trees").onchange = (e) => set("calendar", "trees", e.target.checked, "home");
    // The groups you left open are open again next time.
    const open = new Set((localStorage.getItem("open") ?? "look-part").split(" "));
    for (const d of document.querySelectorAll("details.group")) {
      d.open = open.has(d.id);
      d.addEventListener("toggle", () => { if (d.open) open.add(d.id); else open.delete(d.id); try { localStorage.setItem("open", [...open].join(" ")); } catch {} });
      $("summary", d).addEventListener("click", () => { if (!d.open && GROUPS[d.id]) show(GROUPS[d.id]); });
    }
  },
};
