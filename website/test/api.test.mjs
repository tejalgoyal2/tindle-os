// Starts its own copy of the website (empty, on its own port), with Spotify and Cloudflare's browser
// played by stand-ins, and stops it afterwards. REAL_BROWSER=1 keeps the real browser binding:
// wrangler then needs a Chrome, and downloads one if it has none.
import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { createHash, randomBytes } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { plist } from "../../extras/claude-usage.mjs";
import { slim } from "../public/files.js";
import { named, printPage, runnable, staged } from "../src/page.js";

const real = !!process.env.REAL_BROWSER;
const PORT = 8797, SPOTIFY = 8798;
const base = `http://localhost:${PORT}`;
const password = randomBytes(12).toString("hex");
const at = (p) => fileURLToPath(new URL("../" + p, import.meta.url));
const temp = mkdtempSync(join(tmpdir(), "tindle-test-"));
const config = JSON.parse(readFileSync(at("wrangler.jsonc"), "utf8").replace(/^\s*\/\/.*$/gm, ""));
config.main = at(config.main);
config.assets.directory = at(config.assets.directory);
config.vars = { PASSWORD: password, FRONT: "home", MUSIC_ACCOUNTS: `http://127.0.0.1:${SPOTIFY}`, MUSIC_API: `http://127.0.0.1:${SPOTIFY}` };
const configs = ["-c", join(temp, "wrangler.json")];
if (!real) {
  delete config.browser;
  config.services = [{ binding: "BROWSER", service: "fake-browser" }];
  // Says back what it was asked to print, and fails the ways the real one does when the page asks it to.
  writeFileSync(join(temp, "browser.js"), `import { WorkerEntrypoint } from "cloudflare:workers";
export default class extends WorkerEntrypoint {
  fetch() { return new Response("fake"); }
  quickAction(action, { html, ...options }) {
    if (html.includes("FAIL-DAILY")) return new Response("Browser time limit exceeded for today", { status: 429 });
    if (html.includes("FAIL-RATE")) return Response.json({ success: false, errors: [{ code: 2001, message: "Rate limit exceeded" }] }, { status: 429 });
    if (html.includes("FAIL-BLANK")) return Response.json({ success: false }, { status: 422 });
    return new Response("%PDF-1.7\\n" + JSON.stringify({ action, options }));
  }
}`);
  writeFileSync(join(temp, "browser.json"), JSON.stringify({ name: "fake-browser", main: "browser.js", compatibility_date: config.compatibility_date }));
  configs.push("-c", join(temp, "browser.json"));
}
writeFileSync(join(temp, "wrangler.json"), JSON.stringify(config));

// Spotify, as far as we use it.
const spotify = { calls: [], live: 3600, playing: true, volume: 50, answer: 0, reason: "", refresh: "r1", dead: false, challenge: "", made: 0 };
const fake = createServer(async (q, r) => {
  let body = "";
  for await (const piece of q) body += piece;
  const u = new URL(q.url, "http://x"), say = (status, data) => { r.statusCode = status; r.end(data ? JSON.stringify(data) : ""); };
  spotify.calls.push(q.method + " " + u.pathname + u.search);
  if (u.pathname === "/api/token") {
    const f = new URLSearchParams(body);
    if (f.get("client_secret")) return say(400, { error: "no secrets here" });
    if (f.get("grant_type") === "authorization_code") {
      const ok = f.get("code") === "good" && createHash("sha256").update(f.get("code_verifier")).digest("base64url") === spotify.challenge;
      return ok ? say(200, { access_token: "a" + ++spotify.made, expires_in: spotify.live, refresh_token: spotify.refresh }) : say(400, { error: "invalid_grant" });
    }
    if (spotify.dead || f.get("refresh_token") !== spotify.refresh) return say(400, { error: "invalid_grant" });
    spotify.refresh = "r" + (++spotify.made + 1); // rotates, and the old one stops working
    return say(200, { access_token: "a" + spotify.made, expires_in: spotify.live, refresh_token: spotify.refresh });
  }
  if (!/^Bearer a\d+$/.test(q.headers.authorization)) return say(401);
  if (spotify.answer) return say(spotify.answer, spotify.answer === 204 ? null : { error: { message: spotify.reason } });
  if (q.method === "GET") return say(200, {
    is_playing: spotify.playing, progress_ms: 65400, device: { name: "Phone", volume_percent: spotify.volume },
    item: { name: "Tide", duration_ms: 200000, artists: [{ name: "One" }, { name: "Two" }], album: { name: "Harbour", images: [{ url: "x" }] } },
  });
  if (u.pathname.endsWith("/play")) spotify.playing = true;
  if (u.pathname.endsWith("/pause")) spotify.playing = false;
  if (u.pathname.endsWith("/volume")) spotify.volume = Number(u.searchParams.get("volume_percent"));
  say(204);
}).listen(SPOTIFY, "127.0.0.1");

const dev = spawn(at("node_modules/.bin/wrangler"), ["dev", ...configs, "--port", String(PORT), "--host", `localhost:${PORT}`, "--persist-to", join(temp, "state"), "--inspector-port", "0", "--show-interactive-dev-session=false"],
  { cwd: temp, stdio: ["ignore", "pipe", "pipe"], detached: true, env: { ...process.env, CI: "1", WRANGLER_SEND_METRICS: "false" } });
let said = "";
for (const out of [dev.stdout, dev.stderr]) out.on("data", (d) => { said += d; });
const stop = () => { try { process.kill(-dev.pid); } catch {} fake.close(); rmSync(temp, { recursive: true, force: true }); };
process.on("exit", stop);
process.on("uncaughtException", (e) => { console.error(said.slice(-3000)); console.error(e); process.exit(1); });
for (let i = 0; ; i++) {
  if (await fetch(base + "/guide").then((r) => r.ok, () => false)) break;
  assert.ok(i < 120 && dev.exitCode === null, "the website didn't start:\n" + said);
  await new Promise((done) => setTimeout(done, 500));
}

const hit = (path, method = "GET", body, headers = {}) =>
  fetch(base + "/api/" + path, { method, headers, body: body instanceof Uint8Array ? body : body && JSON.stringify(body) });

assert.equal((await hit("sync", "POST", {})).status, 401, "needs a login");
assert.equal((await hit("login", "POST", { password: "nope" })).status, 401, "wrong password refused");
const signed = await hit("login", "POST", { password });
assert.equal(signed.status, 200);
const web = { cookie: signed.headers.get("set-cookie").split(";")[0] };
assert.equal((await hit("code", "POST", {}, { ...web, origin: "https://evil.example" })).status, 403, "other sites refused");

