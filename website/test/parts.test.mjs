// The parts that need no server: calendar reading, article binding, quick-add sentences.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { inflateSync } from "node:zlib";
import { readFileSync } from "node:fs";
import { bind, readPage } from "../src/article.js";
import { findCover } from "../public/files.js";
import { png as toPng, toGreys } from "../public/greys.js";
import { place, readName } from "../public/names.js";
import { readCalendar } from "../src/ics.js";
import { Book, featuresOf, tagName, understand, zone } from "../public/rules.js";
import { hourOf, moonOf, shape } from "../public/valley.js";

// The same hills, moon and hours as on the Kindle: both sides are held to hills.json.
for (const c of JSON.parse(readFileSync(new URL("hills.json", import.meta.url)))) {
  const { far, weeks } = shape({ look: c.look, W: 1264, k: 1, first: 420, pitch: 124, weeks: c.weeks, year: c.year, month: c.month });
  [...far, ...weeks].forEach((line, i) => c.at.forEach((x, j) => assert.ok(Math.abs(line(x) - c.lines[i][j]) < 0.02, `${c.year}-${c.month} hill ${i} at ${x}`)));
}
assert.ok(Math.abs(moonOf(Date.UTC(2026, 11, 24, 1, 28)) - 0.5) < 0.02, "full moon"); assert.ok([0, 1].some((n) => Math.abs(moonOf(Date.UTC(2026, 11, 9, 0, 52)) - n) < 0.02), "new moon");
assert.deepEqual([4, 5, 8, 16, 17, 19, 20].map(hourOf), ["night", "dawn", "day", "day", "dusk", "dusk", "night"]);

const cal = (body) => `BEGIN:VCALENDAR\r\n${body.trim().replace(/\n/g, "\r\n")}\r\nEND:VCALENDAR`;
const ev = (lines) => `BEGIN:VEVENT\n${lines}\nEND:VEVENT\n`;
const read = (b, from = "2026-12-01", to = "2027-01-31") => readCalendar(cal(b), "America/Denver", from, to).map((e) => `${e.day}${e.time ? " " + e.time : ""} ${e.text}`);

assert.deepEqual(read(ev("UID:1\nSUMMARY:Call\nDTSTART:20261226T013000Z")), ["2026-12-25 18:30 Call"], "UTC becomes local, even across midnight");
// A province that stayed on summer time: the browser's own turns decide, not a table that's behind.
{
  const home = { name: "America/Vancouver", turns: [[Date.UTC(2025, 10, 2, 9) / 1000, -480], [Date.UTC(2026, 2, 8, 10) / 1000, -420]] }, there = (b) => readCalendar(cal(b), home, "2026-01-01", "2027-01-31").map((e) => `${e.day}${e.time ? " " + e.time : ""}`);
  assert.deepEqual(there(ev("UID:z1\nSUMMARY:Call\nDTSTART:20261226T013000Z")), ["2026-12-25 18:30"]);
  assert.deepEqual(there(ev("UID:z2\nSUMMARY:Dentist\nDTSTART;TZID=America/Vancouver:20261226T103000")), ["2026-12-26 10:30"], "ten thirty at home is ten thirty");
  assert.deepEqual(there(ev("UID:z3\nSUMMARY:Before\nDTSTART:20260115T200000Z")), ["2026-01-15 12:00"], "last winter was still an hour back");
  assert.deepEqual(there(ev("UID:z4\nSUMMARY:Rome\nDTSTART;TZID=Europe/Rome:20261220T150000")), ["2026-12-20 07:00"]);
  assert.deepEqual(readCalendar(cal(ev("UID:z5\nSUMMARY:X\nDTSTART:20261226T013000Z")), { name: "Nowhere/None", turns: [] }, "2026-12-01", "2027-01-31").map((e) => e.time), ["01:30"], "a place nobody knows is UTC");
  const z = zone(Date.UTC(2026, 5, 1)); assert.ok(z.name && z.turns.length && z.turns.every(([from, ahead], i) => Number.isInteger(from) && Number.isInteger(ahead) && (!i || from > z.turns[i - 1][0])));
  for (const [from, ahead] of z.turns.slice(1)) assert.deepEqual([-new Date(from * 1000).getTimezoneOffset(), -new Date(from * 1000 - 2000).getTimezoneOffset() === ahead], [ahead, false], "to the second");
}
assert.deepEqual(read(ev("UID:2\nSUMMARY:Race\\, Siena\nDTSTART;TZID=Europe/Rome:20261220T150000")), ["2026-12-20 07:00 Race, Siena"], "other time zones");
assert.deepEqual(read(ev("UID:3\nSUMMARY:Trip\nDTSTART;VALUE=DATE:20261230\nDTEND;VALUE=DATE:20270102")), ["2026-12-30 Trip", "2026-12-31 Trip", "2027-01-01 Trip"], "whole days, end not included");
assert.deepEqual(read(ev("UID:4\nSUMMARY:Gym\nDTSTART;TZID=America/Denver:20261201T180000\nRRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,TH;COUNT=5\nEXDATE;TZID=America/Denver:20261203T180000")),
  ["2026-12-01 18:00 Gym", "2026-12-15 18:00 Gym", "2026-12-17 18:00 Gym", "2026-12-29 18:00 Gym"], "every second week, one skipped");
