// What's on the Kindle: each extra in the bottom bar, under More, or off. Then what the ones that
// are on need: the focus lengths, Spotify, and the Claude usage numbers from your Mac.
import { make, ago } from "./app.js";
import { featuresOf } from "./rules.js";
import { music } from "./music.js";

const $ = (q, from = document) => from.querySelector(q);
const FEATURES = [
  ["habits", "Habits", "A year of squares for each habit"],
  ["words", "Words", "Five new words a day"],
  ["sudoku", "Sudoku", "A new puzzle every day"],
  ["focus", "Focus timer", "Work, then rest"],
  ["music", "Music", "Spotify's buttons"],
  ["claude", "Claude usage", "What's left of your limits"],
];
const WHERE = [["Bottom bar", "bar"], ["Under More", "more"], ["Off", "off"]];
const nameOf = (id) => FEATURES.find((f) => f[0] === id)[1];

// A titled row of choices, one pressed. `key` keeps the keyboard's place when it is made again.
export function picks(title, choices, now, pick, key, ...says) {
  const row = make("div", { className: "picks" }, ...choices.map(([text, v]) => {
    const b = make("button", { type: "button", textContent: text, onclick: () => pick(v) });
    b.dataset.f = `${key}.${v}`; b.setAttribute("aria-pressed", v === now);
    return b;
  }));
  row.setAttribute("role", "group"); row.setAttribute("aria-label", title);
  return make("div", { className: "choice" }, make("h3", { textContent: title }), ...says, row);
}

// The same in one line, for what has many choices or is rarely touched.
export function choice(title, choices, now, pick, key) {
  const list = make("select", { onchange: (e) => pick(choices[e.target.selectedIndex][1]) }, ...choices.map(([text, v]) => make("option", { textContent: text, selected: v === now })));
  list.dataset.f = key;
  if (!choices.some(([, v]) => v === now)) list.selectedIndex = -1;
  return make("label", { className: "line-choice" }, make("span", { textContent: title }), list);
}

let state, shown, code = "";

function choose(id, v) {
  const now = featuresOf(state.book), bar = FEATURES.map((f) => f[0]).filter((k) => now[k] === "bar");
  let moved = "";
  if (v === "bar" && now[id] !== "bar" && bar.length >= 3) { const out = bar.at(-1); now[out] = "more"; moved = `${nameOf(out)} moved under More. The bar holds three.`; }
  now[id] = v;
  $("#bar-says").textContent = moved;
  state.put("s:features", now);
  shown();
}

const focusOf = () => ({ work: 25, rest: 5, ...state.book.s.get("focus") });
function focus(on) {
  $("#focus-more").hidden = !on;
  if (!on) return;
  const { work, rest } = focusOf(), set = (field) => (v) => state.put("s:focus", { work, rest, [field]: v });
  const minutes = (list) => list.map((n) => [`${n} min`, n]);
  $("#focus-more").replaceChildren(make("h3", { textContent: "Focus timer" }), choice("Work for", minutes([15, 25, 45, 60]), work, set("work"), "focus.work"), choice("Then rest for", minutes([5, 10, 15]), rest, set("rest"), "focus.rest"));
}

