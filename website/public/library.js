// The library page: what's on the Kindle, what's on its way there, and what leaves with the next sync.
import { $, api, inBook, make, many, plain, put, putAll, size, state, stir, took } from "./core.js";
import { inOrder } from "./files.js";
import { fronts } from "./fronts.js";
import { action, picks } from "./parts.js";
import { startSending } from "./send.js";
import { tags } from "./tags.js";

const same = (s) => (s ?? "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");
let shelf, looking = "", open = null, drawn = {}, chosen = new Set(), from = null; // the window that's up, what was last drawn, chapters you pressed

// One list from two sources: books the Kindle reports, and books still waiting here.
export function everything() {
  const { book, about } = state, items = new Map(), key = (b) => [b.shelf ?? "books", same(b.series), same(b.name?.replace(/\.\w+$/, ""))].join("|"), covered = new Set(about.covers ?? []);
  for (const [id, b] of book.b) if (!b.gone) items.set(items.has(key(b)) ? key(b) + id : key(b), { ...b, id, there: true, cover: covered.has(id) ? "covers/" + id : undefined });
  for (const b of about.books) {
    const k = key(b), have = items.get(k);
    if (have) { if (b.cover) have.cover = `books/${b.id}/cover`; if (b.state === "waiting") { have.waiting = b.id; have.why = b.why; } }
    else if (b.state === "waiting") items.set(k, { ...b, title: b.name.replace(/\.\w+$/, ""), waiting: b.id, cover: b.cover ? `books/${b.id}/cover` : undefined });
  }
  const out = { books: [], manga: [], articles: [], artifacts: [] }, sets = new Map();
  // A manga, or a folder of books, is one cover however long it is.
  for (const b of items.values()) {
    const name = b.shelf === "manga" ? b.series ?? b.title : b.series, on = out[b.shelf] ?? out.books, k = `${b.shelf} ${name}`;
    if (!name) { on.push(b); continue; }
    if (!sets.has(k)) { const s = { name, title: name, list: [] }; sets.set(k, s); on.push(s); }
    sets.get(k).list.push(b);
  }
  for (const s of sets.values()) { s.list.sort((a, b) => (a.number ?? 1e9) - (b.number ?? 1e9) || inOrder(a.name, b.name)); s.on = Math.max(...s.list.map((b) => b.on ?? 0)); }
  const own = book.s.get("manga")?.fronts;
  for (const s of out.manga) s.front = own && Object.hasOwn(own, s.name) ? "covers/" + own[s.name] : opener(s.list)?.cover;
  const recent = (a, b) => (b.on ?? 0) - (a.on ?? 0) || inOrder(a.title ?? "", b.title ?? "");
  for (const k of Object.keys(out)) out[k] = out[k].map((s) => (k !== "manga" && s.list?.length === 1 ? s.list[0] : s)).sort(recent);
  return out;
}

// The chapter with the cover of the volume you're in, the way the Kindle finds it: from the chapter you're
// in back to one that begins a volume.
export function opener(list) {
  let at = list.reduce((best, b, i) => ((b.on ?? 0) > (list[best].on ?? 0) ? i : best), 0);
  if ((list[at]?.read ?? 0) > 0.97 && list[at + 1]) at++;
  return list.slice(0, at + 1).findLast((b) => b.opens) ?? list[0];
}
// The book you're in.
export function current() {
  const all = Object.values(everything()).flat().flatMap((s) => (s.list ?? [s]).map((b) => ({ ...b, set: s.list && b.shelf === "manga" ? s : null })));
  const b = all.find((x) => x.there && x.id === state.about.device?.reading) ?? all.filter((x) => x.there && x.on && x.read > 0).sort((a, c) => c.on - a.on)[0];
  return b && { title: b.set?.name ?? b.title ?? b.name, by: b.set ? `Chapter ${b.label ?? 1}` : b.author, read: b.read ?? 0, cover: b.set?.front ?? b.cover };
}

