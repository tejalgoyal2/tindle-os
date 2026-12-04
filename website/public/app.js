import { Book, date, due, iso, shift, understand } from "./rules.js";
import { current, library } from "./library.js";
import { learn } from "./learn.js";
import { colours, hourOf, isDark, isPaper, moonOf, paint, plant, treeOf, weather } from "./valley.js";
import { mine } from "./mine.js";

const $ = (q, from = document) => from.querySelector(q);
export const make = (tag, props = {}, ...kids) => { const n = Object.assign(document.createElement(tag), props); n.append(...kids.filter((k) => k != null)); return n; };
const names = { month: { month: "long" }, short: { month: "short" }, long: { weekday: "long", month: "long", day: "numeric" } };
const say = (d, how) => d.toLocaleDateString("en", names[how]);
const long = (day) => say(date(day), "long");

// Everything the pages share.
export const state = { book: new Book(), about: { books: [], pictures: [] }, today: iso(new Date()), api, put, sync, draw };
const { book } = state;
const waiting = new Map(Object.entries(JSON.parse(localStorage.getItem("waiting") ?? "{}"))); // changes not on the server yet
let rev = 0, picked = state.today, month = picked.slice(0, 7), offline = false, busy = null, again = false;

async function api(path, method = "GET", body) {
  const raw = body instanceof Blob;
  const r = await fetch("/api/" + path, { method, body: raw ? body : body && JSON.stringify(body), headers: raw || !body ? {} : { "content-type": "application/json" } });
  const data = await r.json().catch(() => ({}));
  if (r.status === 401 && path !== "login") { try { show(false); } catch (e) { console.error(e); } throw new Error("Sign in again."); }
  if (!r.ok) throw Object.assign(new Error(data.error ?? "Something went wrong."), { status: r.status });
  return data;
}

const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
function took(r) { if (r.changes) { rev = r.rev; book.take(r.changes); } const { changes, rev: _, ...rest } = r; Object.assign(state.about, rest); }
function sync() {
  if (busy) { again = true; return busy; }
  const sent = new Map(waiting);
  return (busy = api("sync", "POST", { since: rev, zone, changes: [...sent.values()] })
    .then((r) => { for (const [k, c] of sent) if (waiting.get(k) === c) waiting.delete(k); took(r); offline = false; }, (e) => { offline = e.message !== "Sign in again."; })
    .finally(() => {
      localStorage.setItem("waiting", JSON.stringify(Object.fromEntries(waiting)));
      busy = null; draw();
      if (again) { again = false; sync(); }
    }));
}
function put(key, data) {
  const at = Math.floor(Date.now() / 1000), change = { key, at, data: { ...data, at } };
  waiting.set(key, change); book.take([change]); draw(); sync();
}

export const ago = (ms) => { const m = Math.round((Date.now() - ms) / 6e4); return m < 1 ? "just now" : m < 60 ? `${m} min ago` : m < 1440 ? `${Math.round(m / 60)} h ago` : `${Math.round(m / 1440)} days ago`; };

function draw() {
  const { kindle } = state.about;
  $("#status").textContent = offline ? "Offline. Your changes are kept and will be sent." : !kindle ? "No Kindle connected yet" : kindle.seen ? `Synced ${ago(kindle.seen)}` : "Waiting for the first sync";
  const page = ["today", "library", "words", "notes", "mine"].find((p) => "#" + p === location.hash) ?? "today";
  for (const m of document.querySelectorAll("main")) m.hidden = m.id !== page;
  for (const a of document.querySelectorAll("nav a")) a.toggleAttribute("aria-current", a.hash === "#" + page);
  drawScene(page);
  if (page === "today") { drawReading(); drawDay(); drawHabits(); }
  if (page === "library") library.draw();
  if (page === "words") learn.draw();
  if (page === "mine") mine.draw(); else mine.forget();
  if (page === "notes") { drawHighlights(); drawWords(); }
  drawSettings();
}

function drawReading() {
  const b = current(), at = $("#reading");
  at.hidden = !b;
  if (!b) return;
  const bar = make("progress", { max: 1, value: b.read }); bar.setAttribute("aria-label", "How far you are");
  at.replaceChildren(make("div", {}, make("strong", { textContent: b.title.replace(/:\s.*$/, "") }), make("small", { textContent: b.by ?? "" }), bar), make("span", { textContent: `${Math.round(b.read * 100)}%` }));
}

