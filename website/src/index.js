import { DurableObject } from "cloudflare:workers";
import { bind, readPage, take } from "./article.js";
import * as music from "./music.js";
import { MOST, printPage, titleOf } from "./page.js";
import { usageFrom } from "./usage.js";
import { readCalendar } from "./ics.js";
import pack from "../build/app.pack";

const PIECE = 1024 * 1024;            // books travel in 1 MB pieces
const ROOM = 800 * 1024 * 1024;       // the free plan stores 1 GB; stop well before it
const KINDS = /\.(epub|pdf|cbz|cbr|mobi|azw3?|fb2|txt|djvu|docx|rtf|html?)$/i;

// This is a mailbox, not a bookcase. A book leaves the moment the Kindle has it, a wallpaper leaves a small copy to
// look at, and what nobody picks up doesn't stay for ever.
const WAIT = 30 * 864e5;
const STAY = 90 * 864e5;              // a browser stays signed in this long after its last visit

const json = (data, status = 200, headers = {}) =>
  Response.json(data, { status, headers: { "cache-control": "no-store", "x-content-type-options": "nosniff", ...headers } });
const no = (status, error) => json({ error }, status);
const HEX16 = /^[0-9a-f]{16}$/;
const LOCAL = ["localhost", "127.0.0.1", "host.docker.internal"];
const hex = (buf) => [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
const sha = async (s) => hex(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)));
const token = () => hex(crypto.getRandomValues(new Uint8Array(32)));
// What was sent, as an object, whatever it was.
const read = async (request) => { const b = await request.json(); return b && typeof b === "object" ? b : {}; };
// Everything stored under one letter.
const under = (letter) => `key >= '${letter}:' AND key < '${letter};'`;
// Who's knocking: an address, or for IPv6 the whole block one connection is given.
const address = (ip) => {
  if (!ip.includes(":")) return ip;
  const [a, b] = ip.split("::"), head = a.split(":").filter(Boolean), tail = b?.split(":").filter(Boolean) ?? [];
  return [...head, ...Array(Math.max(0, 8 - head.length - tail.length)).fill("0"), ...tail].slice(0, 4).join(":");
};

// The newest Tindle for the Kindle: one line saying what's in it, then the files end to end.
const APP = (() => {
  const all = new Uint8Array(pack), end = all.indexOf(10);
  return { ...JSON.parse(new TextDecoder().decode(all.subarray(0, end))), bytes: all.subarray(end + 1) };
})();

// What the Kindle may say about itself: these names only, each held to its kind and range.
const whole = (lo, hi) => (x) => (Number.isFinite(x) && x >= lo && x <= hi ? Math.floor(x) : undefined);
const number = (lo, hi) => (x) => (Number.isFinite(x) && x >= lo && x <= hi ? x : undefined);
const flag = (x) => (typeof x === "boolean" ? x : undefined);
const words = (most) => (x) => (typeof x === "string" && x ? x.slice(0, most) : undefined);
const count = whole(0, 1e6);
const DEVICE = {
  w: whole(1, 1e4), h: whole(1, 1e4), battery: whole(0, 100), charging: flag, days: number(0, 1000),
  // What the battery does: hours of reading left, hours awake on a day, percent for an hour awake and a day asleep.
  hours: number(0, 1e4), up_day: number(0, 24), per_hour: number(0, 100), per_day: number(0, 100), clock: whole(-900, 900),
  free: whole(0, 1e13), size: whole(0, 1e13), memory: whole(0, 1e12), ram: whole(0, 1e12), ramfree: whole(0, 1e12),
  temp: whole(-50, 120), light: whole(0, 10), warmth: whole(0, 10), night: flag, up: whole(0, 1e9),
  model: words(40), reader: words(40), lean: whole(0, 1000), build: whole(1, 1e9), version: words(12), since: whole(1, 1e11), problem: words(600),
  reading: (x) => (typeof x === "string" && /^\w{16}$/.test(x) ? x : undefined),
  have: (x) => (x && typeof x === "object" ? { books: count(x.books), manga: count(x.manga), articles: count(x.articles), artifacts: count(x.artifacts) } : undefined),
};
// Your time zone as your browser knows it: its name, and from which second on it is how many minutes ahead.
const zoneFrom = (z) => {
  if (typeof z === "string") z = { name: z };
  if (!z || typeof z !== "object" || typeof z.name !== "string" || z.name.length >= 60) return null;
  const turns = (Array.isArray(z.turns) ? z.turns.slice(0, 12) : []).filter((t) => Array.isArray(t) && Number.isInteger(t[0]) && Number.isInteger(t[1]) && Math.abs(t[1]) <= 900).map(([from, ahead]) => [from, ahead]).sort((a, b) => a[0] - b[0]);
  return { name: z.name, turns };
};
const deviceFrom = (d) => Object.fromEntries(Object.entries(DEVICE).map(([k, ok]) => [k, ok(Object.hasOwn(d, k) ? d[k] : undefined)]).filter(([, v]) => v !== undefined));

// Calendar links are https only. A copy running on your own computer may also read from itself.
const plain = (u, local) => u.protocol === "https:" || (local && u.protocol === "http:" && LOCAL.includes(u.hostname));
const safe = (link, request) => URL.canParse(link) && plain(new URL(link), LOCAL.includes(new URL(request.url).hostname));
// Redirects are walked by hand so none can step down to http.
async function follow(link, local) {
  const signal = AbortSignal.timeout(12000);
  for (let hop = 0, at = new URL(link); hop < 6; hop++) {
    if (!plain(at, local)) break;
    const r = await fetch(at.href, { redirect: "manual", signal });
    if (r.ok) return r;
    const to = r.headers.get("location");
    if (r.status < 300 || r.status > 399 || !to) break;
    at = new URL(to, at);
  }
  throw new Error("no calendar");
}

