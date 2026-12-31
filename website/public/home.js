// The homepage: a day with Tindle OS. Which part you're reading decides the hour, the world behind
// the page, and what the Kindle shows, until you take over by tapping it.
import { iso, shift, understand } from "./rules.js";
import { colours, hourOf, isPaper, paint, weather } from "./valley.js";
import { demo } from "./kindle/demo.js";
import { clock, toLua } from "./kindle/lua.js";
import { kindle, looks } from "./kindle/screen.js";

const { min, max } = Math;
const $ = (q) => document.querySelector(q), all = (q) => [...document.querySelectorAll(q)];
let look = "valley", land = null, hills = null, seen = "", k = null, step = -1;

// The world ----------------------------------------------------------------------------------
function world() {
  const now = new Date(Date.now() + clock.offset), hour = hourOf(now.getHours()), m = now.getMonth() + 1, W = innerWidth, H = innerHeight, small = W < 900;
  const key = [look, hour, m, W, H].join();
  if (key === seen) return;
  seen = key;
  const o = { W, H, look, k: small ? 0.6 : 0.95, year: now.getFullYear(), month: m, season: m, weeks: 3, first: H * (small ? 0.4 : 0.74), pitch: H * (small ? 0.05 : 0.095), hour, tall: 1.25, quiet: small ? null : [W * 0.05, H * 0.12, W * 0.49, H * 0.45], cold: m > 10 || m < 4, colours: colours(hour, m, "#fcfdfe"), sun: { x: W * (small ? 0.14 : 0.47), y: H * (small ? 0.12 : 0.2), r: small ? 22 : 38 } };
  $("#world").classList.toggle("first", !land);
  const [a, b] = all("#world canvas:not(#air)"), next = a.classList.contains("on") ? b : a, old = next === a ? b : a;
  hills = paint(next, o); next.classList.add("on"); old.classList.remove("on");
  land = o; document.body.classList.toggle("flat", isPaper(look));
  const css = document.documentElement.style, rgb = (v) => `rgb(${v.map(Math.round).join(" ")})`;
  css.setProperty("--sky", isPaper(look) ? "#1c2632" : o.colours.ink); css.setProperty("--back", rgb(isPaper(look) ? [252, 253, 254] : o.colours.low));
  // On a phone the words stand on the nearest hill: light or dark, whichever is easier to read there.
  const lum = (v) => { const [r, g, b] = v.map((n) => ((n /= 255) <= 0.04 ? n / 12.92 : ((n + 0.055) / 1.055) ** 2.4)); return 0.2126 * r + 0.7152 * g + 0.0722 * b; }, l = lum(o.colours.near);
  css.setProperty("--on-land", isPaper(look) ? "#1c2632" : 1.05 / (l + 0.05) > (l + 0.05) / 0.06 ? "#fffaf0" : "#14182a");
  css.setProperty("--near", rgb(o.colours.tree)); css.setProperty("--far", rgb(o.colours.far));
  walk();
  $("meta[name=theme-color]").content = rgb(isPaper(look) ? [252, 253, 254] : o.colours.top);
}
const setHour = (h) => { const n = new Date(); clock.offset = h == null ? 0 : new Date(n.getFullYear(), n.getMonth(), n.getDate(), h, 10).getTime() - n.getTime(); };

// The walker goes along the nearest hill as far as you've read, and back when you go back.
let went = 0, back = false;
function walk() {
  const img = $("#walker"), W = innerWidth, small = W < 900;
  img.hidden = small || isPaper(look) || !hills;
  if (img.hidden) return;
  const far = min(1, scrollY / max(1, $("#walk").offsetHeight - innerHeight)), x = W * (0.05 + far * 0.5), y = hills.at(-1)(x) + 3;
  if (Math.abs(scrollY - went) > 2) { back = scrollY < went; went = scrollY; }
  img.style.transform = `translate(${x}px, ${y - Math.abs(Math.sin(x / 11)) * 2.5}px) translate(-50%, -100%) scaleX(${back ? -1 : 1})`;
}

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
addEventListener("scroll", () => { if (!waiting) { waiting = true; requestAnimationFrame(() => { waiting = false; follow(); walk(); }); } }, { passive: true });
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