// The valley behind the header: the whole month on Today, a corner of it on the other pages.
const PLACES = { library: ["Library", 71], mine: ["My Kindle", 151], notes: ["Notes", 97], words: ["Words", 113] };
let land = null, painted = "", grown = null;
function drawScene(page) {
  const { today } = state, whole = page === "today", [y, m] = month.split("-").map(Number), W = document.documentElement.clientWidth, small = W < 900;
  const first = new Date(y, m - 1, 1, 12).getDay(), days = new Date(y, m, 0).getDate(), weeks = whole ? Math.ceil((first + days) / 7) : 2;
  const k = small ? 0.52 : 0.8, now = new Date(), hour = hourOf(now.getHours()), dark = hour === "night" || hour === "dusk";
  const top = whole ? (small ? 262 : 330) : small ? 150 : 178, pitch = whole ? (small ? 68 : 96) : 44, H = whole ? top + weeks * pitch + 26 : top + 84, season = whole ? m : now.getMonth() + 1;
  const how = book.s.get("calendar") ?? {}, ty = state.today.slice(0, 7), look = how.look ?? "valley", flat = isPaper(look), paper = getComputedStyle(document.body).backgroundColor.match(/\d+/g).slice(0, 3).map((n) => Number(n).toString(16).padStart(2, "0")).join("");
  const o = { W, H, k, year: whole ? y : PLACES[page][1], month: whole ? m : 1, weeks, first: top, pitch, hour, season, tall: whole ? 1 : 0.6, cold: season > 10 || season < 4,
    look, side: small ? 8 : Math.max(24, (W - 1320) / 2), colours: colours(hour, season, "#" + paper, look), sun: small ? whole ? { x: W * 0.72, y: 182, r: 21 } : { x: W * 0.88, y: 112, r: 18 } : { x: W * 0.7, y: whole ? 118 : 92, r: whole ? 40 : 32 } };
  // For the looks that count the days: which squares there are, and how many are behind you.
  if (whole) Object.assign(o, { lead: first, days, now: month === ty, upto: month < ty ? days : month > ty ? 0 : Number(state.today.slice(8)) - 1 });
  const key = JSON.stringify([o, Math.floor(moonOf(Date.now()) * 30)]);
  if (key !== painted) {
    painted = key; $("#scene").style.height = H + "px"; $("header").style.height = H + "px";
    for (const c of document.querySelectorAll("#scene canvas")) { c.style.width = W + "px"; c.style.height = H + "px"; }
    o.lines = paint($("#land"), o);
    if (flat) o.colours.ink = o.colours.paper[0] < 90 ? "#e9eef4" : "#1c2632";
    land = o;
    const css = document.documentElement.style, c = o.colours, rgb = (v) => `rgb(${v.map(Math.round).join(" ")})`;
    css.setProperty("--sky", c.ink); css.setProperty("--near", rgb(c.tree)); css.setProperty("--far", rgb(c.far)); $("header").classList.toggle("dark", flat ? o.colours.paper[0] < 90 : dark); $("header").classList.toggle("flat", flat); $("header").dataset.look = look;
    document.querySelector("meta[name=theme-color]").content = rgb(c.top);
  }
  $("#title").textContent = whole ? `${say(new Date(y, m - 1, 1), "short").toUpperCase()} ${y}` : PLACES[page][0];
  $("#steps").hidden = $("#month").hidden = !whole;
  const things = [], line = (w, x) => land.lines[w](Math.max(0, Math.min(W - 1, x)));
  if (whole) drawMonth(things, { first, days, weeks, line, small, dark, clean: how.trees !== true || look !== "valley", look, flat, top, pitch });
  else if (look === "valley") for (const [i, x] of [0.6, 0.67, 0.86, 0.93].entries()) things.push({ name: treeOf(["todo", "read", "habit", "read"][i], season), x: W * x, y: line(i % 2, W * x) + 3, h: (46 + (i * 17) % 24) * k * 1.3, near: i % 2, flip: i % 2 });
  const ids = new Set(things.map((t) => t.id)), fresh = grown && new Set([...ids].filter((id) => !grown.has(id)));
  grown = whole ? ids : null;
  plant($("#trees"), land, things, fresh);
}

