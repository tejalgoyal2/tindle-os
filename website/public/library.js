// The library page: what's on the Kindle, what's on its way, and sending more.
import { findCover, inOrder } from "./files.js";
import { isComic, place } from "./names.js";
import { make } from "./app.js";
import { fronts } from "./fronts.js";
import { tags } from "./tags.js";
import { picks } from "./features.js";

const $ = (q, from = document) => from.querySelector(q);
const same = (s) => (s ?? "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");
let state, shelf, queue = [], sent = 0, total = 0, running = false, stop = false;
let open = null, drawn = {}, compact = false, way = "looks"; // the window that's up, what was last drawn

// One list from two sources: books the Kindle reports, and books still waiting here.
function everything() {
  const { book, about } = state, items = new Map(), key = (b) => [b.shelf ?? "books", same(b.series), same(b.name?.replace(/\.\w+$/, ""))].join("|");
  const drawn = new Set(about.covers ?? []);
  for (const [id, b] of book.b) if (!b.gone) items.set(key(b), { ...b, id, there: true, cover: drawn.has(id) ? "covers/" + id : undefined });
  for (const b of about.books) {
    const k = key(b), have = items.get(k);
    if (have) { if (b.cover) have.cover = `books/${b.id}/cover`; if (b.state === "waiting") have.waiting = b.id; }
    else if (b.state === "waiting") items.set(k, { ...b, title: b.name.replace(/\.\w+$/, ""), waiting: b.id, cover: b.cover ? `books/${b.id}/cover` : undefined });
  }
  const out = { books: [], manga: [], articles: [] }, sets = new Map();
  // A manga, or a folder of books, is one cover however long it is.
  for (const b of items.values()) {
    const name = b.shelf === "manga" ? b.series ?? b.title : b.series, shelf = out[b.shelf] ?? out.books, k = `${b.shelf} ${name}`;
    if (!name) { shelf.push(b); continue; }
    if (!sets.has(k)) { const s = { name, title: name, list: [] }; sets.set(k, s); shelf.push(s); }
    sets.get(k).list.push(b);
  }
  for (const s of sets.values()) { s.list.sort((a, b) => (a.number ?? 1e9) - (b.number ?? 1e9) || inOrder(a.name, b.name)); s.on = Math.max(...s.list.map((b) => b.on ?? 0)); }
  const chosen = state.book.s.get("manga")?.fronts;
  for (const s of out.manga) if (chosen && Object.hasOwn(chosen, s.name)) s.front = "covers/" + chosen[s.name];
  const recent = (a, b) => (b.on ?? 0) - (a.on ?? 0) || inOrder(a.title ?? "", b.title ?? "");
  for (const k of Object.keys(out)) out[k] = out[k].map((s) => (k !== "manga" && s.list?.length === 1 ? s.list[0] : s)).sort(recent);
  return out;
}

// The book you're in.
export function current() {
  const all = Object.values(everything()).flat().flatMap((s) => (s.list ?? [s]).map((b) => ({ ...b, first: s.list?.[0], set: s.list && b.shelf === "manga" ? s.name : null })));
  const b = all.find((b) => b.there && b.id === state.about.device?.reading) ?? all.filter((b) => b.there && b.on && b.read > 0).sort((a, b) => b.on - a.on)[0];
  return b && { title: b.set ?? b.title ?? b.name, by: b.set ? `Chapter ${b.label ?? 1}` : b.author, read: b.read ?? 0 };
}

export const cover = (path, title) => make("span", { className: "cover" }, path ? make("img", { src: "/api/" + path, alt: "", loading: "lazy" }) : make("b", { textContent: title }));
const note = (b) => (b.remove ? "Leaves at the next sync" : b.waiting ? "Waiting" : b.read > 0.97 ? "Finished" : b.read > 0 ? `${Math.round(b.read * 100)}%` : "On the Kindle");