export const cover = (path, title) => { const b = make("b", { textContent: title }); return make("span", { className: "cover" }, path ? make("img", { src: "/api/" + path, alt: "", loading: "lazy", onerror: (e) => e.target.replaceWith(b) }) : b); };
const weight = (list) => list.reduce((n, b) => n + (b.size > 0 ? b.size : 0), 0);
const saves = (list) => (weight(list) ? ` (${size(weight(list))})` : "");
const LEAVES = "Leaves with the next sync", SOON = "Arrives with the next sync";
const coming = (b) => b.waiting && !b.there;
const WHY = { room: "The Kindle is too full for it", broken: "Came in pieces, so it tries again" };
const note = (b) => (b.remove ? LEAVES : coming(b) ? WHY[b.why] ?? SOON : b.read > 0.97 ? "Finished" : b.read > 0 ? `${Math.round(b.read * 100)}%` : "New");

// Taking away, and changing your mind before the Kindle heard about it.
export async function away(list, problem) {
  problem.textContent = "";
  const there = list.filter((b) => b.there && !b.remove);
  if (there.length) putAll(there.map((b) => inBook(b, { remove: true })));
  try { for (const b of list) if (b.waiting) took(await api("books/" + b.waiting, "DELETE")); } catch (e) { problem.textContent = e.message; }
  stir(); state.draw();
}
export const stay = (list) => putAll(list.filter((b) => b.remove).map((b) => inBook(b, { remove: undefined })));
const mark = (list, read) => { const l = list.filter((b) => b.there && (b.read > 0.97) !== read); if (l.length) putAll(l.map((b) => inBook(b, { read: read ? 1 : 0 }))); };

// The window of a series, a folder or one book -------------------------------------------------
const chapter = (b, i = 0) => (b.label ? `Chapter ${b.label}` : b.title ?? b.name ?? `Chapter ${i + 1}`);
const wrong = () => $("#series-problem");
function line(b, i) {
  const name = chapter(b, i), read = b.read > 0.97, thumb = make("span", { className: "thumb" }, b.cover ? make("img", { src: "/api/" + b.cover, alt: "", loading: "lazy", onerror: (e) => e.target.remove() }) : null);
  return make("li", {}, thumb, make("span", { className: "what" }, make("strong", { textContent: name }), make("small", { textContent: [note(b), b.size > 0 && size(b.size)].filter(Boolean).join(", ") })),
    make("span", { className: "do" }, b.there && !b.remove ? action(read ? "Mark unread" : "Mark read", () => mark([b], !read), "mark." + b.id, `${read ? "Mark unread" : "Mark read"}: ${name}`) : null,
      b.remove ? action("Keep it", () => stay([b]), "keep." + b.id, `Keep ${name}`) : action(b.there ? "Remove" : "Cancel", () => { if (!b.there || confirm(`Delete ${name} from the Kindle?`)) away([b], wrong()); }, "remove." + b.id, `${b.there ? "Remove" : "Cancel"} ${name}`)));
}
// Many chapters: a number each. Press the ones you mean, shift-press for a whole run, then say what to do with them.
function numbers(s) {
  const pick = (i) => (e) => {
    const id = s.list[i].id;
    if (e.shiftKey && from != null) { const yes = chosen.has(s.list[from]?.id); for (let j = Math.min(from, i); j <= Math.max(from, i); j++) chosen[yes ? "add" : "delete"](s.list[j].id); }
    else if (chosen.has(id)) chosen.delete(id); else chosen.add(id);
    from = i; redraw(true);
  };
  return make("div", { className: "numbers" }, s.list.map((b, i) => {
    const n = make("button", { type: "button", textContent: b.label ?? i + 1, className: b.remove ? "going" : coming(b) ? "waiting" : b.read > 0.97 ? "read" : b.read > 0 ? "part" : "", title: note(b), onclick: pick(i) });
    n.dataset.f = "n." + b.id; n.setAttribute("aria-pressed", chosen.has(b.id)); n.setAttribute("aria-label", `${chapter(b, i)}, ${note(b)}`);
    if (n.className === "part") n.style.setProperty("--read", `${Math.round(b.read * 100)}%`);
    return n;
  }));
}
function drawChosen(s) {
  const does = (...of) => { const b = action(...of); b.className = "line-button"; return b; };
  const all = s.list.filter((b) => chosen.has(b.id)), set = (list) => () => { chosen = new Set(list.map((b) => b.id)); from = null; redraw(true); };
  const said = !all.length ? "Press the chapters you mean." : all.length === 1 ? [chapter(all[0]), note(all[0]), all[0].opens && "begins a volume", all[0].size > 0 && size(all[0].size)].filter(Boolean).join(", ") : `${many(all.length, "chapter")}${saves(all)}`;
  const there = all.filter((b) => b.there && !b.remove), going = all.filter((b) => b.remove), wait = all.filter(coming), done = () => { chosen.clear(); from = null; };
  $("#chosen").replaceChildren(make("p", { className: "quiet", textContent: said }), make("div", { className: "row" },
    !all.length ? action("Choose all", set(s.list), "pick.all") : null,
    there.some((b) => !(b.read > 0.97)) ? does("Mark read", () => { done(); mark(there, true); }, "all.read") : null, there.some((b) => b.read > 0.97) ? does("Mark unread", () => { done(); mark(there, false); }, "all.unread") : null,
    going.length ? does("Keep", () => { done(); stay(going); }, "all.keep") : null, wait.length ? does("Cancel sending", () => { done(); away(wait, wrong()); }, "all.cancel") : null,
    there.length ? does("Remove", () => { if (confirm(`Remove ${there.length === 1 ? chapter(there[0]) : many(there.length, "chapter")} from the Kindle?`)) { done(); away(there, wrong()); } }, "all.remove") : null,
    all.length ? action("Choose none", () => { done(); redraw(true); }, "pick.none") : null));
}