assert.deepEqual(read(ev("UID:5\nSUMMARY:Rent\nDTSTART;VALUE=DATE:20250131\nRRULE:FREQ=MONTHLY;BYMONTHDAY=-1")), ["2026-12-31 Rent", "2027-01-31 Rent"], "last day of the month");
assert.deepEqual(read(ev("UID:6\nSUMMARY:Club\nDTSTART;VALUE=DATE:20260113\nRRULE:FREQ=MONTHLY;BYDAY=2TU")), ["2026-12-08 Club", "2027-01-12 Club"], "second Tuesday");
assert.deepEqual(read(ev("UID:7\nSUMMARY:Standup\nDTSTART;TZID=America/Denver:20261221T090000\nRRULE:FREQ=DAILY;UNTIL=20261223T235959Z") +
  ev("UID:7\nRECURRENCE-ID;TZID=America/Denver:20261222T090000\nSUMMARY:Standup late\nDTSTART;TZID=America/Denver:20261222T110000")).sort(),
  ["2026-12-21 09:00 Standup", "2026-12-22 11:00 Standup late", "2026-12-23 09:00 Standup"], "one moved, and an end date");
assert.deepEqual(read(ev("UID:8\nSUMMARY:Spring\nDTSTART;TZID=America/Denver:20260301T090000\nRRULE:FREQ=WEEKLY"), "2026-03-01", "2026-03-15"),
  ["2026-03-01 09:00 Spring", "2026-03-08 09:00 Spring", "2026-03-15 09:00 Spring"], "nine stays nine when the clocks change");
assert.throws(() => readCalendar("<html>", "UTC", "2026-01-01", "2026-02-01"));

