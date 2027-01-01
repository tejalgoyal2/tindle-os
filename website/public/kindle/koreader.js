// The little of KOReader that Tindle OS leans on, made of what a browser has: a screen of greys,
// text, windows, timers, files that live in memory, and a pretend battery. Tindle's own code
// (tindle.js, translated from the Kindle's) runs on it without knowing the difference.
import { G as base, Host, L, LuaError, Ptr, Table, all, bytes, clock, first, fn, fromLua, get, is, keys, latin, md5, raw, set, str, text, toLua } from "./lua.js";

const { floor, max, min, round } = Math;
const T = (o) => new Table(null, Object.entries(o));
const nothing = () => undefined;

// Greys ------------------------------------------------------------------------------------
class Pixel extends Host {
  constructor(d, i) { super(); this.d = d; this.i = i; }
  get a() { return this.d[this.i]; } set a(v) { this.d[this.i] = v; }
}
class Pixels extends Ptr { at(k) { return new Pixel(this.a, this.o + k); } }
export class Bitmap extends Host { constructor(w, h) { super(); this.w = max(1, floor(w)); this.h = max(1, floor(h)); this.d = new Uint8Array(this.w * this.h); this.d.wide = this.w; } }
Object.assign(Bitmap.prototype, {
  getWidth: (b) => b.w, getHeight: (b) => b.h, getType: () => 1, free: nothing,
  writePNG: (b, p) => { b.files?.set(p.replace(/\/+/g, "/"), { data: "a picture", at: base.os.time(), shot: { w: b.w, h: b.h, g: b.d.slice() } }); },
  getPixelP: (b, x, y) => new Pixels(b.d, y * b.w + x), getPixel: (b, x, y) => new Pixel(b.d, floor(y) * b.w + floor(x)),
  setPixel: (b, x, y, c) => { if (x >= 0 && y >= 0 && x < b.w && y < b.h) b.d[floor(y) * b.w + floor(x)] = c.a; },
  fill: (b, c) => { b.d.fill(c.a); },
  paintRect: (b, x, y, w, h, c) => { if (c?.a === undefined) throw new Error("a colour, not a number"); const x0 = max(0, floor(x)), x1 = min(b.w, floor(x + w)); if (x1 > x0) for (let r = max(0, floor(y)); r < min(b.h, floor(y + h)); r++) b.d.fill(c.a, r * b.w + x0, r * b.w + x1); },
  blitFrom: (b, from, dx = 0, dy = 0, sx = 0, sy = 0, w = from.w, h = from.h) => {
    w = min(w, from.w - sx, b.w - dx);
    for (let r = max(0, -dy); r < min(h, from.h - sy, b.h - dy); r++) b.d.set(from.d.subarray((sy + r) * from.w + sx, (sy + r) * from.w + sx + w), (dy + r) * b.w + dx);
  },
  // Letters as a stencil: where `from` is white, this one gets the colour.
  colorblitFrom: (b, from, dx, dy, sx, sy, w, h, c) => { for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const a = from.d[(sy + y) * from.w + sx + x] / 255, i = (dy + y) * b.w + dx + x; if (a > 0 && dx + x < b.w && dy + y < b.h) b.d[i] = b.d[i] * (1 - a) + c.a * a; } },
});
const Color8 = (a) => new Host({ a });