// A page of doodles, with somebody to find ------------------------------------------------------
const doodle = $("#doodle"), GAME = ["doodles", "snacks", "outside"], DARK = ["chalk", "space"];
let hiding = null, page = 0, sheet = 1, dark = false, found = 0, draw = null;
function scribble() {
  const W = doodle.clientWidth, H = doodle.clientHeight, dpr = min(2, devicePixelRatio || 1), ids = dark ? DARK : GAME;
  if (!draw || !W) return;
  doodle.width = W * dpr; doodle.height = H * dpr;
  hiding = draw(doodle.getContext("2d"), doodle.width, doodle.height, ids[page % ids.length], sheet);
  hiding = { x: hiding.x / dpr, y: hiding.y / dpr, r: hiding.r / dpr, dpr };
  doodle.classList.toggle("dark", dark); $("#doodle-says").textContent = "";
}
new IntersectionObserver(async (seen, me) => { if (!seen.some((e) => e.isIntersecting)) return; me.disconnect(); draw = (await import("./prints.js")).draw; scribble(); }, { rootMargin: "600px" }).observe(doodle);
$("#doodle-again").onclick = () => { page++; sheet = 1 + Math.floor(Math.random() * 1e6); scribble(); };
$("#doodle-dark").onclick = (e) => { dark = !dark; e.target.setAttribute("aria-pressed", dark); scribble(); };
doodle.onclick = (e) => {
  if (!hiding) return;
  const b = doodle.getBoundingClientRect(), { x, y, r, dpr } = hiding, near = Math.hypot(e.clientX - b.left - x, e.clientY - b.top - y);
  if (near > r * 1.5) { $("#doodle-says").textContent = near < r * 4 ? "Very warm." : near < r * 9 ? "Warm." : "Not there."; return; }
  const c = doodle.getContext("2d"); c.save(); c.scale(dpr, dpr); c.strokeStyle = dark ? "#ffd15c" : "#d9482f"; c.lineWidth = 4; c.lineCap = "round"; c.beginPath(); // circled, the way you'd do it
  for (let i = 0; i <= 70; i++) { const a = i / 70 * 7.1 - 1.9, R = r * (1.42 + i / 70 * 0.16 + Math.sin(a * 2) * 0.05); c.lineTo(x + Math.cos(a) * R * 0.86, y + Math.sin(a) * R); } c.stroke(); c.restore();
  found++; hiding = null; $("#doodle-says").textContent = found === 1 ? "There they are. Another page?" : `Found ${found} times now.`;
};
let wide = innerWidth; addEventListener("resize", () => { if (innerWidth !== wide) { wide = innerWidth; clearTimeout(scribble.soon); scribble.soon = setTimeout(scribble, 250); } });

// Is there something to download? Only once the project is public.
const ask = `Help me put Tindle OS on my Kindle. It's a home screen for jailbroken Kindles that runs inside KOReader.

First read ${location.origin}/setup.txt. It's written for you, and it has every step. If you can't open links, tell me, and I'll paste it here.

Ask me which Kindle I have, whether it's jailbroken and what computer I use. Then give me one step at a time and wait until I say it worked. Tell me before anything that can't be undone. Never ask me for a password.`;
$("#prompt").textContent = ask;
$("#copy").onclick = async (e) => {
  const b = e.target;
  try { await navigator.clipboard.writeText(ask); b.textContent = "Copied"; } catch { getSelection().selectAllChildren($("#prompt")); b.textContent = "Selected, now copy it"; }
  setTimeout(() => { b.textContent = "Copy it"; }, 2500);
};
fetch("/release").then((r) => (r.ok ? r.json() : null)).then((r) => {
  if (!r?.file) return;
  $("#released").hidden = false; $("#unreleased").hidden = true;
  $("#download").href = r.file; $("#download").textContent = `Download Tindle OS ${r.version}`;
  $("#code").href = r.page; $("#deploy").href = "https://deploy.workers.cloudflare.com/?url=" + r.page;
}).catch(() => {});
