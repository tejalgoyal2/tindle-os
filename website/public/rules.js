// The same rules the Kindle follows (tindle/store.lua), plus reading a typed sentence.
const pad = (n) => String(n).padStart(2, "0");
export const iso = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
// Your time zone, and when it changes in the next year or so: the Kindle and the calendar go by this, because
// your browser is told when a country changes its mind about summer time, and they aren't.
export function zone(now = Date.now()) {
  const ahead = (ms) => -new Date(ms).getTimezoneOffset(), from = now - 40 * 864e5, turns = [[Math.floor(from / 1000), ahead(from)]];
  for (let day = 1; day <= 440; day++) {
    let low = from + (day - 1) * 864e5, high = from + day * 864e5;
    if (ahead(low) === ahead(high)) continue;
    while (high - low > 1000) { const mid = Math.floor((low + high) / 2); if (ahead(mid) === ahead(low)) low = mid; else high = mid; }
    turns.push([Math.round(high / 1000), ahead(high)]);
  }
  return { name: Intl.DateTimeFormat().resolvedOptions().timeZone, turns };
}
export const date = (day) => { const [y, m, d] = day.split("-").map(Number); return new Date(y, m - 1, d, 12); };
export const shift = (day, n) => { const d = date(day); d.setDate(d.getDate() + n); return iso(d); };
export const weekday = (day) => date(day).getDay() + 1; // 1 = Sunday, as on the Kindle

export const guessAuto = (text) =>
  /\bread(ing)?\b/i.test(text) ? "read" : /\bsudoku\b/i.test(text) ? "sudoku" : /\bpuzzles?\b/i.test(text) ? "puzzle" : /\bwords?\b|\bvocab/i.test(text) ? "words" : undefined;

export const due = (t, day) =>
  t.kind === "habit" && t.day <= day && !(t.gone && t.gone <= day) && (!t.on || t.on.includes(weekday(day)));

export class Book {
  constructor() { for (const k of "tmehwrbsf") this[k] = new Map(); this.index(); }
  take(changes) {
    for (const c of changes) {
      const where = this[c.key[0]], id = c.key.slice(2);
      if (where && !(where.get(id)?.at > c.at)) where.set(id, { ...c.data, at: c.at });
    }
    this.index();
  }
  index() {
    this.doneOn = new Map(); this.count = new Map();
    for (const [key, m] of this.m) {
      if (!m.done) continue;
      const cut = key.lastIndexOf("|"), id = key.slice(0, cut), day = key.slice(cut + 1), t = this.t.get(id);
      if (!t || (t.gone && t.kind !== "habit")) continue;
      this.count.set(day, (this.count.get(day) ?? 0) + 1);
      if (t.kind !== "habit") this.doneOn.set(id, day);
    }
  }
  isDone(id, day) { return this.t.get(id)?.kind === "habit" ? !!this.m.get(id + "|" + day)?.done : this.doneOn.has(id); }
  list(day, today) {
    const out = [];
    for (const e of this.e.values()) if (e.day === day && !e.gone) out.push({ ...e, kind: "event" });
    for (const [id, t] of this.t) {
      const on = this.doneOn.get(id);
      const show = t.kind === "habit" ? due(t, day) : t.gone ? false : on ? on === day : (t.day === day && day >= today) || (day === today && t.day < today);
      if (show) out.push({ ...t, id });
    }
    const order = { event: 1, todo: 2, habit: 3 };
    const when = (t) => t.time ?? "~"; // letter by letter, as Lua does it: in a dictionary "~" comes before the digits
    return out.sort((a, b) => order[a.kind] - order[b.kind] || (when(a) < when(b) ? -1 : when(a) > when(b) ? 1 : a.at - b.at));
  }
  streak(id, today) {
    const t = this.t.get(id);
    let n = 0, d = this.isDone(id, today) ? today : shift(today, -1);
    for (; d >= t.day; d = shift(d, -1)) { if (this.isDone(id, d)) n++; else if (due(t, d)) break; }
    return n;
  }
  habits() { return [...this.t].filter(([, t]) => t.kind === "habit" && !t.gone).map(([id, t]) => ({ ...t, id })).sort((a, b) => a.at - b.at); }
}

const DAYS = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];
const MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
const WD = "(sun|mon|tue|wed|thu|fri|sat)(?:s|nes|rs|ur|urs)?(?:days?)?";

