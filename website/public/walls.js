// Wallpapers: place a picture, see it in 16 greys, send it.
import { png, toGreys } from "./greys.js";
import { make } from "./app.js";

const $ = (q, from = document) => from.querySelector(q);
let state, shown, img, title = "", at = { x: 0.5, y: 0.5 }, asked = false;
let drawer = null, previewing = false; // prints.js, once it's here, and whether one of them is on the copy
// The controls go in whole steps; this is what a step means to the picture.
const STEP = { zoom: (v) => 1 + v * 0.3, light: (v) => v / 5, contrast: (v) => v / 10 };
const knob = (n) => STEP[n](Number($(`#tune [name=${n}]`).value));
const wants = () => { const { at: _, ...s } = state.book.s.get("sleep") ?? {}; return { show: "mix", ...s }; };

function paint(canvas, w, h) {
  const x = canvas.getContext("2d", { willReadFrequently: true });
  const k = Math.max(w / img.width, h / img.height) * knob("zoom"), iw = img.width * k, ih = img.height * k;
  x.imageSmoothingQuality = "high"; x.fillStyle = "#fff"; x.fillRect(0, 0, w, h);
  x.drawImage(img, (w - iw) * at.x, (h - ih) * at.y, iw, ih);
  return toGreys(x.getImageData(0, 0, w, h).data, w, h, { light: knob("light"), contrast: knob("contrast") });
}
function preview() {
  if (!img || asked) return;
  asked = true;
  for (const l of document.querySelectorAll("#tune label")) $("output", l).value = $("input", l).value;
  requestAnimationFrame(() => {
    asked = false;
    const c = $("#wall");
    if (img) show(c, paint(c, c.width, c.height));
  });
}
function show(c, g) {
  const out = new ImageData(c.width, c.height);
  for (let i = 0; i < g.length; i++) { out.data[i * 4] = out.data[i * 4 + 1] = out.data[i * 4 + 2] = g[i] * 17; out.data[i * 4 + 3] = 255; }
  c.getContext("2d").putImageData(out, 0, 0);
}
async function open(file) {
  try { img = await createImageBitmap(file); } catch { $("#wall-part .problem").textContent = "That picture couldn't be opened."; return; }
  unpreview(); Object.assign($("#wall"), { width: 632, height: 840, hidden: false }); $("#wall").setAttribute("aria-label", "Your picture. Drag it, or use the arrow keys, to move it."); $("#wall-part .problem").textContent = ""; title = file.name.replace(/\.\w+$/, ""); at = { x: 0.5, y: 0.5 };
  $("#tune").disabled = false; $("#tune [name=zoom]").value = 0; preview();
}
function clear() { img = null; unpreview(); $("#wall").hidden = true; $("#tune").disabled = true; }
// Greys in, a picture on the Kindle's list out: the same way for yours and for ones made here.
async function add(greys, w, h, name) {
  state.took(await state.api("pictures?name=" + encodeURIComponent(name), "POST", await png(greys, w, h)));
  if (!["walls", "mix"].includes(wants().show)) state.put("s:sleep", { ...wants(), show: "walls" });
  state.draw(); shown();
}
const full = () => { const { w = 1264, h = 1680 } = state.about.device ?? {}; return [w, h]; };
async function save() {
  const b = $("#save-wall"), [w, h] = full();
  b.disabled = true; b.textContent = "Adding";
  try {
    await add(paint(make("canvas", { width: w, height: h }), w, h), w, h, title);
    clear();
  } catch (e) { $("#wall-part .problem").textContent = e.message; }
  b.disabled = false; b.textContent = "Add to Kindle";
}

// Made here. A design is drawn from its name and a number; another number, another one.
function greysOf(print, seed, w, h) {
  const c = make("canvas", { width: w, height: h }), x = c.getContext("2d", { willReadFrequently: true });
  drawer(x, w, h, print.id, seed);
  return toGreys(x.getImageData(0, 0, w, h).data, w, h, { levels: false }); // drawn soft on purpose: not stretched
}
function preview1(print, seed) {
  clear(); previewing = true; $("#hide-made").hidden = false;
  const c = Object.assign($("#wall"), { width: 632, height: 840, hidden: false });
  c.setAttribute("aria-label", `${print.title}, as the Kindle will show it`);
  show(c, greysOf(print, seed, c.width, c.height));
}
function unpreview() { if (!previewing) return; previewing = false; $("#hide-made").hidden = true; $("#wall").hidden = true; }

// A few pictures a frame, and only the ones you can see.
const queue = [];
function drawSome() {
  for (const job of queue.splice(0, 2)) job();
  if (queue.length) requestAnimationFrame(drawSome);
}
function later(job) { if (queue.push(job) === 1) requestAnimationFrame(drawSome); }

