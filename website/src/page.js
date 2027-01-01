// An artifact (a page that does something: HTML, a React component or an SVG) is run once in Cloudflare's browser,
// made fit for paper by press.js, and printed into a PDF the size of the Kindle's screen.
import { decode } from "./article.js";
import { bindBook } from "./book.js";
import { crawl } from "./crawl.js";
import { press } from "./press.js";

export const MOST = 8 * 1024 * 1024;
const WAIT = 58000, RUN = 24000, READ = 42000;
// How many CSS pixels wide it's laid out: fewer means larger text.
export const SIZES = { large: 410, medium: 520, small: 680 };
// The paper, less its margins. The size goes in as a style: the browser's own paper size would otherwise win.
const WIDE = 3.94 * 96, TALL = 5.25 * 96, PAPER = "@page{size:4.24in 5.65in;margin:0.2in 0.15in}";

export const titleOf = (html) => decode(html.match(/<title[^>]*>([^<]{0,300})<\/title>/i)?.[1] ?? "");
const fail = (status, error) => ({ status, error });
const inside = (js) => js.replace(/<\/(script)/gi, "<\\/$1").replace(/<!--/g, "<\\!--");

// What a page may expect to find, and doesn't in a browser without a window or a place to keep things.
function stage() {
  const keep = () => { const m = new Map(); return { getItem: (k) => m.get(String(k)) ?? null, setItem: (k, v) => { m.set(String(k), String(v)); }, removeItem: (k) => { m.delete(String(k)); }, clear: () => m.clear(), key: (i) => [...m.keys()][i] ?? null, get length() { return m.size; } }; };
  for (const k of ["localStorage", "sessionStorage"]) try { window[k].length; } catch { Object.defineProperty(window, k, { value: keep(), configurable: true }); }
  // Time runs eight times as fast, so charts that draw themselves are finished when the picture is taken.
  const t0 = performance.now(), now = performance.now.bind(performance), later = setTimeout.bind(window), often = setInterval.bind(window), frame = requestAnimationFrame.bind(window), fast = () => t0 + (now() - t0) * 8;
  window.tindleClock = { now, later };
  performance.now = fast; window.requestAnimationFrame = (f) => frame(() => f(fast()));
  window.setTimeout = (f, ms = 0, ...a) => later(f, ms <= 1500 ? ms / 8 : ms, ...a); window.setInterval = (f, ms = 0, ...a) => often(f, ms <= 100 ? ms / 8 : ms, ...a);
  const m = new Map(), gone = async () => { throw new Error("Not on paper"); };
  window.storage ??= { get: async (key) => (m.has(key) ? { key, value: m.get(key) } : null), set: async (key, value) => { m.set(key, value); return { key, value }; }, delete: async (key) => ({ key, deleted: m.delete(key) }), list: async (prefix = "") => ({ keys: [...m.keys()].filter((k) => k.startsWith(prefix)) }) };
  window.claude ??= { complete: gone };
  window.alert = window.print = () => {}; window.confirm = () => true; window.prompt = window.open = () => null;
  addEventListener("error", (e) => { if (e.message) window.tindleTrouble ??= e.message; });
  addEventListener("unhandledrejection", (e) => { window.tindleTrouble ??= e.reason?.message ?? e.reason; });
}

