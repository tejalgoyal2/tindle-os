// Wallpapers. A picture becomes exactly the Kindle's own screen, in its own sixteen greys, before it's
// sent: the Kindle then shows it pixel for pixel. What you see while you place it is the real thing.
import { edges, fitted, inside, lightness, png, toGreys } from "./greys.js";
import { make } from "./app.js";
import { picks } from "./features.js";

const $ = (q, from = document) => from.querySelector(q);
let state, shown, title = "", at = { x: 0.5, y: 0.5 }, asked = false, fill = true, on = null;
let img = null; // the picture being placed: { big, small }, each { g, w, h }; `exact` when it has the screen's
// size, so nothing is cut off or resized; `made` when it's in the sixteen greys too, like a manga page from a converter
let drawer = null; // prints.js, once it's here
// The controls go in whole steps; this is what a step means to the picture.
const STEP = { zoom: (v) => 1 + v * 0.3, light: (v) => v / 5, contrast: (v) => v / 10 };
const knob = (n) => STEP[n](Number($(`#tune [name=${n}]`).value));
const wants = () => { const { at: _, ...s } = state.book.s.get("sleep") ?? {}; return { show: "mix", ...s }; };
// The Kindle's own screen, as it told us; until then, a Paperwhite's.
const full = () => { const { w = 1272, h = 1696 } = state.about.device ?? {}; return [w, h]; };

const pixels = (source, w, h, most) => {
  const k = Math.min(1, most / Math.max(w, h)), W = Math.round(w * k), H = Math.round(h * k), x = make("canvas", { width: W, height: H }).getContext("2d", { willReadFrequently: true });
  x.imageSmoothingQuality = "high"; x.drawImage(source, 0, 0, W, H);
  return { g: lightness(x.getImageData(0, 0, W, H).data, W * H), w: W, h: H };
};
const greysAt = (p, w, h) => {
  const zoom = fill ? knob("zoom") : 1, light = knob("light"), contrast = knob("contrast");
  if (img.made && p.w === w && p.h === h && zoom === 1 && !light && !contrast) return Uint8Array.from(p.g, (v) => Math.round(v / 17)); // dot for dot
  return fitted(p.g, p.w, p.h, w, h, { fill, zoom, at, light, contrast, trim: !img.exact, levels: !img.made });
};

function show(g, label, own = false) {
  const c = $("#wall"), out = new ImageData(c.width, c.height);
  for (let i = 0; i < g.length; i++) { out.data[i * 4] = out.data[i * 4 + 1] = out.data[i * 4 + 2] = g[i] * 17; out.data[i * 4 + 3] = 255; }
  c.getContext("2d").putImageData(out, 0, 0);
  c.setAttribute("aria-label", label); c.tabIndex = own ? 0 : -1; c.classList.toggle("own", own); c.hidden = false;
  on = own ? "own" : "seen"; shown(true);
}
const hide = () => { if (on) { on = null; $("#wall").hidden = true; } };

function preview() {
  if (!img || asked) return;
  asked = true;
  for (const l of document.querySelectorAll("#tune label")) $("output", l).value = $("input", l).value;
  requestAnimationFrame(() => { asked = false; if (img) show(greysAt(img.small, $("#wall").width, $("#wall").height), "Your picture. Drag it, or use the arrow keys, to move it.", true); });
}
function drawFit() {
  $("#tune-fit").replaceChildren(picks("Fit", [["Fill the screen", true], ["Show all of it", false]], fill, (v) => { fill = v; drawFit(); preview(); }, "fit"));
  $("#tune [name=zoom]").closest("label").hidden = !fill;
}
async function open(file) {
  const problem = $("#wall-part .problem");
  problem.textContent = "";
  const [w, h] = full();
  try { const b = await createImageBitmap(file); img = { big: pixels(b, b.width, b.height, 4000), small: pixels(b, b.width, b.height, 1300), exact: b.width === w && b.height === h }; b.close(); } catch { problem.textContent = "That picture couldn't be opened."; return; }
  img.made = img.exact && img.big.g.every((v) => Math.abs(v - Math.round(v / 17) * 17) < 0.6);
  title = file.name.replace(/\.\w+$/, ""); at = { x: 0.5, y: 0.5 }; fill = true;
  $("#tune").disabled = false; $("#tune [name=zoom]").value = 0; $("#tune [name=light]").value = 0; $("#tune [name=contrast]").value = img.made ? 0 : 2;
  $("#wall-size").textContent = `Made for your Kindle's screen: ${w} × ${h}, sixteen greys.`;
  drawFit(); preview();
}
function clear() { img = null; hide(); $("#tune").disabled = true; }
// Greys in, a picture on the Kindle's list out. What the Kindle shows while asleep stays as you set it.
async function add(greys, w, h, name) { state.took(await state.api("pictures?name=" + encodeURIComponent(name), "POST", await png(greys, w, h))); state.draw(); }
async function save() {
  const b = $("#save-wall"), [w, h] = full();
  b.disabled = true; b.textContent = "Adding"; $("#wall-part .problem").textContent = "";
  await new Promise((r) => setTimeout(r, 30));
  try { await add(greysAt(img.big, w, h), w, h, title); clear(); } catch (e) { $("#wall-part .problem").textContent = e.message; }
  b.disabled = false; b.textContent = "Add to Kindle";
}

