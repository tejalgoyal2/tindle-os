// The home page: one box for whatever you want on the Kindle, and the road it takes to get there. The walker
// carries what's waiting; when the Kindle has everything, he's standing next to it.
import { $, ago, make, many, state, time } from "./core.js";
import { away, cover, current, everything, stay } from "./library.js";
import { action } from "./parts.js";
import { add, dayList, heard } from "./plan.js";
import { lasts, off } from "./power.js";
import { date, shift, understand } from "./rules.js";
import { article, choose, send } from "./send.js";
import { chart } from "./features.js";

const link = (t) => (/^https?:\/\/\S+$/i.test(t) ? t : /^[\w-]+(\.[\w-]+)*\.[a-z]{2,}\/\S+$/i.test(t) ? "https://" + t : null);

// What's on its way ----------------------------------------------------------------------------
const SETTINGS = { calendar: "the look", reading: "reading", sleep: "sleep", manga: "manga", features: "pages", light: "light", clock: "the clock", focus: "focus timer", start: "what Home opens", sync: "syncing" };
const list = (names) => (names.length < 2 ? names.join("") : `${names.slice(0, -1).join(", ")} and ${names.at(-1)}`);
const run = (all) => { const n = all.map((b) => b.label).filter(Boolean); return n.length === all.length && n.length > 1 ? `chapters ${n[0]} to ${n.at(-1)}` : n.length === 1 ? `chapter ${n[0]}` : many(all.length, "chapter"); };
function travelling() {
  const { book, about } = state, seen = about.kindle?.seen ?? 0, after = (at) => at * 1000 > seen, out = [], all = Object.values(everything()).flat();
  const put = (text, says, ...buttons) => out.push({ text, says, buttons });
  for (const t of all) {
    const parts = t.list ?? [t], wait = parts.filter((b) => b.waiting && !b.there), going = parts.filter((b) => b.remove), name = t.list ? t.name : t.title ?? t.name, manga = parts[0].shelf === "manga", why = wait.find((b) => b.why)?.why;
    if (wait.length) put(manga && t.list ? `${name}, ${run(wait)}` : t.list ? `${name}, ${many(wait.length, "book")}` : name, why === "room" ? "The Kindle is too full. Make some room and it goes along." : why ? "It came in pieces. It tries again with the next sync." : "", action("Cancel", () => { if (wait.length < 2 || confirm(`Cancel all ${wait.length}?`)) away(wait, $("#way .problem")); }, "way.cancel." + name, `Cancel ${name}`));
    if (going.length) put(manga && t.list ? `${name}, ${run(going)}` : t.list ? `${name}, ${many(going.length, "book")}` : name, "Leaves the Kindle.", action("Keep", () => stay(going), "way.keep." + name, `Keep ${name}`));
  }
  const walls = (about.pictures ?? []).filter((p) => p.at > seen).length;
  if (walls) put(many(walls, "wallpaper"), "");
  const set = Object.keys(SETTINGS).filter((n) => after(book.s.get(n)?.at ?? 0)).map((n) => SETTINGS[n]), tags = [...book.s].some(([n, v]) => /^(tag|way):/.test(n) && after(v.at));
  if (tags) set.push("tags");
  if (set.length) put(`New settings: ${list(set)}`, "");
  const plans = new Set([...[...book.t].filter(([, t]) => after(t.at)).map(([id]) => id), ...[...book.m].filter(([, m]) => after(m.at)).map(([id]) => id.split("|")[0])]).size;
  if (plans) put(many(plans, "to-do change"), "");
  return out;
}

