// Turns a web page into a small EPUB: find the part people came to read, drop the rest, bind it.

const VOID = new Set(["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"]);
const DROP = new Set(["script", "style", "noscript", "svg", "iframe", "form", "button", "nav", "footer", "aside", "template", "select", "video", "audio", "canvas", "dialog"]);
const KEEP = new Set(["h1", "h2", "h3", "h4", "h5", "h6", "p", "ul", "ol", "li", "blockquote", "pre", "code", "em", "strong", "i", "b", "a", "img", "figure", "figcaption", "table", "tr", "td", "th", "br", "hr", "sub", "sup"]);
const BLOCK = new Set(["p", "div", "ul", "ol", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "pre", "table", "section", "article", "figure", "hr"]);
const NOISE = /comment|sidebar|share|social|related|promo|subscribe|newsletter|cookie|banner|advert|\bads?\b|breadcrumb|popup|modal|toolbar|paywall|recommend/i;
const NAMED = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: "\u00a0", mdash: "—", ndash: "–", hellip: "…", lsquo: "‘", rsquo: "’", ldquo: "“", rdquo: "”", copy: "©", reg: "®", trade: "™", deg: "°", eacute: "é", egrave: "è", middot: "·", bull: "•", times: "×", laquo: "«", raquo: "»" };

