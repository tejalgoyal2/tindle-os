import { Book, date, due, featuresOf, iso, shift, understand } from "./rules.js";
import { library } from "./library.js";
import { learn } from "./learn.js";
import { help } from "./help.js";
import { mine } from "./mine.js";

const $ = (q, from = document) => from.querySelector(q);
export const make = (tag, props = {}, ...kids) => { const n = Object.assign(document.createElement(tag), props); n.append(...kids.filter((k) => k != null)); return n; };
const names = { month: { month: "long", year: "numeric" }, long: { weekday: "long", month: "long", day: "numeric" } };
const say = (d, how) => d.toLocaleDateString("en", names[how]);
const long = (day) => say(date(day), "long");
const PAGES = ["kindle", "today", "library", "words", "notes", "help"];

// Everything the pages share.
export const state = { book: new Book(), about: { books: [], pictures: [] }, today: iso(new Date()), api, put, putAll, sync, draw, settings };
const { book } = state;
const waiting = new Map(Object.entries(JSON.parse(localStorage.getItem("waiting") ?? "{}"))); // changes not on the server yet
let rev = 0, picked = state.today, month = picked.slice(0, 7), offline = false, busy = null, again = false, synced = 0, replacing = false, code = null;
const keep = () => { try { localStorage.setItem("waiting", JSON.stringify(Object.fromEntries(waiting))); } catch {} };

async function api(path, method = "GET", body) {
  const raw = body instanceof Blob;
  let r;
  try { r = await fetch("/api/" + path, { method, body: raw ? body : body && JSON.stringify(body), headers: raw || !body ? {} : { "content-type": "application/json" } }); } catch { offline = true; throw new Error("Can't reach the website. Check your connection."); }
  offline = false;
  const data = await r.json().catch(() => ({}));
  if (r.status === 401 && path !== "login") { show(false); throw new Error("Sign in again."); }
  if (!r.ok) throw Object.assign(new Error(data.error ?? "Something went wrong."), { status: r.status });
  return data;
}

const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
function took(r) { if (r.changes) { rev = r.rev; book.take(r.changes); } const { changes, rev: _, ...rest } = r; Object.assign(state.about, rest); }
function sync() {
  if (busy) { again = true; return busy; }
  const sent = new Map(waiting);
  return (busy = api("sync", "POST", { since: rev, zone, changes: [...sent.values()] })
    .then((r) => { for (const [k, c] of sent) if (waiting.get(k) === c) waiting.delete(k); took(r); }, () => {})
    .finally(() => {
      keep(); busy = null; synced = Date.now(); draw();
      if (again) { again = false; sync(); }
    }));
}
function put(key, data) { putAll([[key, data]]); }
// A change is always newer than what it changes, also when the Kindle's clock runs ahead of this one.
function putAll(list) {
  const made = list.map(([key, data]) => {
    const at = Math.max(Math.floor(Date.now() / 1000), (book[key[0]]?.get(key.slice(2))?.at ?? 0) + 1);
    return { key, at, data: { ...data, at } };
  });
  for (const c of made) waiting.set(c.key, c);
  keep(); book.take(made); draw(); sync();
}

export const ago = (ms) => { const m = Math.round((Date.now() - ms) / 6e4); return m < 1 ? "just now" : m < 60 ? `${m} min ago` : m < 1440 ? `${Math.round(m / 60)} h ago` : `${Math.round(m / 1440)} days ago`; };

// Something sent or taken away that the Kindle hasn't answered for yet.
const pending = () => state.about.books.some((b) => b.state === "waiting") || [...book.b.values()].some((b) => b.remove && !b.gone);

function draw() {
  // Lists are made afresh, so whoever is on the keyboard is put back where they were.
  const held = document.activeElement?.dataset?.f;
  const { kindle } = state.about, on = featuresOf(book);
  $("nav a[href='#words']").hidden = on.words === "off";
  $("#habits").hidden = on.habits === "off";
  $("#status").textContent = offline ? "Offline. Your changes are kept and will be sent." : !kindle ? "No Kindle connected yet" : kindle.seen ? `Synced ${ago(kindle.seen)}` : "Waiting for the first sync";
  const at = location.hash === "#mine" ? "#kindle" : location.hash.startsWith("#send=") ? "#library" : location.hash, page = PAGES.find((p) => "#" + p === at) ?? "kindle";
  for (const m of document.querySelectorAll("main")) m.hidden = m.id !== page;
  for (const a of document.querySelectorAll("nav a")) a.toggleAttribute("aria-current", a.hash === "#" + page);
  if (page === "today") { drawDay(); drawMonth(); drawHabits(); }
  if (page === "library") library.draw();
  if (page === "words") learn.draw();
  if (page === "kindle") mine.draw();
  if (page === "help") help.draw();
  if (page === "notes") { drawHighlights(); drawWords(); }
  drawSettings();
  if (held && !document.activeElement?.dataset?.f) document.querySelector(`[data-f="${CSS.escape(held)}"]`)?.focus({ preventScroll: true });
}