const para = "Tides are long waves, pulled by the moon, and they cross whole oceans, slowly, twice a day. ".repeat(3);
const page = readPage(`<html><head><title>Tides &amp; time - Example</title><meta name="author" content="Ann O"></head><body>
<nav><p>${para}</p></nav><div class="wrap"><article><h2>Start</h2><p>${para}<p>${para} <a href="/more">more</a></p><img src="a.png" alt="A &quot;chart&quot;"><script>if (a < b) "<p>"</script>
<div class="share-tools"><p>${para}</p></div><ul><li>One<li>Two</ul></article></div><div class="comments"><p>${para}</p></div></body></html>`, "https://example.com/tides/");
assert.equal(page.title, "Tides & time");
assert.equal(page.body.match(/Tides are/g).length, 6, "the two real paragraphs only");
assert.match(page.body, /<ul><li>One<\/li><li>Two<\/li><\/ul>/);
assert.match(page.body, /href="https:\/\/example.com\/more"/);
assert.equal(readPage("<p>Sign in to continue</p>", "https://example.com"), null, "no article, no book");
const dot = Uint8Array.from(atob("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAAAAAA6fptVAAAACklEQVR4nGNgAAAAAgABSK+kcQAAAABJRU5ErkJggg=="), (c) => c.charCodeAt(0));
const book = await bind(page, "https://example.com/tides/", async () => new Response(dot, { headers: { "content-type": "image/png" } }));
const file = join(mkdtempSync(join(tmpdir(), "tindle-")), "tides.epub");
writeFileSync(file, book);
assert.match(execFileSync("unzip", ["-t", file], { encoding: "utf8" }), /No errors detected/, "a sound zip");
for (const part of ["book.opf", "nav.xhtml", "text.xhtml"]) execFileSync("xmllint", ["--noout", "--nonet", "-"], { input: execFileSync("unzip", ["-p", file, part]) });
const T = "2026-12-25"; // a Friday
const said = (s, day) => { const u = understand(s, T, day); return [u.text, u.kind === "habit" ? "every " + (u.on ?? "day") : u.day, u.time].filter(Boolean).join(" | "); };
for (const [typed, want] of Object.entries({
  "dentist mon 10:30": "dentist | 2026-12-28 | 10:30", "call mom": "call mom | 2026-12-25", "buy sun cream": "buy sun cream | 2026-12-25",
  "pay rent jan 1": "pay rent | 2027-01-01", "party 31 dec at 9pm": "party | 2026-12-31 | 21:00", "gym every mon, wed and fri 7am": "gym | every 246 | 07:00",
  "gym every mon wed fri": "gym | every 246", "read every day": "read | every day", "standup every weekday 9:15": "standup | every 23456 | 09:15",
  "ship it tomorrow": "ship it | 2026-12-26", "renew passport in 2 weeks": "renew passport | 2027-01-08", "call Friday about car": "call about car | 2027-01-01",
  "read chapter 12": "read chapter 12 | 2026-12-25", "lunch at noon on tuesday": "lunch | 2026-12-29 | 12:00", "watch the 24:60 movie": "watch the 24:60 movie | 2026-12-25",
})) assert.equal(said(typed), want, typed);
assert.equal(said("water plants", "2026-12-30"), "water plants | 2026-12-30", "no date means the day you're looking at");
assert.equal(understand("Reading every day", T).auto, "read");

const b = new Book();
b.take([{ key: "t:a", at: 1, data: { text: "Buy bread", kind: "todo", day: "2026-12-20" } }, { key: "t:g", at: 1, data: { text: "Gym", kind: "habit", day: "2026-12-01", on: "246" } },
  ...["16", "18", "21", "23"].map((d) => ({ key: `m:g|2026-12-${d}`, at: 1, data: { done: true } }))]);
assert.deepEqual(b.list(T, T).map((t) => t.text), ["Buy bread", "Gym"], "same day list as the Kindle");
assert.equal(b.streak("g", T), 4, "same streak as the Kindle");
b.take([{ key: "t:a", at: 0, data: { text: "older" } }]);
assert.equal(b.t.get("a").text, "Buy bread");
for (const [file, folder, series, number, label] of JSON.parse(readFileSync(new URL("names.json", import.meta.url)))) {
  const n = readName(file, folder);
  assert.deepEqual([n.series, n.number ?? null, n.label ?? null], [series, number, label], file);
}
assert.deepEqual(place("c12.cbz", "Night Post"), { shelf: "manga", series: "Night Post", number: 12, label: "12", volume: undefined });
assert.equal(place("Dune.epub").shelf, "books");

// Covers, from an EPUB of ours and from a comic zipped by someone else's tool.
const withCover = await bind({ title: "T", author: "A", body: '<img src="image-1" alt=""/>', images: ["x"] }, "u", async () => new Response(dot, { headers: { "content-type": "image/png" } }));
assert.equal((await findCover(new Blob([withCover]))).title, "T");
const dir = mkdtempSync(join(tmpdir(), "tindle-"));
for (const [n, v] of [["10.png", "ten"], ["2.png", "two"], ["notes.txt", "x"]]) writeFileSync(join(dir, n), v.repeat(400));
execFileSync("zip", ["-q", "comic.cbz", "10.png", "2.png", "notes.txt"], { cwd: dir });
const comic = await findCover(new Blob([readFileSync(join(dir, "comic.cbz"))]));
assert.equal(await comic.cover.text(), "two".repeat(400), "page 2 comes before page 10");
assert.equal(comic.pages, 2);

