// The Kindle page: one entry for each place on the Kindle, and next to what you can set there a copy of your own
// Kindle showing just that. What you pick shows in it right away, and on the real one with its next sync.
import { $, change, make, plain, state } from "./core.js";
import { features } from "./features.js";
import { kindle, looks } from "./kindle/screen.js";
import { mirror, ownOf, readerOf, SAMPLE } from "./kindle/mirror.js";
import { get, toLua } from "./kindle/lua.js";
import { links } from "./links.js";
import { flip, picks, pull } from "./parts.js";
import { power } from "./power.js";
import { wallpapers } from "./walls.js";

// Setting, what it's called, the choices, and what a Kindle does until you choose.
const LINE = [["On", "top"], ["Only the time", "off"]];
const TEXT = [
  ["reading", "size", "Size", [["Small", 20], ["Medium", 22], ["Large", 27], ["Huge", 33]], 22], ["reading", "dark", "Darker", [["Off", 0], ["A little", 1], ["More", 2], ["Most", 3]], 0],
  ["reading", "lines", "Lines", [["Tight", 90], ["Normal", 100], ["Airy", 120]], 100], ["reading", "margins", "Margins", [["Narrow", 10], ["Normal", 20], ["Wide", 50], ["Very wide", 70]], 10],
];
const SHELF = [["manga", "style", "Shown as", [["Boxes", "box"], ["Covers", "cover"], ["Spines", "spines"]], "box"], ["manga", "view", "Chapters as", [["A list", "list"], ["Covers", "covers"], ["Numbers", "numbers"]], "list"]];
const SHOW = [["Surprise me", "mix"], ["Wallpapers", "walls"], ["My month", "month"], ["A line I marked", "line"], ["Cover of my book", "cover"]];
const AFTER = [["2 min", 120], ["5 min", 300], ["10 min", 600], ["15 min", 900], ["30 min", 1800]];
const CLEAN = [["Every page", 1], ["Every 6 pages", 6], ["Every 12 pages", 12], ["Every 30 pages", 30]];
const HOMES = [["Today", "home"], ["The whole month", "month"], ["Library", "shelves"]];
const PARTS = ["calendar", "reading", "sleep", "manga", "features", "light", "clock", "focus", "start", "sync"];

let k = null, last, turn = 0, showing = null, over = false, known = "", made = "", screen = null;
const named = (list, v) => list.find((c) => c[1] === v)?.[0];
const evening = () => plain("light").evening ?? 0;
const lookNow = () => looks.find((l) => l.id === (plain("calendar").look ?? "valley")) ?? looks[0];

// Each place: its name, what it's set to in a few words, and what the picture shows.
const SCREENS = {
  today: { name: "Today", says: () => lookNow().title, shows: "home" },
  reading: { name: "Books", says: () => `${named(TEXT[0][3], plain("reading").size ?? 22) ?? "Your own"} text`, shows: "book" },
  manga: { name: "Manga", says: () => ((plain("reading").manga ?? "top") === "top" ? "Line on top" : "Only the time on top"), shows: "manga" },
  pages: { name: "Pages", says: () => features.says(), shows: "more" },
  asleep: { name: "While it sleeps", says: () => named(SHOW, plain("sleep").show ?? "mix"), shows: "sleep" },
  light: { name: "Battery and light", says: () => power.says(), shows: "light" },
  links: { name: "Sync and connections", says: () => links.says(), shows: "wireless" },
};

