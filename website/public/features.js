// What's on the Kindle: each extra in the bottom bar, under More, or off. Then what the ones that are on need: the
// focus lengths, Spotify, and the Claude usage numbers from your Mac.
import { $, ago, api, change, make, plain, state, took } from "./core.js";
import { music } from "./music.js";
import { pull } from "./parts.js";
import { featuresOf } from "./rules.js";

const FEATURES = [
  ["habits", "Habits", "Two weeks to tick, or your year"],
  ["words", "Words", "Five new words a day"],
  ["puzzles", "Puzzles", "Sudoku, Campsite, Day and night, Five letters, Pairs"],
  ["focus", "Focus timer", "Work, then rest"],
  ["music", "Music", "Spotify's buttons"],
  ["claude", "Claude usage", "What's left of your limits"],
];
const WHERE = [["Bottom bar", "bar"], ["Under More", "more"], ["Off", "off"]];
const nameOf = (id) => FEATURES.find((f) => f[0] === id)[1];
let shown, code = "";

function choose(id, v) {
  const now = featuresOf(state.book), bar = FEATURES.map((f) => f[0]).filter((k) => now[k] === "bar"), patch = { [id]: v };
  let moved = "";
  if (v === "bar" && now[id] !== "bar" && bar.length >= 3) { const out = bar.at(-1); patch[out] = "more"; moved = `${nameOf(out)} moved under More. The bar holds three.`; }
  $("#bar-says").textContent = moved;
  change("features", { ...now, ...patch }); shown();
}

function focus(on) {
  $("#focus-more").hidden = !on;
  if (!on) return;
  const { work, rest } = { work: 25, rest: 5, ...plain("focus") }, set = (field) => (v) => change("focus", { work, rest, [field]: v }), minutes = (list) => list.map((n) => [`${n} min`, n]);
  $("#focus-more .sheet").replaceChildren(pull("Work for", minutes([15, 25, 45, 60]), work, set("work"), "focus.work"), pull("Then rest for", minutes([5, 10, 15]), rest, set("rest"), "focus.rest"));
}

const short = new Intl.NumberFormat("en", { notation: "compact", maximumFractionDigits: 1 });
function limit(title, l) {
  if (!Number.isFinite(l?.used)) return null;
  const used = Math.min(100, Math.max(0, Math.round(l.used))), bar = make("progress", { max: 100, value: used, ariaLabel: `${title}: ${used}% used` });
  const over = l.resets && new Date(l.resets * 1000), far = over && over - Date.now() > 72e6;
  const when = !over ? "" : over < Date.now() ? ", started over since" : `, starts over ${far ? over.toLocaleDateString("en", { weekday: "short" }) + " " : ""}at ${over.toLocaleTimeString("en", { hour: "numeric", minute: "2-digit" })}`;
  return make("div", { className: "limit" }, make("b", { textContent: title }), bar, make("span", { textContent: `${used}%${when}` }));
}
// The last seven days, today on the right.
function days(list) {
  if (!list?.length) return null;
  const by = new Map(list.map((d) => [d.day, d.tokens]));
  const week = Array.from({ length: 7 }, (_, i) => { const d = new Date(); d.setHours(12); d.setDate(d.getDate() - 6 + i); const k = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`; return [d, by.get(k) ?? 0]; });
  const most = Math.max(1, ...week.map((d) => d[1]));
  return make("div", {}, make("p", { className: "quiet", textContent: `Tokens a day, the most ${short.format(most)}` }),
    chart("Tokens on each of the last 7 days", week.map(([d, n]) => [n / most, d.toLocaleDateString("en", { weekday: "narrow" }), `${d.toLocaleDateString("en", { month: "short", day: "numeric" })}: ${short.format(n)} tokens`])));
}
// Bars side by side: { how high from 0 to 1, what's under it, what it says }.
export function chart(title, list) {
  const out = make("ol", { className: "chart", ariaLabel: title }, list.map(([part, under, label]) => { const bar = make("i"); bar.style.height = part ? `${Math.max(4, Math.round(part * 100))}%` : "0"; return make("li", { title: label }, make("span", {}, bar), make("small", { textContent: under }), make("b", { textContent: label })); }));
  return out;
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
    $("#features").replaceChildren(...FEATURES.map(([id, name, says]) => pull(name, WHERE, now[id], (v) => choose(id, v), "on." + id, says)));
    focus(now.focus !== "off"); music.draw(now.music !== "off"); claude(now.claude !== "off");
  },
  start(on) {
    shown = on.shown;
    music.start();
    for (const b of document.querySelectorAll("[data-copy]")) b.onclick = () => copy(b);
    const problem = $("#claude-more .problem");
    $("#usage-connect").onclick = async () => {
      problem.textContent = "";
      try { ({ code } = await api("code", "POST", { for: "usage" })); state.draw(); } catch (e) { problem.textContent = e.message; }
    };
    $("#usage-forget").onclick = async () => {
      if (!confirm("Forget these numbers and stop your Mac from sending more?")) return;
      problem.textContent = "";
      try { took({ usage: null, ...(await api("usage", "DELETE")) }); code = ""; state.draw(); } catch (e) { problem.textContent = e.message; }
    };
  },
};
