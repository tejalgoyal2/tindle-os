// Tags for books and series. One record each, "s:tag:<name>", holding what's in it: a book by its
// id, a whole series or folder as "=<its name>".
import { make } from "./app.js";
import { tagName } from "./rules.js";

const $ = (q, from = document) => from.querySelector(q);
const MOST = 500; // ids in one tag: a record has to stay small
let state, picked = null, renaming = false, adding = false, item = null;

export function tagsOf(book) {
  return [...book.s].filter(([k, v]) => k.startsWith("tag:") && !v.gone)
    .map(([k, v]) => ({ name: k.slice(4), ids: Array.isArray(v.ids) ? v.ids : [] })).sort((a, b) => a.name.localeCompare(b.name));
}
const find = (name) => tagsOf(state.book).find((t) => t.name.toLowerCase() === name.toLowerCase());
const save = (name, ids) => state.put("s:tag:" + name, { ids });
const drop = (name) => state.put("s:tag:" + name, { ids: [], gone: true });
const BAD = "A tag is 1 to 24 characters, without | or :.";

const chip = (text, on, pick, key) => { const b = make("button", { type: "button", textContent: text, onclick: pick }); b.dataset.f = key; if (on != null) b.setAttribute("aria-pressed", on); return b; };

// The filter on the Library page. Returns the ids to show, or null for everything.
function bar() {
  const all = tagsOf(state.book);
  if (picked && !all.some((t) => t.name === picked)) picked = null;
  const choose = (name) => () => { picked = name; adding = renaming = false; state.draw(); };
  $("#tag-picks").replaceChildren(chip("All", !picked, choose(null), "tag.all"), ...all.map((t) => chip(t.name, picked === t.name, choose(t.name), "tag=" + t.name)),
    chip("New tag", null, () => { adding = true; renaming = false; $("#tag-form").reset(); state.draw(); $("#tag-form input").focus(); }, "tag.new"));
  $("#tag-tools").hidden = !picked || renaming;
  $("#tag-form").hidden = !adding && !renaming;
  return picked && all.find((t) => t.name === picked).ids;
}

// The tags of one thing, in its window. `id` is null for something the Kindle doesn't have yet.
function row(id) {
  item = id;
  const at = $("#tags");
  at.hidden = false;
  $("form", at).hidden = !id; $(".picks", at).hidden = !id;
  $(".quiet", at).textContent = id ? "" : "You can tag it once it's on the Kindle.";
  if (!id) return;
  $(".picks", at).replaceChildren(...tagsOf(state.book).map((t) => {
    const on = t.ids.includes(id);
    return chip(t.name, on, () => put(t.name, id, !on), "has=" + t.name);
  }));
  $(".picks", at).hidden = !$(".picks", at).childElementCount;
}
function put(name, id, on) {
  const ids = (find(name)?.ids ?? []).filter((x) => x !== id);
  if (on && ids.length >= MOST) { $("#tags .problem").textContent = "That tag is full."; return; }
  save(name, on ? [...ids, id] : ids);
}

export const tags = {
  bar, row,
  none() { item = null; $("#tags").hidden = true; },
  clear() { $("#tags .problem").textContent = ""; $("#tags form").reset(); },
  get picked() { return picked; },
  start(s) {
    state = s;
    const form = $("#tag-form"), problem = $("#tag-bar .problem"), done = () => { adding = renaming = false; form.reset(); problem.textContent = ""; state.draw(); };
    $("button[type=button]", form).onclick = done;
    $("#tag-rename").onclick = () => { renaming = true; adding = false; problem.textContent = ""; state.draw(); $("input", form).value = picked; $("input", form).focus(); };
    $("#tag-delete").onclick = () => { if (confirm(`Delete the tag ${picked}? The things in it stay.`)) { const was = picked; picked = null; drop(was); } };
    form.onsubmit = (e) => {
      e.preventDefault();
      const name = tagName($("input", form).value), have = name && find(name), was = renaming && picked;
      if (!name) { problem.textContent = BAD; return; }
      if (was && have && have.name !== was) { problem.textContent = "There's already a tag with that name."; return; }
      adding = renaming = false; problem.textContent = ""; form.reset();
      if (was) { if (name !== was) { const { ids } = find(was); picked = name; save(name, ids); drop(was); } }
      else { picked = have?.name ?? name; if (!have) save(name, []); }
      state.draw();
    };
    $("#tags form").onsubmit = (e) => {
      e.preventDefault();
      const name = tagName($("#tags input").value), problem = $("#tags .problem");
      if (!name) { problem.textContent = BAD; return; }
      problem.textContent = "";
      $("#tags form").reset();
      if (item) put(find(name)?.name ?? name, item, true);
    };
  },
};
