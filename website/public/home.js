// The homepage: a day with Tindle OS. Which part you're reading decides the hour, the world behind
// the page, and what the Kindle shows, until you take over by tapping it.
import { iso, shift, understand } from "./rules.js";
import { colours, hourOf, isNight, isPaper, paint, weather } from "./valley.js";
import { demo } from "./kindle/demo.js";
import { clock, toLua } from "./kindle/lua.js";
import { kindle, looks } from "./kindle/screen.js";

const $ = (q) => document.querySelector(q), all = (q) => [...document.querySelectorAll(q)];
let look = "valley", land = null, seen = "", k = null, step = -1;

// The world ----------------------------------------------------------------------------------
function world() {
  const now = new Date(Date.now() + clock.offset), hour = hourOf(now.getHours()), m = now.getMonth() + 1, W = innerWidth, H = innerHeight, small = W < 900;
  const key = [look, hour, m, W, H].join();
  if (key === seen) return;
  seen = key;
  const o = { W, H, look, k: small ? 0.6 : 0.95, year: now.getFullYear(), month: m, season: m, weeks: 3, first: H * (small ? 0.8 : 0.74), pitch: H * (small ? 0.07 : 0.095), hour, tall: 1.25, cold: m > 10 || m < 4, colours: colours(hour, m, "#fcfdfe", look), sun: { x: W * (small ? 0.14 : 0.47), y: H * (small ? 0.12 : 0.2), r: small ? 22 : 38 } };
  if (!isPaper(look)) o.colours.paper = o.colours.near;
  $("#world").classList.toggle("first", !land);
  const [a, b] = all("#world canvas:not(#air)"), next = a.classList.contains("on") ? b : a, old = next === a ? b : a;
  paint(next, o); next.classList.add("on"); old.classList.remove("on");
  land = o; document.body.classList.toggle("flat", isPaper(look));
  const css = document.documentElement.style, rgb = (v) => `rgb(${v.map(Math.round).join(" ")})`;
  css.setProperty("--sky", isNight(look) ? "#ffffff" : isPaper(look) ? "#1c2632" : o.colours.ink); css.setProperty("--back", rgb(o.colours.low));
  css.setProperty("--near", rgb(o.colours.tree)); css.setProperty("--far", rgb(o.colours.far));
  $("meta[name=theme-color]").content = rgb(isNight(look) ? o.colours.near : isPaper(look) ? [252, 253, 254] : o.colours.top);
}
const setHour = (h) => { const n = new Date(); clock.offset = h == null ? 0 : new Date(n.getFullYear(), n.getMonth(), n.getDate(), h, 10).getTime() - n.getTime(); };

// The walk -----------------------------------------------------------------------------------
const steps = all("#walk > section");
function arrive(i) {
  if (i === step) return;
  step = i;
  steps.forEach((s, n) => s.classList.toggle("here", n === i));
  const { page, hour } = steps[i].dataset;
  setHour(hour && Number(hour)); world();
  if (!k) return;
  if (k.asleep) k.wake();
  if (page === "sleep") k.sleep(); else k.go(page);
}
function follow() { // the part whose middle is nearest to the middle of the window
  const small = innerWidth < 900, mid = innerHeight * (small ? 0.78 : 0.45);
  let best = 0, least = Infinity;
  steps.forEach((s, i) => { const r = s.getBoundingClientRect(), d = Math.abs((r.top + Math.min(r.bottom, r.top + innerHeight)) / 2 - mid); if (d < least) { least = d; best = i; } });
  arrive(best);
}
let waiting = false;
addEventListener("scroll", () => { if (!waiting) { waiting = true; requestAnimationFrame(() => { waiting = false; follow(); }); } }, { passive: true });
let sizing; addEventListener("resize", () => { clearTimeout(sizing); sizing = setTimeout(() => { world(); follow(); }, 150); });
follow(); world();
setTimeout(() => document.body.classList.add("moving"), 300);
weather($("#air"), () => (land && !isPaper(look) ? land : null));

// The Kindle ---------------------------------------------------------------------------------
const d = demo();
k = await kindle($("#screen"), { ...d, sync: () => d.sync(k) });
$("#screen").addEventListener("pointerdown", () => $("#hint").classList.add("gone"));
{ const i = step; step = -1; arrive(i); }
for (const b of all("[data-go]")) b.onclick = () => k.go(b.dataset.go);

function choose(id) {
  look = id;
  for (const b of all("#looks button")) b.setAttribute("aria-pressed", b.dataset.look === id);
  $("#look-says").textContent = looks.find((l) => l.id === id).says;
  k.look(id); world();
}
// A small picture of each look, taken with a Kindle nobody sees.
const tiny = document.createElement("div");
const pictures = async () => {
  const p = await kindle(tiny, { ...demo(), wide: 240, still: true });
  for (const l of looks) {
    p.look(l.id); await new Promise((r) => setTimeout(r, 120));
    const c = document.createElement("canvas"), s = p.canvas; c.width = s.width; c.height = Math.round(s.width * 0.82);
    c.getContext("2d").drawImage(s, 0, 0);
    const b = Object.assign(document.createElement("button"), { type: "button", onclick: () => choose(l.id) }); b.dataset.look = l.id; b.setAttribute("aria-pressed", l.id === look); b.append(c, l.title);
    $("#looks").append(b);
  }
  $("#look-says").textContent = looks.find((l) => l.id === look).says;
};
(window.requestIdleCallback ?? ((f) => setTimeout(f, 400)))(pictures);

// The website's half, in small ----------------------------------------------------------------
const long = (day) => new Date(day + "T12:00").toLocaleDateString("en", { weekday: "long", month: "long", day: "numeric" }), today = iso(new Date());
const hear = () => understand($("#say input").value, today), WD = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const told = () => { const h = hear(); $("#heard").textContent = !h.text ? "" : `${h.text}, ${h.kind === "habit" ? (h.on ? "every " + [...h.on].map((n) => WD[n]).join(", ") : "every day") : h.day === today ? "today" : h.day === shift(today, 1) ? "tomorrow" : long(h.day)}${h.time ? " at " + h.time : ""}`; };
$("#say input").oninput = told; told();
$("#say").onsubmit = (e) => {
  e.preventDefault();
  const h = hear(); if (!h.text) return;
  const id = "w" + Date.now().toString(36), at = Math.floor(Date.now() / 1000);
  k.change((kinds) => kinds.raw("t").put(id, toLua({ id, ...h, at })));
  k.home(h.kind === "todo" ? h.day : today);
  $("#say input").value = ""; $("#heard").textContent = `Done. ${innerWidth < 900 ? "Look up." : "Look at the Kindle."}`;
};
$("#send-book").onclick = () => { k.go("shelves"); k.syncNow(); };

// Is there something to download? Only once the project is public.
fetch("/release").then((r) => (r.ok ? r.json() : null)).then((r) => { if (!r?.file) return; $("#released").hidden = false; $("#unreleased").hidden = true; $("#download").href = r.file; $("#download").textContent = `Download ${r.version}`; $("#code").href = r.page; }).catch(() => {});
