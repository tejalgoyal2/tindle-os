// Makes public/kindle/tindle.js: the Kindle's code as a browser can run it, its words and its
// drawings. Run by pack.mjs, so what people try is always what the Kindle gets.
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { translate } from "./lua.mjs";

const app = new URL("../tindle.koplugin/app/", import.meta.url);
// These hold up a real KOReader or talk to the website; koreader.js has its own.
const NOT = new Set(["guard", "link", "sync", "live", "harvest"]);
const names = readdirSync(app).filter((f) => f.endsWith(".lua") && !NOT.has(f.slice(0, -4)));
const code = names.map((f) => `${JSON.stringify(f.slice(0, -4))}: ${translate(readFileSync(new URL(f, app), "latin1"), f)}`);
const files = Object.fromEntries(["version", "art/grain", ...readdirSync(new URL("data/", app)).map((f) => "data/" + f)].map((f) => [f, readFileSync(new URL(f, app), "latin1")]));
// Firefox only draws a picture that says how big it is.
export const sized = (svg) => svg.replace(/<svg(?![^>]*\swidth=)([^>]*viewBox="[\d.-]+ [\d.-]+ ([\d.]+) ([\d.]+)")/, '<svg width="$2" height="$3"$1');
const art = Object.fromEntries(readdirSync(new URL("art/", app)).filter((f) => f.endsWith(".svg")).map((f) => [f.slice(0, -4), sized(readFileSync(new URL("art/" + f, app), "utf8")).replace(/\s*\n\s*/g, " ")]));
// The looks that live on the website: their code, and their drawings as "sea/boat".
const there = new URL("../looks/", import.meta.url), looks = JSON.parse(readFileSync(new URL("looks.json", there), "utf8"));
const lookCode = looks.map(({ id }) => `${JSON.stringify(id)}: ${translate(readFileSync(new URL(id + "/look.lua", there), "latin1"), id)}`);
for (const { id } of looks) for (const f of readdirSync(new URL(id + "/", there))) if (f.endsWith(".svg")) art[`${id}/${f.slice(0, -4)}`] = sized(readFileSync(new URL(`${id}/${f}`, there), "utf8")).trim();
const js = `// Made by kindle.mjs from tindle.koplugin/app. Don't edit; change the Lua and run it again.\nexport const code = {\n${code.join(",\n")}\n};\nexport const lookCode = {\n${lookCode.join(",\n")}\n};\nexport const looks = ${JSON.stringify([{ id: "valley", title: "Valley", says: "A hill for every week, and somebody walking along them a day at a time.", own: true }, { id: "notebook", title: "Notebook", says: "Dots, pencil lines, and a cross through every day that's gone.", own: true }, ...looks])};\nexport const files = ${JSON.stringify(files)};\nexport const art = ${JSON.stringify(art)};\n`;
writeFileSync(new URL("public/kindle/tindle.js", import.meta.url), js);
console.log(`The Kindle for browsers: ${names.length} files, ${Math.round(js.length / 1024)} KB`);
