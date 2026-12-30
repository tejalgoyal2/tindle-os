// What translated Lua runs on: tables, several values at once, text patterns, dates. Strings are
// bytes, one character each; bytes() and text() go back and forth.
const { floor } = Math;

export class Multi { constructor(v) { this.v = v; } }
export const all = (x) => (x instanceof Multi ? x.v : [x]);
export const first = (x) => (x instanceof Multi ? x.v[0] : x);
export const ret = (more) => (more.length === 1 ? more[0] : new Multi(more));
export const is = (x) => x !== undefined && x !== false;

export class Table {
  constructor(flat, named) {
    this.a = flat ?? []; this.h = null; this.m = undefined;
    while (this.a.length && this.a[this.a.length - 1] === undefined) this.a.pop();
    if (named) for (const [k, v] of named) this.put(k, v);
  }
  raw(k) {
    if (typeof k === "number") { const v = this.a[k - 1]; if (v !== undefined) return v; }
    return this.h === null ? undefined : this.h.get(k);
  }
  put(k, v) {
    if (typeof k === "number") {
      const a = this.a, n = a.length;
      if (k >= 1 && k <= n && k === floor(k)) {
        a[k - 1] = v;
        if (v === undefined && k === n) do a.pop(); while (a.length && a[a.length - 1] === undefined);
        return;
      }
      if (k === n + 1) {
        if (v === undefined) { this.h?.delete(k); return; }
        a.push(v);
        if (this.h !== null) { this.h.delete(k); for (let next; (next = this.h.get(a.length + 1)) !== undefined;) { this.h.delete(a.length + 1); a.push(next); } }
        return;
      }
    }
    if (k === undefined) throw new LuaError("a table can't have nothing as a key");
    if (v === undefined) this.h?.delete(k); else (this.h ??= new Map()).set(k, v);
  }
}
// Things made here rather than in Lua. Their functions take `self` first, like Lua's do.
export class Host { constructor(o) { if (o) Object.assign(this, o); } }
// A place in memory, as LuaJIT's ffi has them.
export class Ptr { constructor(a, o = 0) { this.a = a; this.o = o; } at(k) { return this.a[this.o + k]; } }

export class LuaError extends Error { constructor(v) { super(typeof v === "string" ? text(v) : String(v)); this.v = v; } }
const oops = (e) => (e instanceof LuaError ? e.v : bytes(String(e?.stack ?? e)));

export const type = (x) => x === undefined ? "nil" : typeof x === "boolean" ? "boolean" : typeof x === "number" ? "number" : typeof x === "string" ? "string" : typeof x === "function" ? "function" : x instanceof Ptr ? "cdata" : "table";

export function get(t, k) {
  if (t instanceof Table) {
    const v = t.raw(k);
    if (v !== undefined || t.m === undefined) return v;
    const up = t.m.raw("__index");
    return up === undefined ? undefined : typeof up === "function" ? first(up(t, k)) : get(up, k);
  }
  if (t instanceof Ptr) return t.at(k);
  if (t instanceof Host) return t[k];
  if (typeof t === "string") return string[k];
  throw new LuaError(`attempt to index a ${type(t)} value (field '${k}')`);
}
export function set(t, k, v) {
  if (t instanceof Ptr) { if (t.write) t.write(k, v); else t.a[t.o + k] = v; } else if (t instanceof Table) t.put(k, v); else if (t instanceof Host) t[k] = v;
  else throw new LuaError(`attempt to index a ${type(t)} value (field '${k}')`);
}
export function fn(t, k) {
  const f = get(t, k);
  if (typeof f !== "function") throw new LuaError(`attempt to call method '${k}' (a ${type(f)} value)`);
  return f;
}
export const add = (a, b) => (typeof a === "number" && typeof b === "number" ? a + b : a instanceof Ptr ? new Ptr(a.a, a.o + b) : num(a) + num(b));
const num = (x) => { const n = G.tonumber(x); if (n === undefined) throw new LuaError(`attempt to perform arithmetic on a ${type(x)} value`); return n; };
export const mod = (a, b) => { const r = a % b; return r !== 0 && r < 0 !== b < 0 ? r + b : r; };
export const pow = (a, b) => a ** b;
export const len = (x) => { if (typeof x === "string") return x.length; if (x instanceof Table) return x.a.length; throw new LuaError(`attempt to get length of a ${type(x)} value`); };
const digits = (n) => (Number.isInteger(n) && Math.abs(n) < 1e15 ? String(n) : n === Infinity ? "inf" : n === -Infinity ? "-inf" : n !== n ? "nan" : String(Number(n.toPrecision(14))));
export const str = (x) => { if (typeof x === "string") return x; if (typeof x === "number") return digits(x); throw new LuaError(`attempt to concatenate a ${type(x)} value`); };

