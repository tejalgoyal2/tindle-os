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

// Ten blocks: enough to read at a glance, and no false precision.
const blocks = (of10) => { const s = make("span", { className: "blocks" }, ...Array.from({ length: 10 }, (_, i) => make("i", { className: i < of10 ? "on" : "" }))); s.setAttribute("aria-hidden", "true"); return s; };
const meter = (value, label) => { const p = make("progress", { max: 1, value }); p.setAttribute("aria-label", label); return p; };
// A group of rows with a name and a value. A row with nothing to say isn't there.
const rows = (title, list) => { const shown = list.filter(([, v]) => v != null && v !== false); return shown.length ? [make("section", {}, make("h3", { textContent: title }), make("dl", {}, ...shown.map(([name, ...v]) => make("div", {}, make("dt", { textContent: name }), make("dd", {}, ...v.flat())))))] : []; };

let code = "";
export async function showCode(state, at) {
  try { ({ code } = await state.api("code", "POST", {})); } catch (e) { at.textContent = e.message; return; }
  at.replaceChildren(...saying());
}
const saying = () => (code ? ["On the Kindle, tap Connect your website and type this within ten minutes:", make("strong", { textContent: `${code.slice(0, 4)} ${code.slice(4)}` })] : []);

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
  const lines = [whole && `The whole Kindle is using ${mb(v.ram - v.ramfree)} of its ${mb(v.ram)}.`, has(v.memory) && `Tindle and KOReader are ${mb(v.memory)}${whole ? " of that. The rest is the Kindle's own software." : " of it."}`];
  return lines.some(Boolean) && lines.filter(Boolean).join(" ");
}
// What still fits, going by what you've sent before.
function fits(state, free) {
  const each = (shelf, otherwise) => { const sizes = state.about.books.filter((b) => b.shelf === shelf && b.size > 0).map((b) => b.size); return sizes.length ? sizes.reduce((a, b) => a + b, 0) / sizes.length : otherwise * 1048576; };
  const about = (n) => { const step = 10 ** Math.max(0, Math.floor(Math.log10(Math.max(1, n))) - 1); return (Math.floor(n / step) * step).toLocaleString("en"); };
  return `Room for about ${about(free / each("manga", 10))} more manga chapters, or ${about(free / each("books", 3))} books`;
}