// Ready-made ones. A design is drawn from its name and a number; another number, another one.
function greysOf(print, seed, w, h) {
  const x = make("canvas", { width: w, height: h }).getContext("2d", { willReadFrequently: true });
  drawer(x, w, h, print.id, seed);
  return toGreys(x.getImageData(0, 0, w, h).data, w, h, { levels: false }); // drawn soft on purpose: not stretched
}

// A few pictures a frame, and only the ones you can see.
const queue = [];
function drawSome() { for (const job of queue.splice(0, 2)) job(); if (queue.length) requestAnimationFrame(drawSome); }
function later(job) { if (queue.push(job) === 1) requestAnimationFrame(drawSome); }

let ready = false;
async function made() {
  if (ready) return;
  ready = true;
  let file;
  try { file = await import("./prints.js"); } catch { ready = false; return; }
  drawer = file.draw;
  const jobs = new Map(), seen = new IntersectionObserver((all) => { for (const e of all) if (e.isIntersecting) { seen.unobserve(e.target); later(jobs.get(e.target)); } }, { rootMargin: "200px" });
  $("#prints").replaceChildren(...file.prints.map((print) => {
    let seed = 1;
    const c = make("canvas", { width: 318, height: 424 }), problem = make("p", { className: "problem", role: "alert" });
    const paintIt = () => { try { drawer(c.getContext("2d"), c.width, c.height, print.id, seed); } catch (e) { console.warn(print.id, e); } };
    const look = () => { clear(); show(greysOf(print, seed, $("#wall").width, $("#wall").height), `${print.title}, as the Kindle will show it`); };
    c.setAttribute("aria-hidden", "true");
    const see = make("button", { type: "button", className: "see", onclick: look }, c, make("strong", { textContent: print.title }));
    see.setAttribute("aria-label", `Look at ${print.title}`);
    const keep = make("button", { type: "button", className: "plain", textContent: "Add", ariaLabel: `Add ${print.title} to Kindle`, onclick: async () => {
      keep.disabled = true; keep.textContent = "Adding"; problem.textContent = "";
      try { const [w, h] = full(); await add(greysOf(print, seed, w, h), w, h, `${print.title} ${seed}`); keep.textContent = "Added"; setTimeout(() => { keep.textContent = "Add"; keep.disabled = false; }, 2500); }
      catch (e) { problem.textContent = e.message; keep.textContent = "Add"; keep.disabled = false; }
    } });
    const again = make("button", { type: "button", className: "plain", textContent: "Another", ariaLabel: `Another ${print.title}`, onclick: () => { seed = 2 + Math.floor(Math.random() * 1e6); paintIt(); look(); } });
    jobs.set(c, paintIt); seen.observe(c);
    return make("div", {}, see, make("div", { className: "row" }, again, keep), problem);
  }));
}

// One you have already, on the copy.
async function look(p) {
  clear();
  try { const i = new Image(); i.src = "/api/pictures/" + p.id; await i.decode(); const c = $("#wall"), s = pixels(i, i.naturalWidth, i.naturalHeight, 1800); show(fitted(s.g, s.w, s.h, c.width, c.height, { levels: false }), p.name || "A wallpaper"); } catch {}
}

