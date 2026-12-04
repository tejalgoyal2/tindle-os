// Words and sounds, out loud. The browser speaks; nothing is sent anywhere.
import { make } from "./app.js";
import { shift } from "./rules.js";

const $ = (q, from = document) => from.querySelector(q), WAIT = [1, 3, 7, 16, 35, 90], NEW = 5;
let state, tab = "today", words = [], sounds = [], shown = false, lesson = null;

const voice = () => { const all = speechSynthesis.getVoices().filter((v) => /^en/i.test(v.lang)); return ["en-CA", "en-US"].flatMap((l) => all.filter((v) => v.lang.replace("_", "-") === l)).sort((a, b) => b.localService - a.localService)[0] ?? all[0]; };
function speak(text, rate = 0.95) {
  if (!("speechSynthesis" in window)) { $("#mute").hidden = false; return; }
  speechSynthesis.cancel();
  const u = new SpeechSynthesisUtterance(text.replace(/\s*\(t\)/g, "t")), v = voice();
  if (v) u.voice = v;
  u.lang = v?.lang ?? "en-US"; u.rate = rate; speechSynthesis.speak(u);
}
const said = (say, ipa) => { const p = make("p", { className: "said" }); for (const part of say.match(/[^-\s]+[-\s]*/g) ?? []) p.append(/[A-Z]{2}/.test(part) ? make("b", { textContent: part }) : part); if (ipa) p.append(make("i", { textContent: `/${ipa}/` })); return p; };
const plays = (text, more) => make("div", { className: "plays" }, make("button", { className: "play i-sound", textContent: "Hear it", onclick: () => speak(text) }), make("button", { className: "play line", textContent: "Slowly", onclick: () => speak(text, 0.5) }), more ? make("button", { className: "play line", textContent: "In a sentence", onclick: () => speak(more) }) : null);

function deck() {
  const own = [...state.book.w].filter(([, w]) => w.learn && !w.gone).map(([id, w]) => ({ w: w.word, id, like: w.before || w.after ? `${w.before ?? ""} ${w.word} ${w.after ?? ""}`.trim() : undefined }));
  return [...own, ...words.map((w) => ({ ...w, id: "say:" + w.w }))];
}
// The same rule as on the Kindle (tindle/words.lua), so both show the same words.
function due() {
  const today = state.today, old = [], fresh = [], all = deck();
  let started = 0;
  for (const w of all) { const s = state.book.w.get(w.id) ?? {}; if (s.first === today) started++; if (!s.due) fresh.push(w); else if (s.due <= today) old.push(w); }
  old.sort((a, b) => (state.book.w.get(a.id).at ?? 0) - (state.book.w.get(b.id).at ?? 0) || (a.id < b.id ? -1 : 1));
  return [...old, ...fresh.slice(0, Math.max(0, NEW - started))];
}
function answer(w, knew) {
  const { at, ...was } = state.book.w.get(w.id) ?? { word: w.w, deck: true }, step = knew ? Math.min((was.step ?? 0) + 1, WAIT.length) : 0;
  shown = false;
  state.put("w:" + w.id, { ...was, first: was.first ?? state.today, step, due: knew ? shift(state.today, WAIT[step - 1]) : state.today });
}

const views = {
  today() {
    const list = due(), w = list[0];
    if (!w) return [make("div", { className: "big" }, make("h2", { textContent: "Done for today." }), make("p", { className: "quiet", textContent: "More tomorrow. Until then, practise a sound." }))];
    const front = [make("p", { className: "quiet", textContent: `${list.length} to go` }), make("h2", { textContent: w.w })];
    if (!shown) return [make("div", { className: "big" }, ...front, make("p", { className: "quiet", textContent: "How would you say it? Try it out loud first." }), make("div", { className: "row" }, make("button", { textContent: "Show me", onclick: () => { shown = true; draw(); speak(w.w); } })))];
    return [make("div", { className: "big" }, ...front, w.say ? said(w.say, w.ipa) : null, plays(w.w, w.like), w.means ? make("p", { textContent: w.means[0].toUpperCase() + w.means.slice(1) + "." }) : null, w.like ? make("q", { textContent: w.like }) : null, w.tip ? make("p", { className: "quiet", textContent: w.tip }) : null,
      make("div", { className: "row" }, make("button", { className: "line", textContent: "Show me again", onclick: () => answer(w, false) }), make("button", { textContent: "Got it", onclick: () => answer(w, true) })))];
  },
  sounds() {
    if (!lesson) return [make("div", { className: "cards" }, ...sounds.map((s) => make("button", { className: "card line", onclick: () => { lesson = s; draw(); scrollTo(0, 0); } }, make("h3", { textContent: s.name }), make("p", { className: "quiet", textContent: s.short }))))];
    const s = lesson, i = sounds.indexOf(s), go = (n) => () => { lesson = sounds[i + n]; draw(); };
    return [make("div", { className: "lesson" }, make("img", { src: `art/m-${s.mouth}.svg`, alt: "Where the tongue goes" }), make("div", {}, make("h2", { textContent: s.name }), make("p", { textContent: s.how }),
      make("div", { className: "say" }, ...s.words.map((x) => make("button", { onclick: () => speak(x.w) }, x.w, make("small", { textContent: x.say })))),
      s.pairs ? make("p", { className: "quiet", textContent: "Not the same. Press to hear one after the other:" }) : null,
      s.pairs ? make("div", { className: "say" }, ...s.pairs.map((p) => make("button", { textContent: p.join(" / "), onclick: () => speak(`${p[0]}. ${p[1]}.`, 0.75) }))) : null,
      s.note ? make("p", { className: "quiet", textContent: s.note }) : null,
      make("div", { className: "row" }, make("button", { className: "line", textContent: "All sounds", onclick: () => { lesson = null; draw(); } }), i > 0 ? make("button", { className: "line", textContent: "Before", onclick: go(-1) }) : "", i < sounds.length - 1 ? make("button", { textContent: "Next sound", onclick: go(1) }) : "")))];
  },
  all: () => [make("div", { className: "cards" }, ...deck().map((w) => make("div", { className: "card" }, make("h3", { textContent: w.w }), w.say ? said(w.say) : null, w.means ? make("p", { textContent: w.means }) : null, w.tip ? make("p", { className: "quiet", textContent: w.tip }) : null, plays(w.w, w.like))))],
};
function draw() {
  $("#learn-tabs").replaceChildren(...[["today", "Today"], ["sounds", "Sounds"], ["all", "All words"]].map(([k, name]) => { const b = make("button", { textContent: name, onclick: () => { tab = k; lesson = null; shown = false; draw(); } }); b.setAttribute("aria-pressed", k === tab); return b; }));
  $("#learn").replaceChildren(...views[tab]());
}

export const learn = {
  draw() { if (words.length) return draw(); Promise.all(["words", "sounds"].map((n) => fetch(`data/${n}.json`).then((r) => r.json()))).then(([a, b]) => { words = a; sounds = b; draw(); }); },
  start(s) { state = s; if ("speechSynthesis" in window) speechSynthesis.getVoices(); },
};