// A new KOReader. `o` is what the outside gives: size, drawing, files, and what to do when
// something shows. See screen.js for the browser's side and test/kindle.test.mjs for a pretend one.
export function koreader(o) {
  const { W, H, code, draw } = o, files = o.files, G = Object.assign(Object.create(base), { package: { loaded: new Table() } });
  const loaded = G.package.loaded, shims = {};
  let night = false, asleep = false;
  G.require = (name) => {
    const had = get(loaded, name);
    if (had !== undefined) return had;
    let made;
    if (shims[name] !== undefined) made = shims[name];
    else if (name.startsWith("tindle/") && code[name.slice(7)]) made = first(code[name.slice(7)](G, L));
    else throw new LuaError(`module '${name}' not found`);
    set(loaded, name, made ?? true);
    return made ?? true;
  };

  // Files ----------------------------------------------------------------------------------
  for (const [p, data] of Object.entries({ "/proc/meminfo": "MemTotal:  497664 kB\nMemAvailable:  287300 kB\n", "/proc/self/status": "VmRSS:  61440 kB\n", "/proc/loadavg": "0.21 0.2 0.2", "/proc/uptime": "403200.0 1", "/sys/class/thermal/thermal_zone0/temp": "26000" })) files.set(p, { data, at: 1 });
  const clean = (p) => p.replace(/\/+$/, "").replace(/\/+/g, "/"), folders = new Set();
  const read = (p) => { const f = files.get(clean(p)); return f === undefined ? undefined : Array.isArray(f.data) ? (f.data = f.data.join("")) : typeof f.data === "function" ? f.data() : f.data; };
  const write = (p, data) => files.set(clean(p), { data, at: base.os.time() });
  const isDir = (p) => folders.has(p) || [...files.keys()].some((k) => k.startsWith(p + "/"));
  const lfs = new Host({
    attributes: (p, what) => {
      p = clean(p); const f = files.get(p);
      if (!f && !isDir(p)) return undefined;
      const a = { mode: f ? "file" : "directory", size: f ? f.size ?? read(p).length : 0, modification: f?.at ?? 0 };
      return what ? a[what] : T(a);
    },
    dir: (p) => { p = clean(p) + "/"; const names = [...new Set([...files.keys(), ...folders].filter((k) => k.startsWith(p)).map((k) => k.slice(p.length).split("/")[0]))]; let i = 0; return () => names[i++]; },
  });
  class File extends Host {}
  Object.assign(File.prototype, {
    read: (f, how) => { const s = read(f.p); if (how === "*a") return s.slice(f.i); if (how === "*n") return Number(s.slice(f.i)); if (f.i >= s.length && how > 0) return undefined; const part = s.slice(f.i, f.i + how); f.i += how; return part; },
    lines: (f) => { const l = read(f.p).split("\n"); if (l[l.length - 1] === "") l.pop(); let i = 0; return () => l[i++]; },
    write: (f, ...a) => { f.out.push(...a.map(str)); return f; }, close: (f) => { if (f.out) write(f.p, f.out); }, flush: nothing,
  });
  G.io = {
    open: (p, how = "r") => { const f = new File(); f.p = p; f.i = 0; if (how[0] === "r") return files.has(clean(p)) ? f : undefined; f.out = how[0] === "a" && files.has(clean(p)) ? [read(p)] : []; return f; },
    popen: () => new Host({ read: () => 41230 + floor(base.math.random() * 9000), close: nothing }),
  };
  G.os = { ...base.os, getenv: nothing, remove: (p) => { files.delete(clean(p)); return true; }, rename: (a, b) => { const f = files.get(clean(a)); if (!f) return undefined; files.delete(clean(a)); files.set(clean(b), f); return true; } };

  class Settings extends Host { constructor(data) { super(); this.data = data ?? new Table(); } }
  Object.assign(Settings.prototype, {
    readSetting: (s, k, otherwise) => { const v = s.data.raw(k); if (v === undefined && otherwise !== undefined) s.data.put(k, otherwise); return v ?? otherwise; },
    saveSetting: (s, k, v) => { s.data.put(k, v); return s; }, delSetting: (s, k) => { s.data.put(k, undefined); return s; },
    isTrue: (s, k) => s.data.raw(k) === true, isFalse: (s, k) => s.data.raw(k) === false, nilOrTrue: (s, k) => s.data.raw(k) !== false, has: (s, k) => s.data.raw(k) !== undefined, flush: nothing, purge: nothing,
  });
  const kept = new Map(Object.entries(o.settings ?? {}).map(([k, v]) => [k, new Settings(v)]));
  const settings = (p) => { const k = p.split("/").pop(); if (!kept.has(k)) kept.set(k, new Settings()); return kept.get(k); };
  G.G_reader_settings = settings("reader");

  // Text -----------------------------------------------------------------------------------
  const FACES = { "Text.ttf": "Text", "Bold.ttf": "Bold", "Display.ttf": "Display", "Read.ttf": "Read" };
  const Font = new Host({ faces: new Table(), getFace: (_, name, size) => new Host({ family: FACES[name.split("-").pop()] ?? "Text", px: max(1, round(size)) }) });
  const wide = (s, f) => draw.width(s, f.family, f.px);
  function letters(bb, s, f, x, base, c, to = Infinity) {
    const g = draw.letters(s, f.family, f.px); // how much of each pixel the ink covers
    for (let gy = 0; gy < g.h; gy++) {
      const y = floor(base) - g.base + gy;
      if (y < 0 || y >= bb.h) continue;
      for (let gx = 0; gx < g.w; gx++) { const a = g.a[gy * g.w + gx], X = floor(x) - g.left + gx; if (a && X >= 0 && X < bb.w && X < to) { const i = y * bb.w + X; bb.d[i] = round(bb.d[i] + ((c - bb.d[i]) * a) / 255); } }
    }
  }
  const cutTo = (s, f, room) => { if (wide(s, f) <= room) return s; let a = 0, b = s.length; while (a < b) { const m = (a + b + 1) >> 1; if (wide(s.slice(0, m).trimEnd() + "…", f) <= room) a = m; else b = m - 1; } return s.slice(0, a).trimEnd() + "…"; };
  class Line extends Host {}
  Object.assign(Line.prototype, {
    getSize: (t) => new Host({ w: Math.ceil(wide(t.s, t.f)), h: round(t.f.px * 1.45) }), getWidth: (t) => Math.ceil(wide(t.s, t.f)), getBaseline: (t) => round(t.f.px * 1.1), free: nothing,
    paintTo: (t, bb, x, y) => letters(bb, t.s, t.f, x, y + round(t.f.px * 1.1), t.c),
  });
  const TextWidget = new Host({ new: (_, a) => { const t = new Line(); t.f = get(a, "face"); t.s = text(str(get(a, "text"))); if (get(a, "max_width")) t.s = cutTo(t.s, t.f, get(a, "max_width")); t.c = (get(a, "fgcolor") ?? { a: 0 }).a; return t; } });
  function wrap(s, f, room) {
    const out = [];
    for (const para of s.split("\n")) {
      let line = "";
      for (const word of para.split(" ")) {
        const more = line ? line + " " + word : word;
        if (!line || wide(more, f) <= room) line = more; else { out.push(line); line = word; }
      }
      out.push(line);
    }
    return out;
  }
  class Para extends Host {}
  Object.assign(Para.prototype, {
    getSize: (t) => new Host({ w: t.w, h: t.lines.length * t.high }), free: nothing,
    paintTo: (t, bb, x, y) => {
      if (t.back !== undefined) Bitmap.prototype.paintRect(bb, x, y, t.w, t.lines.length * t.high, { a: t.back });
      t.lines.forEach((s, i) => letters(bb, s, t.f, x + (t.how === "center" ? (t.w - wide(s, t.f)) / 2 : t.how === "right" ? t.w - wide(s, t.f) : 0), y + i * t.high + round((t.high - t.f.px * 1.2) / 2 + t.f.px), t.c));
    },
  });
  const TextBoxWidget = new Host({
    new: (_, a) => {
      const t = new Para(), room = get(a, "height"); t.f = get(a, "face"); t.w = get(a, "width"); t.how = get(a, "alignment"); t.c = (get(a, "fgcolor") ?? { a: 0 }).a; t.back = get(a, "bgcolor")?.a;
      t.high = round((1 + (get(a, "line_height") ?? 0.3)) * t.f.px); t.lines = wrap(text(str(get(a, "text"))), t.f, t.w);
      const most = room && max(1, floor(room / t.high));
      if (most && t.lines.length > most) { t.lines.length = most; t.lines[most - 1] = cutTo(t.lines[most - 1] + " …", t.f, t.w).replace(/[\s….,;]+$/, "") + "…"; }
      return t;
    },
  });

  // Windows and time ------------------------------------------------------------------------
  const Base = new Table();
  Base.put("extend", (self, a = new Table()) => { a.m = T({ __index: self }); return a; });
  Base.put("new", (self, a) => { const w = fn(self, "extend")(self, a); const init = get(w, "init"); if (init) init(w); return w; });
  Base.put("handleEvent", (self, e) => { const f = get(self, e.handler); return f ? first(f(self, ...e.args.a)) : undefined; });
  const Event = new Host({ new: (_, name, ...a) => { const args = new Table([...a]); args.put("n", a.length); return new Host({ handler: "on" + name, args }); } });
  const place = T({ __index: T({ intersectWith: (a, b) => get(a, "x") < get(b, "x") + get(b, "w") && get(b, "x") < get(a, "x") + (get(a, "w") ?? 1) && get(a, "y") < get(b, "y") + get(b, "h") && get(b, "y") < get(a, "y") + (get(a, "h") ?? 1) }) });

  const screen = new Bitmap(W, H), stack = [], timers = new Map();
  const sheet = (w, h, g) => { const b = new Bitmap(w, h); b.files = files; if (g) b.d.set(g); return b; }; // it knows where it would be saved
  let due = null, waiting = 0;
  const safely = (f) => { try { return f(); } catch (e) { console.error("Tindle OS:", e?.message ?? e, e?.stack); o.trouble?.(e); } };
  function paint(how = "ui", part) {
    due = null;
    let from = stack.length - 1; while (from > 0 && !(stack[from] instanceof Table && get(stack[from], "covers_fullscreen"))) from--;
    for (const w of stack.slice(max(0, from))) if (!(w instanceof Dialog)) safely(() => fn(w, "paintTo")(w, screen, 0, 0));
    const p = part ? { x: get(part, "x"), y: get(part, "y"), w: get(part, "w"), h: get(part, "h") } : { x: 0, y: 0, w: W, h: H };
    o.show(screen, { how, part: p, wait: waiting, night }); waiting = 0;
  }
  const UI = new Host({
    show: (_, w) => { stack.push(w); if (w instanceof Dialog) w.up(); else { const f = get(w, "onShow"); if (f) safely(() => f(w)); if (!due) UI.setDirty(UI, w, "ui"); } },
    close: (_, w) => { const i = stack.indexOf(w); if (i < 0) return; stack.splice(i, 1); if (w instanceof Dialog) w.down(); else { const f = get(w, "onCloseWidget"); if (f) safely(() => f(w)); if (!stack.some((x) => !(x instanceof Dialog))) UI.show(UI, manager); else if (!due) UI.setDirty(UI, w, "ui"); } },
    setDirty: (_, w, how, part) => {
      if (typeof how === "function") [how, part] = all(how());
      if (due) { if (how === "full") due.how = how; if (due.part && part) due.part = join(due.part, part); else due.part = undefined; return; }
      due = { how, part }; o.later(() => { if (due) paint(due.how, due.part); }, 0);
    },
    forceRePaint: () => { if (due) paint(due.how, due.part); },
    scheduleIn: (_, s, f) => { const id = o.later(() => { timers.delete(f); safely(f); }, s * 1000); timers.set(f, id); },
    unschedule: (_, f) => { if (timers.has(f)) { o.never(timers.get(f)); timers.delete(f); } },
    nextTick: (_, f) => { UI.scheduleIn(UI, 0, f); },
    broadcastEvent: (_, e) => { if (e.handler === "onToggleNightMode") { night = !night; G.G_reader_settings.data.put("night_mode", night); UI.setDirty(UI, null, "full"); } else if (e.handler === "onExit") o.say?.("leave"); else if (e.handler === "onRestart") o.restart?.(); },
    getTopmostVisibleWidget: () => stack[stack.length - 1], getRefreshRate: () => rate, setRefreshRate: (_, n) => { rate = n; },
    suspend: () => sleep(), restartKOReader: () => o.restart?.(), quit: (_, how) => (how === 85 ? o.restart?.() : o.say?.("leave")),
    askForPowerOff: () => UI.show(UI, new Dialog({ text: "Turn the Kindle off?", buttons: [["Cancel"], ["Turn off", () => sleep()]] })),
  });
  let rate = 6;
  const join = (a, b) => { const x = min(get(a, "x"), get(b, "x")), y = min(get(a, "y"), get(b, "y")); return T({ x, y, w: max(get(a, "x") + get(a, "w"), get(b, "x") + get(b, "w")) - x, h: max(get(a, "y") + get(a, "h"), get(b, "y") + get(b, "h")) - y }); };

  // KOReader's own small windows are real ones on the page, so typing in them just works.
  class Dialog extends Host { constructor(d) { super(); this.d = d; } }
  Object.assign(Dialog.prototype, {
    up() { this.gone = o.dialog(this.d, () => UI.close(UI, this)); }, down() { this.gone?.(); },
    getInputText: (w) => bytes(w.d.values?.()[0] ?? ""), getFields: (w) => new Table((w.d.values?.() ?? []).map(bytes)), onShowKeyboard: nothing,
  });
  const say = (v) => (v === undefined ? undefined : text(str(v)));
  const buttons = (a) => (get(a, "buttons")?.a ?? []).flatMap((r) => r.a).map((b) => [say(get(b, "text")), () => safely(() => get(b, "callback")()), is(get(b, "is_enter_default")), true]);
  shims["ui/widget/infomessage"] = new Host({ new: (_, a) => new Dialog({ text: say(get(a, "text")), timeout: get(a, "timeout"), buttons: [] }) });
  shims["ui/widget/confirmbox"] = new Host({ new: (_, a) => new Dialog({ text: say(get(a, "text")), buttons: [["Cancel"], [say(get(a, "ok_text")) ?? "OK", () => safely(() => get(a, "ok_callback")?.()), true]] }) });
  shims["ui/widget/inputdialog"] = new Host({ new: (_, a) => new Dialog({ title: say(get(a, "title")), fields: [{ text: say(get(a, "input")) ?? "" }], buttons: buttons(a) }) });
  shims["ui/widget/multiinputdialog"] = new Host({ new: (_, a) => new Dialog({ title: say(get(a, "title")), fields: get(a, "fields").a.map((f) => ({ label: say(get(f, "description")), text: say(get(f, "text")) ?? "" })), buttons: buttons(a) }) });

  // The machine -----------------------------------------------------------------------------
  const power = new Host({ fl_min: 0, fl_max: 24, light: 10, on: true, warm: 30 });
  const lit = () => o.light?.(power.on ? power.light / 24 : 0, power.warm / 100);
  Object.assign(power, {
    getCapacity: () => o.battery ?? 78, isCharging: () => o.charging === true, isFrontlightOn: () => power.on, isFrontlightOff: () => !power.on, frontlightIntensity: () => power.light, frontlightWarmth: () => power.warm,
    turnOffFrontlight: () => { power.on = false; lit(); }, setIntensity: (_, v) => { power.light = v; power.on = v > 0; lit(); }, setWarmth: (_, v) => { power.warm = v; lit(); },
  });
  const Screen = new Host({ getWidth: () => o.size?.W ?? W, getHeight: () => H, scaleBySize: (_, n) => n, bb: screen, refreshFull: () => { o.show(screen, { how: "full", part: { x: 0, y: 0, w: W, h: H }, wait: waiting, night }); waiting = 120; } });
  const Device = new Host({ screen: Screen, model: "Paperwhite", home_dir: "/mnt/us/documents", isKindle: () => false, hasFrontlight: () => true, hasNaturalLight: () => true, getPowerDevice: () => power });
  let wifi = false; const env = {};
  const Net = new Host({ isWifiOn: () => wifi, toggleWifiOn: (_, then) => { wifi = true; UI.scheduleIn(UI, 0.6, () => then?.()); }, toggleWifiOff: (_, then) => { wifi = false; UI.scheduleIn(UI, 0.3, () => then?.()); } });
  const natural = (a, b) => text(a).localeCompare(text(b), "en", { numeric: true }) < 0;
  const jobs = new Host({ runInSubProcess: (f) => { const job = new Host({ done: false }); o.later(() => { safely(f); job.done = true; }, 50); return job; }, isSubProcessDone: (j) => j.done, terminateSubProcess: nothing, usleep: (us) => { waiting += us / 1000; }, purgeDir: nothing, fsyncDirectory: nothing });
  const view = { "float[?]": Float32Array, "float[4096]": Float32Array, "uint8_t[?]": Uint8Array };

  Object.assign(shims, {
    ffi: new Host({
      new: (kind, n = 4096) => new Ptr(new view[kind](n)), cast: (kind, p) => (typeof p === "string" ? new Ptr(raw(p)) : new Ptr(p.a, p.o)),
      copy: (to, from, n) => { if (typeof from === "string") for (let i = 0; i < min(n ?? from.length, from.length); i++) to.a[to.o + i] = from.charCodeAt(i); else to.a.set(from.a.subarray(from.o, from.o + n), to.o); },
      cdef: nothing, C: new Host({ setenv: (name, value) => { env[text(name)] = text(value); }, unsetenv: (name) => { delete env[text(name)]; }, tzset: nothing }),
      string: (p, n) => latin(p.a.subarray(p.o, p.o + n)), sizeof: (p) => p.a.byteLength, fill: (p) => { p.a.fill(0); },
    }),
    "ffi/blitbuffer": new Host({ TYPE_BB8: 1, Color8, COLOR_BLACK: Color8(0), COLOR_WHITE: Color8(255), new: (w, h) => sheet(w, h) }),
    "ui/renderimage": new Host({
      renderSVGImageFile: (_, p, _w, h) => { const s = draw.svg(p.replace(/^.*\/(looks|art)\//, "").replace(/\.svg$/, ""), h); if (!s) return undefined; return new Host({ getWidth: () => s.w, getHeight: () => s.h, free: nothing, getPixelP: (_b, x, y) => { const at = (y * s.w + x) * 4; const p = new Ptr(s.d, at); p.at = (k) => new Host({ r: s.d[at + k * 4], alpha: s.d[at + k * 4 + 3] }); return p; } }); },
      renderImageFile: (_, p) => { const s = files.get(clean(p))?.shot ?? draw.picture(p.split("/").pop()); return s ? sheet(s.w, s.h, s.g) : undefined; },
      scaleBlitBuffer: (_, b, w, h) => { // each new pixel is the average of what it covers
        const out = sheet(w, h), kx = b.w / out.w, ky = b.h / out.h;
        for (let y = 0; y < out.h; y++) for (let x = 0; x < out.w; x++) {
          const x0 = floor(x * kx), x1 = max(x0 + 1, min(b.w, floor((x + 1) * kx))), y0 = floor(y * ky), y1 = max(y0 + 1, min(b.h, floor((y + 1) * ky)));
          let s = 0; for (let j = y0; j < y1; j++) for (let i = x0; i < x1; i++) s += b.d[j * b.w + i];
          out.d[y * out.w + x] = s / ((x1 - x0) * (y1 - y0));
        }
        return out;
      },
    }),
    "ffi/util": jobs, "libs/libkoreader-lfs": lfs, device: Device, "ui/uimanager": UI, "ui/font": Font, "ui/widget/textwidget": TextWidget, "ui/widget/textboxwidget": TextBoxWidget,
    "ui/geometry": new Host({ new: (_, a) => { a.m = place; return a; } }), "ui/gesturerange": new Host({ new: (_, a) => a }), "ui/widget/container/inputcontainer": Base, "ui/widget/container/widgetcontainer": Base, "ui/event": Event,
    "ui/network/manager": Net, datastorage: new Host({ getDataDir: () => "/koreader", getSettingsDir: () => "/koreader/settings" }), luasettings: new Host({ open: (_, p) => settings(p) }),
    docsettings: new Host({ hasSidecarFile: () => false, findSidecarFile: nothing, open: () => new Settings() }), dispatcher: new Host({ registerAction: nothing }),
    logger: new Host({ dbg: nothing, info: nothing, warn: (...a) => console.warn("Tindle OS:", ...a), err: (...a) => { console.error("Tindle OS:", ...a); o.trouble?.(a.join(" ")); } }),
    json: new Host({ decode: (s) => { try { return toLua(JSON.parse(text(s))); } catch { throw new LuaError("not JSON"); } }, encode: (x) => bytes(JSON.stringify(fromLua(x))) }),
    util: new Host({ readFromFile: read, writeToFile: (d, p) => { write(p, d); return true; }, makePath: (p) => { folders.add(clean(p)); return true; }, fileExists: (p) => files.has(clean(p)), diskUsage: () => T({ total: 13.4e9, available: 10.1e9 }), getSafeFilename: (n) => n }),
    // A piece of a page: `rect` says which, its scaled_rect how big.
    "document/doccache": new Host({ check: nothing }), "document/tilecacheitem": new Host({}),
    "document/document": new Host({ renderPage: (doc, _n, rect) => { if (!rect) return new Host({ bb: doc.whole() }); const from = doc.whole(), to = get(rect, "scaled_rect"), bb = new Bitmap(get(to, "w"), get(to, "h")), kx = get(rect, "w") / bb.w, ky = get(rect, "h") / bb.h;
      for (let y = 0; y < bb.h; y++) for (let x = 0; x < bb.w; x++) bb.d[y * bb.w + x] = from.d[min(H - 1, floor(get(rect, "y") + y * ky)) * W + min(W - 1, floor(get(rect, "x") + x * kx))];
      return new Host({ bb }); } }),
    // A book opened only for its cover.
    "document/documentregistry": new Host({ openDocument: (_, file) => new Host({
      loadDocument: nothing, close: nothing, getProps: () => new Table(),
      getCoverPageImage: () => { const it = first(get(G.require("tindle/library"), "find")(file)), s = it && draw.picture(get(it, "id")); return s ? sheet(s.w, s.h, s.g) : undefined; },
    }) }),
    "ffi/sha2": new Host({ md5 }), sort: new Host({ natsort_cmp: () => natural }), gettext: (s) => s,
    bit: new Host({ band: (...a) => a.reduce((x, y) => x & y), bor: (...a) => a.reduce((x, y) => x | y), bxor: (a, b) => a ^ b, bnot: (a) => ~a, lshift: (a, b) => a << b, rshift: (a, b) => a >>> b }),
    "document/credocument": new Host({ engineInit: () => new Host({ getFontFaces: () => new Table(["Noto Serif", "Palatino", "Baskerville", "Noto Sans"]) }) }),
    // The parts of Tindle that talk to a website or hold up a real KOReader have nothing to do here.
    "tindle/on": new Host({ dir: "/tindle/app", n: o.build ?? 10, builds: "/tindle/builds", own: true, looks: (name) => (o.lookCode?.[name] ? first(o.lookCode[name](G, L)) : undefined) }), "tindle/guard": new Host({ install: nothing }), "tindle/harvest": new Host({ all: () => false }),
    pluginshare: new Host({}),
  });
  // Wi-Fi here is only a switch that takes its time, like the real one.
  let wifiBusy = false;
  const link = new Host({
    wifi: () => [wifi, wifiBusy], held: false, down: nothing, lookout: nothing, away: () => { wifi = wifiBusy = false; }, up: (then) => { UI.scheduleIn(UI, 0.7, () => then(true)); },
    toggle: () => { if (wifiBusy) return false; wifi = !wifi; wifiBusy = true; UI.scheduleIn(UI, 1.2, () => { wifiBusy = false; link.heard?.(); }); return true; },
  });
  shims["tindle/link"] = link;
  // What the website would say: the song that's on, and how much of Claude is used.
  const song = { linked: true, playing: true, title: "Paper Boats", artist: "The Lighthouse Keepers", album: "Low Tide", at: 74, long: 213, device: "Phone", volume: 60 };
  const live = (path, does) => {
    if (o.live) { const got = o.live(path, does); if (got !== undefined) return got; }
    if (path !== "music") return null;
    if (does === "play" || does === "pause") song.playing = does === "play"; else if (does === "next" || does === "prev") Object.assign(song, { at: 0, title: song.title === "Paper Boats" ? "Slow Trains" : "Paper Boats" });
    else if (does) song.volume = max(0, min(100, song.volume + (does === "louder" ? 10 : -10)));
    return { ...song };
  };
  shims["tindle/live"] = new Host({
    ready: () => true, online: () => true, rest: nothing,
    ask: (_m, path, body, done) => { UI.scheduleIn(UI, 0.5, () => { const data = live(text(path), body && text(get(body, "do"))); if (data) done(toLua(data)); else done(undefined, "offline"); }); },
  });
  shims["tindle/sync"] = new Host({
    owes: () => false,
    running: false, settings: () => T({ url: o.site ?? "your-own.website" }), paired: () => true, last: () => o.synced ?? 0, pair: () => true,
    run: (tell, done) => { const got = o.sync?.() ?? []; let at = 0.9; for (const [i] of got.entries()) UI.scheduleIn(UI, at += 0.7, () => tell(`${i + 1}/${got.length}`)); UI.scheduleIn(UI, at + 0.9, () => { o.synced = G.os.time(); safely(() => done(toLua({ got, news: 0 }))); }); return true; },
  });

  // Books and the way in ---------------------------------------------------------------------
  const shell = new Host({ changeOver: () => false });
  const manager = new Host({ // KOReader's file browser: what's underneath when Tindle steps aside
    name: "filemanager", onClose: nothing, menu: new Host({ registerToMainMenu: nothing, onShowMenu: () => { UI.show(UI, new Dialog({ text: "On a real Kindle, KOReader's own menu opens here. You'll hardly ever need it.", buttons: [] })); } }),
    paintTo: (_, bb) => {
      Bitmap.prototype.fill(bb, { a: 255 });
      const k = W / 1264, f = (family, px) => ({ family, px: round(px * k) });
      letters(bb, "KOReader's files", f("Bold", 44), 60 * k, 100 * k, 0); [...files.keys()].filter((k) => k.startsWith("/mnt/us/documents")).slice(0, 24).forEach((k, i) => letters(bb, cutTo(text(k.slice(18)), f("Text", 36), W - 120 * k), f("Text", 36), 60 * k, (200 + i * 58) * k, 60));
    },
    handleEvent: nothing, openFile: (_, file) => openBook(file), dictionary: new Host({ onLookupWord: (_, w) => { UI.show(UI, new Dialog({ text: `The Kindle's dictionary opens here, on "${text(w)}".`, buttons: [] })); } }),
  });
  let app = null, book = null;
  const App = () => G.require("tindle/app");
  const make = (ui) => { app = fn(App(), "new")(App(), T({ ui, shell })); return app; };
  function home() { book = null; make(manager); fn(app, "showHome")(app); }

  function openBook(file) {
    const about = o.book?.(text(file)) ?? {}, manga = /\.(cbz|cbr)$/i.test(file), look = T({ font_size: G.G_reader_settings.data.raw("copt_font_size") ?? 24, line_spacing: G.G_reader_settings.data.raw("copt_line_spacing") ?? 100, h_page_margins: G.G_reader_settings.data.raw("copt_h_page_margins") ?? new Table([20, 20]), status_line: G.G_reader_settings.data.raw("copt_status_line") ?? 1 });
    const extra = []; let pages = [], page = 1, face = "Noto Serif"; const k = W / 1264;
    const kinds = { "Noto Serif": "Read", "Noto Sans": "Text", Palatino: "Palatino", Baskerville: "Baskerville" };
    const lay = () => {
      const px = round(get(look, "font_size") * 2.05 * k), f = { family: kinds[face], px }, side = (20 + get(get(look, "h_page_margins"), 1) * 2.6) * k, high = round(px * 1.5 * get(look, "line_spacing") / 100), most = floor((H - 190 * k) / high);
      const lines = []; for (const [i, para] of (about.text ?? ["Your book opens here."]).entries()) { wrap(para, f, W - 2 * side).forEach((s, n, l) => lines.push({ s, i, last: n === l.length - 1 })); lines.push({ s: "" }); }
      pages = []; for (let i = 0; i < lines.length; i += most) pages.push(lines.slice(i, i + most)); if (pages.length > 1 && pages.at(-1).every((l) => !l.s)) pages.pop();
      page = min(page, pages.length); return { f, side, high };
    };
    const turn = (n) => { if (n > (manga ? 3 : pages.length)) return ui.status.onEndOfBook(ui.status); page = max(1, n); fn(app, "onPageUpdate")(app); UI.setDirty(UI, ui, page % rate ? "partial" : "full"); };
    const say = (s) => UI.show(UI, new Dialog({ text: s, buttons: [] }));
    const ui = new Host({
      document: new Host({ file, configurable: look, getPageCount: () => (manga ? 3 : pages.length), ...(manga && { renderPage: nothing, getFullPageHash: () => "page", getNativePageDimensions: () => T({ w: W, h: H }), whole: () => { const bb = new Bitmap(W, H); bb.d.fill(255); draw.manga?.(bb, page, about, letters, wide); return bb; } }) }), doc_props: new Host({ display_title: about.title ? bytes(about.title) : undefined, authors: about.by && bytes(about.by) }), font: new Host({ font_face: face }),
      toc: new Host({ getTocTitleByPage: () => about.chapter && bytes(about.chapter), getNextChapter: () => pages.length, getPreviousChapter: () => 1 }), getCurrentPage: () => page,
      thumbnail: new Host({}), menu: new Host({ registerToMainMenu: nothing, onShowMenu: manager.menu.onShowMenu, onTapShowMenu: nothing }), config: new Host({ onShowConfigMenu: nothing }), status: new Host({ onEndOfBook: nothing }),
      gestures: new Host({ gestureAction: nothing, multiswipeAction: () => say("You have just performed your first multiswipe gesture.") }),
      view: new Host({
        dimen: T({ x: 0, y: 0, w: W, h: H }), state: T({ zoom: 1, offset: T({ x: 0, y: 0 }) }), visible_area: T({ x: 0, y: 0, w: W, h: H }),
        recalculate: (v) => { const z = ui.zooming.zoom ?? 1, w = min(W * z, get(v.dimen, "w")), h = min(H * z, get(v.dimen, "h")); v.visible_area = T({ x: 0, y: 0, w, h }); v.state.put("zoom", z); v.state.put("offset", T({ x: (get(v.dimen, "w") - w) / 2, y: (get(v.dimen, "h") - h) / 2 })); },
        getSinglePagePosition: (v, at) => T({ x: (get(at, "x") - get(get(v.state, "offset"), "x")) / get(v.state, "zoom"), y: (get(at, "y") - get(get(v.state, "offset"), "y")) / get(v.state, "zoom") }),
        footer_visible: true, registerViewModule: (_, _name, m) => { m.put("ui", ui); extra.push(m); }, inverse_reading_order: manga && (() => { const it = first(get(G.require("tindle/library"), "find")(file)); return !it || !get(it, "series") || is(first(get(G.require("tindle/series"), "backwards")(get(it, "series")))); })() }), zooming: new Host({
        zoom_mode: "page", dimen: T({ x: 0, y: 0, w: W, h: H }), current_page: 1, getZoom: (z) => min(get(z.dimen, "w") / W, get(z.dimen, "h") / H) * (ui.view.footer_visible ? 0.98 : 1),
        setZoom: () => { ui.zooming.zoom = first(fn(ui.zooming, "getZoom")(ui.zooming)); fn(ui.view, "recalculate")(ui.view); UI.setDirty(UI, ui, "partial"); },
      }), highlight: new Host({ onHold: nothing }), dictionary: manager.dictionary,
      covers_fullscreen: true,
      paintTo: (_, bb) => {
        Bitmap.prototype.fill(bb, { a: 255 });
        const small = { family: "Text", px: round(25 * k) }, big = { family: "Display", px: round(34 * k) }, own = G.G_reader_settings.data, time = first(get(G.require("tindle/page"), "clock")(base.os.date("%H:%M")));
        // KOReader's own line along the top of a book, and its small one at the bottom.
        const top = !manga && (look.raw("status_line") ?? own.raw("copt_status_line")) === 0, foot = !manga && !top && (own.raw("reader_footer_mode") ?? 1) !== 0;
        if (manga) {
          const zoom = get(ui.view.state, "zoom"), at = get(ui.view.state, "offset");
          if (zoom >= 1) draw.manga?.(bb, page, about, letters, wide);
          else { const small = shims["ui/renderimage"].scaleBlitBuffer(null, ui.document.whole(), floor(W * zoom), floor(H * zoom)); Bitmap.prototype.blitFrom(bb, small, floor(get(at, "x")), floor(get(at, "y")), 0, 0, small.w, small.h); }
        } else {
          const { f, side, high } = lay();
          if (page === 1 && about.chapter) letters(bb, about.chapter, big, (W - wide(about.chapter, big)) / 2, 92 * k, 90);
          (pages[page - 1] ?? []).forEach((l, i) => letters(bb, l.s, f, side, 130 * k + i * high + f.px * 0.8, 20));
        }
        if (top) {
          const right = `${page} / ${pages.length}   ${power.getCapacity()}%   ${time}`, rule = (to, g) => Bitmap.prototype.paintRect(bb, 22 * k, 36 * k, (W - 44 * k) * to, max(2, 4 * k), { a: g });
          letters(bb, about.title ?? "", small, 22 * k, 28 * k, 60); letters(bb, right, small, W - 22 * k - wide(right, small), 28 * k, 60); rule(1, 0xbb); rule(pages.length > 1 ? (page - 1) / (pages.length - 1) : 1, 0x33);
        }
        if (foot) { const s = `${time}   ${page} / ${pages.length}`; letters(bb, s, small, (W - wide(s, small)) / 2, H - 30 * k, 110); }
        for (const m of extra) fn(m, "paintTo")(m, bb, 0, 0);
      },
      handleEvent: (_, e) => {
        const a = e.args.a[0];
        if (e.handler === "onGotoPage") turn(min(a, manga ? 3 : pages.length));
        else if (e.handler === "onSetFontSize") { look.put("font_size", a); lay(); } else if (e.handler === "onSetLineSpace") { look.put("line_spacing", a); lay(); } else if (e.handler === "onSetPageHorizMargins" || e.handler === "onSetStatusLine") lay();
        else if (e.handler === "onSetFont") { face = a; ui.font.font_face = a; lay(); } else if (e.handler === "onToggleNightMode") UI.broadcastEvent(UI, e); else if (e.handler === "onGoToBeginning") turn(1); else if (e.handler === "onSetZoomMode") ui.zooming.zoom_mode = a; else if (e.handler === "onGammaUpdate") look.put("contrast", a); else if (e.handler === "onToggleReadingOrder") ui.view.inverse_reading_order = !ui.view.inverse_reading_order;
        else say({ onShowToc: "The table of contents opens here.", onShowPageBrowser: "All pages, small, next to each other. Tap one to go there.", onShowGotoDialog: "Type the page you want to go to.", onShowFulltextSearchInput: "Search through the whole book from here.", onToggleBookmark: "This page is marked.", onShowBookmark: "Everything you marked in this book is listed here." }[e.handler] ?? "That works on the real thing.");
        UI.setDirty(UI, ui, "ui");
      },
      onClose: () => { fn(app, "onCloseDocument")(app); const i = stack.indexOf(ui); if (i >= 0) stack.splice(i, 1); }, showFileManager: () => home(), switchDocument: (_, f) => { ui.onClose(); openBook(f); },
      tap: (x, y) => {
        if (y < H * 0.12) return ui.menu.onTapShowMenu(ui.menu); if (y > H * 0.88) return ui.config.onTapShowConfigMenu(ui.config);
        const back = x < W * 0.3; turn(page + (back !== is(ui.view.inverse_reading_order) ? -1 : 1));
      },
    });
    ui[manga ? "paging" : "rolling"] = new Host({ getLastPercent: () => (manga ? page / 3 : page / pages.length) });
    lay(); book = ui; stack.length = 0; UI.show(UI, ui); UI.setDirty(UI, ui, "full");
    G.G_reader_settings.data.put("lastfile", file); make(ui); fn(app, "onReaderReady")(app);
  }

  // Asleep it shows what the Kindle would, and any touch wakes it.
  function sleep() {
    asleep = true;
    const S = G.require("tindle/sleep"), card = safely(() => first(get(S, "card")(first(get(S, "turn")())))), bb = card && safely(() => first(get(S, "draw")(card)));
    if (app) safely(() => fn(app, "onSuspend")(app));
    if (bb) { Bitmap.prototype.blitFrom(screen, bb); o.show(screen, { how: "full", part: { x: 0, y: 0, w: W, h: H }, wait: 0, night: false, asleep: true }); }
  }
  function wake() { asleep = false; UI.setDirty(UI, null, "full"); safely(() => fn(app, "onResume")(app)); }

  const solid = (w) => !(w instanceof Dialog) && !(w instanceof Table && get(w, "toast")); // what a finger lands on
  const gesture = (kind, x, y, direction, more) => {
    if (asleep) return kind === "tap" ? wake() : undefined;
    const top = stack.findLast(solid), pos = shims["ui/geometry"].new(null, T({ x: floor(x), y: floor(y), w: 0, h: 0 }));
    if (!top) return;
    if (top === book) { if (kind === "tap") safely(() => book.tap(x, y)); else if (kind === "multiswipe") safely(() => book.gestures.multiswipeAction(book.gestures, "", T({ ges: kind, pos, direction, ...more }))); else if (kind === "spread" || kind === "pinch") safely(() => book.gestures.gestureAction(book.gestures, kind + "_gesture", T({ ges: kind, pos, ...more }))); else if (kind === "hold") safely(() => book.highlight.onHold(book.highlight, undefined, T({ ges: kind, pos }))); else if (kind === "swipe" && (direction === "west" || direction === "east")) safely(() => turnBook(direction)); else if (kind === "swipe" && (x < W / 8 || x > W * 0.875) && y > H / 6 && (direction === "north" || direction === "south")) safely(() => book.gestures.gestureAction(book.gestures, `one_finger_swipe_${x < W / 2 ? "left" : "right"}_edge_${direction === "north" ? "up" : "down"}`, T({ ges: kind, pos, direction, ...more }))); else if (kind === "swipe" && direction === "south" && y < H / 4) safely(() => (book.menu.onSwipeShowMenu ?? book.menu.onTapShowMenu)(book.menu, T({ direction: "south" }))); else if (kind === "hold") UI.show(UI, new Dialog({ text: "Holding a word looks it up. Dragging over a line marks it.", buttons: [] })); return; }
    const ges = T({ ges: kind, pos }); if (direction) ges.put("direction", direction); for (const [name, v] of Object.entries(more ?? {})) ges.put(name, typeof v === "object" ? T(v) : v);
    if (top === manager) { manager.handleEvent(manager, new Host({ handler: "onGesture", args: new Table([ges]) })); return; }
    safely(() => fn(top, "handleEvent")(top, Event.new(Event, kind.split("_").map((w) => w[0].toUpperCase() + w.slice(1)).join(""), undefined, ges)));
  };
  const turnBook = (d) => book.tap(d === "west" ? W * 0.9 : W * 0.1, H / 2);

  return {
    G, screen, files, env, gesture, get battery() { return o.battery; }, set battery(v) { o.battery = v; }, get charging() { return o.charging; }, set charging(v) { o.charging = v; }, sleep, wake, get asleep() { return asleep; }, get app() { return app; }, UI,
    start() {
      home();
      // Pictures for sleeping are drawn when it sleeps, and covers are already here.
      set(G.require("tindle/sleep"), "prepare", nothing); set(G.require("tindle/library"), "draw", nothing);
      set(App(), "peek", () => sleep());
    },
    go: (name, args) => safely(() => { if (book) { fn(app, "onTindleHome")(app); } fn(app, "go")(app, name, args && toLua(args)); }),
    open: (file) => safely(() => openBook(bytes(file))),
    // Home, looking at one day of any month.
    home: (day) => safely(() => { if (book || asleep) return; fn(app, "go")(app, "home"); const [y, m] = day.split("-").map(Number), it = stack.findLast((w) => w instanceof Table); it.put("year", y); it.put("month", m); it.put("picked", day); fn(it, "refresh")(it); }),
    syncNow: () => safely(() => fn(app, "update")(app, true)),
    // What can be tapped now, for the keyboard.
    hits: () => { const top = stack.findLast(solid); if (!(top instanceof Table)) return []; const lift = get(top, "lift") ?? 0; return (get(top, "hits")?.a ?? []).map((h) => ({ x: get(h, "x"), y: get(h, "y") + lift, w: get(h, "w"), h: get(h, "h") })); },
    top: () => stack.findLast((w) => !(w instanceof Table && get(w, "toast"))),
    page: () => { const top = stack.findLast((w) => w instanceof Table && solid(w)); return top && { place: get(top, "place"), broken: get(top, "broken"), it: top }; },
    paint: () => UI.setDirty(UI, null, "full"),
    // Change what Tindle knows, the way a sync would, and draw what's showing again.
    change(fn_) { const store = G.require("tindle/store"); safely(() => { fn_(get(store, "kinds"), store); get(store, "reindex")(); get(G.require("tindle/library"), "forget")(); }); const top = stack.findLast((w) => w instanceof Table && solid(w)); if (top && get(top, "place")) { if (get(top, "setup")) safely(() => fn(top, "setup")(top)); safely(() => fn(top, "refresh")(top)); } else UI.setDirty(UI, null, "ui"); },
    look(name) { files.set(`/koreader/tindle/looks/${name}/look.lua`, { data: "", at: 1 }); this.change((kinds) => { const was = fromLua(get(kinds, "s").raw("calendar") ?? new Table()); get(kinds, "s").put("calendar", toLua({ ...was, look: name, at: 1 })); }); },
  };
}
export { clock, toLua, fromLua, get, set, Table };