function fillSeries(s) {
  const d = $("#series"), manga = s.list[0].shelf === "manga", grid = manga && s.list.length > 12, read = s.list.filter((b) => b.read > 0.97).length, wait = s.list.filter(coming).length, going = s.list.filter((b) => b.remove), one = manga ? "chapter" : "book";
  $("h2", d).textContent = s.name;
  $("#series-says").textContent = [many(s.list.length, one), `${read} read`, weight(s.list) && size(weight(s.list)), wait && `${wait} on the way`, going.length && `${going.length} leaving`].filter(Boolean).join(", ");
  $("#chapters").replaceChildren(grid ? numbers(s) : manga ? make("ul", {}, s.list.map(line)) : make("div", { className: "books" }, s.list.map(tile)));
  $("#chosen").hidden = !grid; if (grid) drawChosen(s);
  if (manga) {
    const way = plain("way:" + s.name), usual = plain("manga").rtl === false ? "left to right" : "right to left";
    $("#turns").replaceChildren(picks("Pages turn", [["As usual", null], ["Right to left", true], ["Left to right", false]], typeof way.rtl === "boolean" ? way.rtl : null, (rtl) => put("s:way:" + s.name, { ...way, rtl }, ["rtl"]), "way", `As usual is ${usual}.`));
  } else $("#turns").replaceChildren();
  const done = s.list.filter((b) => b.read > 0.97 && !b.remove && b.there), all = s.list.filter((b) => !b.remove);
  $("#series-do").replaceChildren(...[going.length && make("button", { className: "line-button", textContent: `Keep ${going.length === 1 ? "the one" : `the ${going.length}`} that would go`, onclick: () => stay(going) }),
    done.length && done.length < all.length && make("button", { className: "line-button", textContent: `Remove what's read${saves(done)}`, onclick: () => { if (confirm(`Remove the ${many(done.length, one)} you've read from the Kindle?`)) away(done, wrong()); } }),
    all.length && make("button", { className: "line-button", textContent: `Remove all${saves(all)}`, onclick: async () => { if (confirm(`Remove all of ${s.name} from the Kindle?`)) { await away(all, wrong()); if (!wrong().textContent) d.close(); } } })].filter(Boolean));
  $("#series-more").hidden = false;
  tags.row(s.list.some((b) => b.there) ? "=" + s.name : null);
}
function fillBook(b) {
  const d = $("#series"), read = b.read > 0.97;
  $("h2", d).textContent = b.title ?? b.name;
  $("#series-says").textContent = [b.author, note(b), b.size > 0 && size(b.size)].filter(Boolean).join(", ");
  $("#chapters").replaceChildren(); $("#turns").replaceChildren(); $("#chosen").hidden = true;
  $("#series-more").hidden = !b.there;
  $("#series-do").replaceChildren(...[b.there && !b.remove && make("button", { className: "line-button", textContent: read ? "Mark unread" : "Mark read", onclick: () => mark([b], !read) }),
    b.remove ? make("button", { textContent: "Keep it", onclick: () => stay([b]) }) : make("button", { className: "line-button", textContent: b.there ? "Remove from the Kindle" : "Cancel sending", onclick: async () => { if (b.there && !confirm(`Delete ${b.title ?? b.name} from the Kindle?`)) return; await away([b], wrong()); if (!wrong().textContent) d.close(); } })].filter(Boolean));
  tags.row(b.there ? b.id : null);
}
// What the window is about, as things stand now.
const found = (all) => open && all[open.shelf].find((t) => (open.name ? t.list && t.name === open.name : !t.list && (t.title ?? t.name) === open.title));
// The window keeps up: chapters arrive, leave and get read while it is up.
function redraw(anyway) {
  if (!open) return;
  const d = $("#series"), t = found(everything());
  if (!t) { if (d.open) d.close(); return; }
  const now = JSON.stringify([t, state.book.s.get("way:" + t.name), state.book.s.get("manga"), tags.picked, [...state.book.s].filter(([k]) => k.startsWith("tag:")), state.about.covers]);
  if (now === drawn.window && !anyway) return;
  const list = $("#chapters"), was = list.scrollTop, held = document.activeElement?.dataset?.f;
  drawn.window = now;
  if (t.list) { fillSeries(t); fronts.again(open.shelf === "manga" ? t.name : null); } else { fillBook(t); fronts.again(null); }
  list.scrollTop = was;
  if (held && !document.activeElement?.dataset?.f) $(`[data-f="${CSS.escape(held)}"]`, d)?.focus({ preventScroll: true });
}
function show(shelfName, t) {
  open = t.list ? { shelf: shelfName, name: t.name } : { shelf: shelfName, title: t.title ?? t.name };
  drawn.window = null; chosen = new Set(); from = null; tags.clear(); wrong().textContent = "";
  fronts.draw(t.list && shelfName === "manga" ? t.name : null);
  redraw();
  $("#series-more").open = false;
  if (!$("#series").open) $("#series").showModal();
  // Open where you are, not at chapter one.
  const list = $("#chapters"), at = t.list?.findIndex((b) => !(b.read > 0.97)) ?? -1, row = at > 1 && list.querySelectorAll("li, .numbers > button")[at];
  list.scrollTop = row ? row.offsetTop - list.offsetTop - 60 : 0;
}

