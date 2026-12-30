// What reading left behind: lines you marked, words you looked up, and the sounds that go with them.
import { $, make, state } from "./core.js";
import { learn } from "./learn.js";
import { featuresOf } from "./rules.js";

const { book } = state, marks = () => [...book.h.values()].filter((h) => !h.gone).sort((a, b) => (b.on ?? "").localeCompare(a.on ?? ""));
const from = (h) => [h.book, h.author, h.page && `page ${h.page}`].filter(Boolean).join(", ");

function drawMarks() {
  const q = $("#marks input").value.trim().toLowerCase(), all = marks(), found = all.filter((h) => `${h.text} ${h.note ?? ""} ${h.book ?? ""} ${h.author ?? ""}`.toLowerCase().includes(q));
  $("#marks > .row").hidden = !all.length;
  $("#marks > div:last-child").replaceChildren(...found.slice(0, 80).map((h) => {
    const copy = make("button", { type: "button", className: "plain", textContent: "Copy", ariaLabel: "Copy this line", onclick: async () => { try { await navigator.clipboard.writeText(`${h.text}\n${from(h)}`); copy.textContent = "Copied"; } catch { copy.textContent = "Couldn't copy"; } setTimeout(() => { copy.textContent = "Copy"; }, 2000); } });
    return make("div", { className: "mark" }, make("blockquote", { textContent: h.text }), h.note ? make("p", { textContent: h.note }) : null, make("p", { className: "from" }, from(h), copy));
  }), ...(found.length ? [] : [make("p", { className: "quiet", textContent: q ? "Nothing matches." : "Mark a passage on the Kindle and it shows up here." })]));
}

export const notes = {
  draw(sub) {
    const words = featuresOf(book).words !== "off", view = sub === "words" || (sub === "sounds" && words) ? sub : "marks";
    $("#note-tabs").replaceChildren(...[["marks", "Highlights", "#notes"], ["words", "Words", "#notes/words"], words && ["sounds", "Sounds", "#notes/sounds"]].filter(Boolean).map(([k, name, href]) => { const a = make("a", { href, textContent: name }); a.setAttribute("role", "tab"); a.setAttribute("aria-selected", k === view); a.dataset.f = "note." + k; return a; }));
    $("#marks").hidden = view !== "marks"; $("#looked").hidden = view !== "words"; $("#words").hidden = view === "marks" || !words;
    if (view === "marks") drawMarks(); else { if (words) learn.draw(view); if (view === "words") learn.looked(); }
  },
  start() {
    learn.start();
    $("#marks input").oninput = drawMarks;
    $("#marks-save").onclick = () => {
      const text = marks().map((h) => [h.text, h.note, from(h)].filter(Boolean).join("\n")).join("\n\n"), a = make("a", { href: URL.createObjectURL(new Blob([text + "\n"], { type: "text/plain" })), download: `marked-${state.today}.txt` });
      a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1e4);
    };
  },
};
