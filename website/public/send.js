// Getting things onto the Kindle: files, folders, articles and pages of your own. One at a time, with a line at
// the bottom of the screen saying how far it is, whatever page you're on.
import { $, api, make, many, state, stir, sync, took } from "./core.js";
import { findCover, inOrder, slim, sound } from "./files.js";
import { isComic, place } from "./names.js";
import { picks } from "./parts.js";

let queue = [], sent = 0, total = 0, running = false, stopped = null, way = "medium", fit = localStorage.getItem("fit") !== "no", arrived = () => {};
const stopping = () => stopped.signal.aborted;
const trouble = (text) => { for (const p of [$("#send-problem"), $("#give .problem")]) p.textContent = text; };
const more = (text) => trouble(`${$("#send-problem").textContent} ${text}`.trim());

const result = (text, link) => { for (const p of document.querySelectorAll(".made")) { p.replaceChildren(...(text ? [text, link()] : [])); if (text) p.scrollIntoView({ block: "nearest" }); } };
// An artifact is run once over there and comes out as pages. What became of it is said, with a way to look.
async function page(name, html, told = () => {}) {
  const { html: page, left, fits } = slim(html, 8 * 1048576), ask = (size) => api("page", "POST", { name, html: page, size }, running ? stopped.signal : undefined);
  if (!fits) throw new Error("That page is over 8 MB.");
  const { made: r, ...about } = await ask(way).catch(async (e) => {
    if (e.status !== 409) throw e; // too many pages of its own to look like itself: then it's a book
    told("It has many pages of its own, so it becomes a book. That takes about twenty seconds.");
    await new Promise((r) => setTimeout(r, 11000)); // the page printer takes one page every ten seconds
    return ask("book");
  });
  took(about); stir(); arrived("artifacts");
  const book = r.kind === "epub", say = (book ? [`“${r.title}” comes to your Kindle with the next sync, as a book${r.chapters > 1 ? ` of ${many(r.chapters, "chapter")}` : ""}.`, r.answers > 0 && "Answers and solutions are at the end of their chapter, one tap away.", r.more && "It has more pages than could be read in one go, so the last ones are missing.",
    left > 1e5 && `${Math.round(left / 1048576) || 1} MB of built-in programs stayed behind, they can't run on a Kindle.`, r.error && `Something in it failed (${r.error}), so have a look first.`] : [`“${r.title}” comes to your Kindle with the next sync: ${many(r.pages, "page")}.`, r.views > 1 && `Tap its buttons there as you would here, they lead to ${r.views} views.`, r.more && "It has more views than that, so a few buttons lead nowhere.",
    r.dead > 0 && "What you'd type, tick or drag stays as it is.", r.error && `Something in it failed (${r.error}), so have a look first.`]).filter(Boolean).join(" ");
  result(say + " ", () => make("a", { href: `/api/books/${r.id}/look`, ...(!book && { target: "_blank", rel: "noopener" }), textContent: book ? "Download it to look" : "Look at it" }));
}
const ARTIFACT = /\.(html?|jsx|tsx|svg)$/i;
export async function article(url) { took(await api("article", "POST", { url })); stir(); arrived("articles"); }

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

const pause = (ms) => new Promise((r) => { const t = setTimeout(r, ms); stopped.signal.addEventListener("abort", () => { clearTimeout(t); r(); }, { once: true }); });
function progress(text, part) { $("#queue").hidden = !text; if (text) { $("#queue p").textContent = text; $("#queue progress").value = part; } }

