// Runs against `npm run dev`. Uses the local password in .dev.vars.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
const base = process.env.BASE ?? "http://localhost:8788";
const password = readFileSync(new URL("../.dev.vars", import.meta.url), "utf8").match(/PASSWORD=(.+)/)[1].trim();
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
const { code } = await (await hit("code", "POST", {}, web)).json();
assert.equal((await hit("pair", "POST", { code: "AAAAAAAA" })).status, 403, "wrong code refused");
const { key } = await (await hit("pair", "POST", { code })).json();
const kindle = { authorization: "Bearer " + key };
assert.equal((await hit("pair", "POST", { code })).status, 403, "a code works once");
assert.equal((await hit("sync", "POST", {}, kindle)).status, 403, "the Kindle's key can't use the website's side");

// The front door goes to your own page, signed in or not; the homepage is one step aside.
for (const headers of [{}, web]) {
  const r = await fetch(base + "/", { headers, redirect: "manual" });
  assert.equal(r.status, 302); assert.equal(new URL(r.headers.get("location"), base).pathname, "/my");
}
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
const wall = (await (await hit("pictures?name=Harbour", "POST", jpg, web)).json()).pictures.find((p) => p.name === "Harbour");
got = await (await hit("kindle/sync", "POST", { since: got.rev, device: { w: 1264, h: 1680, free: 9e9, build: 7, problem: "home: oops" } }, kindle)).json();
assert.ok(got.pictures.some((p) => p.id === wall.id), "a wallpaper reaches the Kindle");
assert.equal((await fetch(base + "/api/pictures/" + wall.id)).status, 401, "and nobody else");
assert.equal((await (await hit("pictures/" + wall.id, "DELETE", undefined, web)).json()).device.problem, "home: oops", "trouble on the Kindle is told");
assert.equal((await hit("kindle/books/" + book.id, "GET", undefined, web)).status, 404, "only the Kindle can fetch it");
const back = new Uint8Array(await (await hit("kindle/books/" + book.id, "GET", undefined, kindle)).arrayBuffer());
assert.deepEqual(Buffer.from(back), Buffer.from(big), "it arrives byte for byte");
await hit(`kindle/books/${book.id}/got`, "POST", {}, kindle);
assert.equal((await hit("kindle/books/" + book.id, "GET", undefined, kindle)).status, 404, "and then it's gone from the website");
await hit("books/" + book.id, "DELETE", undefined, web);
await hit("sync", "POST", { changes: [{ key: "t:" + id, at: t + 5, data: { id, text: "from web", kind: "todo", day: "2026-12-25", at: t + 5, gone: "2026-12-25" } }] }, web);
await hit("kindle", "DELETE", undefined, web);
assert.equal((await hit("kindle/sync", "POST", {}, kindle)).status, 401, "a cancelled Kindle is locked out");
// What the Kindle says about itself: kept when it makes sense, dropped when it doesn't.
const pairKindle = async () => ({ authorization: "Bearer " + (await (await hit("pair", "POST", { code: (await (await hit("code", "POST", {}, web)).json()).code })).json()).key });
const second = await pairKindle(), site_ = async () => (await hit("sync", "POST", { since: 1e12 }, web)).json();
assert.equal((await site_()).device, null, "a newly connected Kindle starts blank");
const good = { w: 1272, h: 1696, battery: 0, charging: false, days: 12.6, hours: 38, free: 2.4e10, size: 2.7e10, memory: 7e7, ram: 5e8, ramfree: 2e8, temp: -3, light: 0, warmth: 10, night: true, up: 4000, model: "PaperWhite6", reader: "v2025.10", lean: 0, have: { books: 3, manga: 120, articles: 0 }, build: 8 };
await hit("kindle/sync", "POST", { since: 1e12, device: good }, second);
assert.deepEqual((await site_()).device, good, "every field, zeros included");
await hit("kindle/sync", "POST", { since: 1e12, device: { battery: 101, charging: "yes", days: -1, temp: 1e6, light: 11, warmth: "3", night: 1, model: "m".repeat(99), lean: -1, have: { books: "3", manga: 4, other: 1 }, password: "x", reading: "../../x", free: null } }, second);
assert.deepEqual((await site_()).device, { model: "m".repeat(40), have: { manga: 4 } }, "out of range, the wrong kind and unknown are all dropped");
await hit("kindle/sync", "POST", { since: 1e12, device: {} }, second);
assert.deepEqual((await site_()).device, {}, "a Kindle that says nothing is fine");
await hit("kindle/sync", "POST", { since: 1e12, device: { battery: 55 } }, second);
const power = (await site_()).power;
await hit("kindle/sync", "POST", { since: 1e12, device: { battery: 54 } }, second);
assert.deepEqual((await site_()).power, power, "the battery is noted once in half an hour");
assert.ok(power.length >= 1 && power.length <= 120 && power.every((p) => p.at > 0 && p.battery >= 0 && p.battery <= 100));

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
import { createServer } from "node:http";
const soon = new Date(Date.now() + 5 * 864e5).toISOString().slice(0, 10).replace(/-/g, "");
const para = "<p>" + "A long, readable sentence, with commas, about something real. ".repeat(6) + "</p>";
const site = createServer((q, r) => q.url === "/cal" ? r.end(`BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:z\nSUMMARY:From the link\nDTSTART;VALUE=DATE:${soon}\nEND:VEVENT\nEND:VCALENDAR`) : (r.setHeader("content-type", "text/html"), r.end(`<title>Test article ${id}</title><article>${para}${para}</article>`))).listen(8799);
const before = (await (await hit("sync", "POST", {}, web)).json()).calendar;
const cal = await (await hit("calendar", "POST", { url: "http://localhost:8799/cal" }, web)).json();
assert.ok(cal.changes.some((c) => c.key.startsWith("e:") && c.data.text === "From the link" && !c.data.gone), "events arrive from the link");
const none = await (await hit("calendar", "POST", { url: before?.url ?? "" }, web)).json();
assert.ok(!none.changes.some((c) => c.data.text === "From the link" && !c.data.gone), "and leave with it");
const art = await (await hit("article", "POST", { url: "http://localhost:8799/page" }, web)).json();
const made = art.books.find((b) => b.name === `Test article ${id}.epub`);
assert.equal(made.state, "waiting", "an article becomes a waiting book");
await hit("books/" + made.id, "DELETE", undefined, web);
site.close();
console.log("server good");
