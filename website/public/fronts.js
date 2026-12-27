// Which cover stands for a manga: one of its chapters', or a picture of your own.
import { make } from "./app.js";
import { opener } from "./library.js";

const $ = (q, from = document) => from.querySelector(q);
const same = (s) => (s ?? "").toLowerCase().replace(/[^\p{L}\p{N}]+/gu, "");
let state, name = null;
const manga = () => { const { at: _, ...s } = state.book.s.get("manga") ?? {}; return s; };
const chosen = () => { const f = manga().fronts; return f && Object.hasOwn(f, name) ? f[name] : null; };

// The covers the website has for a series: the ones the Kindle shared, and ones for chapters sent from here.
function covers() {
  const shared = new Set(state.about.covers ?? []), out = [], seen = new Set();
  const add = (label, number, src, id) => { const k = label ?? src; if (!seen.has(k)) { seen.add(k); out.push({ label: label ? `Chapter ${label}` : "Cover", number: number ?? 1e9, src, id }); } };
  const all = [];
  for (const [id, b] of state.book.b) if (!b.gone && b.shelf === "manga" && (b.series ?? b.title) === name) { all.push({ ...b, id }); if (shared.has(id)) add(b.label, b.number, "covers/" + id, id); }
  for (const b of state.about.books) if (b.cover && b.shelf === "manga" && same(b.series ?? b.name) === same(name)) add(b.label, b.number, `books/${b.id}/cover`);
  out.sort((a, b) => a.number - b.number);
  const volume = opener(all.sort((a, b) => (a.number ?? 1e9) - (b.number ?? 1e9)));
  return { list: out.slice(0, 40), volume: volume && shared.has(volume.id) ? "covers/" + volume.id : out[0]?.src };
}

function save(id) {
  const fronts = { ...manga().fronts };
  if (id) fronts[name] = id; else delete fronts[name];
  state.put("s:manga", { style: "box", ...manga(), fronts });
  draw(name);
}

// Cut to the shape the Kindle shows, the middle kept, then stored under a new name.
async function own(file) {
  const img = await createImageBitmap(file), c = make("canvas", { width: 400, height: 600 }), x = c.getContext("2d"), k = Math.max(400 / img.width, 600 / img.height);
  x.fillStyle = "#fff"; x.fillRect(0, 0, 400, 600); x.imageSmoothingQuality = "high";
  x.drawImage(img, (400 - img.width * k) / 2, 0, img.width * k, img.height * k);
  img.close();
  const jpeg = await new Promise((r) => c.toBlob(r, "image/jpeg", 0.86)), id = [...crypto.getRandomValues(new Uint8Array(8))].map((n) => n.toString(16).padStart(2, "0")).join("");
  await state.api("covers/" + id, "PUT", jpeg);
  return id;
}

async function take(get) {
  const problem = $("#fronts .problem"), was = name;
  problem.textContent = "";
  try {
    const id = await own(await get());
    if (name !== was) return;
    save(id);
  } catch (e) { problem.textContent = e.name === "InvalidStateError" || e.name === "EncodingError" ? "That picture couldn't be opened." : e.message; }
}

const fetched = (src) => async () => { const r = await fetch("/api/" + src); if (!r.ok) throw new Error("That cover couldn't be fetched."); return r.blob(); };

function draw(series) {
  name = series;
  $("#fronts").hidden = !series;
  if (!series) return;
  const { list, volume } = covers(), now = chosen();
  if (now && !list.some((c) => c.id === now)) list.unshift({ label: "Chosen", src: "covers/" + now, id: now });
  const tile = (label, src, on, pick) => {
    const b = make("button", { type: "button", onclick: pick }, src ? make("img", { src: "/api/" + src, alt: "", loading: "lazy" }) : make("i"), make("small", { textContent: label }));
    b.setAttribute("aria-pressed", on); b.dataset.f = "front." + label;
    return b;
  };
  $("#fronts [role=group]").replaceChildren(tile("Volume I'm in", volume, !now, () => save(null)),
    // A chapter still on its way has no name on the Kindle yet, so its cover is stored as a picture.
    ...list.map((c) => tile(c.label, c.src, c.id === now, () => (c.id ? save(c.id) : take(fetched(c.src))))));
}

export const fronts = {
  draw(series) { $("#fronts .problem").textContent = ""; draw(series); },
  again: draw, // the same series, with whatever has arrived since
  start(s) {
    state = s;
    const file = $("#fronts input");
    $("#fronts > button").onclick = () => file.click();
    file.onchange = () => { const picked = file.files[0]; file.value = ""; if (picked) take(async () => picked); };
  },
};