async function away(list) {
  for (const b of list) {
    if (b.waiting) state.took(await state.api("books/" + b.waiting, "DELETE"));
    if (b.there) { const { id, there, cover: _, waiting, ...rec } = b; state.put("b:" + id, { ...rec, remove: true }); }
  }
  state.draw();
}
function mark(b, read) { const { id, there: _, cover: __, waiting: ___, ...rec } = b; state.put("b:" + id, { ...rec, read: read ? 1 : 0 }); }

const button = (textContent, onclick, key, label) => { const b = make("button", { type: "button", className: "plain", textContent, onclick }); b.dataset.f = key; if (label) b.setAttribute("aria-label", label); return b; };
const chapter = (b, i) => (b.label ? `Chapter ${b.label}` : b.title ?? b.name ?? `Chapter ${i + 1}`);
// One chapter in a line: its cover, its name, where it is, and what you can do with it.
function line(b, i) {
  const name = chapter(b, i), where = b.remove ? "Leaves at the next sync" : b.waiting && !b.there ? "Waiting" : b.read > 0.97 ? "Read" : b.read > 0 ? `${Math.round(b.read * 100)}%` : "New";
  const read = b.read > 0.97, key = b.id;
  return make("li", {}, make("span", { className: "thumb" }, b.cover ? make("img", { src: "/api/" + b.cover, alt: "", loading: "lazy" }) : null),
    make("span", { className: "what" }, make("strong", { textContent: name }), make("small", { textContent: where })),
    make("span", { className: "do" }, b.there && !b.remove ? button(read ? "Mark unread" : "Mark read", () => mark(b, !read), "mark." + key, `${read ? "Mark unread" : "Mark read"}: ${name}`) : null,
      b.remove ? null : button(b.there ? "Remove" : "Cancel", () => { if (!b.there || confirm(`Delete ${name} from the Kindle?`)) away([b]); }, "remove." + key, `${b.there ? "Remove" : "Cancel"} ${name}`)));
}