// Who or what stands on today, how tall, and how far above the ground.
const ON_TODAY = { valley: ["walker", 76, 0], sea: ["sea-boat", 74, -8], rooftops: ["rooftops-cat", 60, 2], clouds: ["clouds-balloon", 100, 10] };
function drawMonth(things, { first, days, weeks, line, small, dark, clean, look, flat, top, pitch }) {
  const { today } = state, side = small ? 8 : Math.max(24, (land.W - 1320) / 2), col = (land.W - 2 * side) / 7, k = small ? 0.62 : 1, m = Number(month.slice(5));
  const out = Array.from({ length: 7 }, (_, i) => { const s = make("span", { textContent: new Date(2023, 0, i + 1).toLocaleDateString("en", { weekday: "short" }) }); s.style.left = side + (i + (flat ? 0.5 : 0.24)) * col + "px"; return s; });
  for (let d = 1; d <= days; d++) {
    const at = first + d - 1, w = Math.floor(at / 7), x = side + (at % 7) * col, near = weeks > 1 ? w / (weeks - 1) : 1, day = `${month}-${String(d).padStart(2, "0")}`;
    const list = book.list(day, today), own = list.filter((t) => t.kind !== "event"), done = own.filter((t) => book.isDone(t.id, day)), plans = list.filter((t) => t.kind !== "habit"), read = book.r.get(day), ahead = day > today, minutes = (read?.seconds ?? 0) / 60;
    // What got finished stands on the hill, the same trees as on the Kindle.
    const up = clean ? [] : [...(minutes >= 1 && !ahead ? [["read", 62 + Math.min(26, minutes / 2), "r"]] : []), ...(ahead ? [] : done.map((t) => [t.kind, t.kind === "habit" ? 44 : 54, t.id]))].slice(0, 5);
    const stand = (name, X, h, more) => things.push({ name, x: X, y: line(w, X) + 4 * k, h: h * k, near, ...more });
    up.forEach(([kind, h, id], i) => stand(treeOf(kind, m), x + col * (day === today ? (small ? 1.02 : 0.92) : 0.64) + (i % 2 ? 1 : -1) * Math.ceil(i / 2) * 24 * k, h - i * 3, { flip: i % 2, id: day + id }));
    if (!clean && ahead && plans.length) stand("flag", x + col * 0.64, 46);
    if (day === today && ON_TODAY[look]) { const [name, h, up] = ON_TODAY[look]; stand(name, x + col * (small ? 0.68 : 0.58), small ? h * 0.9 : h, { self: true, lamp: dark && look === "valley" }); things.at(-1).y -= up * k; }
    const b = make("button", { textContent: d, className: day === today ? "now" : flat ? (ahead ? "" : "gone") : isDark(land, near) ? "pale" : "", title: minutes >= 1 ? read.title : plans.map((t) => t.text).join(", "), onclick: () => { picked = day; draw(); } });
    b.style.left = x + col * (flat ? 0.5 : 0.24) + "px"; b.style.top = (flat ? top - 34 * land.k + (w + 0.5) * pitch : line(w, x + col * 0.24) + (small ? 29 : 40)) + "px";
    b.setAttribute("aria-label", `${long(day)}, ${ahead ? `${plans.length} planned` : `${done.length} of ${own.length} done`}${minutes >= 1 ? ", read " + read.title : ""}`);
    if (day === picked) b.setAttribute("aria-current", "date");
    out.push(b);
  }
  $("#month").replaceChildren(...out);
}
const turn = (n) => () => { const [y, m] = month.split("-").map(Number); month = iso(new Date(y, m - 1 + n, 1, 12)).slice(0, 7); grown = null; draw(); };
$("#steps .i-left").onclick = turn(-1); $("#steps .i-right").onclick = turn(1);
let sizing; addEventListener("resize", () => { clearTimeout(sizing); sizing = setTimeout(() => { if (!$("#app").hidden) draw(); else gate(); }, 120); });
matchMedia("(prefers-color-scheme: dark)").addEventListener("change", () => { painted = ""; if (!$("#app").hidden) draw(); else gate(); });
weather($("#air"), () => ($("#app").hidden ? null : land));

// The way in stands in the same valley.
function gate() {
  const c = $("#login canvas"), W = innerWidth, H = innerHeight, now = new Date(), hour = hourOf(now.getHours()), m = now.getMonth() + 1;
  const o = { W, H, k: 0.9, year: now.getFullYear(), month: m, weeks: 4, first: H * 0.6, pitch: H * 0.1, hour, cold: m > 10 || m < 4, colours: colours(hour, m, "#ffffff"), sun: { x: W * 0.78, y: H * 0.2, r: 46 } };
  o.colours.paper = o.colours.near; paint(c, o); document.documentElement.style.setProperty("--sky", o.colours.ink); document.documentElement.style.setProperty("--near", `rgb(${o.colours.tree.map(Math.round).join(" ")})`);
}