const fileName = (s) => s.replace(/[\/\\\x00-\x1f:*?"<>|]/g, " ").replace(/\s+/g, " ").trim().replace(/^[. ]+/, "").slice(0, 120).trim();

// The covers chosen in a manga setting.
const frontsIn = (data) => new Set(Object.values(data?.fronts ?? {}).filter((id) => typeof id === "string" && HEX16.test(id)));

export default {
  fetch(request, env) {
    const url = new URL(request.url), local = LOCAL.includes(url.hostname);
    // Nothing is ever said in the clear: not the page, not the password, not the Kindle's key.
    if (url.protocol === "http:" && !local) {
      if (request.method !== "GET" && request.method !== "HEAD") return no(403, "Use https.");
      url.protocol = "https:";
      return Response.redirect(url.href, 308);
    }
    if (url.pathname === "/release") return release(env);
    if (!url.pathname.startsWith("/api/")) {
      // The front door goes to your own page, and the homepage is at /?home. With FRONT set to "home" whoever isn't signed
      // in sees the homepage right away; that's for the one site that shows Tindle OS to everybody.
      const guest = env.FRONT === "home" && !/(?:^|; )(?:__Host-)?tindle=/.test(request.headers.get("cookie") ?? "");
      if (url.pathname === "/" && !guest && !url.searchParams.has("home")) return new Response(null, { status: 302, headers: { location: "/my", "cache-control": "no-store" } });
      return env.ASSETS.fetch(request);
    }
    // Without a password, a code or a key there's nothing to ask in there.
    const door = url.pathname === "/api/login" || url.pathname === "/api/pair";
    if (door && !(Number(request.headers.get("content-length") ?? NaN) <= 1000)) return no(413, "That's too much.");
    if (!door && url.pathname !== "/api/music/back" && !request.headers.has("cookie") && !request.headers.has("authorization")) return no(401, "Sign in first.");
    return env.BOX.get(env.BOX.idFromName("mine")).fetch(request);
  },
};

// What the homepage's download button points at: the newest release, once the project is public.
// Asked at most once an hour, however many people come by.
let latest = { at: 0 };
async function release(env) {
  if (!env.REPO) return json({});
  if (Date.now() - latest.at > 36e5) {
    latest = { at: Date.now() };
    try {
      const r = await fetch(`https://api.github.com/repos/${env.REPO}/releases?per_page=1`, { headers: { "user-agent": "tindle-os", accept: "application/vnd.github+json" }, signal: AbortSignal.timeout(6000), cf: { cacheTtl: 600, cacheEverything: true } });
      const got = r.ok ? (await r.json())[0] : null, file = got?.assets?.find((a) => a.name.endsWith(".zip"));
      if (file) latest.found = { version: got.tag_name.replace(/^v/, ""), file: file.browser_download_url, page: `https://github.com/${env.REPO}` };
    } catch (e) { console.warn("release:", e.message); }
    if (!latest.found) latest.at -= 33e5; // nothing there yet: ask again in five minutes
  }
  return latest.found ? json(latest.found, 200, { "cache-control": "public, max-age=600" }) : json({});
}

export class Box extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec(`
      CREATE TABLE IF NOT EXISTS record (key TEXT PRIMARY KEY, at INTEGER, rev INTEGER, data TEXT);
      CREATE INDEX IF NOT EXISTS record_rev ON record (rev);
      CREATE TABLE IF NOT EXISTS book (id TEXT PRIMARY KEY, name TEXT, size INTEGER, state TEXT, at INTEGER);
      CREATE TABLE IF NOT EXISTS piece (book TEXT, n INTEGER, data BLOB, PRIMARY KEY (book, n));
      CREATE TABLE IF NOT EXISTS pass (hash TEXT PRIMARY KEY, who TEXT, at INTEGER, seen INTEGER);
      CREATE TABLE IF NOT EXISTS note (k TEXT PRIMARY KEY, v TEXT);
      CREATE TABLE IF NOT EXISTS cover (book TEXT PRIMARY KEY, data BLOB);
      CREATE TABLE IF NOT EXISTS picture (id TEXT PRIMARY KEY, name TEXT, size INTEGER, at INTEGER, data BLOB);
    `);
    // Columns added after the first version.
    const has = new Set(this.sql.exec("SELECT name FROM pragma_table_info('book')").toArray().map((c) => c.name));
    for (const c of ["shelf TEXT", "series TEXT", "number REAL", "label TEXT", "why TEXT"]) if (!has.has(c.split(" ")[0])) this.sql.exec(`ALTER TABLE book ADD COLUMN ${c}`);
    if (!this.sql.exec("SELECT 1 FROM pragma_table_info('picture') WHERE name = 'kept'").toArray().length) this.sql.exec("ALTER TABLE picture ADD COLUMN kept INTEGER"); // 1: the real one is on the Kindle, and only a small copy is here
  }

  one(q, ...a) { return this.sql.exec(q, ...a).toArray()[0]; }
  note(k, v) {
    if (v === undefined) return JSON.parse(this.one("SELECT v FROM note WHERE k = ?", k)?.v ?? "null");
    this.sql.exec("INSERT OR REPLACE INTO note VALUES (?, ?)", k, JSON.stringify(v));
  }

  // Slow down guessing: eight wrong tries shut the door on that visitor for fifteen minutes, and
  // sixty from anywhere shut it for everyone who never got in before. Browsers already signed in are
  // not affected.
  async doors(request, name) {
    const from = (await sha("from" + address(request.headers.get("cf-connecting-ip") ?? ""))).slice(0, 16);
    return { name, from, all: [[`tries:${name}:${from}`, 8], ...(this.note("known")?.[from] > Date.now() - STAY ? [] : [[`tries:${name}`, 60]])] };
  }
  // One try. Looking and counting happen in one go, so tries sent all at once are counted too.
  knock(doors, ok) {
    const now = Date.now();
    this.sql.exec("DELETE FROM note WHERE k LIKE 'tries:%' AND json_extract(v, '$.at') < ?", now - 9e5);
    if (doors.all.some(([k, most]) => (this.note(k)?.n ?? 0) >= most)) return "shut";
    if (!ok) {
      for (const k of [`tries:${doors.name}:${doors.from}`, `tries:${doors.name}`]) this.note(k, { n: (this.note(k)?.n ?? 0) + 1, at: now });
      return "wrong";
    }
    // Getting it right wipes your own slate, so a few typos never add up to a lockout.
    this.sql.exec("DELETE FROM note WHERE k = ?", doors.all[0][0]);
    if (doors.name === "login") this.note("known", Object.fromEntries([...Object.entries(this.note("known") ?? {}).filter(([k]) => k !== doors.from), [doors.from, now]].slice(-20)));
    return "in";
  }

  // Another password than last time: whoever was signed in with the old one is out.
  async lock() {
    const now = (await sha("lock" + (this.env.PASSWORD ?? ""))).slice(0, 16), was = this.note("lock");
    if (was === now) return;
    if (was) this.sql.exec("DELETE FROM pass WHERE who = 'web'");
    this.note("lock", now);
  }

  async who(request) {
    const bearer = request.headers.get("authorization")?.match(/^Bearer (\w{64})$/)?.[1];
    const cookie = request.headers.get("cookie")?.match(/(?:^|; )(?:__Host-)?tindle=(\w{64})/)?.[1];
    if (!bearer && !cookie) return null;
    const row = this.one("SELECT * FROM pass WHERE hash = ?", await sha(bearer ?? cookie));
    // A key is the Kindle's or the Mac's usage counter's; a cookie is a browser's.
    if (!row || !(bearer ? ["kindle", "usage"] : ["web"]).includes(row.who)) return null;
    if (row.who === "web") {
      if (Date.now() - row.seen > STAY) { this.sql.exec("DELETE FROM pass WHERE hash = ?", row.hash); return null; }
      if (Date.now() - row.seen > 864e5) {
        this.sql.exec("UPDATE pass SET seen = ? WHERE hash = ?", Date.now(), row.hash);
        row.renew = cookie; // and the browser may keep it as long again
      }
    }
    return row;
  }

  // The one cookie. On https its name makes browsers insist that it's ours alone.
  cookie(url, t) {
    const secure = url.protocol === "https:";
    return `${secure ? "__Host-" : ""}tindle=${t}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${t ? STAY / 1000 : 0}${secure ? "; Secure" : ""}`;
  }

  async fetch(request) {
    const url = new URL(request.url), who = {};
    await (this.locked ??= this.lock());
    const reply = await this.answer(request, url, who);
    if (!who.renew || reply.headers.has("set-cookie")) return reply;
    const again = new Response(reply.body, reply);
    again.headers.append("set-cookie", this.cookie(url, who.renew));
    return again;
  }

  async answer(request, url, who) {
    const [, , a, b, c, d] = url.pathname.split("/");
    const did = (m, ...p) => request.method === m && p.every((x, i) => x === [a, b, c][i]);
    try {
      if (did("POST", "login")) return await this.login(request, url);
      if (did("POST", "pair")) return await this.pair(request);
      // Spotify sends people back without our cookie: the one-time state stands in for it.
      if (did("GET", "music", "back")) return (await music.back(this, url)) ?? no(403, "That link has run out. Connect Spotify again.");
      const me = await this.who(request);
      if (!me) return no(401, "Sign in first.");
      who.renew = me.renew;
      // The usage counter may do one thing, and nobody else may do it.
      if (did("PUT", "usage")) return me.who === "usage" ? await this.putUsage(request) : no(403, "Only your Mac can send these.");
      if (me.who === "usage") return no(403, "This key only sends usage numbers.");

      if (a === "kindle" && me.who === "kindle") {
        if (did("POST", "kindle", "sync")) return await this.kindleSync(request, me);
        if (did("GET", "kindle", "books")) return d === "cover" ? this.sendCover(c) : this.sendBook(c);
        if (did("GET", "kindle", "pictures")) return this.sendPicture(c, true);
        // Wallpapers kept or removed on the Kindle itself.
        if (did("PUT", "kindle", "pictures")) return HEX16.test(c ?? "") ? await this.addPicture(request, url, c) : no(400, "That's no wallpaper.");
        if (did("DELETE", "kindle", "pictures")) { this.sql.exec("DELETE FROM picture WHERE id = ?", c ?? ""); return json({}); }
        if (did("PUT", "kindle", "covers")) return await this.addCover(request, c, "b:" + c);
        if (did("GET", "kindle", "covers")) return this.sendFront(c);
        if (did("GET", "kindle", "app")) return this.sendApp(c);
        if (did("GET", "kindle", "look")) return this.sendLook(c);
        if (did("GET", "kindle", "live") && c === "music") return json(await music.state(this));
        if (did("POST", "kindle", "live") && c === "music") return await this.playMusic(request);
        if (did("GET", "kindle", "live") && c === "claude") return json(this.note("usage") ?? { error: "No numbers yet. Connect your Mac on the website." });
        if (request.method === "POST" && b === "books" && url.pathname.endsWith("/got")) return this.gotBook(c, await read(request).catch(() => ({})));
        return no(404, "Nothing here.");
      }
      if (me.who !== "web") return no(403, "Not for the Kindle.");
      // Another site can't make your browser change things here.
      const origin = request.headers.get("origin");
      if (request.method !== "GET" && origin && (!URL.canParse(origin) || new URL(origin).host !== url.host)) return no(403, "Wrong site.");

      if (did("POST", "sync")) {
        const body = await read(request);
        const zone = zoneFrom(body.zone), moved = zone && JSON.stringify(zone) !== JSON.stringify(this.zone());
        if (moved) this.note("zone", zone);
        await this.refreshCalendar(moved && !!this.note("calendar")); // other hours for everything in it
        return json({ ...this.merge(body), ...this.about() });
      }
      if (did("POST", "calendar")) return await this.setCalendar(request);
      if (did("POST", "article")) return await this.article(request);
      if (did("POST", "page")) return await this.page(request);
      if (did("GET", "music") && !b) return json(await music.state(this));
      if (did("POST", "music") && !b) return await this.playMusic(request);
      if (did("GET", "music", "start")) return (await music.start(this, url)) ?? no(400, "Add your Spotify app id first.");
      if (did("PUT", "music", "app")) return music.setApp(this, (await request.json())?.id) ? json(this.about()) : no(400, "A Spotify app id is 32 letters and numbers.");
      if (did("DELETE", "music") && !b) { music.unlink(this); return json(this.about()); }
      if (did("DELETE", "usage")) {
        this.sql.exec("DELETE FROM pass WHERE who = 'usage'");
        this.note("usage", null);
        return json(this.about());
      }
      if (did("POST", "logout")) {
        if (url.searchParams.has("all")) this.sql.exec("DELETE FROM pass WHERE who = 'web'");
        else this.sql.exec("DELETE FROM pass WHERE hash = ?", me.hash);
        const out = json({}, 200, { "set-cookie": this.cookie(url, ""), "clear-site-data": '"cache", "storage"' });
        out.headers.append("set-cookie", "tindle=; Path=/; Max-Age=0"); // what it was called before
        return out;
      }
      if (did("POST", "code")) return await this.code(request);
      if (did("DELETE", "kindle")) { this.sql.exec("DELETE FROM pass WHERE who = 'kindle'"); return json(this.about()); }
      if (did("POST", "books") && !b) return await this.startBook(request);
      if (did("GET", "books") && c === "cover") return this.sendCover(b);
      if (did("GET", "books") && c === "look") return this.showPages(b);
      if (did("PUT", "books") && c === "cover") return await this.addCover(request, b);
      if (did("GET", "covers")) return this.sendFront(b);
      if (did("PUT", "covers")) return await this.addFront(request, b);
      if (did("GET", "pictures")) return this.sendPicture(b);
      if (did("POST", "pictures")) return await this.addPicture(request, url);
      if (did("DELETE", "pictures")) { this.sql.exec("DELETE FROM picture WHERE id = ?", b); return json(this.about()); }
      if (did("PUT", "books")) return await this.addPiece(request, b, Number(c));
      if (did("POST", "books") && c === "ready") return this.finishBook(b);
      if (did("DELETE", "books")) { this.dropBook(b); return json(this.about()); }
      return no(404, "Nothing here.");
    } catch (e) {
      if (e instanceof SyntaxError) return no(400, "That didn't look right.");
      if (/SQLITE_FULL/.test(e?.message)) return no(507, "The mailbox is full until your Kindle picks up what's waiting.");
      console.error(e);
      return no(500, "Something broke.");
    }
  }

  async login(request, url) {
    if ((this.env.PASSWORD ?? "").length < 12) return no(503, "This site has no password yet, or one shorter than 12 characters. Nobody can sign in until that's fixed.");
    // Comparing hashes keeps timing from leaking the password.
    const { password } = await read(request);
    const ok = (await sha("tindle" + password)) === (await sha("tindle" + this.env.PASSWORD));
    const how = this.knock(await this.doors(request, "login"), ok);
    if (how === "shut") return no(429, "Too many tries. Wait fifteen minutes.");
    if (how === "wrong") return no(401, "That's not it.");
    const t = token();
    this.sql.exec("INSERT INTO pass VALUES (?, 'web', ?, ?)", await sha(t), Date.now(), Date.now());
    return json({}, 200, { "set-cookie": this.cookie(url, t) });
  }

  async code(request) {
    const what = (await request.json().catch(() => null))?.for === "usage" ? "usage" : "kindle";
    const letters = "ABCDEFGHJKLMNPQRSTUVWXYZ"; // easy to type on the Kindle
    const code = [...crypto.getRandomValues(new Uint8Array(8))].map((n) => letters[n % 24]).join("");
    this.note("code", { code, for: what, until: Date.now() + 6e5 });
    return json({ code });
  }

  async pair(request) {
    const { code, for: meant } = await read(request), doors = await this.doors(request, "pair");
    const want = this.note("code");
    const how = this.knock(doors, !!want && Date.now() <= want.until && code === want.code);
    if (how === "shut") return no(429, "Too many tries. Wait fifteen minutes.");
    if (how === "wrong") return no(403, "Wrong code.");
    const what = want.for ?? "kindle";
    // Whoever says what they are can't use up, or replace, the other one's place.
    if (meant && meant !== what) return no(403, "That code is for something else.");
    this.note("code", null);
    const key = token();
    this.sql.exec("DELETE FROM pass WHERE who = ?", what); // one of each, one key each
    if (what === "kindle") this.note("device", null); // and nothing is known about the new one yet
    this.sql.exec("INSERT INTO pass VALUES (?, ?, ?, NULL)", await sha(key), what, Date.now());
    return json({ key, for: what });
  }

  async playMusic(request) {
    const what = (await request.json())?.do;
    return music.DOES.includes(what) ? json(await music.control(this, what)) : no(400, "That didn't look right.");
  }

  async putUsage(request) {
    const text = await request.text();
    if (text.length > 20000) return no(413, "That's too much.");
    this.note("usage", usageFrom(JSON.parse(text)));
    return json({});
  }

  // Where you are, in the shape zoneFrom gives.
  zone() { return zoneFrom(this.note("zone")); }

  // Two sides changed the same record, and the one who sends hasn't seen what the other did. For settings and books
  // the sender says which fields it touched, so those are weighed one by one: the newest of each stays.
  // Without that, choosing a text size here and margins on the Kindle threw one of them away.
  blend(key, old, data, fields, at) {
    const ages = this.note("ages:" + key) ?? {}, out = { ...old.data };
    for (const f of fields) if ((ages[f] ?? 0) <= at) { if (data[f] === undefined) delete out[f]; else out[f] = data[f]; ages[f] = at; }
    this.note("ages:" + key, ages);
    return out;
  }

  // Newest change to a thing wins; hand back everything the caller hasn't seen.
  merge({ since = 0, changes = [] }, kindle) {
    let rev = this.note("rev") ?? 0;
    since = Number(since) || 0;
    const refused = [];
    const limit = Math.floor(Date.now() / 1000) + 86400;
    const mine = new Map();
    for (const c of Array.isArray(changes) ? changes.slice(0, 20000) : []) {
      let data = JSON.stringify(c?.data ?? null), blended = false;
      // t things, m marks, h highlights, w words, r reading by day, b books on the Kindle, s settings,
      // f focus rounds by day.
      // Events (e) only ever come from the calendar link.
      if (!/^[tmhwrsbf]:.{1,200}$/.test(c?.key) || !Number.isFinite(c.at) || data.length > 60000 || data[0] !== "{") { if (typeof c?.key === "string") refused.push(c.key.slice(0, 202)); continue; }
      let at = Math.min(Math.floor(c.at), limit);
      const old = this.one("SELECT at, rev, data FROM record WHERE key = ?", c.key), letter = c.key[0], unseen = old && old.rev > since;
      if (old) old.data = JSON.parse(old.data);
      const fields = (letter === "s" || letter === "b") && Array.isArray(c.fields) ? c.fields.filter((f) => typeof f === "string" && f !== "at" && f !== "__proto__").slice(0, 60) : null;
      if (fields?.length && !old?.data.gone) {
        c.data = this.blend(c.key, unseen ? old : { data: c.data }, c.data, fields, at);
        if (unseen) { at = Math.max(at, old.at); c.data.at = at; data = JSON.stringify(c.data); blended = true; }
      } else if (kindle && letter === "b" && unseen && old.data.remove && !c.data.gone) {
        // You read on in a book the website was told to remove: it still goes.
        c.data.remove = old.data.remove; at = Math.max(at, old.at); c.data.at = at; data = JSON.stringify(c.data); blended = true;
      }
      if (old && old.at > at) continue;
      // A picture of your own that the manga setting lets go of is deleted.
      if (c.key === "s:manga" && old) {
        const kept = frontsIn(c.data);
        for (const id of frontsIn(old.data)) if (!kept.has(id)) this.sql.exec("DELETE FROM cover WHERE book = ?", "f:" + id);
      }
      this.sql.exec("INSERT OR REPLACE INTO record VALUES (?, ?, ?, ?)", c.key, at, ++rev, data);
      if (!blended) mine.set(c.key, rev); // a blend is news to the sender too
    }
    this.note("rev", rev);
    const out = this.sql.exec("SELECT key, at, rev, data FROM record WHERE rev > ? ORDER BY rev", since).toArray()
      .filter((r) => mine.get(r.key) !== r.rev)
      .map((r) => ({ key: r.key, at: r.at, data: JSON.parse(r.data) }))
      .filter((r) => since || !(r.key.startsWith("e:") && r.data.gone)); // whoever starts fresh needn't hear what's over
    return { rev, changes: out, ...(refused.length ? { refused } : {}) };
  }

  about() {
    const kindle = this.one("SELECT at, seen FROM pass WHERE who = 'kindle'");
    return {
      books: this.sql.exec("SELECT id, name, size, state, at, shelf, series, number, label, why, id IN (SELECT book FROM cover) AS cover FROM book WHERE state != 'arriving' ORDER BY at DESC LIMIT 3000").toArray(),
      kindle: kindle ? { seen: kindle.seen } : null,
      calendar: this.calendar(),
      room: { used: this.waiting(), most: ROOM },
      music: music.linked(this),
      usage: this.note("usage"),
      pictures: this.sql.exec("SELECT id, name, size, at, kept FROM picture ORDER BY at DESC").toArray(),
      device: this.note("device"),
      power: this.note("power") ?? [],
      covers: this.sql.exec("SELECT substr(book, 3) AS id FROM cover WHERE book LIKE 'b:%'").toArray().map((c) => c.id),
      build: APP.build, version: APP.version,
    };
  }

  // Bytes waiting here for the Kindle.
  waiting() { return this.one("SELECT COALESCE(SUM(size), 0) AS n FROM book WHERE state != 'delivered'").n; }

  // The calendar link opens the whole calendar to anyone who has it, so only its host is ever told.
  calendar() {
    const cal = this.note("calendar");
    if (!cal) return null;
    const events = this.one(`SELECT COUNT(*) AS n FROM record WHERE ${under("e")} AND json_extract(data, '$.gone') IS NULL`).n;
    return { host: URL.canParse(cal.url) ? new URL(cal.url).host : "", checked: cal.checked, events, ...(cal.error ? { error: cal.error } : {}) };
  }

  async kindleSync(request, me) {
    const body = await read(request);
    await this.refreshCalendar();
    const reply = this.merge(body, true), zone = this.zone();
    this.settled(Number(body.since) || 0, body.device?.reading);
    this.sweep();
    this.sql.exec("UPDATE pass SET seen = ? WHERE hash = ?", Date.now(), me.hash);
    if (body.device && typeof body.device === "object") {
      const device = deviceFrom(body.device);
      this.note("device", device);
      this.powerNow(device.battery, device.since);
    }
    reply.books = this.sql.exec("SELECT id, name, size, shelf, series, number, label, id IN (SELECT book FROM cover) AS cover FROM book WHERE state = 'waiting' ORDER BY series, number, at").toArray();
    reply.pictures = this.sql.exec("SELECT id, size, kept FROM picture").toArray();
    reply.now = Math.floor(Date.now() / 1000); // the right time, and where you are
    if (zone?.turns.length) reply.zone = zone;
    reply.build = APP.build;
    reply.looks = Object.fromEntries(Object.entries(APP.looks).map(([id, l]) => [id, l.sha]));
    const features = JSON.parse(this.one("SELECT data FROM record WHERE key = 's:features'")?.data ?? "null");
    if (["bar", "more"].includes(features?.claude)) reply.claude = this.note("usage") ?? undefined;
    return json(reply);
  }

  // The Kindle was told to let these go in an earlier sync, and it's back again: so they're gone, also
  // when it had nothing left to remove. Except the one that's open right now.
  settled(told, open) {
    let rev = this.note("rev") ?? 0;
    for (const r of this.sql.exec(`SELECT key, at, data FROM record WHERE ${under("b")} AND rev <= ? AND key != ? AND json_extract(data, '$.remove') = 1 AND json_extract(data, '$.gone') IS NULL`, told, "b:" + open).toArray()) {
      this.sql.exec("INSERT OR REPLACE INTO record VALUES (?, ?, ?, ?)", r.key, r.at + 1, ++rev, JSON.stringify({ ...JSON.parse(r.data), remove: undefined, gone: true }));
    }
    this.note("rev", rev);
  }

  // What nobody needs any more: uploads that never finished, books nobody fetched in a month, the slips and covers of
  // the ones that arrived last week (the Kindle has sent its own by then), and calendar events that were taken back
  // a season ago.
  sweep() {
    for (const b of this.sql.exec("SELECT id FROM book WHERE (state = 'arriving' AND at < ?) OR (state = 'delivered' AND at < ?) OR (state = 'waiting' AND at < ?)", Date.now() - 36e5, Date.now() - 7 * 864e5, Date.now() - WAIT).toArray()) this.dropBook(b.id);
    this.sql.exec(`DELETE FROM record WHERE ${under("e")} AND at < ? AND json_extract(data, '$.gone') = 1`, Math.floor(Date.now() / 1000) - 90 * 86400);
  }

  // The battery as it was at past syncs, for the line on the website: one in half an hour, 120 at most.
  // When the Kindle starts its own count over (`since`), so does the line.
  powerNow(battery, since) {
    let past = this.note("power") ?? []; const now = Date.now();
    if (since && since !== this.note("since")) { past = []; this.note("since", since); this.note("power", past); }
    if (battery === undefined || (past.length && now - past.at(-1).at < 18e5)) return;
    this.note("power", [...past, { at: now, battery }].slice(-120));
  }

  async setCalendar(request) {
    const sent = (await read(request)).url ?? "";
    let link = typeof sent === "string" ? sent.trim().replace(/^webcal:\/\//i, "https://") : null;
    if (link && !(link.length <= 2000 && safe(link, request))) return no(400, "Paste a calendar link that starts with https:// or webcal://.");
    if (link === null) return no(400, "That didn't look right.");
    const old = this.note("calendar")?.url;
    this.note("calendar", link ? { url: link, checked: 0, local: LOCAL.includes(new URL(request.url).hostname) } : null);
    await this.refreshCalendar(true, old !== this.note("calendar")?.url);
    return json({ ...this.merge({}), ...this.about() });
  }

  // Look at the calendar link at most once an hour, and only store what changed.
  async refreshCalendar(now, different) {
    const cal = this.note("calendar");
    if (!now && (!cal || Date.now() - cal.checked < 36e5)) return;
    let found = [];
    if (cal) {
      cal.checked = Date.now();
      try {
        const r = await follow(cal.url, cal.local);
        const day = (n) => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10), text = new TextDecoder().decode(await take(r, 1e7));
        if (this.note("calendar")?.url !== cal.url) return; // taken away or changed while we were reading it
        found = readCalendar(text, this.zone() ?? "UTC", day(-31), day(120)).slice(0, 1500);
        delete cal.error;
      } catch {
        // Never the reason: a fetch's own words can carry the link, which is a secret.
        console.warn("calendar: couldn't read it");
        if (this.note("calendar")?.url !== cal.url) return;
        cal.error = "Couldn't read that calendar link.";
        this.note("calendar", cal);
        if (!different) return; // a hiccup: keep showing the last good copy
      }
      this.note("calendar", cal);
    }
    const old = new Map(this.sql.exec(`SELECT key, data FROM record WHERE ${under("e")}`).toArray().map((r) => [r.key, JSON.parse(r.data)]));
    let rev = this.note("rev") ?? 0;
    const at = Math.floor(Date.now() / 1000);
    const save = (key, data) => this.sql.exec("INSERT OR REPLACE INTO record VALUES (?, ?, ?, ?)", key, at, ++rev, JSON.stringify(data));
    for (const e of found) {
      const key = "e:" + (await sha([e.uid, e.day, e.time, e.text].join("|"))).slice(0, 20);
      if (!old.has(key) || old.get(key).gone) save(key, { text: e.text, day: e.day, time: e.time, at });
      old.delete(key);
    }
    for (const [key, data] of old) if (!data.gone) save(key, { ...data, gone: true, at });
    this.note("rev", rev);
  }

  async article(request) {
    const { url } = await read(request);
    if (!/^https?:\/\/\S+$/i.test(url ?? "")) return no(400, "That isn't a web address.");
    const get = (u) => fetch(u, { signal: AbortSignal.timeout(15000), headers: { "user-agent": "Mozilla/5.0 (compatible; reader)", accept: "text/html,image/*;q=0.9,*/*;q=0.5" } });
    let page;
    try {
      const r = await get(url);
      if (r.ok && /html/.test(r.headers.get("content-type") ?? "")) page = readPage(new TextDecoder().decode(await take(r, 4e6)), r.url || url);
    } catch { return no(502, "Couldn't open that page."); }
    if (!page) return no(422, "Couldn't find an article on that page. It may need a login or load its text later.");
    return this.shelve((fileName(page.title) || "Article") + ".epub", await bind(page, url, get));
  }

  async page(request) {
    const big = () => no(413, "That page is over 8 MB.");
    if (Number(request.headers.get("content-length")) > 2.5 * MOST) return big();
    const { name, html, size } = await read(request);
    if (typeof html !== "string" || !html.trim()) return no(400, "That page is empty.");
    if (new TextEncoder().encode(html).length > MOST) return big();
    const title = (typeof name === "string" && fileName(name.replace(/\.(html?|jsx|tsx|svg|pdf)$/i, ""))) || fileName(titleOf(html)) || "Artifact";
    const made = await printPage(this.env, html, title, size); // a PDF that looks like it, or a book to read
    if (!made.data) return no(made.status, made.error);
    if (this.waiting() + made.data.length > ROOM) return no(507, "The mailbox is full until your Kindle picks up what's waiting.");
    return this.shelve(`${title}.${made.kind}`, made.data, "artifacts", { title, kind: made.kind, ...made.report });
  }

  // Something made here joins a shelf. `made` is what there is to say about it.
  shelve(name, data, shelf = "articles", made) {
    const id = token().slice(0, 16);
    this.sql.exec("INSERT INTO book (id, name, size, state, at, shelf) VALUES (?, ?, ?, 'arriving', ?, ?)", id, name, data.length, Date.now(), shelf);
    for (let n = 0; n * PIECE < data.length; n++) this.sql.exec("INSERT INTO piece VALUES (?, ?, ?)", id, n, data.slice(n * PIECE, (n + 1) * PIECE).buffer);
    return this.finishBook(id, made && { made: { id, ...made } });
  }

  async startBook(request) {
    const { name, size, shelf, series, number, label } = await read(request);
    const tidy = (s, n) => (typeof s === "string" && s.trim() ? s.replace(/[\/\\\x00-\x1f]/g, "-").replace(/^\.+/, "").trim().slice(0, n) : null);
    if (typeof name !== "string" || name.length > 200 || !KINDS.test(name)) return no(415, "The Kindle can't open that kind of file.");
    if (!(Number.isInteger(size) && size > 0)) return no(400, "That file is empty.");
    this.sweep(); // uploads that never finished don't get to hold on to space
    if (this.waiting() + size > ROOM) return no(507, "The mailbox is full until your Kindle picks up what's waiting.");
    const id = token().slice(0, 16);
    this.sql.exec("INSERT INTO book (id, name, size, state, at, shelf, series, number, label) VALUES (?, ?, ?, 'arriving', ?, ?, ?, ?, ?)",
      id, tidy(name, 200), size, Date.now(), shelf === "manga" ? "manga" : "books", tidy(series, 120), Number.isFinite(number) ? number : null, tidy(label, 20));
    return json({ id, piece: PIECE });
  }

  async addPiece(request, id, n) {
    const book = this.one("SELECT size FROM book WHERE id = ? AND state = 'arriving'", id);
    const data = await request.arrayBuffer();
    if (!book || !Number.isInteger(n) || n < 0 || n * PIECE >= book.size || data.byteLength > PIECE) return no(400, "That piece doesn't fit.");
    this.sql.exec("INSERT OR REPLACE INTO piece VALUES (?, ?, ?)", id, n, data);
    return json({});
  }

  finishBook(id, more) {
    const book = this.one("SELECT * FROM book WHERE id = ? AND state = 'arriving'", id);
    const got = this.one("SELECT COALESCE(SUM(LENGTH(data)), 0) AS n FROM piece WHERE book = ?", id).n;
    if (!book || got !== book.size) return no(400, "Some of the book is missing.");
    // Sending the same thing again replaces the earlier one.
    for (const b of this.sql.exec("SELECT id FROM book WHERE name = ? AND series IS ? AND id != ? AND state != 'arriving'", book.name, book.series, id).toArray()) this.dropBook(b.id);
    this.sql.exec("UPDATE book SET state = 'waiting', at = ? WHERE id = ?", Date.now(), id);
    return json({ ...this.about(), ...more });
  }

  dropBook(id) {
    this.sql.exec("DELETE FROM piece WHERE book = ?", id);
    this.sql.exec("DELETE FROM cover WHERE book = ?", id);
    this.sql.exec("DELETE FROM book WHERE id = ?", id);
  }

  picture(row) {
    if (!row) return no(404, "No such picture.");
    const png = new Uint8Array(row.data, 0, 4)[0] === 137;
    return new Response(row.data, { headers: { "content-type": png ? "image/png" : "image/jpeg", "cache-control": "private, max-age=31536000, immutable", "x-content-type-options": "nosniff" } });
  }
  sendCover(id) { return this.picture(this.one("SELECT data FROM cover WHERE book = ?", id)); }
  // The Kindle only ever gets the real one, never the small copy.
  sendPicture(id, real) { return this.picture(this.one(`SELECT data FROM picture WHERE id = ?${real ? " AND kept IS NULL" : ""}`, id)); }

  // Only real pictures get stored, whatever the sender calls them.
  async pictureFrom(request, most) {
    const data = await request.arrayBuffer(), b = new Uint8Array(data);
    const ok = (b[0] === 137 && b[1] === 80 && b[2] === 78 && b[3] === 71) || (b[0] === 255 && b[1] === 216 && b[2] === 255);
    return ok && b.length <= most ? data : null;
  }
  // A cover belongs to a book sent from here, or to one the Kindle told us about ("b:…").
  async addCover(request, id, record) {
    const data = await this.pictureFrom(request, 6e5);
    const known = record ? this.one("SELECT 1 FROM record WHERE key = ?", record) : this.one("SELECT 1 FROM book WHERE id = ?", id);
    if (!data || !known) return no(400, "That cover doesn't fit.");
    this.sql.exec("INSERT OR REPLACE INTO cover VALUES (?, ?)", record ?? id, data);
    return json({});
  }
  // A cover is found under its book, or among your own.
  sendFront(id) { return this.picture(this.one("SELECT data FROM cover WHERE book IN (?, ?)", "b:" + id, "f:" + id)); }
  // Your own picture for a manga, under an id the website made up.
  async addFront(request, id) {
    const data = await this.pictureFrom(request, 6e5);
    if (!data || !HEX16.test(id)) return no(400, "That cover doesn't fit.");
    const own = () => this.one("SELECT COUNT(*) AS n FROM cover WHERE book LIKE 'f:%'").n;
    if (own() >= 60) { // first let go of any that were uploaded and never chosen
      const used = frontsIn(JSON.parse(this.one("SELECT data FROM record WHERE key = 's:manga'")?.data ?? "null"));
      for (const { book } of this.sql.exec("SELECT book FROM cover WHERE book LIKE 'f:%'").toArray()) if (!used.has(book.slice(2))) this.sql.exec("DELETE FROM cover WHERE book = ?", book);
      if (own() >= 60) return no(507, "That's sixty covers of your own. Change one first.");
    }
    this.sql.exec("INSERT OR REPLACE INTO cover VALUES (?, ?)", "f:" + id, data);
    return json({});
  }
  async addPicture(request, url, id) {
    // From the Kindle: `small` says how big the real one is, which stays there. This is what's shown here from now on.
    const real = id ? Number(url.searchParams.get("small")) : 0, small = Number.isInteger(real) && real > 0;
    const data = await this.pictureFrom(request, small ? 3e5 : 19e5);
    if (!data) return no(400, "That picture is too big or isn't a picture.");
    if (small && this.one("SELECT 1 FROM picture WHERE id = ?", id)) { this.sql.exec("UPDATE picture SET data = ?, size = ?, kept = 1 WHERE id = ?", data, real, id); return json({}); }
    if (this.one("SELECT COUNT(*) AS n FROM picture WHERE id <> ?", id ?? "").n >= 100) return no(507, "That's a hundred wallpapers. Remove one first.");
    this.sql.exec("INSERT OR REPLACE INTO picture (id, name, size, at, data, kept) VALUES (?, ?, ?, ?, ?, ?)", id ?? token().slice(0, 16), (url.searchParams.get("name") ?? "").slice(0, 100), small ? real : data.byteLength, Date.now(), data, small ? 1 : null);
    return json(id ? {} : this.about());
  }

  // A look for the calendar, whole: its code and its drawings.
  sendLook(id) {
    const l = Object.hasOwn(APP.looks, id) && APP.looks[id];
    return l ? new Response(APP.bytes.slice(l.at, l.at + l.size), { headers: { "content-type": "application/json", "cache-control": "no-store" } }) : no(404, "No such look.");
  }

  sendApp(sha) {
    if (!sha) return json({ build: APP.build, files: APP.files.map(({ name, sha, size }) => ({ name, sha, size })) });
    const f = APP.files.find((f) => f.sha === sha);
    if (!f) return no(404, "No such file.");
    return new Response(APP.bytes.slice(f.at, f.at + f.size), { headers: { "content-type": "application/octet-stream", "cache-control": "no-store" } });
  }

  sendBook(id) {
    const book = this.one("SELECT * FROM book WHERE id = ? AND state = 'waiting'", id);
    if (!book) return no(404, "No such book.");
    let n = 0;
    const last = Math.ceil(book.size / PIECE);
    const body = new ReadableStream({
      pull: (out) => {
        if (n >= last) return out.close();
        out.enqueue(new Uint8Array(this.one("SELECT data FROM piece WHERE book = ? AND n = ?", id, n++).data));
      },
    });
    return new Response(body, { headers: { "content-type": "application/octet-stream", "content-length": String(book.size), "cache-control": "no-store" } });
  }

  // An artifact that's waiting, to look at first: the very pages the Kindle gets.
  showPages(id) {
    const b = this.one("SELECT name FROM book WHERE id = ? AND shelf = 'artifacts'", id), r = b ? this.sendBook(id) : no(404, "It's on your Kindle by now."), epub = /\.epub$/i.test(b?.name);
    if (r.ok) for (const [k, v] of [["content-type", epub ? "application/epub+zip" : "application/pdf"], ["content-disposition", epub ? `attachment; filename*=UTF-8''${encodeURIComponent(b.name).replace(/['()*]/g, (c) => "%" + c.charCodeAt(0).toString(16))}` : "inline"], ["x-content-type-options", "nosniff"], ["x-frame-options", "DENY"]]) r.headers.set(k, v);
    return r;
  }

  // The Kindle has it safely, so the copy here can go. The name stays as a record. Or it didn't fit or came in pieces:
  // then it stays, with the reason.
  gotBook(id, { failed }) {
    if (failed) {
      this.sql.exec("UPDATE book SET why = ? WHERE id = ? AND state = 'waiting'", failed === "room" ? "room" : "broken", id);
      return json({});
    }
    this.sql.exec("DELETE FROM piece WHERE book = ?", id);
    this.sql.exec("UPDATE book SET state = 'delivered', why = NULL, at = ? WHERE id = ? AND state = 'waiting'", Date.now(), id);
    return json({});
  }
}