const w = 65, h = 40, rgba = new Uint8ClampedArray(w * h * 4);
for (let i = 0; i < w * h; i++) rgba.set([(i % w) * 3 + 20, (i % w) * 3 + 20, (i % w) * 3 + 20, 255], i * 4);
const greys = toGreys(rgba, w, h), mean = (x) => { let s = 0; for (let y = 0; y < h; y++) s += greys[y * w + x]; return s / h; };
assert.ok(mean(2) < 1 && mean(62) > 14, "stretched to full black and white");
assert.ok(Math.abs(mean(32) - 7.5) < 0.6, "and the middle stays the middle");
const file4 = new Uint8Array(await (await toPng(greys, w, h)).arrayBuffer()), at = Buffer.from(file4).indexOf("IDAT");
const raw = inflateSync(file4.slice(at + 4, at + 4 + new DataView(file4.buffer).getUint32(at - 4)));
assert.equal(raw.length, (33 + 1) * h, "four bits a pixel");
assert.equal(raw[1 + 5] >> 4, greys[10], "pixels where they belong");
writeFileSync(join(dir, "g.png"), file4);
const [look, ...how] = process.platform === "darwin" ? ["sips", "-g", "pixelWidth"] : ["pngcheck"];
assert.match(execFileSync(look, [...how, join(dir, "g.png")], { encoding: "utf8" }), /pixelWidth: 65|OK: .*\(65x40/, "a PNG other programs can read");
const on = (rec) => Object.values(featuresOf({ s: new Map(rec ? [["features", rec]] : []) })).join(" ");
assert.equal(on(), "bar bar bar more off off", "what a Kindle has until you choose");
assert.equal(on({ music: "bar", claude: "bar" }), "bar bar bar more more more", "the bar holds three, in order");
assert.equal(on({ habits: "off", music: "bar", words: "nonsense" }), "off bar bar more bar off");
assert.deepEqual([tagName("  To   read "), tagName("a|b"), tagName("a:b"), tagName(""), tagName("x".repeat(25))], ["To read", null, null, null, null]);
// Calendars as they really are: the last working day, a weekend away, and one event that makes no sense.
{
  const ics = (...events) => "BEGIN:VCALENDAR\n" + events.map((e) => `BEGIN:VEVENT\nUID:${e[0]}\nSUMMARY:${e[0]}\n${e.slice(1).join("\n")}\nEND:VEVENT`).join("\n") + "\nEND:VCALENDAR";
  const got = readCalendar(ics(["pay", "DTSTART;VALUE=DATE:20260130", "RRULE:FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1"], ["odd", "DTSTART:20261399T250000Z", "RRULE:FREQ=DAILY"],
    ["trip", "DTSTART:20261204T200000Z", "DTEND:20261206T120000Z"], ["party", "DTSTART:20261211T200000Z", "DTEND:20261212T020000Z"]), "UTC", "2026-10-01", "2026-12-31");
  const days = (uid) => got.filter((e) => e.uid === uid).map((e) => e.day + (e.time ? " " + e.time : ""));
  assert.deepEqual(days("pay"), ["2026-10-30", "2026-11-30", "2026-12-31"]);
  assert.deepEqual(days("trip"), ["2026-12-04 20:00", "2026-12-05", "2026-12-06"], "on every day it lasts");
  assert.deepEqual(days("party"), ["2026-12-11 20:00"], "a late night is still one evening");
}
// A page built to keep a reader busy doesn't.
{
  const begun = Date.now();
  readPage("<script".repeat(3e5), "https://example.com/"); readPage("<!--".repeat(5e5), "https://example.com/"); readPage('<a b="'.repeat(1e5), "https://example.com/");
  assert.ok(Date.now() - begun < 4000, "took " + (Date.now() - begun) + " ms");
}
// Pictures for the Kindle's screen: the empty border goes, a full page doesn't, the size is exact.
{
  const { edges, fitted, inside, resize, tones } = await import("../public/greys.js");
  const w = 400, h = 600, g = new Float32Array(w * h).fill(250);
  for (let y = 50; y < 560; y++) for (let x = 30; x < 380; x++) g[y * w + x] = (x * 7 + y * 3) % 200;
  g[5 * w + 200] = 0; // a speck of dust
  const box = edges(g, w, h), near = (a, b) => assert.ok(Math.abs(a - b) <= 3, `${a} is not about ${b}`);
  near(box.x, 28); near(box.y, 47); near(box.x + box.w, 382); near(box.y + box.h, 563);
  const inner = inside(box, w, h); assert.ok(inner.x >= 30 && inner.y >= 50 && inner.x + inner.w <= 380 && inner.y + inner.h <= 560, "no hair of the border");
  const full = Float32Array.from({ length: w * h }, (_, i) => (i * 31) % 256); assert.deepEqual({ ...edges(full, w, h), tone: 0 }, { x: 0, y: 0, w, h, tone: 0 }, "a picture without a border keeps all of itself");
  const blank = edges(new Float32Array(w * h).fill(255), w, h); assert.ok(blank.w > w / 2 && blank.h > h / 2, "an empty page is still a page");
  for (const fill of [true, false]) { const out = fitted(g, w, h, 127, 170, { fill, contrast: 0.2 }); assert.equal(out.length, 127 * 170); assert.ok(out.every((v) => v >= 0 && v <= 15)); }
  const made = Float32Array.from({ length: w * h }, (_, i) => 17 * ((i * 7) % 16)), same = fitted(made, w, h, w, h, { trim: false, levels: false }); assert.ok(same.every((v, i) => Math.abs(v * 17 - made[i]) <= 17), "the screen's own size: every pixel stays where it is");
  const half = fitted(Float32Array.from({ length: w * h }, (_, i) => (i % w < 200 ? 121 : 255)), w, h, w, h, { trim: false, levels: false }); assert.ok(half.every((v, i) => i % w < 200 || v === 15), "no stray dots on white");
  const flat = resize(new Float32Array(90 * 70).fill(99), 90, 70, { x: 0, y: 0, w: 90, h: 70 }, 31, 200); assert.ok(flat.every((v) => Math.abs(v - 99) < 0.01), "an even grey stays even, smaller and bigger");
  const t = tones(Float32Array.from({ length: 1000 }, (_, i) => 60 + (i % 100)), {}); assert.ok(Math.min(...t) < 0.3 && Math.max(...t) > 14.7, "stretched from ink to paper");
}
// Comics: a zip others can open, chapters found in a volume, and files that aren't what they say.
{
  const { chapters, pack, sound, unzip } = await import("../public/files.js");
  const z = await pack([{ name: "0001.jpg", blob: new Blob(["one"]) }, { name: "seite ü.jpg", blob: new Blob(["zwei"]) }]);
  writeFileSync(join(dir, "z.cbz"), Buffer.from(await z.arrayBuffer())); execFileSync("unzip", ["-tq", join(dir, "z.cbz")]);
  const back = await unzip(z); assert.deepEqual(back.names, ["0001.jpg", "seite ü.jpg"]); assert.equal(await new Blob([await back.read("seite ü.jpg")]).text(), "zwei");
  const says = (names) => chapters(names).map((c) => `${c.label}:${c.pages.length}`).join(" ");
  assert.equal(says(["V01/A - c001 - p2.jpg", "V01/A - c001 - p1.jpg", "V01/A - c002 - p3.jpg", "V01/info.xml", "__MACOSX/V01/._A - c001 - p1.jpg"]), "1:2 2:1");
  assert.equal(says(["Chapter 10/01.png", "Chapter 9/01.png", "Chapter 9.5/01.png"]), "9:1 9.5:1 10:1");
  assert.equal(says(["01.jpg", "02.jpg"]), "null:2", "no names, one piece"); assert.equal(says(["a cover.jpg", "c1/01.jpg", "c2/01.jpg"]), "1:2 2:1", "the cover goes with the first"); assert.equal(says([...Array(9)].map((_, i) => `a${i}.jpg`).concat("c1/01.jpg", "c2/01.jpg")), "null:11", "many pages that belong nowhere keep it whole"); assert.equal(says(["c1/1.jpg", "c1/2.jpg"]), "null:2", "one chapter is one piece");
  const file = (name, text) => new File([text], name);
  assert.deepEqual(await Promise.all([file("a.cbz", "PK\x03\x04"), file("a.cbz", "Rar!"), file("a.pdf", "%PDF-1.7"), file("a.epub", "hello"), file("a.cbz", ""), file("a.txt", "anything")].map(sound)), [true, false, true, false, false, true]);
}
// The 29th of February waits for a year that has one.
assert.equal(understand("birthday 29 feb", "2027-03-05").day, "2028-02-29"); assert.equal(understand("pay 2026-02-31", "2026-01-05").day === "2026-02-31", false);
console.log("parts good");