for (let i = 0; i < 5; i++) assert.equal((await hit("login", "POST", { password: "typo" + i })).status, 401);
assert.equal((await hit("login", "POST", { password })).status, 200, "five typos don't lock you out");
for (let i = 0; i < 5; i++) assert.equal((await hit("login", "POST", { password: "typo" + i })).status, 401, "and they're forgiven afterwards");
assert.equal((await hit("login", "POST", { password })).status, 200);
assert.equal((await hit("login", "POST", { password: "x".repeat(2000) })).status, 413, "nobody needs that long to say a password");
assert.equal((await hit("login", "POST", new TextEncoder().encode("null"))).status, 401, "nothing at all is a wrong password too");
assert.equal((await hit("code", "POST", {}, { ...web, origin: "null" })).status, 403, "a page without an address is another site");
{ // Twenty guesses at the same moment are twenty guesses.
  const all = await Promise.all(Array.from({ length: 20 }, (_, i) => hit("login", "POST", { password: "burst" + i }, { "cf-connecting-ip": "2001:db8:1:2::" + i })));
  const said = all.map((r) => r.status);
  assert.ok(said.filter((s) => s === 401).length <= 8 && said.filter((s) => s === 429).length >= 12, "a burst is stopped, also from many addresses of one line: " + said);
}
{ // Signing out here, and everywhere.
  const enter = async () => ({ cookie: (await hit("login", "POST", { password }, { "cf-connecting-ip": "192.0.2.7" })).headers.get("set-cookie").split(";")[0] });
  const [a, b] = [await enter(), await enter()];
  const out = await hit("logout", "POST", {}, a);
  assert.match(out.headers.get("clear-site-data"), /storage/, "the browser forgets what it kept");
  assert.deepEqual([(await hit("sync", "POST", {}, a)).status, (await hit("sync", "POST", {}, b)).status], [401, 200]);
}
const { code } = await (await hit("code", "POST", {}, web)).json();
assert.equal((await hit("pair", "POST", { code: "AAAAAAAA" })).status, 403, "wrong code refused");
const { key } = await (await hit("pair", "POST", { code })).json();
const kindle = { authorization: "Bearer " + key };
assert.equal((await hit("pair", "POST", { code })).status, 403, "a code works once");
assert.equal((await hit("sync", "POST", {}, kindle)).status, 403, "the Kindle's key can't use the website's side");

// The front door goes to your own page when you're signed in. Everybody else sees the homepage, on the site that wants that.
{ const r = await fetch(base + "/", { headers: web, redirect: "manual" }); assert.equal(r.status, 302); assert.equal(new URL(r.headers.get("location"), base).pathname, "/my"); }
{ const r = await fetch(base + "/", { redirect: "manual" }); assert.equal(r.status, 200); assert.match(await r.text(), /<h1>Tindle OS<\/h1>/, "a guest gets the homepage"); }
assert.match(await (await fetch(base + "/setup.txt")).text(), /NEVER HAPPEN/, "and an AI its instructions");
const front = await fetch(base + "/?home");
assert.match(await (await fetch(base + "/?home", { headers: web })).text(), /<h1>Tindle OS<\/h1>/, "the homepage is still there");
assert.equal((await fetch(base + "/guide")).status, 200); assert.equal((await fetch(base + "/release")).status, 200);
assert.match((await fetch(base + "/my")).headers.get("x-robots-tag") ?? "", /noindex/, "search engines stay out of the private side");
assert.match(front.headers.get("content-security-policy"), /default-src 'none'.*frame-ancestors 'none'/, "strict page rules");
assert.match(signed.headers.get("set-cookie"), /HttpOnly; SameSite=Strict/, "the login cookie is out of reach of scripts and other sites");
for (const [path, method] of [["sync", "POST"], ["books", "POST"], ["article", "POST"], ["calendar", "POST"], ["code", "POST"], ["kindle", "DELETE"], ["kindle/sync", "POST"], ["kindle/books/x", "GET"]])
  assert.equal((await hit(path, method, method === "GET" ? undefined : {})).status, 401, `${path} is shut without a login`);

const id = "test" + Date.now(), t = Math.floor(Date.now() / 1000);
const at0 = (await (await hit("sync", "POST", {}, web)).json()).rev;
await hit("sync", "POST", { since: at0, changes: [{ key: "t:" + id, at: t, data: { id, text: "from web", kind: "todo", day: "2026-12-25", at: t } }] }, web);
let got = await (await hit("kindle/sync", "POST", { since: at0 }, kindle)).json();
assert.equal(got.changes.find((c) => c.key === "t:" + id).data.text, "from web", "web change reaches the Kindle");
await hit("kindle/sync", "POST", { since: got.rev, changes: [{ key: "t:" + id, at: t - 50, data: { text: "stale" } }] }, kindle);
let all = await (await hit("sync", "POST", { since: 0 }, web)).json();
assert.equal(all.changes.find((c) => c.key === "t:" + id).data.text, "from web", "an older edit loses");
await hit("kindle/sync", "POST", { since: got.rev, changes: [{ key: `m:${id}|2026-12-25`, at: t + 1, data: { done: true, at: t + 1 } }] }, kindle);
all = await (await hit("sync", "POST", { since: got.rev }, web)).json();
assert.equal(all.changes.find((c) => c.key.startsWith("m:" + id)).data.done, true, "a tick on the Kindle reaches the web");

