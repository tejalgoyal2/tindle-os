// Wallpapers: place a picture, see it in 16 greys, send it.
import { png, toGreys } from "./greys.js";
import { make } from "./app.js";

const $ = (q, from = document) => from.querySelector(q);
let state, shown, img, title = "", at = { x: 0.5, y: 0.5 }, asked = false;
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
    const c = $("#wall"), g = paint(c, c.width, c.height), out = new ImageData(c.width, c.height);
    for (let i = 0; i < g.length; i++) { out.data[i * 4] = out.data[i * 4 + 1] = out.data[i * 4 + 2] = g[i] * 17; out.data[i * 4 + 3] = 255; }
    c.getContext("2d").putImageData(out, 0, 0);
  });
}
async function open(file) {
  try { img = await createImageBitmap(file); } catch { $("#wall-part .problem").textContent = "That picture couldn't be opened."; return; }
  Object.assign($("#wall"), { width: 632, height: 840, hidden: false }); $("#wall-part .problem").textContent = ""; title = file.name.replace(/\.\w+$/, ""); at = { x: 0.5, y: 0.5 };
  $("#tune").disabled = false; $("#tune [name=zoom]").value = 0; preview();
}
function clear() { img = null; $("#wall").hidden = true; $("#tune").disabled = true; }
async function save() {
  const b = $("#save-wall"), { w = 1264, h = 1680 } = state.about.device ?? {};
  b.disabled = true; b.textContent = "Adding";
  try {
    const file = await png(paint(make("canvas", { width: w, height: h }), w, h), w, h);
    state.took(await state.api("pictures?name=" + encodeURIComponent(title), "POST", file));
    if (!["walls", "mix"].includes(wants().show)) state.put("s:sleep", { ...wants(), show: "walls" });
    clear(); state.draw(); shown();
  } catch (e) { $("#wall-part .problem").textContent = e.message; }
  b.disabled = false; b.textContent = "Add to Kindle";
}

export const wallpapers = {
  draw() {
    const now = wants(), all = state.about.pictures ?? [];
    $("#gallery").replaceChildren(...all.map((p) => make("div", { className: now.wall === p.id ? "always" : "" }, make("img", { src: "/api/pictures/" + p.id, alt: p.name, loading: "lazy" }),
      make("div", { className: "row" }, make("button", { className: "plain", textContent: now.wall === p.id ? "Take turns again" : "Always this one", onclick: () => state.put("s:sleep", now.wall === p.id ? { ...now, wall: undefined } : { ...now, wall: p.id, show: "walls" }) }),
        make("button", { className: "plain", textContent: "Remove", ariaLabel: `Remove ${p.name}`, onclick: async () => { state.took(await state.api("pictures/" + p.id, "DELETE")); state.draw(); } })))));
  },
  start(s, on) {
    state = s; shown = on.shown;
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
