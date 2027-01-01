// How the battery really does, in words, and everything else the Kindle says about itself. Anything it didn't say
// is left out.
import { $, ago, make, many, plain, size, state, time } from "./core.js";
import { says as line } from "./parts.js";

const has = (n) => Number.isFinite(n);
const day = (d) => d.toLocaleDateString("en", { month: "short", day: "numeric" });
const mb = (n) => `${Math.round(n / 1048576).toLocaleString("en")} MB`;
const some = (n) => (n < 9.95 ? n.toFixed(1).replace(/\.0$/, "") : String(Math.round(n)));
const HOUR = 60;

export function lasts(v = state.about.device ?? {}) {
  if (!has(v.days)) return null;
  return v.days < 1 ? "less than a day" : `about ${many(Math.round(v.days), "day")}`;
}
// Is the Kindle's clock where yours is? In minutes: 0 when it is, or when it didn't say.
export function off() {
  const { clock } = state.about.device ?? {}, here = -new Date(state.about.kindle?.seen ?? Date.now()).getTimezoneOffset();
  return has(clock) ? clock - here : 0;
}

function history(list = []) {
  if (list.length < 2) return null;
  const NS = "http://www.w3.org/2000/svg", svg = document.createElementNS(NS, "svg"), from = list[0], to = list.at(-1), span = Math.max(1, to.at - from.at);
  const put = (tag, a) => { const n = document.createElementNS(NS, tag); for (const [k, v] of Object.entries(a)) n.setAttribute(k, v); return n; };
  for (const [k, v] of Object.entries({ viewBox: "0 0 100 40", preserveAspectRatio: "none", class: "history", role: "img", "aria-label": `Battery over the last ${list.length} syncs, from ${from.battery}% on ${day(new Date(from.at))} to ${to.battery}% on ${day(new Date(to.at))}` })) svg.setAttribute(k, v);
  svg.append(put("path", { d: "M0 39.5H100", class: "rule" }), put("path", { d: "M" + list.map((p) => `${(((p.at - from.at) / span) * 100).toFixed(2)} ${(39 - p.battery * 0.38).toFixed(2)}`).join("L"), class: "line" }));
  return make("figure", {}, svg, make("figcaption", {}, make("span", { textContent: `${from.battery}% on ${day(new Date(from.at))}` }), make("span", { textContent: `${to.battery}% on ${day(new Date(to.at))}` })));
}

// What would help, going by what it says and how it's set. The biggest first, and never more than two.
function advice(v) {
  const after = plain("sleep").after ?? 900, out = [];
  if (v.per_day > 3) out.push("Asleep it should use about one percent a day, and yours uses more. Usually that's Wi-Fi left on: look under More on the Kindle.");
  if (after > 600) out.push("It stays awake for " + Math.round(after / HOUR) + " minutes after you put it down. Falling asleep sooner is the easiest win.");
  if (v.light >= 7) out.push(`The light is at ${v.light} of 10. While you read, it takes more than anything else.`);
  return out.slice(0, 2);
}
function drawLasts() {
  const v = state.about.device ?? {}, at = $("#lasts");
  if (!has(v.battery)) return at.replaceChildren(make("p", { className: "quiet", textContent: "The battery shows up here after the first sync." }));
  const known = has(v.per_hour) && has(v.per_day) && v.per_hour + v.per_day > 0, box = known ? 100 / (v.per_hour / 2 + (v.per_day * 23.5) / 24) : 0;
  at.replaceChildren(...[
    make("p", { className: "tell", textContent: v.charging ? `${v.battery}%, and charging` : lasts(v) ? `${v.battery}%, which is ${lasts(v)}` : `${v.battery}%` }),
    !known ? make("p", { textContent: has(v.days) ? "From the next update on, it also says where the battery goes." : "It's still learning how you use it. Give it a day or so." }) :
      make("p", { textContent: `You have it awake for ${some(v.up_day ?? 0)} hours a day. An hour awake takes ${some(v.per_hour)}%, a whole day asleep ${some(v.per_day)}%.${has(v.hours) ? ` So there are ${Math.round(v.hours)} hours of reading left in it.` : ""}` }),
    known && make("div", { className: "sheet" }, [[0.5, "Half an hour a day"], [1, "An hour a day"], [2, "Two hours a day"], [4, "Four hours a day"]].map(([h, name]) => line(name, many(Math.max(1, Math.round(v.battery / (v.per_hour * h + (v.per_day * (24 - h)) / 24))), "more day")))),
    box > 0 && make("p", { textContent: `Amazon's figure is for half an hour of reading a day with Wi-Fi off. Counted like that, a full charge of yours lasts ${many(Math.round(box), "day")}${/PaperWhite6/i.test(v.model ?? "") ? ", and Amazon says up to 12 weeks" : ""}.` }),
    ...advice(v).map((t) => make("p", { textContent: t })), history(state.about.power)].filter(Boolean));
}

function drawDetails() {
  const { device: d, build, version, kindle } = state.about, v = d ?? {}, have = v.have ?? {}, { today, book } = state, y = today.slice(0, 4);
  const counts = [["books", "book"], ["manga", "manga chapter"], ["articles", "article"], ["artifacts", "artifact"]].filter(([k]) => have[k] > 0).map(([k, one]) => many(have[k], one));
  const year = [...book.r].filter(([x]) => x.startsWith(y)).reduce((n, [, r]) => n + (r.seconds >= 60 ? r.seconds : 0), 0), done = [...book.b.values()].filter((b) => !b.gone && (b.shelf ?? "books") === "books" && b.read > 0.97).length;
  const late = off(), rows = [
    ["Last sync", kindle?.seen && ago(kindle.seen)], ["On it", counts.join(", ")], [`Read in ${y}`, year > 0 && time(year)], ["Books finished", done > 0 && String(done)],
    ["Free", has(v.free) && v.size >= v.free && `${size(v.free)} of ${size(v.size)}`],
    ["Light", has(v.light) && [v.light ? `${v.light} of 10` : "Off", has(v.warmth) && `warmth ${v.warmth}`, v.night && "dark mode"].filter(Boolean).join(", ")],
    ["Clock", has(v.clock) && (late ? `${Math.abs(late) === 60 ? "An hour" : many(Math.abs(late), "minute")} ${late < 0 ? "behind" : "ahead"}, put right with the next sync` : "Right")],
    ["Memory", has(v.ram) && v.ram >= v.ramfree && `${mb(v.ram - v.ramfree)} of ${mb(v.ram)}${has(v.memory) ? `, Tindle ${mb(v.memory)}` : ""}`], ["Temperature", has(v.temp) && `${v.temp} °C`],
    ["Running for", v.up >= 60 && (v.up >= 172800 ? many(Math.floor(v.up / 86400), "day") : time(v.up))], ["KOReader extras off", v.lean > 0 && String(v.lean)],
    ["Tindle OS", v.build && `${v.version ?? "An older version"}${v.build < build ? `, ${version} is ready` : ", the newest"}`], ["KOReader", v.reader], ["Model", v.model && [v.model, v.w && v.h && `${v.w} × ${v.h}`].filter(Boolean).join(", ")],
  ].filter(([, x]) => x);
  $("#details").replaceChildren(rows.length ? make("div", { className: "sheet" }, rows.map(([name, x]) => line(name, x))) : make("p", { className: "quiet", textContent: "Shows up after the first sync." }));
}

export const power = {
  says() { const v = state.about.device ?? {}; return has(v.battery) ? [`${v.battery}%`, v.charging ? "charging" : lasts(v)].filter(Boolean).join(", ") : "Nothing yet"; },
  draw() { drawLasts(); drawDetails(); },
};