// The window for a whole series or folder.
function fillSeries(s) {
  const d = $("#series"), manga = s.list[0].shelf === "manga", read = s.list.filter((b) => b.read > 0.97).length, wait = s.list.filter((b) => b.waiting && !b.there).length;
  $("h2", d).textContent = s.name;
  $(":scope > .quiet", d).textContent = `${s.list.length} ${manga ? "chapters" : "books"}, ${read} read${wait ? `, ${wait} waiting` : ""}`;
  $("#view").replaceChildren(...(manga && s.list.length > 12 ? [picks("Show", [["List", false], ["Numbers", true]], compact, (v) => { compact = v; redraw(true); }, "view")] : []));
  const numbers = manga && compact && s.list.length > 12;
  $(".chapters", d).className = "chapters" + (!manga ? " set" : numbers ? "" : " list");
  $(".chapters", d).replaceChildren(...(!manga ? s.list.map(tile) : numbers ? s.list.map((b, i) => make("span", { textContent: b.label ?? i + 1, className: b.waiting && !b.there ? "waiting" : b.read > 0.97 ? "read" : "", title: note(b) })) : [make("ul", {}, ...s.list.map(line))]));
  if (manga) {
    const own = state.book.s.get("way:" + s.name)?.rtl, usual = state.book.s.get("manga")?.rtl === false ? "left to right" : "right to left";
    $("#turns").replaceChildren(picks("This series turns", [["As usual", null], ["Right to left", true], ["Left to right", false]], typeof own === "boolean" ? own : null,
      (rtl) => state.put("s:way:" + s.name, { rtl }), "way", make("p", { className: "quiet", textContent: `As usual is ${usual}.` })));
  } else $("#turns").replaceChildren();
  $(".row:last-child", d).replaceChildren(manga && read ? make("button", { className: "line", textContent: `Remove the ${read} read`, onclick: () => { if (confirm(`Remove the ${read} read chapters from the Kindle?`)) { away(s.list.filter((b) => b.read > 0.97)); d.close(); } } }) : "",
    make("button", { className: "line", textContent: "Remove all", onclick: () => { if (confirm(`Remove all of ${s.name} from the Kindle?`)) { away(s.list); d.close(); } } }));
  tags.row(s.list.some((b) => b.there) ? "=" + s.name : null);
}
function fillBook(b) {
  const d = $("#series");
  $("h2", d).textContent = b.title ?? b.name; $(".chapters", d).className = "chapters"; $(":scope > .quiet", d).textContent = [b.author, note(b)].filter(Boolean).join(", ");
  for (const q of ["#view", ".chapters", "#turns"]) $(q, d).replaceChildren();
  $(".row:last-child", d).replaceChildren(make("button", { className: "line", textContent: b.there ? "Remove from the Kindle" : "Cancel", onclick: () => { if (b.there && !confirm(`Delete ${b.title ?? b.name} from the Kindle?`)) return; away([b]); d.close(); } }));
  tags.row(b.there ? b.id : null);
}
// What the window is about, as things stand now.
const found = (all) => open && all[open.shelf].find((t) => (open.name ? t.list && t.name === open.name : !t.list && (t.title ?? t.name) === open.title));
// The window keeps up: chapters arrive, leave and get read while it is up.
function redraw(anyway) {
  const d = $("#series"), all = everything(), t = found(all);
  if (!open) return;
  if (!t) { if (d.open) d.close(); return; }
  const now = JSON.stringify([t, state.book.s.get("way:" + t.name), state.book.s.get("manga"), tags.picked, [...state.book.s].filter(([k]) => k.startsWith("tag:")), state.about.covers]);
  if (now === drawn.window && !anyway) return;
  drawn.window = now;
  if (t.list) { fillSeries(t); fronts.again(open.shelf === "manga" ? t.name : null); } else fillBook(t);
}
function show(shelfName, t) {
  open = t.list ? { shelf: shelfName, name: t.name } : { shelf: shelfName, title: t.title ?? t.name };
  drawn.window = null; compact = false; tags.clear();
  fronts.draw(t.list && shelfName === "manga" ? t.name : null);
  redraw();
  if (!$("#series").open) $("#series").showModal();
}
const short = (t) => t?.replace(/:\s.*$/, "") || t;
const shelfOf = (b) => (b.shelf === "manga" || b.shelf === "articles" ? b.shelf : "books");
function count(list) {
  const wait = list.filter((b) => b.waiting && !b.there).length, leave = list.filter((b) => b.remove).length;
  const all = list[0].shelf === "manga" ? `${list.filter((x) => x.read > 0.97).length} of ${list.length} read` : `${list.length} books`;
  return [all, wait && `${wait} waiting`, leave && `${leave} leaving`].filter(Boolean).join(", ");
}
const tile = (s) => {
  const b = s.list ? make("button", { className: "book" + (s.list.length > 1 ? " many" : ""), onclick: () => show(shelfOf(s.list[0]), s) }, cover(s.front ?? s.list.find((x) => x.cover)?.cover, s.name), make("strong", { textContent: s.name }), make("small", { textContent: count(s.list) })) :
    make("button", { className: "book", onclick: () => show(shelfOf(s), s) }, cover(s.cover, s.title), make("strong", { textContent: short(s.title) }), make("small", { textContent: note(s) }));
  b.dataset.f = "book." + (s.name && s.list ? s.name : s.id);
  return b;
};

const size = (n) => `${Math.max(1, Math.round(n / 1048576))} MB`;
function draw() {
  const all = everything(), in_ = tags.bar();
  const kept = (t) => !in_ || (t.list ? in_.includes("=" + t.name) : in_.includes(t.id) || (t.series && in_.includes("=" + t.series)));
  const shown = Object.fromEntries(Object.entries(all).map(([k, list]) => [k, list.filter(kept)]));
  shelf ??= ["books", "manga", "articles"].sort((a, b) => (all[b][0]?.on ?? -1) - (all[a][0]?.on ?? -1) || all[b].length - all[a].length)[0];
  const room = state.about.room;
  $("#room").textContent = room?.used > 0 ? `${size(room.used)} of ${size(room.most)} waiting for your Kindle` : "";
  redraw();
  // Only what changed is made again, so covers don't blink and the keyboard stays put.
  const now = JSON.stringify([shelf, tags.picked, shown]);
  if (now === drawn.shelf) return;
  drawn.shelf = now;
  $("#shelf-tabs").replaceChildren(...[["books", "Books"], ["manga", "Manga"], ["articles", "Articles"]].map(([k, name]) => {
    const b = make("button", { onclick: () => { shelf = k; state.draw(); } }, name, make("small", { textContent: shown[k].length }));
    b.setAttribute("role", "tab"); b.setAttribute("aria-selected", k === shelf); b.dataset.f = "shelf." + k;
    return b;
  }));
  const list = shown[shelf];
  $("#shelf").replaceChildren(list.length ? make("div", { className: "books" }, ...list.map(tile)) :
    make("p", { className: "quiet", textContent: in_ ? "Nothing here has that tag. Open a book or a series to add it." : shelf === "manga" ? "Drop a folder of CBZ files, or single chapters. File names like “Paper Harbour - Chapter 12” sort themselves." : shelf === "articles" ? "Paste a link above and it arrives as a clean little book." : "EPUB, PDF, MOBI and most others work." }));
}

