// Your own Kindle, copied onto the page: the same month, books and habits, from what the website
// knows. It's a copy to look at and try things on; nothing you tap in it is saved.
import { Table, bytes, md5, toLua } from "./lua.js";
import { demo } from "./demo.js";

const ROOT = "/mnt/us/documents/Tindle/", SHELF = { books: "Books", manga: "Manga", articles: "Articles" };
const KINDS = { t: "things", m: "marks", e: "events", h: "highlights", w: "words", r: "reading", s: "settings", f: "focus" };
export const SAMPLE = ROOT + "Books/Alice in Wonderland.epub";
const table = (o) => new Table(null, [["all", toLua(o)]]);
const from = (map) => Object.fromEntries([...map].map(([k, v]) => [k, { ...v }]));

// KOReader's own names for how a page looks, and when it falls asleep.
export const readerOf = (settings) => {
  const r = settings.get("reading") ?? {}, m = r.margins ?? 10;
  return [["copt_font_size", r.size ?? 22], ["copt_line_spacing", r.lines ?? 100], ["copt_h_page_margins", new Table([m, m])], ["copt_font_base_weight", (r.dark ?? 0) / 2], ["copt_status_line", (r.books ?? "top") === "top" ? 0 : 1], ["reader_footer_mode", 0],
    ["inverse_reading_order", r.sides === "swapped"], ["vocabulary_builder", new Table(null, [["enabled", r.words === true]])], ["auto_suspend_timeout_seconds", settings.get("sleep")?.after ?? 900], ["twelve_hour_clock", settings.get("clock")?.h24 === false]];
};

// And what Tindle keeps for itself: the line on a manga page, what Home opens, and how often it syncs.
export const ownOf = (settings) => [["manga_line", (settings.get("reading")?.manga ?? "top") === "top" ? "top" : "off"], ["start_page", settings.get("start")?.page], ["sync_auto", settings.get("sync")?.auto], ["one_line", true], ["one_corner", true]].filter(([, v]) => v !== undefined);

async function pictures(wanted) {
  const got = new Map();
  await Promise.all([...wanted].map(async ([id, url]) => { const img = new Image(); await new Promise((r) => { img.onload = () => { got.set(id, img); r(); }; img.onerror = r; img.src = url; }); }));
  return got;
}

export async function mirror({ book, about }) {
  const files = {}, books = {}, moved = new Map(), names = new Map(), wanted = new Map(), drawn = new Set(about.covers ?? []), sets = new Set(), sample = demo();
  let last;
  for (const [old, b] of [...book.b].sort(([, a], [, c]) => (c.on ?? 0) - (a.on ?? 0) || (a.number ?? 0) - (c.number ?? 0))) {
    if (b.gone || !b.name) continue;
    // The website doesn't know the whole path, so every file gets one here, and its id is made from that.
    const relative = `${SHELF[b.shelf] ?? "Books"}/${b.series ? b.series + "/" : ""}${b.name}`, path = bytes(ROOT + relative), id = md5(bytes(relative)).slice(0, 16), set = b.shelf === "manga" ? b.series ?? b.title : null;
    if (files[path]) continue;
    files[path] = { data: "", size: b.size > 0 ? b.size : 1e6, at: 1 }; books[id] = { ...b }; names.set(path, b); moved.set(old, id);
    if (old === about.device?.reading) last = path;
    if (drawn.has(old) && wanted.size < 30 && (set ? !sets.has(set) || old === about.device?.reading : true)) { wanted.set(id, "/api/covers/" + old); if (set) sets.add(set); }
  }
  // Covers you chose for a manga, kept under their own ids just as on the Kindle.
  const fronts = new Set(Object.values(book.s.get("manga")?.fronts ?? {}).filter((id) => /^[0-9a-f]{16}$/.test(id)).slice(0, 60));
  for (const id of fronts) wanted.set(id, "/api/covers/" + id);
  for (const p of about.pictures ?? []) { files["/koreader/tindle/walls/" + p.id] = { data: "", size: 1, at: 1 }; wanted.set(p.id, "/api/pictures/" + p.id); }
  const got = await pictures(wanted);
  for (const id of got.keys()) if (books[id] || fronts.has(id)) files["/koreader/tindle/covers/" + id] = { data: "", size: 1, at: 1 };
  const known = Object.fromEntries(Object.entries(KINDS).map(([k, name]) => [name, from(book[k] ?? new Map())]));
  for (const [name, r] of Object.entries(known.settings)) if (name.startsWith("tag:") && Array.isArray(r.ids)) r.ids = r.ids.map((id) => moved.get(id) ?? id);
  const settings = Object.fromEntries(Object.entries(known).map(([name, all]) => [`tindle-${name}.lua`, table(all)]));
  Object.assign(settings, {
    "tindle-books.lua": table(books), "tindle.lua": new Table(null, [["shown_way_home", true], ["sleep_screen", true], ...ownOf(book.s)]),
    reader: new Table(null, [["home_dir", "/mnt/us/documents"], ...(last ? [["lastfile", last]] : []), ...readerOf(book.s)]),
  });
  return {
    settings, files, build: about.device?.build ?? about.build, battery: about.device?.battery, site: location.host, synced: Math.floor((about.kindle?.seen ?? Date.now()) / 1000), sync: () => [],
    live: (path) => (path === "claude" ? about.usage ?? null : undefined),
    book: (file) => { const b = file !== SAMPLE && names.get(bytes(file)); return b ? { title: b.title ?? b.name, by: b.author, text: ["This is a copy of your Kindle, so the book itself stays over there. Everything around it works, though."] } : sample.book(SAMPLE); },
    covers(id, { pad }) { const img = got.get(id); if (!img) return null; const c = pad(img.naturalWidth, img.naturalHeight); c.drawImage(img, 0, 0); return c; },
  };
}