// The road -------------------------------------------------------------------------------------
// This month's hill: the same all month, another one next month.
function hill(W) {
  const [y, m] = state.today.split("-").map(Number), seed = y * 12 + m, k = Math.min(1, W / 900), a = [0, 1, 2].map((i) => Math.sin(seed * (12.9898 + i * 41.3)) * 7);
  return (x) => 62 + 15 * k * Math.sin(x / 210 + a[0]) + 8 * k * Math.sin(x / 97 + a[1]) + 3 * Math.sin(x / 41 + a[2]);
}
const FIGURE = `<svg viewBox="-16 0 90 110" width="74" height="90"><g class="load"><path d="M-14 34 q14 -5 27 0 l-1 27 q-13 4 -26 0z"/><path class="string" d="M-1 32 v31 M-14 47 h27"/></g><path d="M58 16 L61 108" fill="none" stroke="currentColor" stroke-width="3.4" stroke-linecap="round"/><path d="M29 82 L24 108 L33 108 L37 86z M38 82 L46 108 L55 107 L47 80z"/><path d="M33 27 C22 34 15 58 13 84 C24 90 42 90 53 83 C52 70 50 58 47 48 L59 53 L60 47 L46 34 C43 29 38 26 33 27z"/><path d="M5 27 C16 21 24 12 33 4 C43 11 52 19 63 24 C48 32 20 34 5 27z"/><path class="pack" d="M17 40 C8 42 4 52 6 64 C8 70 15 70 19 66z"/><path d="M5 27 C16 21 24 12 33 4 C36 12 32 22 24 29 C16 30 10 29 5 27z" fill="#fff" fill-opacity=".3"/></svg>`;
const CABIN = `<svg viewBox="0 0 120 90" width="76" height="57"><path d="M60 8 L112 46 L104 50 V88 H16 V50 L8 46z"/><path d="M78 6h12v22l-12-9z"/><path class="pane" d="M32 56h20v18H32z M68 56h20v32H68z"/></svg>`;
const KINDLE = `<svg viewBox="0 0 48 48" width="58" height="58"><g fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><rect class="sheetlike" x="10" y="4" width="28" height="40" rx="4"/><path d="M15 9.500H33V35.500H15zM15 30C18 24 21 23 24 27C27 21 30 21 33 26M22 40H26"/></g></svg>`;
const calm = matchMedia("(prefers-reduced-motion: reduce)");
let walker = null, at = null, going = 0, before = null;
function road(waiting) {
  const box = $("#path"), W = document.documentElement.clientWidth, y = hill(W), top = box.getBoundingClientRect().top + scrollY, H = 150;
  let land = $("#land");
  if (!land) {
    land = make("div", { id: "land" }); land.setAttribute("aria-hidden", "true");
    land.innerHTML = `<svg class="ground"><path/></svg><i class="cabin">${CABIN}</i><i class="there">${KINDLE}</i><i class="walker">${FIGURE}</i>`;
    $("#stage").prepend(land); walker = $(".walker", land);
  }
  const stage = $("#stage").getBoundingClientRect();
  land.style.top = `${top - stage.top - scrollY}px`; land.style.left = `${-stage.left}px`; land.style.width = `${W}px`;
  document.body.style.setProperty("--horizon", `${Math.round(top + H - 2)}px`);
  const points = []; for (let x = 0; x <= W + 6; x += 6) points.push(`${x} ${y(x).toFixed(1)}`);
  const svg = $(".ground", land); svg.setAttribute("viewBox", `0 0 ${W} ${H}`); svg.setAttribute("width", W); svg.setAttribute("height", H);
  $("path", svg).setAttribute("d", `M0 ${H}L${points.join("L")}L${W} ${H}z`);
  // From your place on the left to the Kindle: the picture of it when that's there, a small one otherwise.
  const from = box.getBoundingClientRect(), copy = $("#copy"), wide = copy.offsetParent, end = wide ? copy.getBoundingClientRect().left - 34 : from.right - 74, start = from.left + 44, { kindle } = state.about;
  const stand = (n, x, up) => { n.style.transform = `translate(${x}px, ${y(x) - up}px) translateX(-50%)`; };
  stand($(".cabin", land), start, 53); $(".there", land).hidden = !!wide || !kindle; stand($(".there", land), from.right - 32, 53);
  const place = (x, bob = 0) => { at = x; stand(walker, x, 85 + bob); }, setOut = start + 70, half = setOut + (end - setOut) * 0.42, to = !kindle ? setOut : waiting ? half : end;
  walker.classList.toggle("loaded", waiting > 0);
  // He only walks when something changed: a new thing sets out from here, and what's fetched arrives there.
  const last = before; before = { waiting, W };
  cancelAnimationFrame(going);
  if (calm.matches || !last || last.W !== W || document.hidden || (last.waiting === waiting && Math.abs(to - at) < 2)) return place(to);
  const begin = waiting > last.waiting ? setOut : at, far = to - begin, long = Math.min(2600, 500 + Math.abs(far) * 5); let first;
  if (Math.abs(far) < 2) return place(to);
  const step = (now) => { first ??= now; const p = Math.min(1, (now - first) / long), e = p < 0.5 ? 2 * p * p : 1 - (2 - 2 * p) ** 2 / 2; place(begin + far * e, p < 1 ? Math.abs(Math.sin((begin + far * e) / 9)) * 2.5 : 0); if (p < 1) going = requestAnimationFrame(step); };
  going = requestAnimationFrame(step);
}

function drawWay() {
  const { kindle, device: d, build, version } = state.about, v = d ?? {}, on = travelling(), late = off(), auto = state.book.s.get("sync")?.auto, update = v.build && v.build < build, news = [];
  const tell = (text, ...more) => news.push(make("p", { className: "notice" }, text, ...more));
  if (v.problem) tell(`Something went wrong on the Kindle: ${v.problem}`);
  if (update) tell(`Version ${version} of Tindle OS.`);
  if (Math.abs(late) >= 20) tell(`The Kindle's clock is ${Math.abs(late) === 60 ? "an hour" : many(Math.abs(late), "minute")} ${late < 0 ? "behind" : "ahead"}. The next sync puts it right.`);
  $("#way h2").textContent = !kindle ? "No Kindle connected yet" : on.length || update ? "On the way" : "Your Kindle has everything";
  const how = auto === 0 ? "Tap Sync on the Kindle to fetch it." : "Goes along with the next sync. In a hurry? Tap Sync on the Kindle.";
  $("#way > div").replaceChildren(...news, ...(!kindle ? [make("p", { textContent: "Connect one, and whatever you put in the box finds its way there." }), make("a", { href: "#kindle/links", className: "button", textContent: "Connect a Kindle" })] :
    on.length ? [make("ul", {}, on.slice(0, 8).map((t) => make("li", {}, make("span", { className: "what" }, t.text, t.says ? make("small", { textContent: t.says }) : null), t.buttons)), on.length > 8 ? make("li", { className: "quiet", textContent: `and ${on.length - 8} more` }) : null), make("p", { className: "quiet", textContent: how })] :
      [make("p", { className: "quiet", textContent: update ? how : kindle.seen ? `It last looked ${ago(kindle.seen)}.` : "Tap Sync on the Kindle to begin." })]), make("p", { className: "problem", role: "alert" }));
  road(on.length + (update ? 1 : 0));
}