async function upload(file, at, who, told) {
  let made;
  while (!stopping()) {
    try { made = await api("books", "POST", { name: file.name, size: file.size, ...at }, stopped.signal); break; } catch (e) {
      if (e.status !== 507 || file.size > 7e8) throw e;
      progress(`The website is full for now. ${total - sent} to go once the Kindle has picked up the rest; keep this page open.`, sent / total);
      await pause(20000); await sync();
    }
  }
  if (!made || stopping()) return;
  try {
    const picture = await thumb(file);
    if (picture) await api(`books/${made.id}/cover`, "PUT", picture, stopped.signal).catch(() => {});
    for (let n = 0; n * made.piece < file.size; n++) {
      const piece = file.slice(n * made.piece, (n + 1) * made.piece);
      for (let tries = 0; ; tries++) { // a lost connection gets two more chances
        try { await api(`books/${made.id}/${n}`, "PUT", piece, stopped.signal); break; } catch (e) { if (stopping() || tries > 1 || (e.status && e.status < 500)) throw e; await pause(1500 * (tries + 1)); }
      }
      told(Math.min(1, ((n + 1) * made.piece) / file.size));
    }
    took(await api(`books/${made.id}/ready`, "POST", {}, stopped.signal)); stir(); arrived(at.shelf);
  } catch (e) { // half a book is no use to anyone
    api("books/" + made.id, "DELETE").catch(() => {});
    if (!stopping()) throw e;
  }
}

async function run() {
  if (running) return;
  running = true; stopped = new AbortController();
  while (queue.length && !stopping()) {
    const { file, at, ready } = queue.shift(), who = at?.series ? `${at.series}${at.label ? " " + at.label : ""}` : file.name, of = total > 1 ? `${sent + 1} of ${total}: ` : "";
    progress(`${at ? "Sending" : "Making pages of"} ${of}${who}`, sent / total);
    try {
      if (!at) await page(file.name.replace(ARTIFACT, "").replace(/_(?= )/g, " -"), await file.text(), (text) => progress(text, sent / total));
      else {
        if (!(await sound(file))) throw new Error(`this isn't a real ${file.name.split(".").pop().toUpperCase()} file.`);
        if (fit && !ready && at.shelf === "manga" && /\.cbz$/i.test(file.name)) {
          const parts = await fitted(file, (n, all) => progress(`Fitting ${of}${who}, page ${n} of ${all}`, (sent + (n / all) * 0.5) / total)).catch((e) => { console.warn("fit:", e); return [{ label: null, blob: file }]; });
          if (!parts) break;
          queue.unshift(...parts.map((p) => (p.label ? { ready: true, file: new File([p.blob], `${at.series} - Chapter ${p.label}.cbz`), at: { ...at, number: Number(p.label), label: p.label } } : { ready: true, file: new File([p.blob], file.name), at })));
          total += parts.length - 1;
          continue;
        }
        await upload(file, at, who, (part) => progress(`Sending ${of}${who}`, (sent + part) / total));
      }
    } catch (e) { if (!stopping()) more(`${file.name}: ${e.message}`); }
    if (!stopping()) sent++;
  }
  const left = total - sent;
  if (stopping() && left > 0) more(`Stopped. ${left === 1 ? "One file wasn't" : left + " files weren't"} sent.`);
  queue = []; sent = total = 0; running = false; progress("");
}

// The Kindle's own size: pages are made for exactly that.
function fitted(file, tell) {
  const { w: W = 1272, h: H = 1696 } = state.about.device ?? {};
  return new Promise((yes, no) => {
    const w = new Worker(new URL("./fitter.js", import.meta.url), { type: "module" }), end = (f, x) => { w.terminate(); f(x); };
    stopped.signal.addEventListener("abort", () => end(yes, null), { once: true });
    w.onmessage = ({ data: m }) => { if (m.out) end(yes, m.out); else if (m.error) end(no, new Error(m.error)); else tell(m.done, m.all); };
    w.onerror = () => end(no, new Error("worker"));
    w.postMessage({ file, W, H });
  });
}

