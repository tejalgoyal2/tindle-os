// Packs the Kindle app into one file for the website to hand out, and gives it the next number
// when anything in it changed. `node pack.mjs tested` is what dev/ko.sh runs after its checks;
// without that, nothing untested can be packed.
import { createHash } from "node:crypto";
import { copyFileSync, existsSync, readdirSync, readFileSync, writeFileSync, mkdirSync } from "node:fs";

const here = new URL("./build/", import.meta.url), app = new URL("../tindle.koplugin/app/", import.meta.url);
mkdirSync(here, { recursive: true });
const sha = (b) => createHash("sha256").update(b).digest("hex");
const names = readdirSync(app, { recursive: true, withFileTypes: true }).filter((f) => f.isFile() && f.name !== "build" && !f.name.startsWith("."))
  .map((f) => (f.parentPath ?? f.path).replace(/\/?$/, "/").slice(app.pathname.length) + f.name).sort();
const files = names.map((name) => ({ name, bytes: readFileSync(new URL(name, app)) })).map((f) => ({ ...f, sha: sha(f.bytes) }));
// The looks that stay on the website until somebody picks one: each a small bundle of its own.
const there = new URL("../looks/", import.meta.url);
const looks = JSON.parse(readFileSync(new URL("looks.json", there), "utf8")).map(({ id }) => {
  const bytes = Buffer.from(JSON.stringify(Object.fromEntries(readdirSync(new URL(id + "/", there)).filter((f) => /^[\w-]+\.(lua|svg)$/.test(f)).sort().map((f) => [f, readFileSync(new URL(`${id}/${f}`, there), "utf8")]))));
  return { id, bytes, sha: sha(bytes) };
});
const print = sha([...files.map((f) => f.name + f.sha), ...looks.map((l) => l.id + l.sha)].join("\n"));
// The number this code goes by, and which code last passed the checks. Kept with the project, so a
// fresh copy of it packs the very same version.
const card = new URL("./version.json", import.meta.url), last = existsSync(card) ? JSON.parse(readFileSync(card, "utf8")) : { build: 0 };
const keep = (o) => writeFileSync(card, JSON.stringify({ ...last, ...o }, null, 1) + "\n");

if (process.argv[2] === "tested") { keep({ tested: print }); process.exit(); }
if (last.tested !== print && process.argv[2] !== "anyway") { console.error("The Kindle app changed since it was last tested. Run dev/ko.sh test first."); process.exit(1); }

// The website draws with the same trees and icons.
const art = new URL("./public/art/", import.meta.url);
mkdirSync(art, { recursive: true });
for (const n of names) if (n.startsWith("art/") && n.endsWith(".svg")) copyFileSync(new URL(n, app), new URL(n.slice(4), art));

for (const { id } of looks) for (const f of readdirSync(new URL(id + "/", there))) if (f.endsWith(".svg")) copyFileSync(new URL(`${id}/${f}`, there), new URL(`${id}-${f}`, art));

const drawings = new URL("./drawings/", import.meta.url); // the few only the website needs
for (const f of readdirSync(drawings)) copyFileSync(new URL(f, drawings), new URL(f, art));

const data = new URL("./public/data/", import.meta.url);
mkdirSync(data, { recursive: true });
for (const n of names) if (n.startsWith("data/")) copyFileSync(new URL(n, app), new URL(n.slice(5), data));

await import("./kindle.mjs"); // and the same code, for browsers

// Keep what was published before, so a version can always be looked at or brought back.
if (last.print && last.print !== print && existsSync(new URL("app.pack", here))) copyFileSync(new URL("app.pack", here), new URL(`app-${last.build}.pack`, here));
const build = last.print === print ? last.build : last.build + 1;
let at = 0;
const list = files.map(({ name, bytes, sha }) => { const f = { name, sha, at, size: bytes.length }; at += bytes.length; return f; });
const extra = Object.fromEntries(looks.map(({ id, sha, bytes }) => { const l = { sha, at, size: bytes.length }; at += bytes.length; return [id, l]; }));
writeFileSync(new URL("app.pack", here), Buffer.concat([Buffer.from(JSON.stringify({ build, files: list, looks: extra }) + "\n"), ...files.map((f) => f.bytes), ...looks.map((l) => l.bytes)]));
keep({ build, print });
writeFileSync(new URL("build", app), String(build));
console.log(`Tindle OS ${build}: ${files.length} files and ${looks.length} looks, ${Math.round(at / 1024)} KB`);