// A web page sent as it looks: run once over there, and it arrives as a PDF with the articles.
async function page(name, html) {
  if (new Blob([html]).size > 8 * 1048576) throw new Error("That page is over 8 MB.");
  state.took(await state.api("page", "POST", { name, html }));
  shelf = "articles"; state.draw();
}
function drawWay() {
  $("#page-way").replaceChildren(picks("How it arrives", [["As it looks", "looks"], ["Just the text", "text"]], way, (v) => { way = v; drawWay(); $(`[data-f="way.${v}"]`).focus(); }, "way",
    make("p", { className: "quiet", textContent: way === "looks" ? "Its code runs once here, and the finished page goes as a PDF." : "The words and pictures go as a book you can resize." })));
}

async function thumb(file) {
  try {
    const found = await findCover(file);
    if (!found.cover) return null;
    const img = await createImageBitmap(found.cover), w = 440, h = 638, k = Math.max(w / img.width, h / img.height), c = make("canvas", { width: w, height: h }), x = c.getContext("2d");
    x.fillStyle = "#fff"; x.fillRect(0, 0, w, h); x.imageSmoothingQuality = "high";
    x.drawImage(img, (w - img.width * k) / 2, 0, img.width * k, img.height * k);
    return await new Promise((r) => c.toBlob(r, "image/jpeg", 0.86));
  } catch { return null; }
}

const pause = (ms) => new Promise((r) => setTimeout(r, ms));
function progress(text, part) { $("#queue").hidden = !text; if (text) { $("#queue p").textContent = text; $("#queue progress").value = part; } }

async function run() {
  if (running) return;
  running = true; stop = false;
  const problem = $("#send .problem");
  while (queue.length && !stop) {
    const { file, at } = queue.shift(), who = at?.series ? `${at.series}${at.label ? " " + at.label : ""}` : file.name, many = total > 1 ? `${sent + 1} of ${total}: ` : "";
    progress(`${at ? "Sending" : "Drawing"} ${many}${who}`, sent / total);
    try {
      if (!at) { await page(file.name.replace(/\.html?$/i, ""), await file.text()); sent++; continue; }
      let made;
      while (!stop) {
        try { made = await state.api("books", "POST", { name: file.name, size: file.size, ...at }); break; } catch (e) {
          if (e.status !== 507 || file.size > 7e8) throw e;
          progress(`Full for now. ${total - sent} to go once the Kindle has picked up the rest; keep this page open.`, sent / total);
          await pause(20000); await state.sync();
        }
      }
      if (!made) break;
      const picture = await thumb(file);
      if (picture) await state.api(`books/${made.id}/cover`, "PUT", picture).catch(() => {});
      for (let n = 0; n * made.piece < file.size; n++) {
        await state.api(`books/${made.id}/${n}`, "PUT", file.slice(n * made.piece, (n + 1) * made.piece));
        progress(`Sending ${many}${who}`, (sent + Math.min(1, ((n + 1) * made.piece) / file.size)) / total);
      }
      state.took(await state.api(`books/${made.id}/ready`, "POST", {}));
      shelf = at.shelf; state.draw();
    } catch (e) { problem.textContent += `${file.name}: ${e.message} `; }
    sent++;
  }
  queue = []; sent = total = 0; running = false; progress("");
}