const held = (n, key) => { n.dataset.f = key; return n; };

// A plain month, for picking a day. A dot means something is still to do there.
function drawMonth() {
  const { today } = state, [y, m] = month.split("-").map(Number), first = new Date(y, m - 1, 1, 12).getDay(), days = new Date(y, m, 0).getDate();
  $("#cal h2").textContent = say(date(month + "-01"), "month");
  const out = Array.from({ length: 7 }, (_, i) => make("abbr", { textContent: new Date(2023, 0, i + 1).toLocaleDateString("en", { weekday: "narrow" }), title: new Date(2023, 0, i + 1).toLocaleDateString("en", { weekday: "long" }) }));
  for (let i = 0; i < first; i++) out.push(make("span"));
  for (let d = 1; d <= days; d++) {
    const day = `${month}-${String(d).padStart(2, "0")}`, open = book.list(day, today).filter((t) => t.kind !== "habit" && (t.kind === "event" || !book.isDone(t.id, day))).length;
    const b = make("button", { type: "button", textContent: d, className: open ? "busy" : "", onclick: () => { picked = day; draw(); } });
    b.setAttribute("aria-label", long(day) + (open ? `, ${open} to do` : ""));
    b.setAttribute("aria-pressed", day === picked);
    if (day === today) b.setAttribute("aria-current", "date");
    out.push(b);
  }
  // The buttons are made afresh, so whoever is on the keyboard stays where they were.
  const had = $("#month").contains(document.activeElement) && document.activeElement.textContent;
  $("#month").replaceChildren(...out);
  if (had) [...$("#month").querySelectorAll("button")].find((b) => b.textContent === had)?.focus();
}
const turn = (n) => () => { const [y, m] = month.split("-").map(Number); month = iso(new Date(y, m - 1 + n, 1, 12)).slice(0, 7); draw(); };
$("#steps .i-left").onclick = turn(-1); $("#steps .i-right").onclick = turn(1);

function drawDay() {
  const { today } = state;
  $("#day h2").textContent = picked === today ? "Today" : long(picked);
  const items = book.list(picked, today).map((t) => {
    if (t.kind === "event") return make("li", { className: "event" }, make("label", {}, t.text), make("small", { textContent: t.time ?? "" }));
    const done = book.isDone(t.id, picked), streak = t.kind === "habit" ? book.streak(t.id, picked) : 0;
    const tick = (e) => put(`m:${t.id}|${t.kind === "habit" || e.target.checked ? picked : book.doneOn.get(t.id) ?? picked}`, { done: e.target.checked });
    return make("li", {}, make("label", { className: done ? "done" : "" }, held(make("input", { type: "checkbox", checked: done, disabled: picked > today, onchange: tick }), "tick." + t.id), t.text),
      make("small", { textContent: streak > 1 ? `${streak} in a row` : t.time ?? (t.auto ? "counts itself" : "") }),
      make("button", { className: "plain", textContent: "Remove", ariaLabel: `Remove ${t.text}`, onclick: () => { if (t.kind === "habit" && !confirm(`Remove the habit ${t.text}?`)) return; const { id, ...rest } = t; put("t:" + id, { ...rest, id, gone: today }); $("#add input").focus({ preventScroll: true }); } }));
  });
  $("#day ul").replaceChildren(...(items.length ? items : [make("li", { className: "quiet", textContent: "Nothing planned." })]));
}

function year(shade) {
  const NS = "http://www.w3.org/2000/svg", svg = document.createElementNS(NS, "svg"), { today } = state;
  // A phone shows half a year, so the squares stay big enough to see.
  const weeks = matchMedia("(max-width: 40rem)").matches ? 26 : 52;
  svg.setAttribute("viewBox", `0 0 ${(weeks + 1) * 20 - 4} 136`); svg.setAttribute("aria-hidden", "true");
  let day = shift(today, -(weeks * 7 + date(today).getDay()));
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
    ...(all.length ? [] : [make("p", { className: "quiet", textContent: "Words you look up while reading collect here, if you turn that on on the Kindle page, under Reading." })]));
}

