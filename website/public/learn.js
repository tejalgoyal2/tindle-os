// Words and sounds, out loud. The browser speaks; nothing is sent anywhere.
import { $, make, put, state } from "./core.js";
import { shift } from "./rules.js";
import { action } from "./parts.js";

const WAIT = [1, 3, 7, 16, 35, 90], NEW = 5;
let words = [], sounds = [], shown = false, lesson = null, view = "words", asked = null;

const voice = () => { const all = speechSynthesis.getVoices().filter((v) => /^en/i.test(v.lang)); return ["en-CA", "en-US"].flatMap((l) => all.filter((v) => v.lang.replace("_", "-") === l)).sort((a, b) => b.localService - a.localService)[0] ?? all[0]; };
function speak(text, rate = 0.95) {
  if (!("speechSynthesis" in window)) { $("#mute").hidden = false; return; }
  speechSynthesis.cancel();
  const u = new SpeechSynthesisUtterance(text.replace(/\s*\(t\)/g, "t")), v = voice();
  if (v) u.voice = v;
  u.lang = v?.lang ?? "en-US"; u.rate = rate; speechSynthesis.speak(u);
}
const said = (say, ipa) => { const p = make("p", { className: "said" }); for (const part of say.match(/[^-\s]+[-\s]*/g) ?? []) p.append(/[A-Z]{2}/.test(part) ? make("b", { textContent: part }) : part); if (ipa) p.append(make("i", { textContent: `/${ipa}/` })); return p; };
const plays = (text, more) => make("div", { className: "plays" }, make("button", { className: "i-sound", textContent: "Hear it", onclick: () => speak(text) }), make("button", { className: "line-button", textContent: "Slowly", onclick: () => speak(text, 0.5) }), more ? make("button", { className: "line-button", textContent: "In a sentence", onclick: () => speak(more) }) : null);
const around = (w) => (w.before || w.after ? `${w.before ?? ""} ${w.word}${/^[\s,.;:!?’”)]/.test(w.after ?? "") ? "" : " "}${w.after ?? ""}`.trim() : undefined);

function deck() {
  const own = [...state.book.w].filter(([, w]) => w.learn && !w.gone).map(([id, w]) => ({ w: w.word, id, like: around(w) }));
  return [...own, ...words.map((w) => ({ ...w, id: "say:" + w.w }))];
}
// The same rule as on the Kindle (tindle/words.lua), so both show the same words.
function due() {
  const today = state.today, old = [], fresh = [], of = (w) => state.book.w.get(w.id) ?? {};
  let started = 0;
  for (const w of deck()) { const s = of(w); if (s.first === today) started++; if (!s.due) fresh.push(w); else if (s.due <= today) old.push(w); }
  old.sort((a, b) => (of(a).at ?? 0) - (of(b).at ?? 0) || (a.id < b.id ? -1 : 1));
  return [...old, ...fresh.slice(0, Math.max(0, NEW - started))];
}
function answer(w, knew) {
  const { at: _, ...was } = state.book.w.get(w.id) ?? { word: w.w, deck: true }, step = knew ? Math.min((was.step ?? 0) + 1, WAIT.length) : 0;
  shown = false;
  put("w:" + w.id, { ...was, first: was.first ?? state.today, step, due: knew ? shift(state.today, WAIT[step - 1]) : state.today });
}