export function send(files) {
  const good = files.filter(({ file }) => /\.(epub|pdf|cbz|cbr|mobi|azw3?|fb2|txt|djvu|docx|rtf|html?)$/i.test(file.name)).sort((a, b) => inOrder(a.folder + a.file.name, b.folder + b.file.name));
  $("#send .problem").textContent = good.length ? "" : "Nothing in there the Kindle can open.";
  if (!good.length) return;
  // No place means a web page to be drawn first.
  for (const { file, folder } of good) queue.push({ file, at: way === "looks" && /\.html?$/i.test(file.name) ? null : place(file.name, isComic(file.name) ? folder : "") });
  total += good.length; location.hash = "library"; run();
}

// A dropped folder has to be walked by hand.
async function walk(entry, folder = "") {
  if (entry.isFile) return [{ file: await new Promise((yes, no) => entry.file(yes, no)), folder }];
  const reader = entry.createReader(), out = [];
  for (;;) { const some = await new Promise((yes, no) => reader.readEntries(yes, no)); if (!some.length) break; for (const e of some) out.push(...(await walk(e, entry.name))); }
  return out;
}

export const library = {
  draw,
  start(s) {
    state = s;
    fronts.start(s); tags.start(s); drawWay();
    $("#series").addEventListener("close", () => { open = null; });
    $("#paste").onsubmit = async (e) => {
      e.preventDefault();
      const f = $("#paste"), b = $("button", f), problem = $("#send .problem"), name = f.title.value.trim().replace(/[\\/]+/g, " ") || "Page", html = f.html.value;
      problem.textContent = "";
      if (way === "text") { send([{ file: new File([html], name + ".html", { type: "text/html" }), folder: "" }]); f.reset(); return; }
      b.disabled = true; b.textContent = "Drawing";
      try { await page(name, html); f.reset(); } catch (x) { problem.textContent = x.message; }
      b.disabled = false; b.textContent = "Send";
    };
    $("#pick").onclick = () => $("#files").click(); $("#pick-folder").onclick = () => $("#folder").click();
    $("#files").onchange = (e) => { send([...e.target.files].map((file) => ({ file, folder: "" }))); e.target.value = ""; };
    $("#folder").onchange = (e) => { send([...e.target.files].map((file) => ({ file, folder: file.webkitRelativePath.split("/").at(-2) ?? "" }))); e.target.value = ""; };
    $("#queue button").onclick = () => { stop = true; queue = []; };
    $("#article").onsubmit = async (e) => {
      e.preventDefault();
      const b = $("#article button"), problem = $("#send .problem");
      b.disabled = true; b.textContent = "Fetching"; problem.textContent = "";
      try { state.took(await state.api("article", "POST", { url: $("#article input").value })); $("#article").reset(); shelf = "articles"; state.draw(); } catch (x) { problem.textContent = x.message; }
      b.disabled = false; b.textContent = "Send";
    };
    let depth = 0;
    const carries = (e) => !$("#app").hidden && e.dataTransfer?.types.includes("Files"), cover = (on) => { $("#drop").hidden = !on; };
    addEventListener("dragenter", (e) => { if (carries(e)) { depth++; cover(true); } });
    addEventListener("dragleave", (e) => { if (carries(e) && --depth <= 0) { depth = 0; cover(false); } });
    addEventListener("dragover", (e) => { if (carries(e)) e.preventDefault(); });
    addEventListener("drop", async (e) => {
      if (!carries(e)) return;
      e.preventDefault(); depth = 0; cover(false);
      const entries = [...e.dataTransfer.items].map((i) => i.webkitGetAsEntry?.()).filter(Boolean), plain = [...e.dataTransfer.files].map((file) => ({ file, folder: "" }));
      send(entries.length ? (await Promise.all(entries.map((x) => walk(x)))).flat() : plain);
    });
    addEventListener("beforeunload", (e) => { if (running) e.preventDefault(); });
  },
};