export function send(files) {
  if (!state.ready) return;
  result();
  const good = files.filter(({ file }) => /\.(epub|pdf|cbz|cbr|mobi|azw3?|fb2|txt|djvu|docx|rtf|html?|jsx|tsx|svg)$/i.test(file.name)).sort((a, b) => inOrder(a.folder + a.file.name, b.folder + b.file.name));
  const not = files.map((f) => f.file.name).filter((n) => !/^\.|^thumbs\.db$/i.test(n) && !good.some((g) => g.file.name === n)); // hidden files are in every folder
  trouble(!good.length ? "Nothing in there the Kindle can open. EPUB, PDF, MOBI, CBZ, HTML and most others work." : not.length ? `The Kindle can't open ${not.length === 1 ? not[0] : `${not.length} of the files`}. The rest is on its way.` : "");
  if (!good.length) return;
  // No place means an artifact, to be made into pages first.
  for (const { file, folder } of good) queue.push({ file, at: ARTIFACT.test(file.name) ? null : place(file.name, isComic(file.name) ? folder : "") });
  total += good.length; run();
}
export const choose = (folder) => $(folder ? "#folder" : "#files").click();

// A dropped folder has to be walked by hand.
async function walk(entry, folder = "") {
  if (entry.isFile) return [{ file: await new Promise((yes, no) => entry.file(yes, no)), folder }];
  const reader = entry.createReader(), out = [];
  for (;;) { const some = await new Promise((yes, no) => reader.readEntries(yes, no)); if (!some.length) break; for (const e of some) out.push(...(await walk(e, entry.name))); }
  return out;
}

function drawWay() {
  $("#page-way").replaceChildren(picks("Text", [["Large", "large"], ["Medium", "medium"], ["Small", "small"], ["Book", "book"]], way, (v) => { way = v; drawWay(); $(`[data-f="way.${v}"]`).focus(); }, "way",
    way === "book" ? "For reading: every page it has becomes a chapter, with text you can resize, mark and look up. A long one goes this way by itself." : "Its code runs once. Tabs and buttons become links you can tap, dark pages turn light, and what scrolled lies open."));
}
function drawFit() {
  $("#fit-way").replaceChildren(picks("Fit manga to the Kindle", [["On", true], ["Off", false]], fit, (v) => { fit = v; try { localStorage.setItem("fit", v ? "yes" : "no"); } catch {} drawFit(); $(`[data-f="fit.${v}"]`).focus(); }, "fit",
    "For CBZ files. Trims empty edges, sizes pages for the screen, and splits a volume into its chapters."));
}

export function startSending(o) {
  arrived = (shelf) => { o.arrived(shelf); state.draw(); };
  drawWay(); drawFit();
  $("#pick").onclick = () => choose(false); $("#pick-folder").onclick = () => choose(true);
  $("#files").onchange = (e) => { send([...e.target.files].map((file) => ({ file, folder: "" }))); e.target.value = ""; };
  $("#folder").onchange = (e) => { send([...e.target.files].map((file) => ({ file, folder: file.webkitRelativePath.split("/").at(-2) ?? "" }))); e.target.value = ""; };
  $("#queue button").onclick = () => { queue = []; stopped?.abort(); };
  $("#article").onsubmit = async (e) => {
    e.preventDefault();
    const b = $("#article button");
    b.disabled = true; b.textContent = "Fetching"; trouble("");
    try { await article($("#article input").value); $("#article").reset(); } catch (x) { trouble(x.message); }
    b.disabled = false; b.textContent = "Send";
  };
  $("#paste").onsubmit = async (e) => {
    e.preventDefault();
    const f = $("#paste"), b = $("button", f), name = f.title.value.trim().replace(/[\\/]+/g, " ") || "Artifact", html = f.html.value;
    trouble(""); result();
    b.disabled = true; b.textContent = "Making pages";
    try { await page(name, html, (text) => result(text + " ", () => "")); f.reset(); } catch (x) { trouble(x.message); }
    b.disabled = false; b.textContent = "Send";
  };
  // A button for the bookmarks bar. The address travels after a #, so it's never part of a request, and nothing
  // is sent before you say so.
  $("#mark").href = `javascript:location.href='${location.origin}/my#send='+encodeURIComponent(location.href)`;
  $("#mark").onclick = (e) => { e.preventDefault(); $("#mark").textContent = "Drag me to your bookmarks"; };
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
}
