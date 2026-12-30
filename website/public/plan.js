// To-dos: a day and what's on it, a month to pick the day from, and a year of every habit.
import { $, make, many, put, state } from "./core.js";
import { date, due, iso, shift, understand } from "./rules.js";
import { action } from "./parts.js";

const { book } = state;
const say = (d, how) => d.toLocaleDateString("en", how), long = (day) => say(date(day), { weekday: "long", month: "long", day: "numeric" });
const WEEK = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"], ALL = "1234567";
let picked = state.today, month = picked.slice(0, 7), editing = null;

const evening = (time) => { const h24 = book.s.get("clock")?.h24 !== false, [h, m] = time.split(":"); return h24 ? time : `${h % 12 || 12}:${m} ${h < 12 ? "AM" : "PM"}`; };
// What a sentence was heard as.
export const heard = (h) => (!h.text ? "" : `${h.text}, ${h.kind === "habit" ? (h.on && h.on !== ALL ? "every " + [...h.on].map((n) => WEEK[n]).join(", ") : "every day") : h.day === state.today ? "today" : h.day === shift(state.today, 1) ? "tomorrow" : long(h.day)}${h.time ? " at " + evening(h.time) : ""}`);
export function add(h) {
  const id = "s" + Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36);
  put("t:" + id, { id, ...h });
  return h;
}
// And the other way around: a thing as the sentence you'd type for it.
const sentence = (t) => [t.text, t.kind === "habit" && (t.on ? "every " + [...t.on].map((n) => WEEK[n].toLowerCase()).join(" ") : "every day"), t.time].filter(Boolean).join(" ");

function edit(t) {
  const field = make("input", { value: sentence(t), ariaLabel: `Change ${t.text}`, maxLength: 300, autocomplete: "off" }), quit = () => { editing = null; state.draw(); };
  field.dataset.f = "edit";
  const form = make("form", { onsubmit: (e) => {
    e.preventDefault();
    const h = understand(field.value, state.today, t.day), { id, at: _, ...was } = t;
    editing = null;
    if (!h.text || field.value === sentence(t)) return state.draw();
    put("t:" + id, { ...was, id, text: h.text, kind: h.kind, time: h.time, on: h.on, auto: h.auto, day: h.kind === "habit" ? (was.kind === "habit" ? was.day : state.today) : h.day });
  }, onkeydown: (e) => { if (e.key === "Escape") quit(); } }, field, make("button", { textContent: "Save" }), action("Cancel", quit, "edit.cancel"));
  return make("li", { className: "editing" }, form);
}

function item(t, day, small) {
  if (t.kind === "event") return make("li", { className: "event" }, make("span", { className: "what", textContent: t.text }), make("small", { textContent: t.time ? evening(t.time) : "All day" }));
  if (editing === t.id && !small) return edit(t);
  const done = book.isDone(t.id, day), streak = t.kind === "habit" ? book.streak(t.id, day) : 0, late = t.kind !== "habit" && !done && t.day < state.today;
  const tick = (e) => put(`m:${t.id}|${t.kind === "habit" || e.target.checked ? day : book.doneOn.get(t.id) ?? day}`, { done: e.target.checked });
  const box = make("input", { type: "checkbox", checked: done, disabled: day > state.today, onchange: tick }); box.dataset.f = "tick." + t.id;
  const says = streak > 1 ? `${streak} in a row` : t.time ? evening(t.time) : late ? `since ${say(date(t.day), { month: "short", day: "numeric" })}` : t.auto ? "ticks itself" : "";
  return make("li", {}, make("label", { className: done ? "done" : "" }, box, make("span", { className: "what", textContent: t.text })), make("small", { textContent: says }), small ? null : make("span", { className: "do" },
    action("Edit", () => { editing = t.id; state.draw(); const f = $("#day-list .editing input"); f?.focus(); f?.select(); }, "edit." + t.id, `Change ${t.text}`),
    action("Remove", () => {
      if (t.kind === "habit" && !confirm(`Remove the habit ${t.text}? Its year goes with it.`)) return;
      const { at: _, ...rest } = t; put("t:" + t.id, { ...rest, gone: state.today }); $("#add input").focus({ preventScroll: true });
    }, "gone." + t.id, `Remove ${t.text}`)));
}
// The list of a day. `most` is for where there's only room for a few.
export function dayList(day, most) {
  const all = book.list(day, state.today), shown = most ? all.slice(0, most) : all;
  return [...shown.map((t) => item(t, day, !!most)), ...(all.length > shown.length ? [make("li", { className: "quiet" }, make("a", { href: "#todos", textContent: `${all.length - shown.length} more` }))] : [])];
}