// A React component on its own needs the things it imports, and somebody to put it on the page.
function component(code) {
  const names = new Set([...code.matchAll(/import\s*(?:type\s*)?\{([^}]*)\}\s*from\s*["']@\/[^"']+["']/g)].flatMap((m) => m[1].split(",").map((x) => x.trim().split(/\s+as\s+/)[0]).filter((x) => /^\w+$/.test(x))));
  const kit = `import React from "react";
const h = React.createElement, join = (...c) => c.filter(Boolean).join(" "), Picked = React.createContext({});
const LOOK = { Card: "rounded-lg border bg-white", CardHeader: "p-5 pb-2", CardTitle: "text-xl font-semibold", CardDescription: "text-sm text-gray-600", CardContent: "p-5 pt-2", CardFooter: "p-5 pt-0", Badge: "inline-block rounded-full border px-2 text-xs", Alert: "rounded-lg border p-4", AlertTitle: "font-semibold", Separator: "border-t my-3", TabsList: "flex flex-wrap gap-1 border-b mb-3", Label: "text-sm font-medium" };
const TAG = { Button: "button", Input: "input", Textarea: "textarea", Label: "label", Table: "table", TableHeader: "thead", TableBody: "tbody", TableRow: "tr", TableHead: "th", TableCell: "td" };
const only = ({ asChild, variant, size, onValueChange, onCheckedChange, onOpenChange, defaultValue, value, collapsible, open, ...p }) => p;
const any = (name) => (p) => h(TAG[name] ?? "div", { ...only(p), ...(name === "Input" || name === "Textarea" ? { value: p.value ?? p.defaultValue ?? "", readOnly: true } : {}), className: join(LOOK[name], name === "Button" && "rounded-md border px-3 py-1.5 text-sm font-medium", p.className) });
const own = {
  Tabs: (p) => { const [v, set] = React.useState(p.defaultValue); return h(Picked.Provider, { value: { v: p.value ?? v, set: (x) => { set(x); p.onValueChange?.(x); } } }, h("div", { className: p.className }, p.children)); },
  TabsTrigger: (p) => { const c = React.useContext(Picked), on = c.v === p.value; return h("button", { role: "tab", "aria-selected": on, onClick: () => c.set?.(p.value), className: join("px-3 py-1.5 text-sm", on ? "font-bold border-b-2 border-black" : "", p.className) }, p.children); },
  TabsContent: (p) => (React.useContext(Picked).v === p.value ? h("div", { className: p.className }, p.children) : null),
  Progress: (p) => h("div", { className: join("h-2 rounded border", p.className) }, h("div", { className: "h-full bg-black", style: { width: (p.value ?? 0) + "%" } })),
  cn: join,
};
${[...names].map((n) => `export const ${n} = own.${n} ?? any("${n}");`).join("\n")}`;
  const start = `
const say = (e) => { window.tindleTrouble ??= e.message; };
window.tindleReady = (async () => {
  const at = (js) => URL.createObjectURL(new Blob([js], { type: "text/javascript" })), $ = (id) => JSON.parse(document.getElementById(id).textContent);
  const made = Babel.transform($("code"), { filename: "artifact.tsx", presets: [["react", { runtime: "classic" }], "typescript"] }).code;
  const has = new Set(["react", "react-dom", "react-dom/client"]), imports = { react: "https://esm.sh/react@18", "react-dom": "https://esm.sh/react-dom@18", "react-dom/client": "https://esm.sh/react-dom@18/client" }, kit = at($("kit"));
  for (const [, , from] of made.matchAll(/(import|export)\\s[^"';]*?from\\s*["']([^"']+)["']|import\\s*["']([^"']+)["']/g).map((m) => [m[0], m[1], m[2] ?? m[3]])) if (!has.has(from) && !/^(https?:|blob:)/.test(from)) imports[from] = /^(@\\/|\\.)/.test(from) ? kit : "https://esm.sh/" + from + "?external=react,react-dom";
  const map = document.createElement("script"); map.type = "importmap"; map.textContent = JSON.stringify({ imports }); document.head.append(map);
  const js = /^\\s*import\\s+(\\*\\s+as\\s+)?React\\b/m.test(made) ? made : 'import React from "react";\\n' + made;
  const [React, { createRoot }, all] = await Promise.all([import("react"), import("react-dom/client"), import(at(js))]);
  const It = all.default ?? Object.values(all).find((x) => typeof x === "function");
  if (!It) throw new Error("There is no component to show: it needs an export default.");
  createRoot(document.getElementById("root")).render(React.createElement(It));
  await new Promise((r) => tindleClock.later(r, 400));
})().catch(say);`;
  const data = (id, x) => `<script type="text/plain" id="${id}">${JSON.stringify(x).replace(/</g, "\\u003c")}</script>`;
  return `<!doctype html><html><head><meta charset="utf-8"><script src="https://cdn.tailwindcss.com"></script><script src="https://cdn.jsdelivr.net/npm/@babel/standalone@7/babel.min.js"></script></head><body><div id="root"></div>${data("code", code)}${data("kit", kit)}<script>${inside(start)}</script></body></html>`;
}