const file = crypto.getRandomValues(new Uint8Array(60000));
const big = new Uint8Array(2.5 * 1024 * 1024); for (let i = 0; i < big.length; i += file.length) big.set(file.subarray(0, Math.min(file.length, big.length - i)), i);
assert.equal((await hit("books", "POST", { name: "x.exe", size: 5 }, web)).status, 415, "only books");
const book = await (await hit("books", "POST", { name: id + ".cbz", size: big.length, shelf: "manga", series: "../Se/ries", number: 12.5, label: "12.5" }, web)).json();
const jpg = Uint8Array.from([255, 216, 255, 224, 1, 2, 3]);
assert.equal((await hit(`books/${book.id}/cover`, "PUT", new TextEncoder().encode("<script>"), web)).status, 400, "a cover has to be a picture");
assert.equal((await hit(`books/${book.id}/cover`, "PUT", jpg, web)).status, 200);
for (let n = 0; n * book.piece < big.length; n++) {
  if (n === 1) assert.equal((await hit(`books/${book.id}/ready`, "POST", {}, web)).status, 400, "half a book isn't ready");
  await hit(`books/${book.id}/${n}`, "PUT", big.subarray(n * book.piece, (n + 1) * book.piece), web);
}
assert.equal((await hit(`books/${book.id}/ready`, "POST", {}, web)).status, 200);
got = await (await hit("kindle/sync", "POST", { since: got.rev }, kindle)).json();
const seen = got.books.find((b) => b.id === book.id);
assert.deepEqual([seen.shelf, seen.series, seen.number, seen.cover], ["manga", "-Se-ries", 12.5, 1], "it waits, with its place on the shelf and nothing that climbs out of the folder");
assert.equal((await (await hit(`kindle/books/${book.id}/cover`, "GET", undefined, kindle)).arrayBuffer()).byteLength, 7, "the cover comes along");
// A new version of the Kindle app: only for a connected Kindle, and exactly as packed.
const app = await (await hit("kindle/app", "GET", undefined, kindle)).json();
assert.equal(got.build, app.build, "a sync says which version is newest");
assert.ok(app.files.some((f) => f.name === "app.lua") && app.files.some((f) => f.name.startsWith("fonts/")));
await Promise.all(app.files.map(async (f) => {
  const bytes = Buffer.from(await (await hit("kindle/app/" + f.sha, "GET", undefined, kindle)).arrayBuffer());
  assert.equal(createHash("sha256").update(bytes).digest("hex"), f.sha, f.name);
  assert.deepEqual(bytes, readFileSync(new URL("../../tindle.koplugin/app/" + f.name, import.meta.url)), f.name);
}));
// The looks that live here: a sync names them, and one comes along on its own.
for (const { id: look } of JSON.parse(readFileSync(new URL("../../looks/looks.json", import.meta.url)))) {
  const r = await hit("kindle/look/" + look, "GET", undefined, kindle), all = Buffer.from(await r.arrayBuffer());
  assert.equal(r.status, 200, look);
  assert.equal(createHash("sha256").update(all).digest("hex"), got.looks[look], look + " is what the sync said it would be");
}
assert.equal((await hit("kindle/look/sea")).status, 401); assert.equal((await hit("kindle/look/nope", "GET", undefined, kindle)).status, 404);
assert.equal((await hit("kindle/app")).status, 401, "nobody else can have it");
assert.equal((await hit("kindle/app", "GET", undefined, web)).status, 404);
assert.equal((await hit("kindle/app/nope", "GET", undefined, kindle)).status, 404);
for (const path of ["build/app.pack", "app.pack", "../build/app.pack", "kindle/app"]) assert.notEqual((await fetch(base + "/" + path)).status, 200, "nor by guessing where it lies");
// A book you removed that the Kindle no longer has: gone for good once it has heard so and come back.
{
  const now = Math.floor(Date.now() / 1000), rev = (await (await hit("sync", "POST", { since: 1e12 }, web)).json()).rev;
  const ghost = ["b:00000000000000aa", "b:00000000000000bb"];
  await hit("kindle/sync", "POST", { since: rev, changes: ghost.map((key) => ({ key, at: now + 500, data: { name: "00177.cbz", series: "x", at: now + 500 } })) }, kindle);
  await hit("sync", "POST", { changes: ghost.map((key) => ({ key, at: now + 501, data: { name: "00177.cbz", series: "x", remove: true, at: now + 501 } })) }, web);
  const told = await (await hit("kindle/sync", "POST", { since: rev }, kindle)).json();
  assert.ok(ghost.every((g) => told.changes.some((c) => c.key === g && c.data.remove)), "the Kindle is told");
  await hit("kindle/sync", "POST", { since: told.rev, device: { reading: "00000000000000bb" } }, kindle);
  const left = (await (await hit("sync", "POST", { since: 0 }, web)).json()).changes.filter((c) => ghost.includes(c.key));
  assert.deepEqual(left.map((c) => [c.key, !!c.data.gone, !!c.data.remove]).sort(), [[ghost[0], true, false], [ghost[1], false, true]], "and next time it's over, except for the one being read");
}
const wall = (await (await hit("pictures?name=Harbour", "POST", jpg, web)).json()).pictures.find((p) => p.name === "Harbour");
got = await (await hit("kindle/sync", "POST", { since: got.rev, device: { w: 1264, h: 1680, free: 9e9, build: 7, problem: "home: oops" } }, kindle)).json();
assert.ok(got.pictures.some((p) => p.id === wall.id), "a wallpaper reaches the Kindle");
assert.equal((await fetch(base + "/api/pictures/" + wall.id)).status, 401, "and nobody else");
{ // once it's there, only a small copy stays here
  const real = wall.size, before = Buffer.from(await (await hit("kindle/pictures/" + wall.id, "GET", undefined, kindle)).arrayBuffer());
  assert.equal(before.length, real, "the Kindle gets the real one");
  const little = new Uint8Array([...jpg, 1, 2, 3]), now = async () => (await (await hit("sync", "POST", { since: 1e12 }, web)).json()).pictures.find((p) => p.id === wall.id);
  assert.equal((await hit(`kindle/pictures/${wall.id}?small=${real}&name=`, "PUT", little, kindle)).status, 200);
  assert.deepEqual([(await now()).size, (await now()).kept, (await now()).name], [real, 1, "Harbour"], "its name and its real size stay, or an older Kindle would fetch it again");
  assert.deepEqual(Buffer.from(await (await hit("pictures/" + wall.id, "GET", undefined, web)).arrayBuffer()), Buffer.from(little), "the website shows the small one");
  assert.equal((await hit("kindle/pictures/" + wall.id, "GET", undefined, kindle)).status, 404, "and the Kindle never mistakes that for the real one");
  const told = await (await hit("kindle/sync", "POST", { since: got.rev, device: { w: 1264, h: 1680, free: 9e9, build: 7, problem: "home: oops" } }, kindle)).json();
  assert.deepEqual(told.pictures.find((p) => p.id === wall.id), { id: wall.id, size: real, kept: 1 });
  assert.equal((await hit(`kindle/pictures/${wall.id}?small=5`, "PUT", new Uint8Array(4e5).fill(9), kindle)).status, 400, "small means small");
}
assert.equal((await (await hit("pictures/" + wall.id, "DELETE", undefined, web)).json()).device.problem, "home: oops", "trouble on the Kindle is told");
{ // one kept on the Kindle itself, under the name the Kindle gave it
  const id = "00000000000000ff", at = `kindle/pictures/${id}?name=Paper%20Lanterns%2C%20page%205`, there = async () => (await (await hit("sync", "POST", { since: 1e12 }, web)).json()).pictures.filter((p) => p.id === id);
  assert.equal((await hit(at, "PUT", jpg, kindle)).status, 200); assert.equal((await hit(at, "PUT", jpg, kindle)).status, 200, "twice is once");
  assert.deepEqual((await there()).map((p) => p.name), ["Paper Lanterns, page 5"]);
  assert.equal((await hit(at, "PUT", new TextEncoder().encode("<script>"), kindle)).status, 400); assert.equal((await hit("kindle/pictures/../x", "PUT", jpg, kindle)).status >= 400, true); assert.equal((await hit("kindle/pictures/short", "PUT", jpg, kindle)).status, 400);
  assert.ok((await hit(at, "PUT", jpg, web)).status >= 400, "a browser has its own way"); assert.equal((await fetch(base + "/api/" + at, { method: "PUT", body: jpg })).status, 401);
  assert.equal((await hit("kindle/pictures/" + id, "DELETE", undefined, kindle)).status, 200); assert.deepEqual(await there(), []);
}
assert.equal((await hit("kindle/books/" + book.id, "GET", undefined, web)).status, 404, "only the Kindle can fetch it");
const back = new Uint8Array(await (await hit("kindle/books/" + book.id, "GET", undefined, kindle)).arrayBuffer());
assert.deepEqual(Buffer.from(back), Buffer.from(big), "it arrives byte for byte");
const whyOf = async () => (await (await hit("sync", "POST", { since: 1e12 }, web)).json()).books.find((b) => b.id === book.id);
await hit(`kindle/books/${book.id}/got`, "POST", { failed: "room" }, kindle);
assert.deepEqual([(await whyOf()).state, (await whyOf()).why], ["waiting", "room"], "a book that didn't fit stays, and says why");
await hit(`kindle/books/${book.id}/got`, "POST", { failed: "<b>" }, kindle);
assert.equal((await whyOf()).why, "broken", "only reasons we know");
await hit(`kindle/books/${book.id}/got`, "POST", {}, kindle);
assert.deepEqual([(await whyOf()).state, (await whyOf()).why], ["delivered", null]);
assert.equal((await hit("kindle/books/" + book.id, "GET", undefined, kindle)).status, 404, "and then it's gone from the website");
await hit("books/" + book.id, "DELETE", undefined, web);
await hit("sync", "POST", { changes: [{ key: "t:" + id, at: t + 5, data: { id, text: "from web", kind: "todo", day: "2026-12-25", at: t + 5, gone: "2026-12-25" } }] }, web);
await hit("kindle", "DELETE", undefined, web);
assert.equal((await hit("kindle/sync", "POST", {}, kindle)).status, 401, "a cancelled Kindle is locked out");
// What the Kindle says about itself: kept when it makes sense, dropped when it doesn't.
const pairKindle = async () => ({ authorization: "Bearer " + (await (await hit("pair", "POST", { code: (await (await hit("code", "POST", {}, web)).json()).code })).json()).key });
const second = await pairKindle(), site_ = async () => (await hit("sync", "POST", { since: 1e12 }, web)).json();
assert.equal((await site_()).device, null, "a newly connected Kindle starts blank");
const good = { w: 1272, h: 1696, battery: 0, charging: false, days: 12.6, hours: 31.5, up_day: 1.2, per_hour: 2.1, per_day: 1.4, clock: -60, free: 2.4e10, size: 2.7e10, memory: 7e7, ram: 5e8, ramfree: 2e8, temp: -3, light: 0, warmth: 10, night: true, up: 4000, model: "PaperWhite6", reader: "v2025.10", lean: 0, have: { books: 3, manga: 120, articles: 0 }, build: 8 };
await hit("kindle/sync", "POST", { since: 1e12, device: good }, second);
assert.deepEqual((await site_()).device, good, "every field, zeros included");
await hit("kindle/sync", "POST", { since: 1e12, device: { battery: 101, charging: "yes", days: -1, temp: 1e6, light: 11, warmth: "3", night: 1, model: "m".repeat(99), lean: -1, have: { books: "3", manga: 4, artifacts: 2, other: 1 }, password: "x", reading: "../../x", free: null } }, second);
assert.deepEqual((await site_()).device, { model: "m".repeat(40), have: { manga: 4, artifacts: 2 } }, "out of range, the wrong kind and unknown are all dropped");
await hit("kindle/sync", "POST", { since: 1e12, device: {} }, second);
assert.deepEqual((await site_()).device, {}, "a Kindle that says nothing is fine");
await hit("kindle/sync", "POST", { since: 1e12, device: { battery: 55 } }, second);
const power = (await site_()).power;
await hit("kindle/sync", "POST", { since: 1e12, device: { battery: 54 } }, second);
assert.deepEqual((await site_()).power, power, "the battery is noted once in half an hour");
await hit("kindle/sync", "POST", { since: 0, device: { ...good, battery: 55, since: 1798300000, version: "2.0" } }, second);
{ const now = await site_(); assert.deepEqual(now.power.map((p) => p.battery), [55], "a Kindle that starts its battery over starts the line over"); assert.equal(now.device.version, "2.0"); assert.equal(now.version, readFileSync(at("../tindle.koplugin/app/version"), "utf8").trim()); }
assert.ok(power.length >= 1 && power.length <= 120 && power.every((p) => p.at > 0 && p.battery >= 0 && p.battery <= 100));

