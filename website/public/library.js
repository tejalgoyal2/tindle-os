// The library page: what's on the Kindle, what's on its way, and sending more.
import { findCover, inOrder } from "./files.js";
import { isComic, place } from "./names.js";
import { make } from "./app.js";

const $ = (q, from = document) => from.querySelector(q);
const same = (s) => (s ?? "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");
let state, shelf, queue = [], sent = 0, total = 0, running = false, stop = false;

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
  const recent = (a, b) => (b.on ?? 0) - (a.on ?? 0) || inOrder(a.title ?? "", b.title ?? "");
  for (const k of Object.keys(out)) out[k] = out[k].map((s) => (k !== "manga" && s.list?.length === 1 ? s.list[0] : s)).sort(recent);
  return out;
}

// For the calendar and the band on top: the cover that goes with a book's id, and the book you're in.
export function covers() { const found = new Map(); for (const s of Object.values(everything()).flat()) for (const b of s.list ?? [s]) if (b.id && b.cover) found.set(b.id, b.cover); return found; }
export function current() {
  const all = Object.values(everything()).flat().flatMap((s) => (s.list ?? [s]).map((b) => ({ ...b, first: s.list?.[0], set: s.list && b.shelf === "manga" ? s.name : null })));
  const b = all.find((b) => b.there && b.id === state.about.device?.reading) ?? all.filter((b) => b.there && b.on && b.read > 0).sort((a, b) => b.on - a.on)[0];
  return b && { title: b.set ?? b.title ?? b.name, by: b.set ? `Chapter ${b.label ?? 1}` : b.author, read: b.read ?? 0, cover: (b.set ? b.first?.cover : null) ?? b.cover };
}

export const cover = (path, title) => make("span", { className: "cover" }, path ? make("img", { src: "/api/" + path, alt: "", loading: "lazy" }) : make("b", { textContent: title }));
const note = (b) => (b.remove ? "Leaves at the next sync" : b.waiting ? "Waiting for the Kindle" : b.read > 0.97 ? "Finished" : b.read > 0 ? `${Math.round(b.read * 100)}%` : "New");

async function away(list) {
  for (const b of list) {
    if (b.waiting) state.took(await state.api("books/" + b.waiting, "DELETE"));
    if (b.there) { const { id, there, cover: _, waiting, ...rec } = b; state.put("b:" + id, { ...rec, remove: true }); }
  }
  state.draw();
}

function openSeries(s) {
  const d = $("#series"), manga = s.list[0].shelf === "manga", read = s.list.filter((b) => b.read > 0.97).length, wait = s.list.filter((b) => b.waiting).length;
  $("h2", d).textContent = s.name;
  $(".quiet", d).textContent = `${s.list.length} ${manga ? "chapters" : "books"}, ${read} read${wait ? `, ${wait} waiting for the Kindle` : ""}`;
  $(".chapters", d).className = "chapters" + (manga ? "" : " set");
  $(".chapters", d).replaceChildren(...s.list.map((b, i) => (manga ? make("span", { textContent: b.label ?? i + 1, className: b.waiting ? "waiting" : b.read > 0.97 ? "read" : "", title: note(b) }) : tile(b))));
  $(".row", d).replaceChildren(manga && read ? make("button", { className: "line", textContent: `Remove the ${read} read`, onclick: () => { away(s.list.filter((b) => b.read > 0.97)); d.close(); } }) : "",
    make("button", { className: "line", textContent: "Remove all", onclick: () => { if (confirm(`Remove all of ${s.name} from the Kindle?`)) { away(s.list); d.close(); } } }));
  if (!d.open) d.showModal();
}
function openBook(b) {
  const d = $("#series");
  $("h2", d).textContent = b.title ?? b.name; $(".chapters", d).className = "chapters"; $(".quiet", d).textContent = [b.author, note(b)].filter(Boolean).join(", "); $(".chapters", d).replaceChildren();
  $(".row", d).replaceChildren(make("button", { className: "line", textContent: b.there ? "Remove from the Kindle" : "Cancel", onclick: () => { if (b.there && !confirm(`Delete ${b.title ?? b.name} from the Kindle?`)) return; away([b]); d.close(); } }));
  if (!d.open) d.showModal();
}
const short = (t) => t?.replace(/:\s.*$/, "") || t;
const tile = (s) => s.list ? make("button", { className: "book" + (s.list.length > 1 ? " many" : ""), onclick: () => openSeries(s) }, cover(s.list.find((x) => x.cover)?.cover, s.name), make("strong", { textContent: s.name }),
  make("small", { textContent: s.list[0].shelf === "manga" ? `${s.list.filter((x) => x.read > 0.97).length} of ${s.list.length} read` : `${s.list.length} books` })) :
  make("button", { className: "book", onclick: () => openBook(s) }, cover(s.cover, s.title), make("strong", { textContent: short(s.title) }), make("small", { textContent: note(s) }));

function draw() {
  const all = everything();
  shelf ??= ["books", "manga", "articles"].sort((a, b) => (all[b][0]?.on ?? -1) - (all[a][0]?.on ?? -1) || all[b].length - all[a].length)[0];
  $("#shelf-tabs").replaceChildren(...[["books", "Books"], ["manga", "Manga"], ["articles", "Articles"]].map(([k, name]) => {
    const b = make("button", { onclick: () => { shelf = k; draw(); } }, name, make("small", { textContent: all[k].length }));
    b.setAttribute("role", "tab"); b.setAttribute("aria-selected", k === shelf);
    return b;
  }));
  const list = all[shelf];
  $("#shelf").replaceChildren(list.length ? make("div", { className: "books" }, ...list.map(tile)) :
    make("p", { className: "quiet", textContent: shelf === "manga" ? "Drop a folder of CBZ files, or single chapters. File names like “Paper Harbour - Chapter 12” sort themselves." : shelf === "articles" ? "Paste a link above and it arrives as a clean little book." : "EPUB, PDF, MOBI and most others work." }));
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
    const { file, at } = queue.shift(), who = at.series ? `${at.series}${at.label ? " " + at.label : ""}` : file.name, many = total > 1 ? `${sent + 1} of ${total}: ` : "";
    progress(`Sending ${many}${who}`, sent / total);
    try {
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
  for (const { file, folder } of good) queue.push({ file, at: place(file.name, isComic(file.name) ? folder : "") });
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
