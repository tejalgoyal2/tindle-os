// Help: the questions and explanations of the guide, one line each, with a search. The guide is the only
// place they're written; this page reads them from there.
import { make } from "./app.js";

const $ = (q) => document.querySelector(q);
const plain = (s) => s.toLowerCase().normalize("NFD").replace(/[^\p{L}\p{N}]+/gu, " ").trim();
// Words that are in every question say nothing about which one you mean.
const SMALL = new Set("a an and are can do does for from how i in is it me my of on or the to what when where which why with".split(" "));
let sections = null, asked = false;

async function load() {
  if (asked) return;
  asked = true;
  try {
    const r = await fetch("/guide");
    if (!r.ok) throw new Error();
    const page = new DOMParser().parseFromString(await r.text(), "text/html");
    sections = [...page.querySelectorAll("#guide article")].map((a) => ({
      title: a.querySelector("h2").textContent, about: [...a.querySelectorAll(":scope > div > p")].map((p) => p.textContent),
      lines: [...a.querySelectorAll("dl > div")].map((d) => ({ q: d.querySelector("dt").textContent, a: d.querySelector("dd").textContent })),
    }));
    draw();
  } catch { asked = false; $("#help-says").textContent = "The answers couldn't be loaded. Try again when you're online."; }
}
const line = (q, a, open) => make("details", { open }, make("summary", { textContent: q }), ...[a].flat().map((t) => make("p", { textContent: t })));
function draw() {
  if (!sections) return load();
  const want = plain($("#help input").value).split(" ").filter((w) => w && !SMALL.has(w));
  let n = 0;
  const found = sections.map((s) => {
    const all = [...(s.about.length ? [{ q: s.lines.length ? "In short" : s.title, a: s.about }] : []), ...s.lines];
    const fits = want.length ? all.filter((l) => { const t = plain([s.title, l.q, l.a].flat().join(" ")); return want.every((w) => t.includes(w)); }) : all;
    n += fits.length;
    return fits.length && make("section", {}, make("h2", { textContent: s.title }), ...fits.map((l) => line(l.q, l.a, want.length > 0 && fits.length < 6)));
  }).filter(Boolean);
  $("#help-says").textContent = !want.length ? "" : n ? `${n} ${n === 1 ? "answer" : "answers"}` : "Nothing about that. Try one word, like wallpaper or sync.";
  $("#answers").replaceChildren(...found);
}
let shown = false;
export const help = {
  // Made once: what you opened stays open when something else on the site changes.
  draw() { if (!shown) { shown = true; $("#help input").oninput = draw; draw(); } else if (!sections) load(); },
};