// The picture ----------------------------------------------------------------------------------
function show(what) {
  wallpapers.hide(); over = false; showing = what;
  if (!k) return;
  if (k.asleep) k.wake();
  k.G.G_reader_settings.data.put("lastfile", last); // a sample was open, but you're still in your own book
  if (what === "sleep") k.sleep(); else if (what === "book") k.open(SAMPLE); else if (what === "manga") k.open([...k.files.keys()].find((f) => /\/Tindle\/Manga\/.+\.\w+$/.test(f)) ?? SAMPLE);
  else if (what === "light") k.go("setup", { what: "screen" }); else if (what === "wireless") k.go("setup", { what });
  else if (what === "chapters") { const first = get(k.G.require("tindle/library"), "scan")().raw("manga")?.a[0]; if (first) k.go("series", { series: first }); else k.go("shelves"); } else k.go(what);
}
// The copy hears about a choice the way the real one does: as a settings record.
function tell() {
  if (!k) return;
  // Tags, and series that turn their own way, have a record each.
  const { s: all } = state.book, each = [...all.keys()].filter((n) => /^(tag|way):/.test(n)).sort(), s = [...PARTS, ...each].map((n) => [n, all.get(n)]).filter(([, v]) => v), now = JSON.stringify(s);
  if (now === known) return;
  known = now;
  for (const l of looks) k.files.set(`/koreader/tindle/looks/${l.id}/look.lua`, { data: "", at: 1 });
  for (const [name, v] of readerOf(all)) k.G.G_reader_settings.data.put(name, v);
  const own = get(k.G.require("tindle/store"), "file"); for (const [name, v] of ownOf(all)) get(own, "saveSetting")(own, name, v);
  k.change((kinds) => { for (const [n, v] of s) kinds.raw("s").put(toLua(n), toLua(v)); });
}
const set = (name, field, what) => (v) => { change(name, { [field]: v }); tell(); show(what ?? SCREENS[screen].shows); };
const chosen = (name, field, choices, otherwise) => { const v = plain(name)[field] ?? otherwise; return choices === LINE && v !== "top" ? "off" : v; }; // there used to be a third
const row = ([name, field, title, choices, otherwise], what, says) => picks(title, choices, chosen(name, field, choices, otherwise), set(name, field, what), `${name}.${field}`, says);

// Everything the copy is made of besides the settings: when that changes, a new copy is made behind the
// old one and takes its place.
const stuff = () => { const { about, book, today } = state; return JSON.stringify([about.pictures?.map((p) => p.id), about.covers?.length, [...book.b].filter(([, b]) => !b.gone).length, about.device?.reading, today, book.t.size, book.m.size, book.e.size]); };
async function start() {
  const mine = ++turn;
  made = stuff();
  try {
    const data = await mirror(state);
    if (mine !== turn) return;
    const box = make("div"), next = await kindle(box, { ...data, still: true, wide: $("#mirror").clientWidth || 400 });
    if (mine !== turn) return;
    next.canvas.tabIndex = -1; k = next; known = ""; last = k.G.G_reader_settings.data.raw("lastfile");
    const drawn = new Promise((r) => { next.onchange(r); setTimeout(r, 2000); });
    tell(); if (!over) show(showing);
    await drawn; next.onchange(null); // the old picture stays until there's something to see
    if (mine !== turn) return;
    $("#mirror").replaceChildren(box); $("#drawing").hidden = true;
  } catch (e) {
    console.error(e);
    if (mine === turn && !k) $("#drawing").textContent = "The picture couldn't be drawn. Everything else still works.";
  }
}
// Next to the settings and on a wide Home page. Nothing is drawn while nobody sees it.
export const copy = {
  show(what) {
    if (!$("#copy").offsetParent) return;
    if (what && what !== showing) { showing = what; if (k && !over) show(what); }
    if (stuff() !== made) start(); else tell();
  },
};

// The small pictures of the looks, with your own month in them.
let shots = new Map(), taking = false;
async function pictures() {
  if (taking || shots.size) return;
  taking = true;
  const p = await kindle(document.createElement("div"), { ...(await mirror(state)), wide: 240, still: true }), all = new Map();
  p.go("home"); // the month, whatever Home opens
  for (const l of looks) {
    p.look(l.id); await new Promise((r) => setTimeout(r, 40));
    const c = document.createElement("canvas"), s = p.canvas; c.width = s.width; c.height = Math.round(s.width * 0.86); c.getContext("2d").drawImage(s, 0, 0); all.set(l.id, c);
  }
  shots = all; taking = false; if (screen === "today") drawLooks();
}
function drawLooks() {
  const here = lookNow(), all = [...looks.filter((l) => !l.own), ...looks.filter((l) => l.own)];
  $("#faces").replaceChildren(...all.map((l) => {
    const b = make("button", { type: "button", onclick: () => set("calendar", "look")(l.id) }, shots.get(l.id) ?? make("i"), l.title);
    b.dataset.f = "look." + l.id; b.setAttribute("aria-pressed", l === here);
    return b;
  }));
  $("#face-says").textContent = here.says;
}