// Every key a table has now; what's removed on the way is skipped by the loop itself.
export function* keys(t) {
  if (!(t instanceof Table)) throw new LuaError(`bad argument to 'pairs' (table expected, got ${type(t)})`);
  for (let i = 1; i <= t.a.length; i++) yield [i, t];
  if (t.h !== null) for (const k of [...t.h.keys()]) yield [k, t];
}
export function walk([f, s, c]) { return () => { const r = all(f(s, c)); if (r[0] === undefined) return undefined; c = r[0]; return r; }; }

const encoder = new TextEncoder(), decoder = new TextDecoder();
export const latin = (a) => { let s = ""; for (let i = 0; i < a.length; i += 8192) s += String.fromCharCode.apply(null, a.subarray(i, i + 8192)); return s; };
export const raw = (s) => { const a = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) a[i] = s.charCodeAt(i); return a; };
export const bytes = (s) => (/^[\x00-\x7f]*$/.test(s) ? s : latin(encoder.encode(s)));
export const text = (s) => (/^[\x00-\x7f]*$/.test(s) ? s : decoder.decode(raw(s)));

// Text patterns -----------------------------------------------------------------------------
const kinds = { a: /[A-Za-z]/, d: /\d/, l: /[a-z]/, s: /[ \t-\r]/, u: /[A-Z]/, w: /[A-Za-z0-9]/, x: /[\da-fA-F]/, p: /[!-/:-@[-`{-~]/, c: /[\x00-\x1f\x7f]/, z: /\0/ };
const inKind = (c, k) => { const low = k.toLowerCase(), re = kinds[low]; return re ? re.test(c) !== (k !== low) : c === k; };
const endOf = (p, i) => { // where one item of a pattern ends
  if (p[i] === "%") return i + 2;
  if (p[i] !== "[") return i + 1;
  let j = i + 1; if (p[j] === "^") j++;
  do { if (p[j] === "%") j++; j++; } while (p[j] !== "]" && j < p.length);
  return j + 1;
};
function fits(c, p, i, end) {
  if (c === undefined) return false;
  if (p[i] === ".") return true;
  if (p[i] === "%") return inKind(c, p[i + 1]);
  if (p[i] !== "[") return p[i] === c;
  let j = i + 1, yes = true;
  if (p[j] === "^") { yes = false; j++; }
  for (; j < end - 1; j++) {
    if (p[j] === "%") { if (inKind(c, p[++j])) return yes; }
    else if (p[j + 1] === "-" && j + 2 < end - 1) { if (c >= p[j] && c <= p[j + 2]) return yes; j += 2; }
    else if (p[j] === c) return yes;
  }
  return !yes;
}
function match(s, at, p, i, caps) {
  for (;;) {
    if (i >= p.length) return at;
    if (p[i] === "(") {
      const spot = p[i + 1] === ")";
      caps.push([at, spot ? "here" : null]);
      const end = match(s, at, p, i + (spot ? 2 : 1), caps);
      if (end === -1) caps.pop();
      return end;
    }
    if (p[i] === ")") {
      const open = caps.findLast((c) => c[1] === null);
      open[1] = at;
      const end = match(s, at, p, i + 1, caps);
      if (end === -1) open[1] = null;
      return end;
    }
    if (p[i] === "$" && i === p.length - 1) return at === s.length ? at : -1;
    if (p[i] === "%" && p[i + 1] === "b") {
      if (s[at] !== p[i + 2]) return -1;
      let deep = 1, j = at + 1;
      for (; j < s.length && deep; j++) if (s[j] === p[i + 3]) deep--; else if (s[j] === p[i + 2]) deep++;
      if (deep) return -1;
      at = j; i += 4; continue;
    }
    const end = endOf(p, i), more = p[end];
    if (more === "?") {
      if (fits(s[at], p, i, end)) { const r = match(s, at + 1, p, end + 1, caps); if (r !== -1) return r; }
      i = end + 1; continue;
    }
    if (more === "*" || more === "+") {
      let n = 0; while (fits(s[at + n], p, i, end)) n++;
      for (const least = more === "+" ? 1 : 0; n >= least; n--) { const r = match(s, at + n, p, end + 1, caps); if (r !== -1) return r; }
      return -1;
    }
    if (more === "-") {
      for (;;) { const r = match(s, at, p, end + 1, caps); if (r !== -1) return r; if (!fits(s[at], p, i, end)) return -1; at++; }
    }
    if (!fits(s[at], p, i, end)) return -1;
    at++; i = end;
  }
}
const got = (s, from, to, caps, whole) => (caps.length ? caps.map(([a, b]) => (b === "here" ? a + 1 : s.slice(a, b))) : whole ? [s.slice(from, to)] : []);
function seek(s, p, at) {
  const tied = p[0] === "^";
  for (let i = at; i <= s.length; i++) { const caps = [], end = match(s, i, p, tied ? 1 : 0, caps); if (end !== -1) return { from: i, to: end, caps }; if (tied) break; }
  return null;
}
const start = (s, i = 1) => Math.max(0, i < 0 ? s.length + i : i - 1);

export const string = {
  byte: (s, i = 1, j = i) => { const out = []; for (let k = i; k <= j; k++) if (k <= s.length) out.push(s.charCodeAt(k - 1)); return out.length === 1 ? out[0] : new Multi(out); },
  char: (...c) => String.fromCharCode(...c),
  sub: (s, i, j = -1) => { s = str(s); const a = Math.max(1, i < 0 ? s.length + i + 1 : i), b = Math.min(s.length, j < 0 ? s.length + j + 1 : j); return a > b ? "" : s.slice(a - 1, b); },
  len: (s) => s.length, rep: (s, n) => s.repeat(Math.max(0, n)), reverse: (s) => [...s].reverse().join(""),
  upper: (s) => s.replace(/[a-z]+/g, (x) => x.toUpperCase()), lower: (s) => s.replace(/[A-Z]+/g, (x) => x.toLowerCase()),
  find: (s, p, i, plain) => {
    if (is(plain)) { const at = s.indexOf(p, start(s, i)); return at < 0 ? undefined : new Multi([at + 1, at + p.length]); }
    const m = seek(s, p, start(s, i));
    return m ? new Multi([m.from + 1, m.to, ...got(s, m.from, m.to, m.caps)]) : undefined;
  },
  match: (s, p, i) => { s = str(s); const m = seek(s, p, start(s, i)); return m ? ret(got(s, m.from, m.to, m.caps, true)) : undefined; },
  gmatch: (s, p) => { let at = 0; return () => { const m = at <= s.length ? seek(s, p, at) : null; if (!m) { at = s.length + 1; return undefined; } at = m.to === m.from ? m.to + 1 : m.to; return ret(got(s, m.from, m.to, m.caps, true)); }; },
  gsub: (s, p, to, most = Infinity) => {
    s = str(s);
    let out = "", at = 0, n = 0;
    const tied = p[0] === "^";
    while (n < most) {
      const caps = [], end = match(s, at, p, tied ? 1 : 0, caps);
      if (end !== -1) {
        n++;
        const whole = s.slice(at, end), c = got(s, at, end, caps, true);
        const v = typeof to === "function" ? first(to(...c)) : to instanceof Table ? get(to, c[0]) : str(to).replace(/%(.)/gs, (_, d) => (d === "0" ? whole : /\d/.test(d) ? str(c[d - 1]) : d));
        out += is(v) ? str(v) : whole;
      }
      if (end !== -1 && end > at) at = end; else if (at < s.length) out += s[at++]; else break;
      if (tied) break;
    }
    return new Multi([out + s.slice(at), n]);
  },
  format: (f, ...a) => {
    let i = 0;
    return f.replace(/%([-+ 0#]*)(\d*)(?:\.(\d+))?([a-zA-Z%])/g, (_, flags, wide, exact, how) => {
      if (how === "%") return "%";
      const v = a[i++], n = Number(v);
      let s = how === "s" ? G.tostring(v) : how === "d" || how === "i" ? String(Math.trunc(n)) : how === "x" ? floor(n).toString(16) : how === "X" ? floor(n).toString(16).toUpperCase() : how === "f" ? n.toFixed(exact ?? 6)
        : how === "g" ? String(Number(n.toPrecision(exact ?? 6))) : how === "c" ? String.fromCharCode(n) : how === "q" ? JSON.stringify(v) : fail(`format %${how}`);
      if (how === "s" && exact) s = s.slice(0, exact);
      const zero = flags.includes("0") && how !== "s";
      return flags.includes("-") ? s.padEnd(wide) : zero && s[0] === "-" ? "-" + s.slice(1).padStart(wide - 1, "0") : s.padStart(wide, zero ? "0" : " ");
    });
  },
};
const fail = (what) => { throw new LuaError("this browser Kindle doesn't know " + what); };

// The clock can be set, so you can see any hour of the day.
export const clock = { at: null, offset: 0, now() { return (this.at ?? Date.now()) + this.offset; } };
const DAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"], MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const two = (n) => String(n).padStart(2, "0");
function date(f = "%c", t = floor(clock.now() / 1000)) {
  const d = new Date(t * 1000);
  if (f.replace("!", "").startsWith("*t")) return new Table(null, [["year", d.getFullYear()], ["month", d.getMonth() + 1], ["day", d.getDate()], ["hour", d.getHours()], ["min", d.getMinutes()], ["sec", d.getSeconds()], ["wday", d.getDay() + 1], ["yday", Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(d.getFullYear(), 0, 1)) / 864e5) + 1], ["isdst", false]]);
  return f.replace(/%(.)/g, (_, k) => ({ Y: () => d.getFullYear(), y: () => two(d.getFullYear() % 100), m: () => two(d.getMonth() + 1), d: () => two(d.getDate()), H: () => two(d.getHours()), I: () => two(d.getHours() % 12 || 12), M: () => two(d.getMinutes()), S: () => two(d.getSeconds()),
    p: () => (d.getHours() < 12 ? "AM" : "PM"), A: () => DAYS[d.getDay()], a: () => DAYS[d.getDay()].slice(0, 3), B: () => MONTHS[d.getMonth()], b: () => MONTHS[d.getMonth()].slice(0, 3), "%": () => "%" }[k] ?? (() => fail("date %" + k)))());
}

let dice = Math.random;
const seeded = (s) => () => { s = (s + 0x6d2b79f5) | 0; let t = Math.imul(s ^ (s >>> 15), 1 | s); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
const math = { pi: Math.PI, huge: Infinity, random: (a, b) => { const r = dice(); return a === undefined ? r : b === undefined ? 1 + floor(r * a) : a + floor(r * (b - a + 1)); }, randomseed: (s) => { dice = seeded(floor(s)); } };
for (const k of ["floor", "ceil", "max", "min", "abs", "sin", "cos", "tan", "exp", "sqrt", "log", "atan2"]) math[k] = Math[k];

export const G = {
  math, string,
  type: (x) => type(x),
  tostring: (x) => (typeof x === "string" ? x : typeof x === "number" ? digits(x) : typeof x === "boolean" ? String(x) : x === undefined ? "nil" : x instanceof Error ? oops(x) : type(x) + ": 0x1"),
  tonumber: (x, base) => { if (typeof x === "number") return x; if (typeof x !== "string") return undefined; const s = x.trim(); if (base && base !== 10) { const n = parseInt(s, base); return n === n ? n : undefined; } return /^[+-]?(0[xX][\da-fA-F]+|(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?)$/.test(s) ? Number(s) : undefined; },
  pcall: (f, ...a) => { try { return new Multi([true, ...all(f(...a))]); } catch (e) { return new Multi([false, oops(e)]); } },
  xpcall: (f, how, ...a) => { try { return new Multi([true, ...all(f(...a))]); } catch (e) { return new Multi([false, first(how(oops(e)))]); } },
  error: (v) => { throw new LuaError(v); },
  assert: (v, why, ...more) => { if (!is(v)) throw new LuaError(why ?? "assertion failed!"); return new Multi([v, why, ...more]); },
  select: (n, ...a) => (n === "#" ? a.length : new Multi(a.slice(n - 1))),
  unpack: (t, i = 1, j = len(t)) => { const out = []; for (let k = i; k <= j; k++) out.push(get(t, k)); return new Multi(out); },
  next: (t, k) => { let found = k === undefined; for (const [key] of keys(t)) { if (found) return new Multi([key, get(t, key)]); if (key === k) found = true; } return undefined; },
  pairs: (t) => { const each = keys(t); return new Multi([() => { for (;;) { const n = each.next(); if (n.done) return undefined; const v = get(t, n.value[0]); if (v !== undefined) return new Multi([n.value[0], v]); } }, t]); },
  ipairs: (t) => new Multi([(_, i) => { const v = get(t, i + 1); return v === undefined ? undefined : new Multi([i + 1, v]); }, t, 0]),
  setmetatable: (t, m) => { t.m = m; return t; }, getmetatable: (t) => t.m, rawget: (t, k) => t.raw(k), rawequal: (a, b) => a === b,
  collectgarbage: () => 0, loadstring: () => undefined, loadfile: () => undefined,
  table: {
    insert: (t, i, v) => { if (v === undefined) t.put(t.a.length + 1, i); else t.a.splice(i - 1, 0, v); },
    remove: (t, i = t.a.length) => { if (i < 1 || i > t.a.length) return undefined; const [v] = t.a.splice(i - 1, 1); return v; },
    concat: (t, by = "", i = 1, j = t.a.length) => t.a.slice(i - 1, j).map((x) => (x === undefined ? fail("nil in table.concat") : str(x))).join(by),
    sort: (t, less = (a, b) => a < b) => { t.a.sort((a, b) => (is(first(less(a, b))) ? -1 : is(first(less(b, a))) ? 1 : 0)); },
    pack: (...a) => { const t = new Table([...a]); t.put("n", a.length); return t; },
  },
  os: {
    time: (t) => (t === undefined ? floor(clock.now() / 1000) : floor(new Date(get(t, "year"), get(t, "month") - 1, get(t, "day"), get(t, "hour") ?? 12, get(t, "min") ?? 0, get(t, "sec") ?? 0).getTime() / 1000)),
    date, clock: () => performance.now() / 1000, execute: () => 0, getenv: () => undefined,
  },
  debug: { traceback: (x) => x },
  package: { loaded: new Table() },
};

// Things that go over the wire or into a file as JSON.
export function toLua(x) {
  if (x === null || x === undefined) return undefined;
  if (typeof x === "string") return bytes(x);
  if (x instanceof Table) return x;
  if (Array.isArray(x)) return new Table(x.map(toLua));
  return typeof x === "object" ? new Table(null, Object.entries(x).map(([k, v]) => [bytes(k), toLua(v)])) : x;
}
export function fromLua(x) {
  if (typeof x === "string") return text(x);
  if (!(x instanceof Table)) return typeof x === "function" ? undefined : x;
  if (x.h === null || !x.h.size) return x.a.map(fromLua);
  const o = {}; for (const [k] of keys(x)) o[text(String(k))] = fromLua(get(x, k));
  return o;
}

export function md5(s) {
  const K = Array.from({ length: 64 }, (_, i) => floor(Math.abs(Math.sin(i + 1)) * 4294967296)), S = [7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21];
  const n = s.length, m = new Uint8Array(((n + 72) >> 6) * 64); m.set(raw(s)); m[n] = 128;
  const view = new DataView(m.buffer); view.setUint32(m.length - 8, n * 8, true);
  let h = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476];
  for (let at = 0; at < m.length; at += 64) {
    let [a, b, c, d] = h;
    for (let i = 0; i < 64; i++) {
      const r = i >> 4, f = [(b & c) | (~b & d), (d & b) | (~d & c), b ^ c ^ d, c ^ (b | ~d)][r], g = [i, 5 * i + 1, 3 * i + 5, 7 * i][r] % 16;
      const x = (a + f + K[i] + view.getUint32(at + g * 4, true)) | 0, by = S[r * 4 + (i % 4)];
      [a, d, c, b] = [d, c, b, (b + ((x << by) | (x >>> (32 - by)))) | 0];
    }
    h = [h[0] + a, h[1] + b, h[2] + c, h[3] + d].map((x) => x | 0);
  }
  return h.map((x) => [0, 8, 16, 24].map((by) => ((x >>> by) & 255).toString(16).padStart(2, "0")).join("")).join("");
}

export const L = { get, set, fn, add, mod, pow, str, is, all, first, ret, len, Table, Multi, keys, walk };