const short = new Intl.NumberFormat("en", { notation: "compact", maximumFractionDigits: 1 });
const seconds = (s) => new Date(s * 1000);
function limit(title, l) {
  if (!Number.isFinite(l?.used)) return null;
  const used = Math.min(100, Math.max(0, Math.round(l.used))), bar = make("progress", { max: 100, value: used });
  bar.setAttribute("aria-label", `${title}: ${used}% used`);
  const over = l.resets && seconds(l.resets), far = over && over - Date.now() > 72e6;
  const when = !over ? "" : over < Date.now() ? ", started over since" : `, starts over ${far ? over.toLocaleDateString("en", { weekday: "short" }) + " " : ""}at ${over.toLocaleTimeString("en", { hour: "numeric", minute: "2-digit" })}`;
  return make("div", { className: "limit" }, make("b", { textContent: title }), bar, make("span", { textContent: `${used}%${when}` }));
}
// The last seven days, today on the right.
function days(list) {
  if (!list?.length) return null;
  const by = new Map(list.map((d) => [d.day, d.tokens]));
  const week = Array.from({ length: 7 }, (_, i) => { const d = new Date(); d.setHours(12); d.setDate(d.getDate() - 6 + i); const k = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`; return [d, by.get(k) ?? 0]; });
  const most = Math.max(1, ...week.map((d) => d[1]));
  const chart = make("ol", { className: "chart" }, ...week.map(([d, n]) => {
    const bar = make("i"), label = `${d.toLocaleDateString("en", { month: "short", day: "numeric" })}: ${short.format(n)} tokens`;
    bar.style.height = n ? `${Math.max(4, Math.round((n / most) * 100))}%` : "0";
    return make("li", { title: label }, make("span", {}, bar), make("small", { textContent: d.toLocaleDateString("en", { weekday: "narrow" }) }), make("b", { textContent: label }));
  }));
  chart.setAttribute("aria-label", "Tokens on each of the last 7 days");
  return make("div", {}, make("p", { className: "quiet", textContent: `Tokens a day, the most ${short.format(most)}` }), chart);
}
function claude(on) {
  $("#claude-more").hidden = !on;
  if (!on) return;
  const u = state.about.usage, ready = u !== undefined;
  if (u?.at && code) code = "";
  $("#usage").replaceChildren(...(!ready ? [""] : !u ? [make("p", { className: "quiet", textContent: "No numbers yet. They come from a small program on your Mac." })] : [
    limit("5-hour limit", u.five), limit("Weekly limit", u.week), days(u.days),
    u.today && make("p", { textContent: [Number.isFinite(u.today.tokens) && `Today: ${short.format(u.today.tokens)} tokens`, Number.isFinite(u.today.messages) && `${u.today.messages} messages`].filter(Boolean).join(", ") }),
    make("p", { className: "quiet", textContent: u.at ? `Last sent ${ago(u.at < 1e12 ? u.at * 1000 : u.at)}` : "" })].filter(Boolean)));
  $("#usage-connect").hidden = !ready || !!u;
  $("#usage-forget").hidden = !u && !code;
  $("#usage-code").hidden = !code;
  $("#usage-letters").textContent = `${code.slice(0, 4)} ${code.slice(4)}`;
  $("#usage-command").textContent = `node extras/claude-usage.mjs connect ${location.origin} ${code}`;
}

async function copy(b) {
  try { await navigator.clipboard.writeText($("#" + b.dataset.copy).textContent); b.textContent = "Copied"; } catch { getSelection().selectAllChildren($("#" + b.dataset.copy)); b.textContent = "Selected"; }
  setTimeout(() => { b.textContent = "Copy"; }, 2000);
}

export const features = {
  says() { const now = featuresOf(state.book), bar = FEATURES.filter((f) => now[f[0]] === "bar").map((f) => f[1]); return bar.length ? bar.join(", ") : "None in the bar"; },
  draw() {
    const now = featuresOf(state.book);
    $("#features").replaceChildren(...FEATURES.map(([id, name, says]) => { const row = choice(name, WHERE, now[id], (v) => choose(id, v), "on." + id); $("span", row).append(make("small", { textContent: says })); return row; }));
    focus(now.focus !== "off");
    music.draw(now.music !== "off");
    claude(now.claude !== "off");
  },
  start(s, on) {
    state = s; shown = on.shown;
    music.start(s);
    for (const b of document.querySelectorAll("[data-copy]")) b.onclick = () => copy(b);
    const problem = $("#claude-more .problem");
    $("#usage-connect").onclick = async () => {
      problem.textContent = "";
      try { ({ code } = await state.api("code", "POST", { for: "usage" })); state.draw(); } catch (e) { problem.textContent = e.message; }
    };
    $("#usage-forget").onclick = async () => {
      if (!confirm("Forget these numbers and stop your Mac from sending more?")) return;
      problem.textContent = "";
      try { state.took({ usage: null, ...(await state.api("usage", "DELETE")) }); code = ""; state.draw(); } catch (e) { problem.textContent = e.message; }
    };
  },
};