// A look at the day, the book and the battery ---------------------------------------------------
const read = (d) => { const s = state.book.r.get(d)?.seconds ?? 0; return s >= 60 ? s : 0; };
const head = (text, href, more) => make("h2", {}, make("a", { href, textContent: text }), more ? make("small", { textContent: more }) : null);
function drawGlance() {
  const { today, about } = state, v = about.device ?? {}, days = Array.from({ length: 14 }, (_, i) => shift(today, i - 13)), most = Math.max(...days.map(read)), now = current();
  const todo = dayList(today, 6);
  $("#g-today").replaceChildren(head("Today", "#todos", date(today).toLocaleDateString("en", { weekday: "long", month: "long", day: "numeric" })), make("ul", { className: "days" }, todo.length ? todo : make("li", { className: "quiet", textContent: "Nothing planned." })));
  let streak = 0; for (let d = read(today) ? today : shift(today, -1); read(d); d = shift(d, -1)) streak++;
  const week = days.slice(-7).reduce((n, d) => n + read(d), 0);
  $("#g-book").replaceChildren(head("Reading", "#library"), ...[
    now && make("div", { className: "now" }, cover(now.cover, now.title), make("div", {}, make("strong", { textContent: now.title.replace(/:\s.*$/, "") }), now.by ? make("small", { textContent: now.by }) : null, make("progress", { max: 1, value: now.read, ariaLabel: "How far you are" }), make("small", { textContent: `${Math.round(now.read * 100)}%` }))),
    make("p", { textContent: !most ? "Your reading days show up here." : [read(today) ? `${time(read(today))} today` : "Nothing yet today", `${time(week)} this week`, streak > 1 && `${streak} days in a row`].filter(Boolean).join(", ") + "." }),
    most > 0 && chart("Time read on each of the last 14 days", days.map((d) => [read(d) / most, String(date(d).getDate()), `${date(d).toLocaleDateString("en", { month: "short", day: "numeric" })}: ${read(d) ? time(read(d)) : "nothing"}`]))].filter(Boolean));
  $("#g-power").replaceChildren(head("Battery", "#kindle/light"), ...(Number.isFinite(v.battery) ? [make("progress", { max: 100, value: v.battery, ariaLabel: "Battery" }),
    make("p", { textContent: `${v.battery}%${v.charging ? ", charging" : lasts(v) ? `, ${lasts(v)}` : ""}.` })] : [make("p", { className: "quiet", textContent: "Shows up after the first sync." })]));
}

export const front = {
  draw() { drawWay(); drawGlance(); },
  tick() { if (!$("#home").hidden) drawWay(); },
  gone() { document.body.style.removeProperty("--horizon"); $("#land")?.remove(); before = null; at = null; cancelAnimationFrame(going); },
  start() {
    const box = $("#give-text"), says = $("#give-says"), b = $("#give .paper button"), problem = $("#give .problem");
    const hear = () => { const t = box.value.trim(), url = link(t); says.textContent = !t ? "" : url ? "An article. It arrives as a small book." : heard(understand(t, state.today)); b.textContent = url ? "Send" : "Add"; return url; };
    box.oninput = () => { problem.textContent = ""; hear(); };
    box.onpaste = (e) => { const files = [...(e.clipboardData?.files ?? [])]; if (files.length) { e.preventDefault(); send(files.map((file) => ({ file, folder: "" }))); } };
    $("#give").onsubmit = async (e) => {
      e.preventDefault();
      const url = hear(), t = box.value.trim();
      problem.textContent = "";
      if (!t) return;
      if (!url) { const h = understand(t, state.today); if (h.text) { add(h); box.value = ""; says.textContent = `Added: ${heard(h)}.`; } return; }
      b.disabled = true; says.textContent = "Fetching the article";
      try { await article(url); box.value = ""; says.textContent = "Got it. It's on the way."; b.textContent = "Add"; } catch (x) { problem.textContent = x.message; says.textContent = ""; }
      b.disabled = false;
    };
    $("#give-files").onclick = () => choose(false); $("#give-folder").onclick = () => choose(true);
    let sizing; addEventListener("resize", () => { clearTimeout(sizing); sizing = setTimeout(() => { if (!$("#home").hidden && !$("#app").hidden) drawWay(); }, 60); });
    new ResizeObserver(() => { if (!$("#home").hidden && !$("#app").hidden && $("#land")) drawWay(); }).observe($("#give"));
  },
};