// Both sides change one thing before they hear of each other: every field keeps its newest value.
{
  const say = async (who, key, at, data, fields, since) => (await hit(who === web ? "sync" : "kindle/sync", "POST", { since, changes: [{ key, at, fields, data: { ...data, at } }] }, who)).json();
  const now_ = Math.floor(Date.now() / 1000), rev = (await site_()).rev, of = (r, key) => r.changes.find((c) => c.key === key)?.data;
  await say(web, "s:reading", now_, { size: 22, margins: 10 }, ["size", "margins"], rev);
  const both = (await site_()).rev;
  await say(second, "s:reading", now_ + 5, { size: 27, margins: 10 }, ["size"], both);
  const heard = await say(web, "s:reading", now_ + 3, { size: 22, margins: 50 }, ["margins"], both);
  assert.deepEqual([of(heard, "s:reading").size, of(heard, "s:reading").margins], [27, 50], "text from the Kindle, margins from here, and whoever sent last hears the result");
  const told = await say(second, "s:reading", now_ + 4, { size: 27, margins: 10 }, ["margins"], both);
  assert.equal(of(told, "s:reading").margins, 10, "the newer of the same field wins");
  const stale = await say(web, "s:reading", now_ + 1, { size: 33, margins: 10 }, ["size"], both);
  assert.equal(of(stale, "s:reading").size, 27, "an older one doesn't");
  const later = (await site_()).rev, plainly = await say(web, "s:reading", now_ + 9, { size: 20 }, ["size", "margins"], later);
  assert.equal(of(plainly, "s:reading"), undefined, "nothing to hear when nobody else was at it");
  assert.equal(of(await (await hit("sync", "POST", { since: later }, web)).json(), "s:reading").margins, undefined, "a field you take away is gone");
  // Reading on in a book the website was told to remove: it still goes.
  const b = "b:00000000000000cc", r0 = (await site_()).rev;
  await say(second, b, now_, { name: "c.epub", read: 0.2 }, ["read"], r0);
  const r1 = (await site_()).rev;
  await say(web, b, now_ + 1, { name: "c.epub", read: 0.2, remove: true }, ["remove"], r1);
  assert.equal(of(await say(second, b, now_ + 9, { name: "c.epub", read: 0.6 }, undefined, r1), b).remove, true);
  assert.deepEqual((await (await hit("sync", "POST", { since: 0 }, web)).json()).changes.filter((c) => c.key === b).map((c) => [c.data.read, c.data.remove]), [[0.6, true]]);
  await say(second, b, now_ + 10, { gone: true }, undefined, (await site_()).rev);
  const odd = await (await hit("sync", "POST", { since: 1e12, changes: [{ key: "x:1", at: now_, data: {} }, { key: "t:ok", at: now_, data: { gone: "2026-01-01" } }] }, web)).json();
  assert.deepEqual(odd.refused, ["x:1"], "what can't be kept is said");
}
// The right time and place come from your browser, and reach the Kindle with every sync.
{
  const turns = [[1700000000, -480], [1772964000, -420]];
  await hit("sync", "POST", { since: 1e12, zone: { name: "America/Vancouver", turns: [...turns, ["x", 1], [1, 5000]] } }, web);
  const r = await (await hit("kindle/sync", "POST", { since: 1e12 }, second)).json();
  assert.deepEqual(r.zone, { name: "America/Vancouver", turns }); assert.ok(Math.abs(r.now - Date.now() / 1000) < 5);
  await hit("sync", "POST", { since: 1e12, zone: "Europe/Paris" }, web);
  assert.equal((await (await hit("kindle/sync", "POST", { since: 1e12 }, second)).json()).zone, undefined, "a name alone can't set a clock");
}

