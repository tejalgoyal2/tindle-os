// What the Kindle says about itself, and what your reading adds up to. Whole numbers only, and
// anything it didn't say is left out.
import { make, ago } from "./app.js";
import { current } from "./library.js";
import { date, shift } from "./rules.js";

const $ = (q, from = document) => from.querySelector(q);
const has = (n) => Number.isFinite(n);
const many = (n, one, more = one + "s") => `${n.toLocaleString("en")} ${Math.round(n) === 1 ? one : more}`;
const gb = (n) => (n >= 1e9 ? `${Math.round(n / 1e9)} GB` : `${Math.round(n / 1e6)} MB`);
const mb = (n) => `${Math.round(n / 1048576).toLocaleString("en")} MB`;
const time = (seconds) => { const m = Math.round(seconds / 60), h = Math.floor(m / 60); return h ? `${h} h${m % 60 ? ` ${m % 60} min` : ""}` : `${m} min`; };
const day = (d) => d.toLocaleDateString("en", { month: "short", day: "numeric" });

const meter = (value, label) => { const p = make("progress", { max: 1, value }); p.setAttribute("aria-label", label); return p; };
// A group of rows with a name and a value. A row with nothing to say isn't there.
const rows = (title, list) => { const shown = list.filter(([, v]) => v != null && v !== false); return shown.length ? [make("section", {}, make("h3", { textContent: title }), make("dl", {}, ...shown.map(([name, ...v]) => make("div", {}, make("dt", { textContent: name }), make("dd", {}, ...v.flat())))))] : []; };

function history(power = []) {
  if (power.length < 2) return null;
  const NS = "http://www.w3.org/2000/svg", svg = document.createElementNS(NS, "svg"), from = power[0], to = power.at(-1), span = Math.max(1, to.at - from.at);
  const set = (n, a) => { for (const [k, v] of Object.entries(a)) n.setAttribute(k, v); return n; };
  set(svg, { viewBox: "0 0 100 40", preserveAspectRatio: "none", class: "history", role: "img", "aria-label": `Battery over the last ${power.length} syncs, from ${from.battery}% on ${day(new Date(from.at))} to ${to.battery}% on ${day(new Date(to.at))}` });
  for (const y of [0.5, 20, 39.5]) svg.append(set(document.createElementNS(NS, "path"), { d: `M0 ${y}H100`, class: "rule" }));
  svg.append(set(document.createElementNS(NS, "path"), { d: "M" + power.map((p) => `${(((p.at - from.at) / span) * 100).toFixed(2)} ${(39 - p.battery * 0.38).toFixed(2)}`).join("L"), class: "line" }));
  return make("figure", {}, svg, make("figcaption", {}, make("span", { textContent: day(new Date(from.at)) }), make("span", { textContent: day(new Date(to.at)) })));
}

// Memory is the room to work in: what all of it is doing, and how little of that is us.
function memory(v) {
  const whole = has(v.ram) && has(v.ramfree) && v.ram >= v.ramfree;
  const lines = [whole && `${mb(v.ram - v.ramfree)} of ${mb(v.ram)} in use.`, has(v.memory) && `Tindle and KOReader: ${mb(v.memory)}.`];
  return lines.some(Boolean) && lines.filter(Boolean).join(" ");
}
const read = (state, d) => (state.book.r.get(d)?.seconds >= 60 ? state.book.r.get(d).seconds : 0);
function reading(state) {
  const { today } = state, days = Array.from({ length: 14 }, (_, i) => shift(today, i - 13)), most = Math.max(...days.map((d) => read(state, d)));
  let streak = 0;
  for (let d = read(state, today) ? today : shift(today, -1); read(state, d); d = shift(d, -1)) streak++;
  const sum = (from) => [...state.book.r.keys()].filter((d) => d >= from && d <= today).reduce((n, d) => n + read(state, d), 0);
  const chart = make("ol", { className: "chart" }, ...days.map((d) => {
    const bar = make("i"), n = read(state, d), label = `${day(date(d))}: ${n ? time(n) : "nothing"}`;
    bar.style.height = n ? `${Math.max(4, Math.round((n / most) * 100))}%` : "0";
    return make("li", { title: label }, make("span", {}, bar), make("small", { textContent: date(d).getDate() }), make("b", { textContent: label }));
  }));
  chart.setAttribute("aria-label", "Time read on each of the last 14 days");
  return [make("dl", { className: "totals" }, ...[["Today", time(read(state, today))], ["Last 7 days", time(sum(shift(today, -6)))], ["In a row", many(streak, "day")]].map(([k, v]) => make("div", {}, make("dt", { textContent: k }), make("dd", { textContent: v })))), most ? chart : null].filter(Boolean);
}