// The places -----------------------------------------------------------------------------------
// An hour of the day, written the way the Kindle's clock is set.
const hours = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => { const h = from + i; return [plain("clock").h24 === false ? `${h % 12 || 12} ${h < 12 ? "AM" : "PM"}` : `${String(h).padStart(2, "0")}:00`, h]; });
const DRAW = {
  today() {
    drawLooks(); pictures().catch((e) => { taking = false; console.warn("looks:", e); });
    $("#today-rows").replaceChildren(...[
      lookNow().id === "valley" && flip("Grow trees", plain("calendar").trees === true, set("calendar", "trees"), "calendar.trees", "One for everything you finish."),
      picks("Home opens", HOMES, plain("start").page ?? "home", (v) => { change("start", { page: v }); tell(); show(v); }, "start.page"),
      flip("24-hour clock", plain("clock").h24 !== false, set("clock", "h24"), "clock.h24")].filter(Boolean));
  },
  reading() {
    $("#read-rows").replaceChildren(row(["reading", "books", "On top of the page", LINE, "top"], "book", "The line has the title, the page and the battery. The time stays in the corner either way."), row(["reading", "sides", "Next page", [["Tap right", "normal"], ["Tap left", "swapped"]], "normal"], "book"),
      flip("Save words I look up", plain("reading").words === true, set("reading", "words"), "reading.words", "They collect here, under Notes."),
      pull("Clean the screen", CLEAN, plain("reading").clean ?? 6, set("reading", "clean"), "reading.clean", "A blink that takes away what's left of older pages."));
    $("#text-rows").replaceChildren(...TEXT.map((f) => row(f, "book")));
  },
  manga() {
    $("#manga-rows").replaceChildren(row(["reading", "manga", "On top of the page", LINE, "top"], "manga", "With the line, the page starts below it, so nothing is covered. The time stays in the corner either way."),
      row(["manga", "rtl", "Pages turn", [["Right to left", true], ["Left to right", false]], true], "manga", "One series can turn its own way: open it in the Library."));
    $("#shelf-rows").replaceChildren(...SHELF.map((f) => row(f, f[1] === "view" ? "chapters" : "shelves")));
  },
  pages() { features.draw(); },
  asleep() {
    const now = plain("sleep");
    $("#sleep-rows").replaceChildren(pull("It shows", SHOW, now.own === false ? null : now.show ?? "mix", (v) => { change("sleep", { show: v, own: true }); tell(); show("sleep"); }, "sleep.show"));
    wallpapers.draw();
  },
  light() {
    power.draw();
    const on = evening() > 0;
    $("#light-rows").replaceChildren(...[
      pull("Fall asleep after", AFTER, plain("sleep").after ?? 900, set("sleep", "after"), "sleep.after", "Sooner saves the most battery."),
      picks("Warmer in the evening", [["Off", 0], ...[2, 4, 6, 8, 10].map((n) => [String(n), n])], evening(), set("light", "evening"), "light.evening"),
      on && pull("From", hours(17, 23), plain("light").from ?? 20, set("light", "from"), "light.from"), on && pull("Until", hours(5, 9), plain("light").till ?? 7, set("light", "till"), "light.till")].filter(Boolean));
  },
  links() { links.draw(); },
};
function drawScreens() {
  $("#screens").replaceChildren(...Object.entries(SCREENS).map(([id, s]) => { const a = make("a", { href: "#kindle/" + id }, make("strong", { textContent: s.name }), make("small", { textContent: s.says() })); a.dataset.f = "screen." + id; if (id === screen) a.setAttribute("aria-current", "page"); return a; }));
}

export const mine = {
  // `sub` is the place; without one a phone shows the list of them, and a wide window starts with the first.
  draw(sub) {
    const list = !SCREENS[sub] && matchMedia("(max-width: 56.24rem)").matches, id = SCREENS[sub] ? sub : "today", other = id !== screen;
    $("#kindle").classList.toggle("list", list); $("#copy").classList.toggle("off", list);
    screen = list ? null : id;
    drawScreens();
    if (list) return;
    $("#set h1").textContent = SCREENS[id].name;
    for (const s of document.querySelectorAll("[data-screen]")) s.hidden = s.dataset.screen !== id;
    DRAW[id]();
    if (other) { wallpapers.hide(); over = false; }
    copy.show(other ? SCREENS[id].shows : undefined);
  },
  left() { screen = null; wallpapers.hide(); over = false; },
  start() {
    wallpapers.start({ shown: (yes) => { over = yes; if (!yes) show(showing); } });
    features.start({ shown: () => { tell(); show("more"); } });
    links.start();
  },
};