export const decode = (s) => s.replace(/&(#x[\da-f]+|#\d+|\w+);/gi, (all, e) => {
  if (e[0] !== "#") return NAMED[e] ?? all;
  const n = e[1].toLowerCase() === "x" ? parseInt(e.slice(2), 16) : Number(e.slice(1));
  return n > 31 && n < 0x110000 ? String.fromCodePoint(n) : "";
});
export const escape = (s) => s.replace(/[\x00-\x08\x0b\x0c\x0e-\x1f]/g, "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

// The first so many bytes of an answer, without waiting for the rest.
export async function take(r, most) {
  const parts = [], from = r.body?.getReader();
  let size = 0;
  while (from && size < most) {
    const { done, value } = await from.read();
    if (done) break;
    parts.push(value); size += value.length;
  }
  from?.cancel().catch(() => {});
  const out = new Uint8Array(Math.min(size, most));
  let at = 0;
  for (const p of parts) { out.set(p.subarray(0, out.length - at), at); at += Math.min(p.length, out.length - at); }
  return out;
}

// Everything that's never read out. Each kind is looked for from left to right just once, so a page that
// opens a thousand of them and closes none doesn't keep us busy.
function strip(html) {
  const low = html.replace(/[A-Z]+/g, (s) => s.toLowerCase()), never = new Set(), open = /<!--|<!\[cdata\[|<(script|style|noscript|svg|template)\b/g;
  let out = "", at = 0;
  for (let m; (m = open.exec(low)); ) {
    const end = m[1] ? "</" + m[1] : m[0] === "<!--" ? "-->" : "]]>";
    const found = never.has(end) ? -1 : low.indexOf(end, m.index + m[0].length);
    if (found < 0) { never.add(end); continue; }
    const after = m[1] ? low.indexOf(">", found) + 1 || low.length : found + 3;
    out += html.slice(at, m.index);
    open.lastIndex = at = after;
  }
  return out + html.slice(at);
}

function parse(html) {
  const root = { tag: "#root", attrs: {}, kids: [] };
  let at = root;
  const token = /<(\/?)([a-z][\w:-]*)((?:"[^"]{0,4000}"|'[^']{0,4000}'|[^'"<>]){0,2000})>|([^<]+|<)/gi;
  for (const m of strip(html).matchAll(token)) {
    if (m[4]) { at.kids.push({ text: decode(m[4]) }); continue; }
    const tag = m[2].toLowerCase();
    if (m[1]) {
      for (let n = at; n !== root; n = n.up) if (n.tag === tag) { at = n.up; break; }
      continue;
    }
    // People leave <p> and <li> open; the next one closes it.
    if (at.tag === "p" && BLOCK.has(tag)) at = at.up;
    if (at.tag === "li" && tag === "li") at = at.up;
    const attrs = {};
    for (const a of m[3].matchAll(/([\w:-]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?/g)) attrs[a[1].toLowerCase()] = decode(a[2] ?? a[3] ?? a[4] ?? "");
    const node = { tag, attrs, kids: [], up: at };
    at.kids.push(node);
    if (!VOID.has(tag) && !m[3].endsWith("/")) at = node;
  }
  return root;
}

const words = (n) => (n.text ?? n.kids.map(words).join(""));
const walk = (n, fn) => { for (const k of n.kids ?? []) if (k.tag && fn(k) !== false) walk(k, fn); };
const linky = (n) => { let l = 0; walk(n, (k) => { if (k.tag === "a") { l += words(k).length; return false; } }); return l / Math.max(1, words(n).length); };
const noisy = (n) => DROP.has(n.tag) || n.attrs.hidden !== undefined || n.attrs["aria-hidden"] === "true" ||
  (NOISE.test(`${n.attrs.class ?? ""} ${n.attrs.id ?? ""}`) && !["body", "article", "main", "html"].includes(n.tag));

// Paragraphs vote for the box they sit in, longer ones louder. Boxes full of links lose.
function heart(root) {
  const score = new Map();
  const vote = (n, v) => n && n.tag !== "#root" && score.set(n, (score.get(n) ?? 0) + v);
  walk(root, (n) => {
    if (noisy(n)) return false;
    if (["p", "pre", "blockquote"].includes(n.tag)) {
      const t = words(n).trim();
      if (t.length < 40) return;
      const v = 1 + Math.min(4, t.length / 120) + (t.match(/[,،、]/g)?.length ?? 0) * 0.3;
      vote(n.up, v); vote(n.up?.up, v / 2); vote(n.up?.up?.up, v / 4);
    }
  });
  let best = null, top = 0;
  for (const [n, v] of score) {
    const s = v * (1 - linky(n)) * (n.tag === "article" ? 1.4 : n.tag === "main" ? 1.2 : 1);
    if (s > top) { best = n; top = s; }
  }
  return best;
}

function print(n, base, images) {
  if (n.text !== undefined) return escape(n.text);
  if (n.tag !== "#root" && noisy(n)) return "";
  if (n.tag === "img") {
    const src = n.attrs["data-src"] || n.attrs.src || n.attrs.srcset?.split(/[\s,]/)[0];
    if (!src || src.startsWith("data:")) return "";
    try { images.push(new URL(src, base).href); } catch { return ""; }
    return `<img src="image-${images.length}" alt="${escape(n.attrs.alt ?? "")}"/>`;
  }
  const inside = n.kids.map((k) => print(k, base, images)).join("");
  if (!KEEP.has(n.tag)) return BLOCK.has(n.tag) && inside.trim() && !/^\s*</.test(inside) ? `<p>${inside}</p>` : inside;
  if (VOID.has(n.tag)) return `<${n.tag}/>`;
  if (!inside.trim()) return "";
  if (n.tag === "a") {
    let to = "";
    try { const u = new URL(n.attrs.href, base); if (/^https?:$/.test(u.protocol)) to = u.href; } catch {}
    return to ? `<a href="${escape(to)}">${inside}</a>` : inside;
  }
  return `<${n.tag}>${inside}</${n.tag}>`;
}

export function readPage(html, url) {
  const root = parse(html);
  const meta = {};
  let title = "";
  walk(root, (n) => {
    if (n.tag === "meta") meta[n.attrs.property ?? n.attrs.name] ??= n.attrs.content;
    if (n.tag === "title" && !title) title = words(n);
  });
  const body = heart(root);
  if (!body || words(body).trim().length < 250) return null;
  const images = [];
  // "Tides - The Daily Wave" is a tab title; the site's name isn't part of the article's.
  const site = (meta["og:site_name"] ?? "").toLowerCase(), host = new URL(url).hostname.toLowerCase();
  const name = (meta["og:title"] || title || url).replace(/\s+/g, " ").trim()
    .replace(/\s+[-|–—·]\s+([^-|–—·]+)$/, (all, end) => (end.toLowerCase() === site || host.includes(end.toLowerCase().replace(/\W/g, "")) ? "" : all));
  return {
    title: name.slice(0, 150),
    author: (meta.author || meta["og:site_name"] || new URL(url).hostname).slice(0, 100),
    body: print(body, url, images), images,
  };
}

const CRC = Uint32Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n; });
const crc = (b) => { let c = -1; for (const x of b) c = CRC[(c ^ x) & 255] ^ (c >>> 8); return ~c >>> 0; };