// "dentist mon 10:30" -> { text: "dentist", day, time }. `day` is where it goes if none is named.
export function understand(input, today, day = today) {
  let s = ` ${input.trim()} `, on, time, kind = "todo", when;
  const take = (re, fn) => { const m = s.match(re); if (m && fn(m) !== false) s = s.replace(m[0], " "); return !!m; };

  take(/\s(?:every ?day|daily)\s/i, () => { kind = "habit"; }) ||
  take(/\severy (weekday|weekend)s?\s/i, (m) => { kind = "habit"; on = /day/i.test(m[1]) ? "23456" : "17"; }) ||
  take(new RegExp(`\\severy ((?:${WD}(?:,? and |, ?| ))+)`, "i"), (m) => {
    kind = "habit";
    on = [...new Set([...m[1].matchAll(/\b(sun|mon|tue|wed|thu|fri|sat)/gi)].map((x) => DAYS.indexOf(x[1].toLowerCase()) + 1))].sort().join("");
  });

  const clock = (h, m, half) => {
    h = Number(h);
    if (/p/i.test(half ?? "") && h < 12) h += 12;
    if (/a/i.test(half ?? "") && h === 12) h = 0;
    if (h > 23 || Number(m ?? 0) > 59) return false;
    time = `${pad(h)}:${m ?? "00"}`;
  };
  take(/\s(?:at )?(\d{1,2}):(\d\d) ?([ap]m)?\s/i, (m) => clock(m[1], m[2], m[3])) ||
  take(/\s(?:at )?(\d{1,2}) ?([ap]m)\s/i, (m) => clock(m[1], undefined, m[2])) ||
  take(/\sat noon\s/i, () => { time = "12:00"; });

  if (kind === "todo") {
    const next = (name) => { const n = (DAYS.indexOf(name.toLowerCase()) + 1 - weekday(today) + 7) % 7; when = shift(today, n || 7); };
    const named = (d, m) => {
      const y = Number(today.slice(0, 4)), mm = MONTHS.indexOf(m.toLowerCase().slice(0, 3)) + 1;
      const days = (year) => new Date(year, mm, 0).getDate();
      if (d < 1 || d > Math.max(days(y), days(y + 1))) return false;
      when = `${y}-${pad(mm)}-${pad(d)}`;
      if (when < today || d > days(y)) when = `${y + 1}-${pad(mm)}-${pad(d)}`;
    };
    const MO = "(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sep(?:t|tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)";
    take(/\s(?:on )?(\d{4}-\d\d-\d\d)\s/, (m) => { if (iso(date(m[1])) !== m[1]) return false; when = m[1]; }) ||
    take(/\stoday\s/i, () => { when = today; }) ||
    take(/\s(?:tomorrow|tmrw?|tmr)\s/i, () => { when = shift(today, 1); }) ||
    take(/\sin (\d{1,2}|a) (day|week)s?\s/i, (m) => { when = shift(today, (m[1] === "a" ? 1 : Number(m[1])) * (/week/i.test(m[2]) ? 7 : 1)); }) ||
    take(new RegExp(`\\s(?:on )?${MO} (\\d{1,2})(?:st|nd|rd|th)?\\s`, "i"), (m) => named(Number(m[2]), m[1])) ||
    take(new RegExp(`\\s(?:on )?(\\d{1,2})(?:st|nd|rd|th)? ${MO}\\s`, "i"), (m) => named(Number(m[1]), m[2])) ||
    // Short names only count where a date would go, so "buy sun cream" stays whole.
    take(new RegExp(`\\s(?:on|next|this|by) ${WD}\\s`, "i"), (m) => next(m[1])) ||
    take(/\s(sun|mon|tues|wednes|thurs|fri|satur)day\s/i, (m) => next(m[1].slice(0, 3))) ||
    take(new RegExp(`\\s${WD}\\s*$`, "i"), (m) => next(m[1]));
  }
  const text = s.replace(/\s+/g, " ").replace(/\s+(on|at)$/i, "").trim();
  return { text, kind, day: kind === "habit" ? today : when ?? day, time, on, auto: kind === "habit" ? guessAuto(text) : undefined };
}

// Where each extra is on the Kindle. The bar has room for three: past that, the later ones are under More.
const EXTRAS = { habits: "bar", words: "bar", puzzles: "bar", focus: "more", music: "off", claude: "off" };
export function featuresOf(book) {
  const rec = book.s.get("features") ?? {}, out = {};
  let bar = 0;
  for (const [id, otherwise] of Object.entries(EXTRAS)) {
    const set = rec[id] ?? (id === "puzzles" ? rec.sudoku : undefined), v = ["bar", "more", "off"].includes(set) ? set : otherwise;
    out[id] = v === "bar" && ++bar > 3 ? "more" : v;
  }
  return out;
}
// A tag's name: 1 to 24 characters, no "|" or ":". Null when it won't do.
export function tagName(text) { const n = text.trim().replace(/\s+/g, " "); return n && n.length <= 24 && !/[|:]/.test(n) ? n : null; }