function drawDay() {
  const { today } = state;
  $("#day h2").textContent = picked === today ? "Today" : long(picked);
  const items = book.list(picked, today).map((t) => {
    if (t.kind === "event") return make("li", { className: "event" }, make("label", {}, t.text), make("small", { textContent: t.time ?? "" }));
    const done = book.isDone(t.id, picked), streak = t.kind === "habit" ? book.streak(t.id, picked) : 0;
    const tick = (e) => put(`m:${t.id}|${t.kind === "habit" || e.target.checked ? picked : book.doneOn.get(t.id) ?? picked}`, { done: e.target.checked });
    return make("li", {}, make("label", { className: done ? "done" : "" }, make("input", { type: "checkbox", checked: done, disabled: picked > today, onchange: tick }), t.text),
      make("small", { textContent: streak > 1 ? `${streak} in a row` : t.time ?? (t.auto ? "counts itself" : "") }),
      make("button", { className: "plain", textContent: "Remove", ariaLabel: `Remove ${t.text}`, onclick: () => { const { id, ...rest } = t; put("t:" + id, { ...rest, id, gone: today }); } }));
  });
  $("#day ul").replaceChildren(...(items.length ? items : [make("li", { className: "quiet", textContent: "Nothing planned." })]));
}

function year(shade) {
  const NS = "http://www.w3.org/2000/svg", svg = document.createElementNS(NS, "svg"), { today } = state;
  svg.setAttribute("viewBox", "0 0 1056 136"); svg.setAttribute("aria-hidden", "true");
  let day = shift(today, -(52 * 7 + date(today).getDay()));
  for (let i = 0; day <= today; i++, day = shift(day, 1)) {
    const s = shade(day);
    const r = document.createElementNS(NS, "rect"), off = s == null ? 6 : 0; // a dot: not asked for that day
    for (const [k, v] of Object.entries({ x: Math.floor(i / 7) * 20 + off, y: (i % 7) * 20 + off, width: 16 - 2 * off, height: 16 - 2 * off, rx: off ? 2 : 3 })) r.setAttribute(k, v);
    r.style.fill = s ? "var(--accent)" : "var(--mist)"; if (s) r.style.opacity = s;
    svg.append(r);
  }
  return svg;
}
function drawHabits() {
  const { today } = state, all = book.habits(), row = (name, note, shade) => make("div", { className: "year" }, make("p", {}, name, make("small", { textContent: note })), year(shade));
  const y = today.slice(0, 4), read = [...book.r].filter(([d, r]) => d.startsWith(y) && r.seconds >= 60), hours = Math.round(read.reduce((n, [, r]) => n + r.seconds, 0) / 3600);
  const shade = (d) => { const m = (book.r.get(d)?.seconds ?? 0) / 60; return m < 1 ? 0 : m < 10 ? 0.3 : m < 25 ? 0.5 : m < 50 ? 0.75 : 1; };
  $("#habits").replaceChildren(row("Reading", `${read.length} days, ${hours} hours in ${y}`, shade), ...(all.length ? [
    ...all.map((t) => row(t.text, `${book.streak(t.id, today)} in a row`, (d) => (book.isDone(t.id, d) ? 1 : due(t, d) ? 0 : null)))] :
    [make("p", { className: "quiet", textContent: "Add one with “every day” or “every mon wed fri”. Reading, Sudoku and words tick themselves on the Kindle." })]));
}

function drawHighlights() {
  const q = $("#highlights input").value.trim().toLowerCase();
  const found = [...book.h.values()].filter((h) => !h.gone && `${h.text} ${h.note ?? ""} ${h.book ?? ""}`.toLowerCase().includes(q)).sort((a, b) => (b.on ?? "").localeCompare(a.on ?? ""));
  $("#highlights div").replaceChildren(...found.slice(0, 60).map((h) => make("div", { className: "mark" }, make("blockquote", { textContent: h.text }), h.note ? make("p", { textContent: h.note }) : null, make("small", { textContent: [h.book, h.author, h.page && `page ${h.page}`].filter(Boolean).join(", ") }))),
    ...(found.length ? [] : [make("p", { className: "quiet", textContent: q ? "Nothing matches." : "Mark a passage on the Kindle and it shows up here." })]));
}
function drawWords() {
  const all = [...book.w].map(([id, w]) => ({ ...w, id })).filter((w) => !w.gone && !w.deck).sort((a, b) => (b.added ?? 0) - (a.added ?? 0));
  $("#looked div").replaceChildren(...all.slice(0, 80).map((w) => make("div", { className: "word" }, make("b", { textContent: w.word }), make("p", { className: "quiet" }, w.learn ? "Learning. " : make("button", { className: "plain learn", textContent: "Learn it", onclick: () => put("w:" + w.id, { ...w, id: undefined, learn: true }) }), w.before || w.after ? `${w.before ?? ""} ${w.word} ${w.after ?? ""}`.trim() : w.book ?? ""))),
    ...(all.length ? [] : [make("p", { className: "quiet", textContent: "Words you look up while reading collect here, if you turn that on under My Kindle, Reading." })]));
}