// Whatever was pasted, as a page that can be run.
export function runnable(text) {
  const code = text.replace(/^\uFEFF/, "").trim().replace(/^```[\w-]*\n([\s\S]*?)\n```$/, "$1");
  if (/^(<\?xml[^>]*>\s*)?(<!doctype svg[^>]*>\s*)?<svg[\s>]/i.test(code)) return `<!doctype html><meta charset="utf-8"><style>body{margin:0}svg{width:100%;height:auto}</style>${code.replace(/^<[?!][^>]*>\s*/g, "")}`;
  if (!/^\s*<(!doctype|html|head|body|meta|style|script|div)/i.test(code) && /^\s*(import\s[^;]*["']|export\s+(default|const|function)|["']use client)/m.test(code)) return component(code);
  return code;
}
// The page with the stage set before anything of its own runs, and the press waiting at the end.
export function staged(text, wide, book = false) {
  const html = runnable(text).replace(/<meta[^>]+http-equiv=["']?content-security-policy[^>]*>/gi, ""), first = `<script>const __name=(f)=>f;(${inside(String(stage))})()</script>`;
  const at = html.match(/<head(\s[^>]*)?>/i) ?? html.match(/<html(\s[^>]*)?>/i) ?? html.match(/^\s*<!doctype[^>]*>/i), n = at ? at.index + at[0].length : 0;
  return `${html.slice(0, n)}${first}${html.slice(n)}<script>(${inside(String(crawl))})();(${inside(String(press))})(${wide},${Math.round((wide * TALL) / WIDE)},${book ? READ : RUN},${book})</script>`;
}

// The press leaves what it did in the PDF's title. It's read there, and the real title is written in its place;
// every other byte stays where it was.
export function named(pdf, title) {
  const text = new TextDecoder("latin1").decode(pdf), m = text.match(/\(tindle:([A-Za-z0-9+/=]+)~*\)/);
  const report = { pages: text.match(/\/Type\s*\/Page\b(?!s)/g)?.length ?? 0 };
  if (!m) return report;
  try { Object.assign(report, JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(m[1]), (c) => c.charCodeAt(0))))); } catch {}
  const name = `<FEFF${[...title.slice(0, 110)].flatMap((c) => c.split("")).map((c) => c.charCodeAt(0).toString(16).padStart(4, "0")).join("").toUpperCase()}>`;
  if (name.length <= m[0].length) for (let i = 0; i < m[0].length; i++) pdf[m.index + i] = i < name.length ? name.charCodeAt(i) : 32;
  return report;
}

// What came back from the browser as a book: the chapters, or nothing.
function chaptersIn(text) {
  if (text[0] === "{") text = JSON.parse(text).result ?? "";
  const from = text.indexOf('id="tindle-book"'), at = text.indexOf(">", from) + 1;
  return from < 0 ? null : JSON.parse(text.slice(at, text.indexOf("</script>", at)));
}

export async function printPage(env, text, title, size) {
  if (!env.BROWSER?.quickAction) return fail(503, "This website has no page printer set up yet.");
  const book = size === "book", wide = SIZES[size] ?? SIZES.medium;
  let timer;
  try {
    const work = (async () => {
      const r = await env.BROWSER.quickAction(book ? "content" : "pdf", {
        html: staged(text, wide, book), viewport: { width: wide, height: Math.round((wide * TALL) / WIDE) }, emulateMediaType: "screen",
        gotoOptions: { waitUntil: "load", timeout: 20000 }, waitForSelector: { selector: "html[data-tindle]", timeout: (book ? READ : RUN) + 12000 },
        bestAttempt: true, // a page that never gets there is printed as it is
        actionTimeout: WAIT,
        ...(!book && { addStyleTag: [{ content: PAPER }], pdfOptions: { width: "4.24in", height: "5.65in", preferCSSPageSize: true, printBackground: true, scale: Number((WIDE / wide).toFixed(4)), timeout: 30000 } }),
      });
      return { ok: r.ok, status: r.status, body: new Uint8Array(await r.arrayBuffer()) };
    })();
    const r = await Promise.race([work, new Promise((_, no) => { timer = setTimeout(() => no(new Error("slow")), WAIT + READ); })]);
    const said = () => new TextDecoder().decode(r.body.subarray(0, 2000));
    if (r.status === 429) return fail(429, /for today/i.test(said())
      ? "The page printer has used up today's free time. Try again tomorrow."
      : "The page printer takes one page every ten seconds. Try again in a moment.");
    if (r.ok && book) {
      const b = chaptersIn(new TextDecoder().decode(r.body));
      if (b?.chapters.length && b.chapters.some((c) => c.html)) return { data: bindBook(title, b), report: b.report, kind: "epub" };
      return fail(422, b?.report.error ? `It doesn't run: ${b.report.error}` : "There's nothing to read on that page.");
    }
    if (!r.ok || String.fromCharCode(...r.body.subarray(0, 4)) !== "%PDF") return fail(422, "Nothing came out of that page.");
    const report = named(r.body, title);
    if (report.long) return fail(409, `It has ${report.long} pages of its own, so it's better as a book.`);
    if (report.empty) return fail(422, report.error ? `It doesn't run: ${report.error}` : "It runs, but there's nothing on the page.");
    return { data: r.body, report, kind: "pdf" };
  } catch (e) {
    if (/429|rate limit|time limit/i.test(e.message)) return fail(429, "The page printer is busy or has used up today's free time. Try again later.");
    return fail(502, "That page took too long or couldn't be printed.");
  } finally {
    clearTimeout(timer);
  }
}