// One card: is it well, what are you reading, how much room is left.
function card(state) {
  const { kindle, device: d, build, version } = state.about, at = $("#stats"), v = d ?? {};
  if (!kindle || !kindle.seen) {
    at.replaceChildren(make("h2", { textContent: "Your Kindle" }), kindle ? make("p", { className: "quiet", textContent: "Connected. Tap Sync on the Kindle, and it shows up here." }) :
      make("div", { className: "none" }, make("p", { textContent: "No Kindle connected yet." }), make("button", { textContent: "Connect a Kindle", onclick: () => { state.settings(); $("#code").click(); } })));
    return;
  }
  const book = current(), free = has(v.size) && has(v.free) && v.size >= v.free;
  const update = !v.build ? "This Kindle can't update itself yet. Copy the Tindle folder onto it over USB one last time." : v.build < build ? `Version ${version} is ready. On the Kindle: More, then Sync.` : null;
  const lasts = has(v.days) && (v.days < 1 ? "less than a day left" : `about ${many(Math.round(v.days), "day")} left`);
  at.replaceChildren(...[make("h2", { textContent: "Your Kindle" }),
    update && make("p", { className: "notice", textContent: update }),
    v.problem && make("p", { className: "problem", textContent: `Something went wrong on the Kindle: ${v.problem}` }),
    book && make("div", { className: "now" }, make("div", {}, make("small", { textContent: "You're reading" }), make("strong", { textContent: book.title.replace(/:\s.*$/, "") }), book.by && make("small", { textContent: book.by })), meter(book.read, "How far you are"), make("span", { textContent: `${Math.round(book.read * 100)}%` })),
    make("dl", { className: "well" }, ...[
      ["Battery", has(v.battery) && [meter(v.battery / 100, "Battery"), `${v.battery}%${v.charging ? ", charging" : lasts ? ", " + lasts : ""}`]],
      ["Storage", free && [meter((v.size - v.free) / v.size, "Storage used"), `${gb(v.free)} free of ${gb(v.size)}`]],
      ["Last sync", [ago(kindle.seen)]]].filter(([, x]) => x).map(([name, x]) => make("div", {}, make("dt", { textContent: name }), make("dd", {}, ...x)))),
    ...reading(state)].filter(Boolean));
}

function details(state) {
  const { device: d, build, version, power } = state.about, v = d ?? {}, have = v.have ?? {}, at = $("#details"), { today, book } = state;
  const counts = [["books", "book"], ["manga", "manga chapter"], ["articles", "article"]].filter(([k]) => have[k] > 0).map(([k, one]) => many(have[k], one));
  const year = [...book.r.keys()].filter((x) => x.startsWith(today.slice(0, 4))).reduce((n, x) => n + read(state, x), 0), done = [...book.b.values()].filter((b) => !b.gone && (b.shelf ?? "books") === "books" && b.read > 0.97).length;
  const all = [
    ...rows("Reading", [[`In ${today.slice(0, 4)}`, year > 0 && time(year)], ["Books finished", done > 0 && String(done)], ["On the Kindle", counts.length > 0 && counts.join(", ")]]),
    ...rows("Battery", [["Reading time left", has(v.hours) && (v.hours < 1 ? "Less than an hour" : `About ${many(Math.round(v.hours), "hour")}`)], ["Last syncs", history(power)]]),
    ...rows("Light", [["Light", has(v.light) && (v.light ? `${v.light} of 10` : "Off")], ["Warmth", has(v.warmth) && `${v.warmth} of 10`], ["Dark mode", typeof v.night === "boolean" && (v.night ? "On" : "Off")]]),
    ...rows("Inside", [["Memory", memory(v)], ["Temperature", has(v.temp) && `${v.temp} °C`], ["Running for", v.up >= 60 && (v.up >= 172800 ? many(Math.floor(v.up / 86400), "day") : time(v.up))], ["Kept light", has(v.lean) && (v.lean ? `${v.lean} KOReader extras are off` : "No")]]),
    ...rows("About", [["Tindle OS", v.build && `${v.version ? `Version ${v.version}` : "An older version"}${v.build < build ? `, ${version} is ready` : ", the newest"}`], ["Model", v.model], ["Screen", v.w && v.h && `${v.w} × ${v.h}`], ["KOReader", v.reader]])];
  at.replaceChildren(...(all.length ? [make("div", { className: "groups" }, ...all)] : [make("p", { className: "quiet", textContent: "Shows up after the first sync." })]));
}

export const stats = { draw(state) { card(state); if ($("#detail-part").open) details(state); else $("#detail-part").ontoggle = () => { if ($("#detail-part").open) details(state); }; } };