// The shelves ----------------------------------------------------------------------------------
const short = (t) => t?.replace(/:\s.*$/, "") || t;
const NAMES = [["books", "Books"], ["manga", "Manga"], ["articles", "Articles"], ["artifacts", "Artifacts"]];
const shelfOf = (b) => (NAMES.some(([k]) => k === b.shelf) ? b.shelf : "books");
function count(list) {
  const wait = list.filter(coming).length, leave = list.filter((b) => b.remove).length;
  return [list[0].shelf === "manga" ? `${list.filter((x) => x.read > 0.97).length} of ${list.length} read` : many(list.length, "book"), wait && `${wait} on the way`, leave && `${leave} leaving`].filter(Boolean).join(", ");
}
const tile = (s) => {
  const list = s.list, b = make("button", { type: "button", className: "book" + (list?.length > 1 ? " many" : ""), onclick: () => show(shelfOf(list?.[0] ?? s), s) }, cover(list ? s.front ?? list.find((x) => x.cover)?.cover : s.cover, s.title),
    make("strong", { textContent: list ? s.name : short(s.title) }), make("small", { textContent: list ? count(list) : note(s) }));
  b.dataset.f = "book." + (list ? s.name : s.id);
  return b;
};

// How full the Kindle is, and what with.
function drawRoom() {
  const { room, device: d } = state.about, sum = { manga: 0, books: 0, articles: 0, artifacts: 0 };
  for (const b of state.book.b.values()) if (!b.gone && b.size > 0) sum[shelfOf(b)] += b.size;
  const parts = NAMES.filter(([k]) => sum[k] > 0), used = d?.size > 0 && d.free >= 0 ? d.size - d.free : 0;
  const piece = (name, n) => { const i = make("i", { className: name }); i.style.width = (Math.max(0, n) / d.size) * 100 + "%"; return i; };
  const bar = used && make("div", { className: "room-bar", ariaHidden: "true" }, parts.map(([k]) => piece(k, sum[k])), piece("rest", used - Object.values(sum).reduce((a, b) => a + b)));
  $("#room").replaceChildren(...[(parts.length || used) && make("h2", { textContent: used ? `${size(d.free)} free on the Kindle` : "On the Kindle" }), bar,
    parts.length && make("p", { className: "quiet" }, parts.map(([k, name]) => make("span", { className: "key " + k, textContent: `${name} ${size(sum[k])}` }))),
    room?.used > 0 && make("p", { className: "quiet", textContent: `${size(room.used)} waits here for your Kindle, for 30 days at most. Once it's there, it's deleted here.` })].filter(Boolean));
}
const EMPTY = { manga: "Drop a folder of CBZ files, or single chapters. File names like “Paper Harbour - Chapter 12” sort themselves.", articles: "Paste a link on the Home page, and it arrives as a clean little book.", artifacts: "Something you made with Claude, or any page of your own, becomes pages here. Press Add to paste it, or drop the file anywhere.", books: "Drop a book anywhere on this page. EPUB, PDF, MOBI and most others work." };
function draw() {
  const all = everything(), in_ = tags.bar(), want = looking.trim().toLowerCase();
  const tagged = (t) => !in_ || (t.list ? in_.includes("=" + t.name) : in_.includes(t.id) || (t.series && in_.includes("=" + t.series)));
  const fits = (t) => !want || [t.title, t.name, t.author, ...(t.list ?? []).slice(0, 1).map((b) => b.author)].some((x) => x?.toLowerCase().includes(want));
  const shown = Object.fromEntries(Object.entries(all).map(([k, list]) => [k, list.filter((t) => tagged(t) && fits(t))]));
  shelf ??= NAMES.map(([k]) => k).sort((a, b) => (all[b][0]?.on ?? -1) - (all[a][0]?.on ?? -1) || all[b].length - all[a].length)[0];
  if (want && !shown[shelf].length) shelf = Object.keys(shown).find((k) => shown[k].length) ?? shelf;
  drawRoom(); redraw();
  $("#find").hidden = !want && Object.values(all).flat().length < 12;
  // Only what changed is made again, so covers don't blink and the keyboard stays put.
  const now = JSON.stringify([shelf, tags.picked, shown]);
  if (now === drawn.shelf) return;
  drawn.shelf = now;
  $("#shelf-tabs").replaceChildren(...NAMES.map(([k, name]) => {
    const b = make("button", { type: "button", onclick: () => { shelf = k; state.draw(); } }, name, make("small", { textContent: shown[k].length }));
    b.setAttribute("role", "tab"); b.setAttribute("aria-selected", k === shelf); b.dataset.f = "shelf." + k;
    return b;
  }));
  const list = shown[shelf];
  $("#shelf").replaceChildren(list.length ? make("div", { className: "books" }, list.map(tile)) : make("p", { className: "quiet", textContent: want ? "Nothing by that name." : in_ ? "Nothing here has that tag. Open a book or a series to add it." : EMPTY[shelf] }));
}

export const library = {
  draw, redraw,
  add(yes) { $("#adder").hidden = !yes; $("#add-open").setAttribute("aria-expanded", yes); },
  start() {
    fronts.start(); tags.start(); startSending({ arrived: (k) => { shelf = k; } });
    $("#add-open").onclick = () => library.add($("#adder").hidden);
    $("#find").oninput = () => { looking = $("#find").value; draw(); };
    $("#series").addEventListener("close", () => { open = null; });
  },
};
