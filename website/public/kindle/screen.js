// The Kindle as you see it on a page: the e-ink, the light behind it, fingers, and KOReader's
// small windows. koreader.js does the thinking, this does the showing.
import { koreader } from "./koreader.js";
import { art, code, files as own, lookCode, looks } from "./tindle.js";
export { looks };

const FAMILY = { Text: "TindleText", Bold: "TindleBold", Display: "TindleDisplay", Read: "TindleRead", Palatino: "Palatino, 'Palatino Linotype', Georgia", Baskerville: "Baskerville, Georgia" };
const FILES = { TindleText: "tindle-text", TindleBold: "tindle-bold", TindleDisplay: "tindle-display", TindleRead: "tindle-read" };
const at = (path) => new URL(path, import.meta.url);
const calm = matchMedia("(prefers-reduced-motion: reduce)");

let ready;
const pictures = new Map(); // our drawings, opened once for every Kindle on the page
function load() {
  return (ready ??= Promise.all([
    ...Object.entries(FILES).map(([name, file]) => new FontFace(name, `url(${at(`../${file}.woff2`)})`).load().then((f) => document.fonts.add(f))),
    ...Object.entries(art).map(([name, svg]) => {
      const img = new Image(), url = URL.createObjectURL(new Blob([svg], { type: "image/svg+xml" }));
      pictures.set(name, img); // not decode(): that waits for a frame, and a tab in the background never gets one
      return new Promise((ok, no) => { img.onload = ok; img.onerror = no; img.src = url; }).catch(() => pictures.delete(name)).finally(() => URL.revokeObjectURL(url));
    }),
  ]));
}

const pad = (w, h) => { const c = document.createElement("canvas"); c.width = w; c.height = h; return c.getContext("2d", { willReadFrequently: true }); };
function pens(covers) {
  const pen = pad(1400, 300), kept = new Map(), widths = new Map();
  const font = (family, px) => `${px}px ${FAMILY[family] ?? "TindleText"}, serif`;
  const width = (s, family, px) => { const k = `${family}|${px}|${s}`; let w = widths.get(k); if (w === undefined) { pen.font = font(family, px); w = pen.measureText(s).width; if (widths.size > 6000) widths.clear(); widths.set(k, w); } return w; };
  return {
    width,
    letters(s, family, px) {
      const k = `${family}|${px}|${s}`; let g = kept.get(k);
      if (g) return g;
      const left = Math.ceil(px * 0.2), w = Math.min(1400, Math.ceil(width(s, family, px)) + 2 * left), base = Math.ceil(px * 1.15), h = Math.ceil(px * 1.6);
      if (pen.canvas.height < h) pen.canvas.height = h;
      pen.clearRect(0, 0, w, h); pen.font = font(family, px); pen.fillStyle = "#000"; pen.fillText(s, left, base);
      const d = pen.getImageData(0, 0, w, h).data, a = new Uint8Array(w * h);
      for (let i = 0; i < a.length; i++) a[i] = d[i * 4 + 3];
      if (kept.size > 500) kept.clear();
      kept.set(k, (g = { w, h, left, base, a }));
      return g;
    },
    svg(name, h) {
      const img = pictures.get(name); if (!img) return null;
      const w = Math.max(1, Math.round((h * img.naturalWidth) / img.naturalHeight)), c = pad(w, h);
      c.drawImage(img, 0, 0, w, h);
      return { w, h, d: c.getImageData(0, 0, w, h).data };
    },
    picture(id) {
      const c = covers?.(id, { pad, font, pictures }); if (!c) return null;
      const { width: w, height: h } = c.canvas, d = c.getImageData(0, 0, w, h).data, g = new Uint8Array(w * h);
      for (let i = 0; i < g.length; i++) g[i] = d[i * 4] * 0.3 + d[i * 4 + 1] * 0.59 + d[i * 4 + 2] * 0.11;
      return { w, h, g };
    },
    manga(bb, page, about, letters, wide) {
      const W = bb.w, H = bb.h, k = W / 1264, box = (x, y, w, h) => { for (let r = 0; r < h; r++) for (let c = 0; c < w; c++) if (r < 5 * k || c < 5 * k || r >= h - 5 * k || c >= w - 5 * k) bb.d[Math.floor(y + r) * W + Math.floor(x + c)] = 30; };
      const plan = [[[50, 60, 1164, 720], [50, 810, 560, 680], [640, 810, 574, 680]], [[50, 60, 560, 560], [640, 60, 574, 560], [50, 650, 1164, 840]], [[50, 60, 1164, 1430]]][page - 1], cast = [["d-cat", "d-lamp", "d-mug"], ["sea/boat", "d-plant", "d-cat"], ["d-star"]][page - 1];
      plan.forEach(([x, y, w, h], i) => {
        box(x * k, y * k, w * k, h * k);
        const size = Math.floor(Math.min(w, h) * 0.6 * k), s = this.svg(cast[i], size); if (!s) return;
        const X = Math.floor((x + w / 2) * k - s.w / 2), Y = Math.floor((y + h * 0.92) * k - s.h);
        for (let r = 0; r < s.h; r++) for (let c = 0; c < s.w; c++) { const p = (r * s.w + c) * 4, a = s.d[p + 3] / 255, j = (Y + r) * W + X + c; bb.d[j] = bb.d[j] * (1 - a) + (40 + s.d[p] * 0.84) * a; }
      });
      const line = ["Your manga opens here.", "It turns right to left.", "And the next chapter follows."][page - 1], f = { family: "Display", px: Math.round(50 * k) };
      letters(bb, line, f, (W - wide(line, f)) / 2, 160 * k, 20);
    },
  };
}