// Manga covers of your own.
const hex16 = () => Buffer.from(crypto.getRandomValues(new Uint8Array(8))).toString("hex"), one = hex16(), two = hex16();
assert.equal((await hit("covers/" + one, "PUT", jpg)).status, 401, "strangers can't add one");
assert.equal((await hit("covers/" + one, "PUT", jpg, second)).status, 403, "nor can the Kindle, this way");
assert.equal((await hit("covers/" + one, "PUT", jpg, { ...web, origin: "https://evil.example" })).status, 403);
assert.equal((await hit("covers/nope", "PUT", jpg, web)).status, 400, "the name has to be sixteen hex");
assert.equal((await hit("covers/" + one, "PUT", new TextEncoder().encode("<script>"), web)).status, 400, "a cover has to be a picture");
assert.equal((await hit("covers/" + one, "PUT", new Uint8Array(7e5).fill(255, 0, 3).fill(216, 1, 2), web)).status, 400, "and not too big");
for (const id of [one, two]) assert.equal((await hit("covers/" + id, "PUT", jpg, web)).status, 200);
assert.equal((await (await hit("covers/" + one, "GET", undefined, web)).arrayBuffer()).byteLength, 7);
assert.equal((await (await hit("kindle/covers/" + one, "GET", undefined, second)).arrayBuffer()).byteLength, 7, "the Kindle can fetch it");
assert.equal((await hit("covers/" + one)).status, 401); assert.equal((await hit("kindle/covers/" + one)).status, 401);
assert.equal((await hit("kindle/covers/" + one, "GET", undefined, web)).status, 404, "the Kindle's way is the Kindle's");
assert.equal((await hit("covers/" + one, "GET", undefined, second)).status, 403);
const manga = (fronts, at) => hit("sync", "POST", { since: 1e12, changes: [{ key: "s:manga", at, data: { style: "cover", fronts, at } }] }, web);
const now = Math.floor(Date.now() / 1000);
await manga({ "Paper Harbour": one, "Night Post": two }, now);
await manga({ "Night Post": two }, now + 1);
assert.equal((await hit("covers/" + one, "GET", undefined, web)).status, 404, "a picture no series uses goes");
assert.equal((await hit("covers/" + two, "GET", undefined, web)).status, 200, "the others stay");
await manga({}, now - 100);
assert.equal((await hit("covers/" + two, "GET", undefined, web)).status, 200, "an older change takes nothing with it");
await manga({}, now + 2);
assert.equal((await hit("covers/" + two, "GET", undefined, web)).status, 404);
let kept = 0, last;
for (; kept < 70; kept++) { last = hex16(); const r = await hit("covers/" + last, "PUT", jpg, web); if (r.status !== 200) break; }
assert.ok(kept === 70, "ones never chosen make room for new ones");
const many = Object.fromEntries(Array.from({ length: 60 }, (_, i) => ["s" + i, hex16()]));
for (const id of Object.values(many)) await hit("covers/" + id, "PUT", jpg, web);
await manga(many, now + 3);
for (const id of Object.values(many)) await hit("covers/" + id, "PUT", jpg, web);
assert.equal((await hit("covers/" + hex16(), "PUT", jpg, web)).status, 507, "sixty of your own is the most");
await manga({}, now + 4);
await hit("kindle", "DELETE", undefined, web);
// Calendar link and article, served from here.
const soon = new Date(Date.now() + 5 * 864e5).toISOString().slice(0, 10).replace(/-/g, "");
const para = "<p>" + "A long, readable sentence, with commas, about something real. ".repeat(6) + "</p>";
const site = createServer((q, r) => q.url === "/away" || q.url === "/moved" ? (r.writeHead(302, { location: q.url === "/moved" ? "/cal" : "http://example.com/cal" }), r.end()) : q.url.startsWith("/down") ? (r.writeHead(500), r.end()) : q.url === "/cal" ? r.end(`BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:z\nSUMMARY:From the link\nDTSTART;VALUE=DATE:${soon}\nEND:VEVENT\nEND:VCALENDAR`) : (r.setHeader("content-type", "text/html"), r.end(`<title>Test article ${id}</title><article>${para}${para}</article>`))).listen(8796);
const jsonOf = async (path, method, body, headers = web) => (await hit(path, method, body, headers)).json();
const cal = await jsonOf("calendar", "POST", { url: "http://localhost:8796/cal" });
assert.ok(cal.changes.some((c) => c.key.startsWith("e:") && c.data.text === "From the link" && !c.data.gone), "events arrive from the link");
assert.deepEqual([cal.calendar.host, cal.calendar.events, cal.calendar.error, Object.keys(cal.calendar).sort()], ["localhost:8796", 1, undefined, ["checked", "events", "host"]], "the link itself is never told");
assert.ok(!JSON.stringify(cal).includes("/cal"), "not anywhere in the reply");
assert.ok(!JSON.stringify(await jsonOf("sync", "POST", { since: 0 })).includes("8796/cal"));
assert.ok(!JSON.stringify(await jsonOf("kindle/sync", "POST", { since: 0 }, await pairKindle())).includes("8796"), "nor to the Kindle");
await hit("kindle", "DELETE", undefined, web);
for (const url of ["http://example.com/secret-abc", "ftp://example.com/secret-abc", "secret-abc", "file:///etc/secret-abc", "webcal:secret-abc", 7]) {
  const r = await hit("calendar", "POST", { url }, web), text = await r.text();
  assert.equal(r.status, 400, "only https and webcal: " + url);
  assert.ok(!text.includes("secret-abc"));
}
assert.equal((await jsonOf("sync", "POST", {})).calendar.events, 1, "a refused link leaves the old one alone");
const bad = await jsonOf("calendar", "POST", { url: "http://localhost:8796/down-secret-abc" });
assert.ok(bad.calendar.error && !JSON.stringify(bad).includes("secret-abc") && bad.calendar.events === 0, "a link that fails says so without saying what it was");
const secure = await jsonOf("calendar", "POST", { url: "webcal://localhost:1/secret-abc" });
assert.ok(secure.calendar.host === "localhost:1" && secure.calendar.error && !JSON.stringify(secure).includes("secret-abc"));
const stepped = await jsonOf("calendar", "POST", { url: "http://localhost:8796/away" });
assert.ok(stepped.calendar.error, "a redirect to another scheme or plain host is refused");
assert.equal((await jsonOf("calendar", "POST", { url: "http://localhost:8796/moved" })).calendar.events, 1, "an allowed redirect is followed");
const none = await jsonOf("calendar", "POST", { url: "" });
assert.equal(none.calendar, null);
assert.equal((await jsonOf("sync", "POST", { since: 0 })).changes.filter((c) => c.data.text === "From the link" && !c.data.gone).length, 0, "and the events leave with it");
assert.ok(!said.includes("secret-abc") && !said.includes("8796/cal"), "nothing about the link is logged");
const art = await (await hit("article", "POST", { url: "http://localhost:8796/page" }, web)).json();
const made = art.books.find((b) => b.name === `Test article ${id}.epub`);
assert.equal(made.state, "waiting", "an article becomes a waiting book");
await hit("books/" + made.id, "DELETE", undefined, web);
site.close();

// How much is waiting, and the ceiling.
const room = async () => (await jsonOf("sync", "POST", { since: 1e12 })).room;
const empty = await room();
assert.equal(empty.most, 800 * 1024 * 1024);
assert.ok(empty.used >= 0);