function drawSettings() {
  const { kindle, device, calendar, build } = state.about, gb = device?.free && (device.free / 1e9).toFixed(1);
  $("#kindle").textContent = !kindle ? "Not connected." : `${kindle.seen ? `Connected, last synced ${ago(kindle.seen)}.` : "Connected, not synced yet."}${gb ? ` ${gb} GB free.` : ""}${device?.battery ? ` Battery ${device.battery}%.` : ""}`;
  $("#cancel").hidden = !kindle;
  $("#version").textContent = !kindle ? "" : !device?.build ? "This Kindle can't update itself yet. Copy the Tindle folder onto it over USB one last time." : device.build < build ? "Something new is waiting for it. On the Kindle: More, then Sync." : "It has everything there is.";
  $("#trouble").textContent = device?.problem ? `Something went wrong on the Kindle: ${device.problem}` : "";
  if (kindle?.seen) $("#shown").replaceChildren();
  const f = $("#calendar input");
  if (document.activeElement !== f) f.value = calendar?.url ?? "";
  $("#calendar + .problem").textContent = calendar?.error ?? "";
}

const hear = () => understand($("#add input").value, state.today, picked < state.today ? state.today : picked);
$("#add").oninput = () => {
  const h = hear(), wd = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  $("#heard").textContent = !h.text ? "" : `${h.text}, ${h.kind === "habit" ? (h.on ? "every " + [...h.on].map((n) => wd[n]).join(", ") : "every day") : h.day === state.today ? "today" : long(h.day)}${h.time ? " at " + h.time : ""}`;
};
$("#add").onsubmit = (e) => {
  e.preventDefault();
  const h = hear();
  if (!h.text) return;
  const id = "s" + Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36);
  $("#add").reset(); $("#heard").textContent = "";
  if (h.kind === "todo") { picked = h.day; month = h.day.slice(0, 7); }
  put("t:" + id, { id, ...h });
};
$("#highlights input").oninput = drawHighlights;
$("#settings-open").onclick = () => { drawSettings(); $("#settings").showModal(); };
for (const b of document.querySelectorAll("[data-close]")) b.onclick = () => b.closest("dialog").close();
$("#code").onclick = async () => { const { code } = await api("code", "POST", {}); $("#shown").replaceChildren("On the Kindle, tap Connect your website and type this within ten minutes:", make("strong", { textContent: `${code.slice(0, 4)} ${code.slice(4)}` })); };
$("#cancel").onclick = async () => { took({ kindle: null, ...(await api("kindle", "DELETE")) }); draw(); };
$("#calendar").onsubmit = async (e) => { e.preventDefault(); took(await api("calendar", "POST", { url: $("#calendar input").value.trim() })); draw(); };
$("#backup").onclick = async () => {
  const all = await api("sync", "POST", { since: 0 }), a = make("a", { href: URL.createObjectURL(new Blob([JSON.stringify(all.changes, null, 1)], { type: "application/json" })), download: `tindle-${state.today}.json` });
  a.click(); URL.revokeObjectURL(a.href);
};
$("#logout").onclick = async () => { await api("logout", "POST", {}); localStorage.clear(); location.reload(); };
$("#login").onsubmit = async (e) => {
  e.preventDefault();
  $("#login .problem").textContent = "";
  try { await api("login", "POST", { password: $("#password").value }); $("#login").reset(); start(); } catch (x) { $("#login .problem").textContent = x.message; }
};

function show(inside) { $("#app").hidden = !inside; $("#login").hidden = inside; if (!inside) gate(); }
function start() {
  return api("sync", "POST", { since: 0, zone }).then((r) => {
    took(r);
    if (waiting.size) { book.take([...waiting.values()]); sync(); }
    show(true); draw();
  }, (e) => { if (e.message !== "Sign in again.") { offline = true; show(true); draw(); } });
}
state.took = took;
addEventListener("hashchange", () => { for (const d of document.querySelectorAll("dialog[open]")) d.close(); draw(); scrollTo(0, 0); });
const wake = () => {
  if (document.hidden || $("#app").hidden) return;
  const now = iso(new Date());
  if (now !== state.today) { if (picked === state.today) { picked = now; month = now.slice(0, 7); } state.today = now; }
  sync();
};
document.addEventListener("visibilitychange", wake);
setInterval(wake, 6e4);
library.start(state); mine.start(state); learn.start(state);
start();