const SHOWS = { mix: "Your Kindle takes turns between these, your month and lines you marked.", walls: "Your Kindle shows these while it's asleep, a new one each time.", month: "Your Kindle shows your month while it's asleep, not these.", line: "Your Kindle shows lines you marked while it's asleep, not these.", cover: "Your Kindle shows your book while it's asleep, not these." };
export const wallpapers = {
  // Something else wants to be seen now.
  hide,
  says() { const n = state.about.pictures?.length ?? 0; return n ? `${n} on the Kindle` : "None yet"; },
  draw() {
    const now = wants(), all = state.about.pictures ?? [], pinned = all.find((p) => p.id === now.wall), seen = state.about.kindle?.seen ?? 0;
    const use = (o) => state.put("s:sleep", { ...now, ...o, own: true });
    $("#wall-use").replaceChildren(!all.length ? "They show while your Kindle is asleep." : pinned && now.show === "walls" ? `Your Kindle always shows ${pinned.name || "one of these"} while it's asleep. ` : SHOWS[now.show] + " ",
      ...(!all.length ? [] : pinned && now.show === "walls" ? [make("button", { className: "plain", textContent: "Let them take turns", onclick: () => use({ wall: undefined }) })] : ["month", "line", "cover"].includes(now.show) ? [make("button", { className: "plain", textContent: "Show these instead", onclick: () => use({ show: "walls", wall: undefined }) })] : []));
    $("#gallery").replaceChildren(...all.map((p) => {
      const always = pinned === p && now.show === "walls", b = (textContent, key, onclick) => { const n = make("button", { className: "plain", textContent, onclick, ariaLabel: `${textContent}: ${p.name}` }); n.dataset.f = `${key}.${p.id}`; return n; };
      return make("div", { className: always ? "always" : "" }, make("button", { className: "see", ariaLabel: `Look at ${p.name}`, onclick: () => look(p) }, make("img", { src: "/api/pictures/" + p.id, alt: "", loading: "lazy" })),
        p.at > seen ? make("small", { textContent: "Arrives with the next sync" }) : null,
        make("div", { className: "row" }, always ? null : b("Only this one", "only", () => use({ wall: p.id, show: "walls" })),
          b("Remove", "gone", async () => { if (!confirm(`Remove ${p.name || "this wallpaper"} from the Kindle?`)) return; try { state.took(await state.api("pictures/" + p.id, "DELETE")); if (now.wall === p.id) use({ wall: undefined }); else state.draw(); } catch (e) { $("#wall-part .problem").textContent = e.message; } })));
    }));
    $("#made").hidden = false;
  },
  start(s, o) {
    state = s; shown = o.shown;
    $("#made").addEventListener("toggle", () => { if ($("#made").open) made(); });
    const c = $("#wall");
    $("#pick-wall").onclick = () => $("#wall-file").click();
    $("#wall-file").onchange = (e) => { if (e.target.files[0]) open(e.target.files[0]); e.target.value = ""; };
    $("#tune").oninput = preview; $("#save-wall").onclick = save; $("#drop-wall").onclick = () => { clear(); shown(false); };
    const move = (dx, dy) => {
      if (!img || on !== "own" || !fill) return;
      const { g, w, h } = img.small, p = img.exact ? { w, h } : inside(edges(g, w, h), w, h), k = Math.max(c.width / p.w, c.height / p.h) * knob("zoom"), sx = p.w * k - c.width, sy = p.h * k - c.height, keep = (v) => Math.min(1, Math.max(0, v));
      at = { x: sx > 1 ? keep(at.x - dx / sx) : 0.5, y: sy > 1 ? keep(at.y - dy / sy) : 0.5 }; preview();
    };
    c.onpointerdown = (e) => { if (on === "own") c.setPointerCapture(e.pointerId); };
    c.onpointermove = (e) => { if (c.hasPointerCapture(e.pointerId)) { const k = c.width / c.clientWidth; move(e.movementX * k, e.movementY * k); } };
    c.onkeydown = (e) => { const d = { ArrowLeft: [20, 0], ArrowRight: [-20, 0], ArrowUp: [0, 20], ArrowDown: [0, -20] }[e.key]; if (d && on === "own") { e.preventDefault(); move(...d); } };
  },
};