// An artifact becomes a PDF on a shelf of its own.
const third = await pairKindle();
const print = (body, headers = web) => hit("page", "POST", body, headers);
const html = `<!doctype html><title>Sums &amp; things</title><body style="background:#eee"><div id="x">before</div><script>document.getElementById("x").textContent = "drawn by script";</script>`;
for (const headers of [{}, third]) assert.ok([401, 403].includes((await print({ html }, headers)).status));
assert.equal((await print({ html }, { ...web, origin: "https://evil.example" })).status, 403);
assert.equal((await print({ name: "x", html: " " })).status, 400);
assert.equal((await print({ name: "x" })).status, 400);
assert.equal((await print({ html: "é".repeat(4.2 * 1024 * 1024) })).status, 413, "over 8 MB of bytes");
const printed = await (await print({ name: "../My: page?.html", html })).json();
const page = printed.books.find((b) => b.name === "My page .pdf" || b.name === "My page.pdf");
assert.ok(page && page.state === "waiting" && page.shelf === "artifacts", "it waits on the artifacts shelf: " + printed.books.map((b) => b.name));
assert.equal(printed.made.id, page.id); assert.equal(printed.made.title, "My page");
const peek = await hit(`books/${page.id}/look`, "GET", undefined, web);
assert.deepEqual([peek.status, peek.headers.get("content-type"), peek.headers.get("x-frame-options")], [200, "application/pdf", "DENY"], "and can be looked at before the Kindle has it");
assert.equal(Buffer.from(await peek.arrayBuffer()).length, page.size);
assert.ok([401, 403].includes((await hit(`books/${page.id}/look`, "GET")).status), "only by you");
assert.equal((await hit("books/0123456789abcdef/look", "GET", undefined, web)).status, 404);
assert.equal((await room()).used, empty.used + page.size);
const pdf = Buffer.from(await (await hit("kindle/books/" + page.id, "GET", undefined, third)).arrayBuffer());
assert.equal(pdf.subarray(0, 4).toString(), "%PDF");
if (real) {
  const box = pdf.toString("latin1").match(/\/MediaBox\s*\[\s*0 0 ([\d.]+) ([\d.]+)/);
  assert.ok(box && Math.abs(box[1] - 4.24 * 72) < 1.5 && Math.abs(box[2] - 5.65 * 72) < 1.5, "the page is the Kindle's screen: " + box?.[0]);
  writeFileSync(process.env.KEEP_PDF ?? join(temp, "page.pdf"), pdf);
  console.log("real browser printed", pdf.length, "bytes,", box[0]);
} else {
  const { action, options } = JSON.parse(pdf.subarray(pdf.indexOf(10) + 1));
  assert.deepEqual([action, options.pdfOptions.width, options.pdfOptions.height, options.pdfOptions.printBackground, options.emulateMediaType, options.waitForSelector.selector], ["pdf", "4.24in", "5.65in", true, "screen", "html[data-tindle]"]);
  const wide = (o) => Math.round((4.24 - 0.3) * 96 / o.pdfOptions.scale);
  assert.equal(wide(options), 520, "laid out as wide as it says"); assert.equal(options.viewport.width, 520);
  const large = await (await print({ name: "big", html, size: "large" })).json();
  assert.equal(wide(JSON.parse(Buffer.from(await (await hit("kindle/books/" + large.made.id, "GET", undefined, third)).arrayBuffer()).toString().split("\n")[1]).options), 410, "larger text is a narrower page");
  await hit("books/" + large.made.id, "DELETE", undefined, web);
  const named = await (await print({ html })).json();
  assert.ok(named.books.some((b) => b.name === "Sums & things.pdf"), "the page's own title");
  for (const [word, status, say] of [["FAIL-DAILY", 429, /today/], ["FAIL-RATE", 429, /ten seconds/], ["FAIL-BLANK", 422, /Nothing came out/]]) {
    const r = await print({ html: word });
    assert.equal(r.status, status, word);
    assert.match((await r.json()).error, say);
  }
}
assert.equal((await printPage({}, "<p>x")).status, 503, "no browser binding");
// A long artifact comes back as chapters, and they're bound into a book.
const entries = (zip) => { const out = new Map(); let at = 0; while (zip.readUInt32LE(at) === 0x04034b50) { const size = zip.readUInt32LE(at + 18), n = zip.readUInt16LE(at + 26), x = zip.readUInt16LE(at + 28); out.set(zip.toString("utf8", at + 30, at + 30 + n), zip.subarray(at + 30 + n + x, at + 30 + n + x + size)); at += 30 + n + x + size; } return out; };
const answers = (body) => ({ BROWSER: { quickAction: async (what, o) => { assert.equal(what, "content"); assert.match(o.html, /tindleBook/); return new Response(body); } } });
const lessons = { chapters: [{ title: "Start & go", part: "", html: '<p>Hi <a href="c2.xhtml">on</a></p>' }, { title: "One", part: "Basics", html: "<h1>One</h1><pre>if a &lt; b:\n    pass</pre>" }, { title: "Two", part: "Basics", html: '<p class="pic"><img src="p1" alt=""/></p><p class="pic"><img src="p9" alt=""/></p>' }], pictures: [{ name: "p1", type: "image/png", data: btoa("png") }, { name: "../p2", type: "image/png", data: btoa("x") }, { name: "p3", type: "text/html", data: btoa("x") }], report: { views: 1, chapters: 3, answers: 0 } };
const inPage = (b) => `<html data-tindle="done"><head></head><body><script type="application/json" id="tindle-book">${JSON.stringify(b).replace(/</g, "\\u003c")}</script></body></html>`;
const course = await printPage(answers(inPage(lessons)), "<p>x", "A & B", "book"), inBook = entries(Buffer.from(course.data)), textOf = (n) => inBook.get(n).toString();
assert.equal(course.kind, "epub"); assert.equal(course.report.chapters, 3);
assert.deepEqual([...inBook.keys()], ["mimetype", "META-INF/container.xml", "book.opf", "nav.xhtml", "book.css", "c1.xhtml", "c2.xhtml", "c3.xhtml", "p1.png"], "only what belongs in a book, under its own names");
assert.match(textOf("c1.xhtml"), /<h1>Start &amp; go<\/h1>\n<p>Hi <a href="c2.xhtml">on<\/a>/); assert.equal(textOf("c2.xhtml").match(/<h1>/g).length, 1, "a title it has isn't said twice");
assert.match(textOf("c3.xhtml"), /src="p1.png"/); assert.ok(!textOf("c3.xhtml").includes("p9"), "a picture that didn't come leaves no hole");
assert.match(textOf("nav.xhtml"), /Start &amp; go<\/a><\/li><li><a href="c2.xhtml">Basics<\/a><ol><li><a href="c2.xhtml">One<\/a><\/li><li><a href="c3.xhtml">Two<\/a><\/li><\/ol><\/li><\/ol>/, "the contents, in parts");
const alone = await printPage(answers(JSON.stringify({ success: true, result: inPage({ chapters: [{ title: "R", part: "", html: "<h2>A</h2><p>a</p><h2><i>B</i></h2>" }], pictures: [], report: {} }) })), "<p>x", "R", "book");
assert.match(entries(Buffer.from(alone.data)).get("nav.xhtml").toString(), /#h-1">A<.*#h-2">B</, "one long page has its headings as contents");
assert.equal((await printPage(answers("<html><body>nothing</body></html>"), "<p>x", "x", "book")).status, 422);
assert.match((await printPage(answers(inPage({ chapters: [], pictures: [], report: { error: "no such thing" } })), "<p>x", "x", "book")).error, /no such thing/);
// Too long to look like itself: the website is told, and asks for a book.
const tooLong = await printPage({ BROWSER: { quickAction: async () => new Response(`%PDF-1.4\n/Title (tindle:${btoa(JSON.stringify({ views: 1, long: 80 }))}~~~~)`) } }, "<p>x", "x", "medium");
assert.deepEqual([tooLong.status, /80 pages.*book/.test(tooLong.error)], [409, true]);
// What makes a page too big and can't run on a Kindle stays behind, but only when it's too big.
const lump = "QUJD".repeat(50000), heavy = `<script type="application/x-rt" id="a">${lump}</script><script type="application/json" id="b">${lump}</script><script>${lump}</script><style>@font-face{src:url(data:font/woff2;base64,${lump})}</style><p>Text</p>`;
assert.equal(slim(heavy, 1e7).html, heavy);
const lighter = slim(heavy, 650000); assert.ok(lighter.fits && lighter.html.includes('id="a"></script>') && lighter.html.includes("font/woff2") && lighter.html.split(lump).length === 4, "the program goes first");
assert.ok(slim(heavy, 450000).html.includes("url(data:,)") && slim(heavy, 450000).html.split(lump).length === 3, "then the fonts"); assert.equal(slim(heavy, 1000).fits, false, "its own text and code never");

// What's pasted may be a page, a drawing or a React component, and the page's own rules don't keep the press out.
assert.match(runnable('<?xml version="1.0"?>\n<svg viewBox="0 0 1 1"></svg>'), /^<!doctype html>.*<svg viewBox/s);
assert.match(runnable('```jsx\nimport { Card } from "@/components/ui/card";\nexport default function A() { return <Card/>; }\n```'), /esm\.sh.*|babel/);
assert.match(runnable('import { Card, CardTitle as T } from "@/components/ui/card";\nexport default () => <Card/>;'), /export const CardTitle = own\.CardTitle/);
assert.equal(runnable("<p>import this from that</p>"), "<p>import this from that</p>");
{
  const out = staged('<!doctype html><html><head><meta http-equiv="Content-Security-Policy" content="default-src \'none\'"><title>x</title></head><body>hi</body></html>', 520);
  assert.ok(!/Content-Security/.test(out)); assert.ok(out.startsWith("<!doctype html><html><head><script>") && out.endsWith("</script>"), "first on stage, and last");
  assert.equal(out.match(/<\/script>/g).length, 2, "nothing in there ends its own script early");
  const report = btoa(JSON.stringify({ views: 3, dead: 1 })), head = "%PDF-1.4\n<</Title (tindle:" + report + "~".repeat(480) + ")>> /Type /Pages /Type /Page /Type /Page\n", bytes = new TextEncoder().encode(head);
  assert.deepEqual(named(bytes, "Café"), { pages: 2, views: 3, dead: 1 });
  const now = new TextDecoder().decode(bytes);
  assert.equal(now.length, head.length, "not a byte longer"); assert.match(now, /\/Title <FEFF00430061006600E9> +>>/);
}
await hit("books/" + page.id, "DELETE", undefined, web);

// Features, focus days and tags travel like other records.
const t1 = Math.floor(Date.now() / 1000) + 10;
const sent = [["f:2026-12-25", { n: 3, seconds: 4500 }], ["s:tag:night reading", { ids: ["0123456789abcdef", "=Blue Lock"] }]];
const base1 = (await jsonOf("sync", "POST", {})).rev;
await hit("kindle/sync", "POST", { since: base1, changes: sent.map(([key, data]) => ({ key, at: t1, data })) }, third);
const have = (await jsonOf("sync", "POST", { since: base1 })).changes;
for (const [key, data] of sent) assert.deepEqual(have.find((c) => c.key === key)?.data, data, key);

// Spotify.
const music = async (path = "", method = "GET", body, headers = web) => jsonOf("music" + path, method, body, headers);
for (const [path, method] of [["music", "GET"], ["music", "POST"], ["music", "DELETE"], ["music/app", "PUT"], ["music/start", "GET"], ["kindle/live/music", "GET"], ["kindle/live/music", "POST"], ["kindle/live/claude", "GET"], ["page", "POST"], ["usage", "PUT"], ["usage", "DELETE"]])
  assert.equal((await hit(path, method, method === "GET" ? undefined : {})).status, 401, path + " is shut without a login");
assert.deepEqual([(await music()).app, (await music()).linked], [false, false]);
assert.equal((await hit("music/start", "GET", undefined, web)).status, 400, "no app id yet");
assert.equal((await hit("music/app", "PUT", { id: "nope" }, web)).status, 400);
const app_ = "0123456789abcdef".repeat(2);
assert.deepEqual((await jsonOf("music/app", "PUT", { id: app_ })).music, { app: true, linked: false });
const begin = async () => {
  const r = await fetch(base + "/api/music/start", { headers: web, redirect: "manual" });
  assert.equal(r.status, 302);
  const to = new URL(r.headers.get("location"));
  spotify.challenge = to.searchParams.get("code_challenge");
  assert.deepEqual([to.origin, to.pathname, to.searchParams.get("client_id"), to.searchParams.get("redirect_uri"), to.searchParams.get("code_challenge_method"), to.searchParams.get("scope")],
    [`http://127.0.0.1:${SPOTIFY}`, "/authorize", app_, base + "/api/music/back", "S256", "user-read-playback-state user-read-currently-playing user-modify-playback-state"]);
  return to.searchParams.get("state");
};
const come = (query) => fetch(base + "/api/music/back?" + query, { redirect: "manual" });
const state = await begin();
assert.equal((await come("code=good&state=nope")).status, 403, "a made up state is refused");
assert.equal((await come("code=good")).status, 403);
spotify.live = 30; // ends within a minute, so the next use renews it
const home = await come("code=good&state=" + state);
assert.deepEqual([home.status, home.headers.get("location")], [302, "/my#kindle"]);
assert.equal((await come("code=good&state=" + state)).status, 403, "a state works once");
spotify.calls.length = 0;
let song = await music();
assert.deepEqual(song, { app: true, linked: true, playing: true, title: "Tide", artist: "One, Two", album: "Harbour", art: true, at: 65, long: 200, device: "Phone", volume: 50 });
assert.equal(spotify.calls[0], "POST /api/token", "a token about to end is renewed first");
song = await music();
assert.equal(song.linked, true, "and the rotated refresh token was kept");
spotify.live = 3600;
await music();
spotify.calls.length = 0;
await music();
assert.ok(!spotify.calls.includes("POST /api/token"), "a fresh one is reused");
assert.equal((await music("", "POST", { do: "pause" })).playing, false);
assert.equal((await music("", "POST", { do: "louder" })).volume, 60);
assert.equal((await music("", "POST", { do: "quieter" })).volume, 50);
for (const what of ["next", "prev", "play"]) assert.equal((await music("", "POST", { do: what })).error, undefined, what);
assert.ok(["POST /next", "POST /previous", "PUT /play"].every((c) => spotify.calls.includes(c.replace("/", "/v1/me/player/"))), spotify.calls.join());
assert.equal((await hit("music", "POST", { do: "explode" }, web)).status, 400);
assert.equal((await music("", "POST", { do: "next" }, { ...web, origin: "https://evil.example" })).error, "Wrong site.");
for (const [answer, reason, say] of [[403, "Premium required", /Premium/], [403, "Restriction violated", /just now/], [404, "No active device", /Open Spotify on a phone or computer first/], [429, "", /wait a moment/], [500, "", /reach Spotify/]]) {
  spotify.answer = answer; spotify.reason = reason;
  const r = await music("", "POST", { do: "play" });
  assert.match(r.error, say, String(answer));
  assert.equal(r.linked, true);
}
spotify.answer = 204;
song = await music();
assert.deepEqual([song.playing, song.title, song.error], [false, "", undefined], "nothing playing");
spotify.answer = 0;
// The Kindle's own way in.
const live = async (path, method = "GET", body) => jsonOf("kindle/live/" + path, method, body, third);
assert.equal((await live("music")).title, "Tide");
assert.equal((await live("music", "POST", { do: "pause" })).playing, false);
assert.equal((await hit("kindle/live/music", "GET", undefined, web)).status, 404);
assert.equal((await hit("music", "GET", undefined, third)).status, 403);
for (const text of [JSON.stringify(await jsonOf("sync", "POST", { since: 0 })), JSON.stringify(await live("music")), JSON.stringify(await music())])
  assert.ok(!/"a\d+"|"r\d+"|access|refresh/.test(text), "no token ever leaves");
// Six months on, or taken back at Spotify's end.
spotify.live = 30; await music("", "POST", { do: "louder" });
spotify.answer = 401; await music(); spotify.answer = 0;
spotify.dead = true;
song = await music();
assert.deepEqual([song.linked, song.app, song.error], [false, true, "Connect Spotify again."]);
spotify.dead = false; spotify.live = 3600;
await come("code=good&state=" + (await begin()));
assert.equal((await music()).linked, true);
assert.deepEqual((await jsonOf("music", "DELETE")).music, { app: true, linked: false });
assert.equal((await live("music")).linked, false);
await come("error=access_denied&state=" + (await begin()));
assert.equal((await music()).linked, false, "saying no connects nothing");

// Claude usage: a key that can do one thing.
assert.equal((await live("claude")).error !== undefined, true);
const usageCode = async () => (await jsonOf("code", "POST", { for: "usage" })).code;
let c1 = await usageCode();
assert.equal((await hit("pair", "POST", { code: c1, for: "kindle" })).status, 403, "a usage code is not for a Kindle");
const mac = await (await hit("pair", "POST", { code: c1, for: "usage" })).json();
assert.equal(mac.for, "usage");
const usage = { authorization: "Bearer " + mac.key };
assert.equal((await live("music")).app, true, "pairing the Mac leaves the Kindle connected");
const soonTime = Math.floor(Date.now() / 1000) + 3600;
const numbers = { five: { used: 42.5, resets: soonTime }, week: { used: 7, resets: soonTime + 500000 }, days: [{ day: "2026-12-25", tokens: 1200 }], today: { tokens: 1200, messages: 3 }, models: [{ name: "claude-sonnet-5-6", tokens: 1200 }] };
assert.equal((await hit("usage", "PUT", numbers, usage)).status, 200);
const { at: when, ...stored } = (await jsonOf("sync", "POST", { since: 1e12 })).usage;
assert.ok(Math.abs(when - Date.now() / 1000) < 30);
assert.deepEqual(stored, numbers);
assert.deepEqual((await live("claude")).five, numbers.five);
for (const [who, headers, status] of [["the Kindle", third, 403], ["a browser", web, 403], ["a stranger", {}, 401]])
  assert.equal((await hit("usage", "PUT", numbers, headers)).status, status, who + " can't send usage");
assert.equal((await hit("usage", "DELETE", undefined, third)).status, 403);
for (const [path, method] of [["sync", "POST"], ["books", "POST"], ["article", "POST"], ["page", "POST"], ["calendar", "POST"], ["code", "POST"], ["logout", "POST"], ["kindle", "DELETE"], ["usage", "DELETE"], ["usage", "GET"],
  ["music", "GET"], ["music", "POST"], ["music", "DELETE"], ["music/app", "PUT"], ["music/start", "GET"], ["kindle/sync", "POST"], ["kindle/live/music", "GET"], ["kindle/live/music", "POST"], ["kindle/live/claude", "GET"],
  ["kindle/app", "GET"], ["kindle/books/x", "GET"], ["kindle/books/x/got", "POST"], ["kindle/covers/x", "PUT"], ["kindle/pictures/x", "GET"], ["kindle/pictures/00000000000000ff", "PUT"], ["kindle/pictures/00000000000000ff", "DELETE"], ["kindle/look/sea", "GET"], ["covers/x", "GET"], ["pictures", "POST"]])
  assert.equal((await hit(path, method, method === "GET" ? undefined : {}, usage)).status, 403, "the usage key is refused at " + method + " " + path);
assert.equal((await hit("usage", "PUT", numbers, { cookie: "tindle=" + mac.key })).status, 401, "and is no cookie");
assert.equal((await hit("usage", "PUT", new TextEncoder().encode("{nope"), usage)).status, 400);
assert.equal((await hit("usage", "PUT", { days: Array(2000).fill({ day: "2026-12-25", tokens: 1 }) }, usage)).status, 413);
await hit("usage", "PUT", { five: { used: 101, resets: soonTime }, week: { used: 5, resets: 3 }, days: [{ day: "today", tokens: 1 }, ...Array(20).fill({ day: "2026-12-25", tokens: 5, project: "secret" })], today: { tokens: -1, messages: 2 }, models: [{ name: "/Users/me/x", tokens: 1 }], text: "hello" }, usage);
const odd = (await jsonOf("sync", "POST", { since: 1e12 })).usage;
assert.deepEqual([Object.keys(odd).sort(), odd.days.length, odd.days[0], odd.models], [["at", "days", "models"], 13, { day: "2026-12-25", tokens: 5 }, []], "out of range and unknown are dropped");
// The sync carries it only when the Kindle wants it.
const want = (claude, t) => hit("sync", "POST", { since: 1e12, changes: [{ key: "s:features", at: t, data: { claude } }] }, web);
assert.equal((await live("claude")).at > 0, true);
const synced = async () => jsonOf("kindle/sync", "POST", { since: 1e12 }, third);
assert.equal((await synced()).claude, undefined, "off unless chosen");
await want("more", t1);
assert.equal((await synced()).claude.at, odd.at);
await want("off", t1 + 1);
assert.equal((await synced()).claude, undefined);
assert.equal((await jsonOf("usage", "DELETE")).usage, null);
assert.equal((await hit("usage", "PUT", numbers, usage)).status, 401, "the key goes with the numbers");

// The program on the Mac, against made up logs in a made up home.
const fakeHome = join(temp, "home"), logs = join(fakeHome, ".claude", "projects", "p", "s");
execFileSync("mkdir", ["-p", logs, join(fakeHome, ".config", "tindle")]);
const stamp = new Date().toISOString();
const answer = (id, output, more = {}) => JSON.stringify({ type: "assistant", timestamp: stamp, requestId: "q" + id, message: { id, model: "claude-sonnet-5-6", content: "PRIVATE WORDS", usage: { input_tokens: 10, cache_creation_input_tokens: 100, cache_read_input_tokens: 9999, output_tokens: output } }, ...more });
writeFileSync(join(logs, "a.jsonl"), [answer("1", 1), answer("1", 50), answer("1", 20), "not json {\"usage\"", answer("2", 5), answer("3", 5, { type: "user" })].join("\n"));
writeFileSync(join(logs, "old.jsonl"), answer("9", 1e6));
execFileSync("touch", ["-t", "202001010000", join(logs, "old.jsonl")]);
const script = fileURLToPath(new URL("../../extras/claude-usage.mjs", import.meta.url));
const run = (args, input = "") => new Promise((done) => {
  const p = spawn(process.execPath, [script, ...args], { env: { ...process.env, HOME: fakeHome } });
  let out = "";
  for (const s of [p.stdout, p.stderr]) s.on("data", (d) => { out += d; });
  p.on("close", (code) => done({ code, out }));
  p.stdin.end(input);
});
let r = await run(["send"]);
assert.ok(r.code === 1 && /Not connected/.test(r.out), r.out);
const lineIn = JSON.stringify({ rate_limits: { five_hour: { used_percentage: 33.3, resets_at: soonTime }, seven_day: { used_percentage: 80, resets_at: 1700000001 } } });
r = await run(["line"], lineIn);
assert.equal(r.out.trim(), "Used: 5 hours 33%", "a window that has ended is left out");
assert.equal((await run(["line"], "garbage")).out.trim(), "Used: 5 hours 33%", "what was said before is remembered");
r = await run(["status"]);
assert.ok(r.code === 0 && /Cache reads are not counted/.test(r.out) && !/PRIVATE|projects/.test(r.out), r.out);
const would = JSON.parse(r.out.slice(r.out.indexOf("{")));
assert.deepEqual([would.today, would.days.length, would.models, would.five, would.week], [{ tokens: 160 + 115, messages: 2 }, 14, [{ name: "claude-sonnet-5-6", tokens: 275 }], { used: 33.3, resets: soonTime }, undefined]);
// Paired by hand here: `connect` would also set a timer on this Mac.
const paired = await (await hit("pair", "POST", { code: await usageCode(), for: "usage" })).json();
writeFileSync(join(fakeHome, ".config", "tindle", "usage.json"), JSON.stringify({ site: base, key: paired.key }), { mode: 0o600 });
r = await run(["send"]);
assert.equal(r.code, 0, r.out);
assert.deepEqual((await jsonOf("sync", "POST", { since: 1e12 })).usage.today, { tokens: 275, messages: 2 });
await hit("usage", "DELETE", undefined, web);
r = await run(["send"]);
assert.ok(r.code === 1 && /isn't connected any more/.test(r.out) && !r.out.includes(paired.key), r.out);
if (process.platform === "darwin") {
  writeFileSync(join(temp, "a.plist"), plist("/usr/local/bin/node", "/Users/a & b/x.mjs"));
  execFileSync("plutil", ["-lint", join(temp, "a.plist")]);
}
assert.ok(!/PRIVATE|"a\d+"/.test(said));
console.log("server good");
process.exit(0);