// A zip with nothing compressed: EPUB asks for that on its first file, and the rest is small.
export function zip(files) {
  const parts = [], index = [];
  let at = 0;
  const put = (b) => { parts.push(b); at += b.length; };
  const head = (sig, size, set) => { const b = new Uint8Array(size), v = new DataView(b.buffer); v.setUint32(0, sig, true); set(v); return b; };
  for (const [name, content] of files) {
    const n = new TextEncoder().encode(name), d = typeof content === "string" ? new TextEncoder().encode(content) : content, c = crc(d), start = at;
    const common = (v, o) => { v.setUint16(o, 20, true); v.setUint16(o + 2, 0x800, true); v.setUint16(o + 8, 0x21, true); v.setUint32(o + 10, c, true); v.setUint32(o + 14, d.length, true); v.setUint32(o + 18, d.length, true); v.setUint16(o + 22, n.length, true); };
    put(head(0x04034b50, 30, (v) => common(v, 4))); put(n); put(d);
    index.push([head(0x02014b50, 46, (v) => { v.setUint16(4, 20, true); common(v, 6); v.setUint32(42, start, true); }), n]);
  }
  const start = at;
  for (const [h, n] of index) { put(h); put(n); }
  const size = at - start;
  put(head(0x06054b50, 22, (v) => { v.setUint16(8, files.length, true); v.setUint16(10, files.length, true); v.setUint32(12, size, true); v.setUint32(16, start, true); }));
  const out = new Uint8Array(at);
  let o = 0;
  for (const p of parts) { out.set(p, o); o += p.length; }
  return out;
}

const TYPES = { "image/jpeg": "jpg", "image/png": "png", "image/gif": "gif", "image/webp": "webp" };

export async function bind(page, url, get) {
  const pictures = [];
  let body = page.body;
  const load = async (src, i) => {
    try {
      const r = await get(src);
      const type = r.headers.get("content-type")?.split(";")[0];
      if (!r.ok || !TYPES[type] || Number(r.headers.get("content-length")) >= 3e6) { r.body?.cancel().catch(() => {}); return null; }
      const data = await take(r, 3e6);
      return data.length < 3e6 ? { name: `image-${i + 1}.${TYPES[type]}`, type, data } : null;
    } catch { return null; }
  };
  const loaded = [];
  for (let i = 0; i < Math.min(15, page.images.length); i += 3) loaded.push(...await Promise.all(page.images.slice(i, i + 3).map((src, n) => load(src, i + n)))); // three at a time
  page.images.forEach((_, i) => {
    const p = loaded[i], tag = new RegExp(`<img src="image-${i + 1}"([^>]*)/>`);
    body = p ? body.replace(tag, (_all, rest) => `<img src="${p.name}"${rest}/>`) : body.replace(tag, "");
    if (p) pictures.push(p);
  });
  const t = escape(page.title), a = escape(page.author), id = escape(url);
  const xhtml = (inside) => `<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE html>\n<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>${t}</title></head><body>${inside}</body></html>`;
  return zip([
    ["mimetype", "application/epub+zip"],
    ["META-INF/container.xml", `<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>`],
    ["book.opf", `<?xml version="1.0" encoding="utf-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">${id}</dc:identifier><dc:title>${t}</dc:title><dc:creator>${a}</dc:creator><dc:language>en</dc:language><meta property="dcterms:modified">${new Date().toISOString().slice(0, 19)}Z</meta></metadata><manifest><item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/><item id="text" href="text.xhtml" media-type="application/xhtml+xml"/>${pictures.map((p, i) => `<item id="p${i}" href="${p.name}" media-type="${p.type}"/>`).join("")}</manifest><spine><itemref idref="text"/></spine></package>`],
    ["nav.xhtml", xhtml(`<nav epub:type="toc"><ol><li><a href="text.xhtml">${t}</a></li></ol></nav>`)],
    ["text.xhtml", xhtml(`<h1>${t}</h1><p><i>${a}</i></p>${body}`)],
    ...pictures.map((p) => [p.name, p.data]),
  ]);
}