// A plain month, for picking a day. A dot means something is still to do there.
function drawMonth() {
  const { today } = state, [y, m] = month.split("-").map(Number), first = new Date(y, m - 1, 1, 12).getDay(), days = new Date(y, m, 0).getDate();
  $("#cal h2").textContent = say(date(month + "-01"), { month: "long", year: "numeric" });
  const out = Array.from({ length: 7 }, (_, i) => { const d = new Date(2023, 0, i + 1); return make("abbr", { textContent: say(d, { weekday: "narrow" }), title: say(d, { weekday: "long" }) }); });
  for (let i = 0; i < first; i++) out.push(make("span"));
  for (let d = 1; d <= days; d++) {
    const day = `${month}-${String(d).padStart(2, "0")}`, open = book.list(day, today).filter((t) => t.kind !== "habit" && (t.kind === "event" || !book.isDone(t.id, day))).length;
    const b = make("button", { type: "button", textContent: d, className: open ? "busy" : "", onclick: () => { picked = day; editing = null; state.draw(); } });
    b.setAttribute("aria-label", long(day) + (open ? `, ${open} to do` : "")); b.setAttribute("aria-pressed", day === picked); b.dataset.f = "day." + day;
    if (day === today) b.setAttribute("aria-current", "date");
    out.push(b);
  }
  $("#month").replaceChildren(...out);
}
const turn = (n) => () => { const [y, m] = month.split("-").map(Number); month = iso(new Date(y, m - 1 + n, 1, 12)).slice(0, 7); state.draw(); };

function year(shade) {
  const NS = "http://www.w3.org/2000/svg", svg = document.createElementNS(NS, "svg"), { today } = state;
  // A phone shows half a year, so the squares stay big enough to see.
  const weeks = matchMedia("(max-width: 40rem)").matches ? 26 : 52;
  svg.setAttribute("viewBox", `0 0 ${(weeks + 1) * 20 - 4} 136`); svg.setAttribute("aria-hidden", "true");
  let day = shift(today, -(weeks * 7 + date(today).getDay()));
  for (let i = 0; day <= today; i++, day = shift(day, 1)) {
    const s = shade(day), r = document.createElementNS(NS, "rect"), off = s == null ? 6 : 0; // a dot: not asked for that day
    for (const [k, v] of Object.entries({ x: Math.floor(i / 7) * 20 + off, y: (i % 7) * 20 + off, width: 16 - 2 * off, height: 16 - 2 * off, rx: off ? 2 : 3 })) r.setAttribute(k, v);
    r.style.fill = s ? "var(--accent)" : "var(--off)"; if (s) r.style.opacity = s;
    svg.append(r);
  }
  return svg;
}
function drawHabits() {
  const { today } = state, all = book.habits(), row = (name, note, shade) => make("div", { className: "year" }, make("p", {}, name, make("small", { textContent: note })), year(shade));
  const y = today.slice(0, 4), read = [...book.r].filter(([d, r]) => d.startsWith(y) && r.seconds >= 60), hours = Math.round(read.reduce((n, [, r]) => n + r.seconds, 0) / 3600);
  const focus = [...book.f].filter(([d, f]) => d.startsWith(y) && f.seconds > 0);
  const deep = (m) => (m < 1 ? 0 : m < 10 ? 0.3 : m < 25 ? 0.5 : m < 50 ? 0.75 : 1);
  $("#habits").replaceChildren(row("Reading", `${many(read.length, "day")}, ${many(hours, "hour")} in ${y}`, (d) => deep((book.r.get(d)?.seconds ?? 0) / 60)),
    ...(focus.length ? [row("Focus", `${many(Math.round(focus.reduce((n, [, f]) => n + f.seconds, 0) / 3600), "hour")} in ${y}`, (d) => deep((book.f.get(d)?.seconds ?? 0) / 60))] : []),
    ...all.map((t) => row(t.text, `${book.streak(t.id, today)} in a row`, (d) => (book.isDone(t.id, d) ? 1 : due(t, d) ? 0 : null))),
    make("p", { className: "quiet", textContent: "Type “every day” or “every mon wed fri” to start a habit. Ones with reading, puzzle, sudoku or words in the name tick themselves on the Kindle." }));
}

export const plan = {
  draw(habits) {
    if (editing && !book.list(picked, state.today).some((t) => t.id === editing)) editing = null;
    const typed = editing && $("#day-list .editing input")?.value;
    $("#day h1").textContent = picked === state.today ? "Today" : picked === shift(state.today, 1) ? "Tomorrow" : long(picked);
    const list = dayList(picked);
    $("#day-list").replaceChildren(...(list.length ? list : [make("li", { className: "quiet", textContent: "Nothing planned." })]));
    if (typed) $("#day-list .editing input").value = typed; // whatever arrived meanwhile leaves your typing alone
    drawMonth();
    $("#habits").hidden = !habits; if (habits) drawHabits();
  },
  turned(was) { if (picked === was) { picked = state.today; month = picked.slice(0, 7); } },
  start() {
    const hear = () => understand($("#add input").value, state.today, picked < state.today ? state.today : picked);
    $("#add").oninput = () => { $("#heard").textContent = heard(hear()); };
    $("#add").onsubmit = (e) => {
      e.preventDefault();
      const h = hear();
      if (!h.text) return;
      $("#add").reset(); $("#heard").textContent = "";
      if (h.kind === "todo") { picked = h.day; month = h.day.slice(0, 7); }
      add(h);
    };
    $("#steps .i-left").onclick = turn(-1); $("#steps .i-right").onclick = turn(1);
  },
};