function device(state) {
  const { kindle, device: d = {}, build, power } = state.about, at = $("#stats"), head = make("h2", { textContent: "Your Kindle" });
  if (!kindle) {
    const shown = make("p", { className: "code" }, ...saying());
    at.replaceChildren(head, make("div", { className: "none" }, make("p", { textContent: "No Kindle connected yet." }), make("button", { textContent: "Connect a Kindle", onclick: () => showCode(state, shown) })), shown);
    return;
  }
  code = "";
  if (!kindle.seen) { at.replaceChildren(head, make("p", { className: "quiet", textContent: "Connected. Its numbers show up here after the first sync." })); return; }
  const v = d ?? {}, book = current(), have = v.have ?? {};
  const update = !v.build ? "This Kindle can't update itself yet. Copy the Tindle folder onto it over USB one last time." : v.build < build ? `Version ${build} is ready. On the Kindle tap the refresh icon, or More and then Sync.` : null;
  const counts = [["books", "book"], ["manga", "manga chapter"], ["articles", "article"]].filter(([k]) => have[k] > 0).map(([k, one]) => many(have[k], one));
  const space = has(v.size) && has(v.free) && v.size >= v.free;
  at.replaceChildren(...[head,
    update && make("p", { className: "notice", textContent: update }),
    v.problem && make("p", { className: "problem", textContent: `Something went wrong on the Kindle: ${v.problem}` }),
    make("div", { className: "groups" }, ...rows("Battery", [
      ["Charge", has(v.battery) && [blocks(Math.round(v.battery / 10)), make("span", { textContent: `${v.battery}%${v.charging ? ", charging" : ""}` })]],
      ["Lasts", has(v.days) && (v.days < 1 ? "Less than a day" : `About ${many(Math.round(v.days), "day")}`)],
      ["Reading time left", has(v.hours) && (v.hours < 1 ? "Less than an hour" : `About ${many(Math.round(v.hours), "hour")}`)],
      ["Last syncs", history(power)],
    ]),
    ...rows("Now", [
      ["Reading", book && [make("strong", { textContent: book.title.replace(/:\s.*$/, "") }), book.by && make("small", { textContent: book.by }), make("span", { className: "far" }, meter(book.read, "How far you are"), make("span", { textContent: `${Math.round(book.read * 100)}%` }))].filter(Boolean)],
      ["On it", counts.length > 0 && counts.join(", ")],
      ["Last sync", ago(kindle.seen)],
    ]),
    ...rows("Light, set on the Kindle", [
      ["Light", has(v.light) && [blocks(v.light), make("span", { textContent: v.light ? `${v.light} of 10` : "Off" })]],
      ["Warmth", has(v.warmth) && [blocks(v.warmth), make("span", { textContent: `${v.warmth} of 10` })]],
      ["Dark mode", typeof v.night === "boolean" && (v.night ? "On" : "Off")],
    ]),
    ...rows("Inside", [
      ["Storage", space ? [meter((v.size - v.free) / v.size, "Storage used"), make("span", { textContent: `${gb(v.size - v.free)} of ${gb(v.size)} used` })] : has(v.free) && `${gb(v.free)} free`],
      ["Still fits", has(v.free) && fits(state, v.free)],
      ["Memory", memory(v)],
      ["Temperature", has(v.temp) && `${v.temp} °C`],
      ["Running for", v.up >= 60 && (v.up >= 172800 ? many(Math.floor(v.up / 86400), "day") : time(v.up))],
      ["Extras off", has(v.lean) && (v.lean ? `${v.lean} of KOReader's extras are switched off` : "None switched off")],
    ]),
    ...rows("About", [
      ["Model", v.model],
      ["Screen", v.w && v.h && `${v.w} × ${v.h}`],
      ["KOReader", v.reader],
      ["Tindle", v.build && `Version ${v.build}${v.build < build ? "" : ", up to date"}`],
    ]))].filter(Boolean));
}

function reading(state) {
  const { book, today } = state, read = (d) => (book.r.get(d)?.seconds >= 60 ? book.r.get(d).seconds : 0);
  const days = Array.from({ length: 14 }, (_, i) => shift(today, i - 13)), sunday = shift(today, -date(today).getDay());
  const sum = (from) => [...book.r.keys()].filter((d) => d >= from && d <= today).reduce((n, d) => n + read(d), 0);
  let streak = 0;
  for (let d = read(today) ? today : shift(today, -1); read(d); d = shift(d, -1)) streak++;
  const finished = [...book.b.values()].filter((b) => !b.gone && b.shelf !== "manga" && b.read > 0.97).length;
  const most = Math.max(...days.map(read)), chart = make("ol", { className: "chart" }, ...days.map((d) => {
    const bar = make("i"), label = `${day(date(d))}: ${read(d) ? time(read(d)) : "nothing"}`;
    bar.style.height = read(d) ? `${Math.max(4, Math.round((read(d) / most) * 100))}%` : "0";
    return make("li", { title: label }, make("span", {}, bar), make("small", { textContent: date(d).getDate() }), make("b", { textContent: label }));
  }));
  chart.setAttribute("aria-label", "Time read on each of the last 14 days");
  $("#yours").replaceChildren(make("h2", { textContent: "Your reading" }),
    make("dl", { className: "totals" }, ...[["Today", time(read(today))], ["This week", time(sum(sunday))], ["Streak", many(streak, "day")], [`In ${today.slice(0, 4)}`, time(sum(today.slice(0, 4)))], ["Books finished", finished]].map(([k, v]) => make("div", {}, make("dt", { textContent: k }), make("dd", { textContent: v })))),
    make("p", { className: "quiet", textContent: most ? `Last 14 days, the longest ${time(most)}` : "Nothing read in the last 14 days." }), chart);
}

export const stats = { draw(state) { device(state); reading(state); } };