const el = (tag, props = {}, ...kids) => { const n = Object.assign(document.createElement(tag), props); n.append(...kids.filter((k) => k != null)); return n; };

// Put a working Kindle in `box`. Gives back what you can do with it from outside.
export async function kindle(box, { settings, files = {}, covers, book, sync, site, synced, build, battery, label = "Tindle OS, running. Tap it.", wide, still } = {}) {
  await load();
  const width = Math.max(480, Math.min(1272, Math.round((wide ?? box.clientWidth) * Math.min(3, devicePixelRatio || 1)))), W = width - (width % 2), H = Math.round((W * 1696) / 1272);
  const canvas = el("canvas", { width: W, height: H, tabIndex: 0 }), glass = el("div", { className: "glass" }), ring = el("i", { className: "ring", hidden: true });
  canvas.setAttribute("role", "application"); canvas.setAttribute("aria-label", label + " Arrow keys move between things, Enter taps.");
  box.replaceChildren(canvas, ring, glass);
  const c = canvas.getContext("2d", { alpha: false }), out = c.createImageData(W, H), px = new Uint32Array(out.data.buffer), before = new Uint8Array(W * H).fill(255);

  // Sixteen greys on paper, under a light that can be turned up and made warmer.
  let light = 10 / 24, warm = 0.3, night = false, table = new Uint32Array(256);
  function tones() {
    const paper = [206 + 44 * light ** 0.6, 204 + 44 * light ** 0.6 - 9 * warm * (light > 0 ? 1 : 0), 196 + 50 * light ** 0.6 - 42 * warm * (light > 0 ? 1 : 0)], ink = [30, 30, 29];
    for (let i = 0; i < 256; i++) { const t = (Math.round((night ? 255 - i : i) / 17) * 17) / 255; table[i] = (255 << 24) | (Math.round(ink[2] + (paper[2] - ink[2]) * t) << 16) | (Math.round(ink[1] + (paper[1] - ink[1]) * t) << 8) | Math.round(ink[0] + (paper[0] - ink[0]) * t); }
  }
  tones();
  const lay = (d, { x, y, w, h }, f) => {
    const x0 = Math.max(0, x), y0 = Math.max(0, y), x1 = Math.min(W, x + w), y1 = Math.min(H, y + h);
    if (x1 <= x0 || y1 <= y0) return;
    for (let r = y0; r < y1; r++) for (let i = r * W + x0, e = r * W + x1; i < e; i++) px[i] = table[f ? f(d[i], before[i]) : d[i]];
    c.putImageData(out, 0, 0, x0, y0, x1 - x0, y1 - y0);
  };
  const all = { x: 0, y: 0, w: W, h: H }, line = [];
  let busy = false, last = 0;
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  async function play() { // e-ink takes its time: a full clean turns everything over first
    busy = true;
    while (line.length) {
      const f = line.shift();
      if (f.wait) await wait(f.wait);
      if (night !== f.night) { night = f.night; tones(); }
      if (f.how === "full" && !calm.matches && performance.now() - last > 900) { lay(f.d, f.part, (v, b) => 255 - (v * 0.35 + b * 0.35)); last = performance.now(); await wait(95); }
      else if (!calm.matches && f.how !== "fast") { lay(f.d, f.part, (v, b) => (v + b) >> 1); await wait(36); }
      lay(f.d, f.part); before.set(f.d);
    }
    busy = false;
  }
  let hush = 0;
  const machine = koreader({
    W, H, battery, build, code, lookCode, site, synced, sync, book, settings, draw: pens(covers),
    files: new Map([...Object.entries(own).map(([k, v]) => ["/tindle/app/" + k, { data: v, at: 1 }]), ...Object.entries(files)]),
    later: (f, ms) => setTimeout(f, ms), never: (t) => clearTimeout(t),
    show: (bb, f) => { if (hush) return; if (still) { if (night !== f.night) { night = f.night; tones(); } lay(bb.d, all); before.set(bb.d); changed?.(); return; } line.push({ ...f, d: bb.d.slice() }); if (line.length > 6) line.splice(0, line.length - 6); if (!busy) play(); changed?.(); },
    light: (l, w) => { light = l; warm = w; tones(); lay(before, all); },
    dialog, restart: () => { machine.start(); }, say: () => { const away = dialog({ text: "On a real Kindle this closes Tindle OS and shows the Kindle's own screen. Here, there's nowhere else to go.", buttons: [] }, () => { away(); machine.start(); }); },
    trouble: (e) => { box.dataset.trouble = String(e?.message ?? e).slice(0, 300); },
  });
  let changed = null;

  function dialog(d, close) {
    const fields = (d.fields ?? []).map((f) => el("input", { value: f.text, autocomplete: "off", spellcheck: false, ariaLabel: f.label ?? d.title ?? "Text" }));
    d.values = () => fields.map((f) => f.value);
    const go = (b) => { if (!b[3]) close(); b[1]?.(); if (!d.quiet) canvas.focus({ preventScroll: true }); };
    const list = d.buttons?.length ? d.buttons : [["OK"]], main = list.find((b) => b[2]);
    const form = el("form", { className: "window" }, d.title ? el("strong", { textContent: d.title }) : null, d.text ? el("p", { textContent: d.text }) : null,
      ...fields.map((f, i) => el("label", {}, d.fields[i].label ? el("span", { textContent: d.fields[i].label }) : null, f)), el("div", {}, ...list.map((b) => el("button", { type: b === main ? "submit" : "button", className: b === main ? "main" : "", textContent: b[0], onclick: b === main ? null : () => go(b) }))));
    form.onsubmit = (e) => { e.preventDefault(); if (main) go(main); };
    const shade = el("div", { className: "shade", onpointerdown: (e) => { if (e.target === shade && !d.buttons?.length) close(); } }, form);
    glass.append(shade);
    if (fields.length) fields[0].focus({ preventScroll: true });
    const t = d.timeout && setTimeout(close, d.timeout * 1000);
    let gone = false;
    const away = () => { if (gone) return; gone = true; clearTimeout(t); shade.remove(); };
    if (!close.length && !machine) return away;
    return away;
  }

  // Fingers.
  const spot = (e) => { const r = canvas.getBoundingClientRect(); return [((e.clientX - r.left) / r.width) * W, ((e.clientY - r.top) / r.height) * H]; };
  let down = null;
  canvas.addEventListener("pointerdown", (e) => { if (e.button) return; const [x, y] = spot(e); ring.hidden = true; down = { x, y, held: setTimeout(() => { if (down) { machine.gesture("hold", x, y); down = null; } }, 520) }; try { canvas.setPointerCapture(e.pointerId); } catch {} });
  canvas.addEventListener("pointerup", (e) => {
    if (!down) return; clearTimeout(down.held);
    const [x, y] = spot(e), dx = x - down.x, dy = y - down.y, from = down, far = W * 0.05; down = null;
    if (Math.hypot(dx, dy) < far) machine.gesture("tap", from.x, from.y); else machine.gesture("swipe", from.x, from.y, Math.abs(dx) > Math.abs(dy) ? (dx < 0 ? "west" : "east") : dy < 0 ? "north" : "south");
  });
  canvas.addEventListener("pointercancel", () => { if (down) clearTimeout(down.held); down = null; });
  canvas.addEventListener("pointermove", (e) => { if (!down) return; const [x, y] = spot(e); if (Math.hypot(x - down.x, y - down.y) > W * 0.03) clearTimeout(down.held); });
  let on = -1;
  canvas.addEventListener("keydown", (e) => {
    const hits = machine.hits(), step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key];
    if (step) { e.preventDefault(); if (!hits.length) { machine.gesture("tap", step > 0 ? W * 0.9 : W * 0.1, H / 2); return; } on = (on + step + hits.length) % hits.length; const h = hits[on]; ring.hidden = false; Object.assign(ring.style, { left: (h.x / W) * 100 + "%", top: (h.y / H) * 100 + "%", width: (h.w / W) * 100 + "%", height: (h.h / H) * 100 + "%" }); }
    else if ((e.key === "Enter" || e.key === " ") && machine.asleep) { e.preventDefault(); machine.wake(); }
    else if ((e.key === "Enter" || e.key === " ") && hits[on]) { e.preventDefault(); machine.gesture("tap", hits[on].x + hits[on].w / 2, hits[on].y + hits[on].h / 2); on = Math.min(on, machine.hits().length - 1); }
    else if (e.key === "Escape") ring.hidden = true;
  });
  canvas.addEventListener("blur", () => { ring.hidden = true; });

  machine.start();
  return Object.assign(machine, { canvas, onchange: (f) => { changed = f; }, hush: (yes) => { hush = yes; }, grey: () => ({ w: W, h: H, d: before }) });
}