function practice() {
  const list = due(), w = list[0];
  if (!w) return make("div", { className: "big" }, make("h2", { textContent: "Done for today." }), make("p", { className: "quiet", textContent: "More tomorrow. Until then, practise a sound." }));
  const front = [make("p", { className: "quiet", textContent: `${list.length} to go today` }), make("h2", { textContent: w.w })];
  if (!shown) return make("div", { className: "big" }, front, make("p", { textContent: "How would you say it? Try it out loud first." }), make("div", { className: "row" }, make("button", { textContent: "Show me", onclick: () => { shown = true; draw(); speak(w.w); } })));
  return make("div", { className: "big" }, front, w.say ? said(w.say, w.ipa) : null, plays(w.w, w.like), w.means ? make("p", { textContent: w.means[0].toUpperCase() + w.means.slice(1) + "." }) : null, w.like ? make("q", { textContent: w.like }) : null, w.tip ? make("p", { className: "quiet", textContent: w.tip }) : null,
    make("div", { className: "row" }, make("button", { className: "line-button", textContent: "Show me again", onclick: () => answer(w, false) }), make("button", { textContent: "Got it", onclick: () => answer(w, true) })));
}
function sound() {
  if (!lesson) return make("div", { className: "cards" }, sounds.map((s) => make("button", { className: "card", onclick: () => { lesson = s; draw(); scrollTo(0, 0); } }, make("h3", { textContent: s.name }), make("p", { className: "quiet", textContent: s.short }))));
  const s = lesson, i = sounds.indexOf(s), go = (n) => () => { lesson = sounds[i + n]; draw(); };
  return make("div", { className: "lesson" }, make("img", { src: `art/m-${s.mouth}.svg`, alt: "Where the tongue goes" }), make("div", {}, make("h2", { textContent: s.name }), make("p", { textContent: s.how }),
    make("div", { className: "say" }, s.words.map((x) => make("button", { onclick: () => speak(x.w) }, x.w, make("small", { textContent: x.say })))),
    s.pairs ? make("p", { className: "quiet", textContent: "Not the same. Press to hear one after the other:" }) : null,
    s.pairs ? make("div", { className: "say" }, s.pairs.map((p) => make("button", { textContent: p.join(" / "), onclick: () => speak(`${p[0]}. ${p[1]}.`, 0.75) }))) : null,
    s.note ? make("p", { className: "quiet", textContent: s.note }) : null,
    make("div", { className: "row" }, make("button", { className: "line-button", textContent: "All sounds", onclick: () => { lesson = null; draw(); } }), i > 0 ? make("button", { className: "line-button", textContent: "Before", onclick: go(-1) }) : null, i < sounds.length - 1 ? make("button", { textContent: "Next sound", onclick: go(1) }) : null)));
}
// Words you looked up while reading, newest first.
function looked() {
  const all = [...state.book.w].map(([id, w]) => ({ ...w, id })).filter((w) => !w.gone && !w.deck).sort((a, b) => (b.added ?? 0) - (a.added ?? 0));
  const learn = (w, yes) => { const { id, at: _, ...rest } = w; put("w:" + id, { ...rest, learn: yes || undefined }); };
  return [make("h2", { textContent: "Words you looked up" }), ...(all.length ? all.slice(0, 80).map((w) => make("div", { className: "word" }, make("div", {}, make("b", { textContent: w.word }), make("p", { className: "quiet", textContent: around(w) ?? w.book ?? "" })),
    action(w.learn ? "Stop learning" : "Learn it", () => learn(w, !w.learn), "learn." + w.id, `${w.learn ? "Stop learning" : "Learn"} ${w.word}`))) :
    [make("p", { className: "quiet" }, "Words you look up while reading collect here, if you turn that on under ", make("a", { href: "#kindle/reading", textContent: "Kindle, Reading" }), ".")])];
}
function everyWord() {
  const d = make("details", { open: allOpen, ontoggle: () => { allOpen = d.open; if (d.open && d.children.length < 2) d.append(cards()); } }, make("summary", { textContent: "Every word in your deck" }));
  const cards = () => make("div", { className: "cards" }, deck().map((w) => make("div", { className: "card" }, make("h3", { textContent: w.w }), w.say ? said(w.say) : null, w.means ? make("p", { textContent: w.means }) : null, w.tip ? make("p", { className: "quiet", textContent: w.tip }) : null, plays(w.w, w.like))));
  if (allOpen) d.append(cards());
  return d;
}
let allOpen = false;
function draw() { $("#learn").replaceChildren(...(view === "sounds" ? [sound()] : [practice(), everyWord()])); }

const load = () => (asked ??= Promise.all(["words", "sounds"].map((n) => fetch(`data/${n}.json`).then((r) => (r.ok ? r.json() : Promise.reject(new Error())))))
  .then(([a, b]) => { words = a; sounds = b; draw(); }, () => { asked = null; $("#learn").replaceChildren(make("p", { className: "quiet", textContent: "The words couldn't be loaded. Try again when you're online." })); }));
export const learn = {
  looked: () => $("#looked > div").replaceChildren(...looked().flat()),
  draw(which) { if (which !== view) { view = which; lesson = null; shown = false; } if (words.length) draw(); else load(); },
  start() { if ("speechSynthesis" in window) speechSynthesis.getVoices(); },
};
