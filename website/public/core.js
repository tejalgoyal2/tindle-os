// What every signed-in page stands on: your things, and keeping them the same here, on the website and on
// the Kindle. A change is kept in this browser until the website has it, so nothing gets lost on a train.
import { Book, iso, zone } from "./rules.js";

export const $ = (q, from = document) => from.querySelector(q);
export const make = (tag, props = {}, ...kids) => { const n = Object.assign(document.createElement(tag), props); n.append(...kids.flat().filter((k) => k != null && k !== false)); return n; };
export const ago = (ms) => { const m = Math.round((Date.now() - ms) / 6e4); return m < 1 ? "just now" : m < 60 ? `${m} min ago` : m < 1440 ? `${Math.round(m / 60)} h ago` : m < 2880 ? "yesterday" : `${Math.round(m / 1440)} days ago`; };
export const many = (n, one, more = one + "s") => `${n.toLocaleString("en")} ${Math.round(n) === 1 ? one : more}`;
export const size = (n) => (n >= 1e9 ? `${(n / 1e9).toFixed(1)}\u00a0GB` : n >= 1e6 ? `${Math.round(n / 1e6)}\u00a0MB` : `${Math.max(1, Math.round(n / 1e3))}\u00a0KB`);
export const time = (seconds) => { const m = Math.round(seconds / 60), h = Math.floor(m / 60); return h ? `${h} h${m % 60 ? ` ${m % 60} min` : ""}` : `${m} min`; };

const book = new Book(), KEEP = "waiting";
const read = () => { try { return JSON.parse(localStorage.getItem(KEEP)) ?? {}; } catch { return {}; } };
const waiting = new Map(Object.entries(read())); // changes the website doesn't have yet
let rev = 0, busy = null, again = false, asked = 0, stirred = 0, seen = "";

// `ready` once the website answered for the first time: until then nobody knows what's set to what, so there is
// nothing to press. `trouble` is why it doesn't answer now, `refused` what it wouldn't take.
export const state = {
  book, about: { books: [], pictures: [] }, today: iso(new Date()), ready: false, trouble: "", refused: 0,
  get unsent() { return waiting.size; }, draw: () => {}, out: () => {},
};

export async function api(path, method = "GET", body, signal) {
  const raw = body instanceof Blob;
  let r;
  try { r = await fetch("/api/" + path, { method, body: raw ? body : body && JSON.stringify(body), headers: raw || !body ? {} : { "content-type": "application/json" }, signal }); }
  catch (e) { if (e.name === "AbortError") throw e; throw Object.assign(new Error("Can't reach the website. Check your connection."), { away: true }); }
  const data = await r.json().catch(() => ({}));
  if (r.status === 401 && path !== "login") { state.out(); throw Object.assign(new Error("Sign in again."), { out: true }); }
  if (!r.ok) throw Object.assign(new Error(data.error ?? "Something went wrong on the website."), { status: r.status });
  return data;
}

// Another tab may be keeping changes too: only what this one knows about is touched.
function keep(done = []) {
  const all = read();
  for (const c of done) if (all[c.key] && all[c.key].at <= c.at) delete all[c.key];
  for (const [k, c] of waiting) if (!all[k] || all[k].at <= c.at) all[k] = c;
  try { localStorage.setItem(KEEP, JSON.stringify(all)); } catch {}
}
addEventListener("storage", (e) => { if (e.key === KEEP && e.newValue) { book.take(Object.values(read())); state.draw(); } });

export function took(r) {
  if (r.changes) { rev = r.rev; book.take(r.changes); }
  const { changes: _, rev: __, refused: ___, ...rest } = r;
  Object.assign(state.about, rest);
}
// Is there anything new to see? The pages are only made again when there is.
const changed = () => { const now = [rev, state.trouble, state.refused, waiting.size, state.today, JSON.stringify(state.about)].join("|"), yes = now !== seen; seen = now; return yes; };

export function sync() {
  if (busy) { again = true; return busy; }
  const sent = [...waiting.values()];
  return (busy = api("sync", "POST", { since: rev, zone: zone(), changes: sent })
    .then((r) => {
      for (const c of sent) if (waiting.get(c.key) === c) waiting.delete(c.key);
      keep(sent); took(r); state.ready = true; state.trouble = "";
      if (r.refused?.length) state.refused = r.refused.length;
    }, (e) => { if (!e.out) state.trouble = e.message; })
    .finally(() => {
      busy = null; asked = Date.now();
      if (changed()) state.draw(); else state.draw("time");
      if (again) { again = false; sync(); }
    }));
}

// A change is always newer than what it changes, also when the Kindle's clock runs ahead of this one. `fields`
// says what was touched in a setting or a book, so the website can put it together with what the Kindle touched.
export function putAll(list) {
  const made = list.map(([key, data, fields]) => {
    const at = Math.max(Math.floor(Date.now() / 1000), (book[key[0]]?.get(key.slice(2))?.at ?? 0) + 1), before = waiting.get(key);
    const all = fields && (!before || before.fields) ? [...new Set([...(before?.fields ?? []), ...fields])] : undefined;
    return { key, at, data: { ...data, at }, ...(all ? { fields: all } : {}) };
  });
  for (const c of made) waiting.set(c.key, c);
  keep(); book.take(made); stirred = Date.now(); state.refused = 0; state.draw(); sync();
}
export const put = (key, data, fields) => putAll([[key, data, fields]]);
// One setting, as it is now without its date, and a change to it.
export const plain = (name) => { const { at: _, ...s } = book.s.get(name) ?? {}; return s; };
export const change = (name, patch) => put("s:" + name, { ...plain(name), ...patch }, Object.keys(patch));
// What the Kindle says about a book, with a change to it.
export const inBook = (b, patch) => { const { at: _, ...was } = book.b.get(b.id) ?? {}; return ["b:" + b.id, { ...was, ...patch }, Object.keys(patch)]; };

export function start() {
  if (waiting.size) book.take([...waiting.values()]);
  return sync();
}
// Once a minute, and every fifteen seconds for a while after you sent something or took something away.
export function wake() {
  if (document.hidden) return;
  const now = iso(new Date());
  if (now !== state.today) { const was = state.today; state.today = now; state.turned?.(was); }
  return sync();
}
const quick = () => Date.now() - stirred < 4 * 6e4;
export const stir = () => { stirred = Date.now(); };
setInterval(() => { if ((state.ready || state.trouble) && Date.now() - asked >= (quick() || !state.ready ? 14000 : 59000)) wake(); }, 3000);
document.addEventListener("visibilitychange", () => { if (state.ready || state.trouble) wake(); });
addEventListener("online", () => wake());

// Signing out leaves nothing of yours in this browser.
export async function leave(path) {
  if (waiting.size) await sync();
  if (waiting.size && !confirm("Some changes haven't been sent yet and would be lost. Sign out anyway?")) return;
  await api(path, "POST", {}); localStorage.clear(); location.reload();
}