async function made() {
  let file;
  try { file = await import("./prints.js"); } catch { return; } // not there: the rest of the page is as before
  drawer = file.draw;
  const list = (Array.isArray(file.prints) ? file.prints : Object.entries(file.prints ?? {}).map(([id, v]) => ({ id, ...(typeof v === "string" ? { title: v } : v) })))
    .map((p) => (typeof p === "string" ? { id: p, title: p } : { id: p.id, title: p.title ?? p.name ?? p.id }));
  if (!drawer || !list.length) return;
  const jobs = new Map(), seen = new IntersectionObserver((all) => { for (const e of all) if (e.isIntersecting) { seen.unobserve(e.target); later(jobs.get(e.target)); } }, { rootMargin: "200px" });
  $("#prints").replaceChildren(...list.map((print) => {
    let seed = 1;
    const c = make("canvas", { width: 318, height: 424 }), problem = make("p", { className: "problem", role: "alert" });
    const paintIt = () => { try { drawer(c.getContext("2d"), c.width, c.height, print.id, seed); } catch (e) { console.warn(print.id, e); } };
    c.setAttribute("aria-hidden", "true");
    const see = make("button", { type: "button", className: "see", onclick: () => preview1(print, seed) }, c, make("strong", { textContent: print.title }));
    see.setAttribute("aria-label", `Preview ${print.title}`);
    const keep = make("button", { type: "button", className: "plain", textContent: "Add to Kindle", ariaLabel: `Add ${print.title} to Kindle`, onclick: async () => {
      keep.disabled = true; keep.textContent = "Adding"; problem.textContent = "";
      try { const [w, h] = full(); await add(greysOf(print, seed, w, h), w, h, `${print.title} ${seed}`); keep.textContent = "Added"; }
      catch (e) { problem.textContent = e.message; keep.textContent = "Add to Kindle"; keep.disabled = false; }
    } });
    const again = make("button", { type: "button", className: "plain", textContent: "Another one", ariaLabel: `Another ${print.title}`, onclick: () => {
      seed = 2 + Math.floor(Math.random() * 1e6); paintIt(); keep.disabled = false; keep.textContent = "Add to Kindle"; if (previewing) preview1(print, seed);
    } });
    jobs.set(c, paintIt); seen.observe(c);
    return make("div", {}, see, make("div", { className: "row" }, again, keep), problem);
  }));
  $("#made").hidden = false;
}

export const wallpapers = {
  forget() { unpreview(); },
  draw() {
    const now = wants(), all = state.about.pictures ?? [];
    $("#gallery").replaceChildren(...all.map((p) => make("div", { className: now.wall === p.id ? "always" : "" }, make("img", { src: "/api/pictures/" + p.id, alt: p.name, loading: "lazy" }),
      make("div", { className: "row" }, make("button", { className: "plain", textContent: now.wall === p.id ? "Take turns again" : "Always this one", ariaLabel: `${now.wall === p.id ? "Take turns again" : "Always show " + p.name}`, onclick: () => state.put("s:sleep", now.wall === p.id ? { ...now, wall: undefined } : { ...now, wall: p.id, show: "walls" }) }),
        make("button", { className: "plain", textContent: "Remove", ariaLabel: `Remove ${p.name}`, onclick: async () => { state.took(await state.api("pictures/" + p.id, "DELETE")); state.draw(); } })))));
  },
  start(s, on) {
    state = s; shown = on.shown;
    made();
    $("#hide-made").onclick = () => { unpreview(); };
    const c = $("#wall");
    $("#pick-wall").onclick = () => $("#wall-file").click();
    $("#wall-file").onchange = (e) => { if (e.target.files[0]) open(e.target.files[0]); e.target.value = ""; };
    $("#tune").oninput = preview; $("#save-wall").onclick = save; $("#drop-wall").onclick = clear;
    const move = (dx, dy) => {
      if (!img) return;
      const k = Math.max(c.width / img.width, c.height / img.height) * knob("zoom"), sx = img.width * k - c.width, sy = img.height * k - c.height, keep = (v) => Math.min(1, Math.max(0, v));
      at = { x: sx > 1 ? keep(at.x - dx / sx) : 0.5, y: sy > 1 ? keep(at.y - dy / sy) : 0.5 }; preview();
    };
    c.onpointerdown = (e) => c.setPointerCapture(e.pointerId);
    c.onpointermove = (e) => { if (c.hasPointerCapture(e.pointerId)) { const k = c.width / c.clientWidth; move(e.movementX * k, e.movementY * k); } };
    c.onkeydown = (e) => { const d = { ArrowLeft: [20, 0], ArrowRight: [-20, 0], ArrowUp: [0, 20], ArrowDown: [0, -20] }[e.key]; if (d) { e.preventDefault(); move(...d); } };
  },
};