function drawSettings() {
  const { kindle, calendar } = state.about;
  $("#code").textContent = kindle ? "Connect another" : "Connect a Kindle";
  $("#paired").textContent = !kindle ? "Not connected." : kindle.seen ? `Connected, last synced ${ago(kindle.seen)}.` : "Connected. Tap Sync on the Kindle.";
  const { build, version, device } = state.about;
  $("#version").textContent = build ? `Tindle OS, version ${version}. ${!device?.build ? "" : device.build < build ? `Your Kindle has ${device.version ? `version ${device.version}` : "an older one"} and updates with its next sync.` : "Your Kindle has it too."}` : "";
  $("#cancel").hidden = !kindle;
  $("#code").classList.toggle("line", !!kindle);
  // The code stays up until it's used or has run out.
  if (code && ((kindle && !kindle.seen) || Date.now() - code.at > 6e5)) code = null;
  $("#shown").replaceChildren(...(code ? ["On the Kindle: More, Connection, Connect your website. Type this within ten minutes:", make("strong", { textContent: `${code.code.slice(0, 4)} ${code.code.slice(4)}` })] : []));
  drawCalendar(calendar);
}

// The link is a secret: it is typed in once and never shown again.
function drawCalendar(c) {
  const at = c?.checked, when = at ? `, checked ${ago(at < 1e12 ? at * 1000 : at)}` : "", many = Number.isFinite(c?.events) ? `, ${c.events} event${c.events === 1 ? "" : "s"}` : "";
  $("#cal-state").textContent = c ? `Connected to ${c.host ?? "your calendar"}${when}${many}` : "";
  $("#cal-have").hidden = !c;
  $("#cal-replace").textContent = replacing ? "Keep the old one" : "Replace";
  $("#calendar").hidden = !!c && !replacing;
  $("#cal-problem").textContent = c?.error ?? $("#cal-problem").dataset.said ?? "";
}
async function sendCalendar(url) {
  const problem = $("#cal-problem"), b = $("#calendar button");
  delete problem.dataset.said; problem.textContent = ""; b.disabled = true;
  try { took(await api("calendar", "POST", { url })); replacing = false; $("#calendar").reset(); } catch (e) { problem.dataset.said = e.message; }
  b.disabled = false; draw();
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
function settings() { replacing = false; delete $("#cal-problem").dataset.said; $("#calendar").reset(); drawSettings(); $("#settings").showModal(); }
$("#settings-open").onclick = settings;
for (const b of document.querySelectorAll("[data-close]")) b.onclick = () => b.closest("dialog").close();
// A button that asks the website something: whatever goes wrong is said right under it.
const asks = (id, job) => { const b = $(id); b.onclick = async () => { b.disabled = true; try { await job(); } catch (e) { alert(e.message); } b.disabled = false; }; };
asks("#code", async () => { code = { ...(await api("code", "POST", {})), at: Date.now() }; drawSettings(); });
asks("#cancel", async () => { if (!confirm("Disconnect the Kindle? It stops syncing until you connect it again. Nothing on it is lost.")) return; took({ kindle: null, ...(await api("kindle", "DELETE")) }); draw(); });
$("#settings").addEventListener("close", () => $("#calendar").reset());
$("#cal-replace").onclick = () => { replacing = !replacing; $("#calendar").reset(); draw(); if (replacing) $("#calendar input").focus(); };
$("#cal-remove").onclick = () => { if (confirm("Stop showing this calendar?")) sendCalendar(""); };
$("#calendar").onsubmit = (e) => { e.preventDefault(); sendCalendar($("#calendar input").value.trim()); };
asks("#backup", async () => {
  const all = await api("sync", "POST", { since: 0 }), a = make("a", { href: URL.createObjectURL(new Blob([JSON.stringify(all.changes, null, 1)], { type: "application/json" })), download: `tindle-${state.today}.json` });
  a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1e4);
});
const leave = (path) => async () => {
  if (waiting.size) await sync();
  if (waiting.size && !confirm("Some changes haven't been sent yet and would be lost. Sign out anyway?")) return;
  await api(path, "POST", {}); localStorage.clear(); location.reload();
};
asks("#logout", leave("logout")); asks("#logout-all", leave("logout?all"));
$("#login").onsubmit = async (e) => {
  e.preventDefault();
  $("#login .problem").textContent = "";
  try { await api("login", "POST", { password: $("#password").value }); $("#login").reset(); start(); } catch (x) { $("#login .problem").textContent = x.message; }
};

function show(inside) { $("#app").hidden = !inside; $("#login").hidden = inside; if (!inside) for (const d of document.querySelectorAll("dialog[open]")) d.close(); }
function start() {
  return api("sync", "POST", { since: 0, zone }).then((r) => {
    took(r);
    if (waiting.size) { book.take([...waiting.values()]); sync(); }
    show(true); draw();
  }, (e) => { if (e.message !== "Sign in again.") { if (waiting.size) book.take([...waiting.values()]); show(true); draw(); } });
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
// Once a minute, or every twenty seconds while something is on its way to or from the Kindle.
setInterval(() => { if (Date.now() - synced >= (pending() ? 19000 : 59000)) wake(); }, 5000);
addEventListener("online", wake);
matchMedia("(max-width: 40rem)").addEventListener("change", () => { if (!$("#app").hidden) draw(); });
library.start(state); mine.start(state); learn.start(state);
start();
