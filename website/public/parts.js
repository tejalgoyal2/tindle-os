// The pieces the settings are made of. Every one is a line: what it's called on the left, what it's set to on
// the right. `key` keeps the keyboard's place when a line is made again.
import { make } from "./core.js";

const line = (title, note, control, className = "") => make("div", { className: "line " + className }, make("span", {}, title, note ? make("small", { textContent: note }) : null), control);

// A few choices next to each other, one pressed.
export function picks(title, choices, now, pick, key, note) {
  const row = make("div", { className: "picks" }, choices.map(([text, v]) => {
    const b = make("button", { type: "button", textContent: text, onclick: () => { if (v !== now) pick(v); } });
    b.dataset.f = `${key}.${v}`; b.setAttribute("aria-pressed", v === now);
    return b;
  }));
  row.setAttribute("role", "group"); row.setAttribute("aria-label", title);
  return line(title, note, row, "wide");
}

// Many choices, or ones you rarely touch.
export function pull(title, choices, now, pick, key, note) {
  const list = make("select", { ariaLabel: title, onchange: (e) => pick(choices[e.target.selectedIndex][1]) }, choices.map(([text, v]) => make("option", { textContent: text, selected: v === now })));
  list.dataset.f = key;
  if (!choices.some(([, v]) => v === now)) list.selectedIndex = -1;
  return line(title, note, list);
}

// On or off.
export function flip(title, on, set, key, note) {
  const box = make("input", { type: "checkbox", className: "switch", checked: on, ariaLabel: title, onchange: (e) => set(e.target.checked) });
  box.setAttribute("role", "switch"); box.dataset.f = key;
  const l = line(title, note, box), out = make("label", { className: l.className }, ...l.childNodes);
  return out;
}

export const says = (title, value, note) => line(title, note, make("b", { textContent: value }));
export const action = (textContent, onclick, key, label) => { const b = make("button", { type: "button", className: "plain", textContent, onclick }); b.dataset.f = key; if (label) b.setAttribute("aria-label", label); return b; };

// A press that asks the website for something: it can't be pressed twice, and what goes wrong is said next to it.
export const asks = (b, problem, job) => {
  b.onclick = async () => {
    b.disabled = true; problem.textContent = "";
    try { await job(); } catch (e) { problem.textContent = e.message; }
    b.disabled = false;
  };
};
