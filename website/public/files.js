// Opens books in the browser to find their covers, so the Kindle never has to.

const u16 = (v, o) => v.getUint16(o, true), u32 = (v, o) => v.getUint32(o, true);

export async function unzip(blob) {
  const tail = blob.slice(Math.max(0, blob.size - 66000)), t = new DataView(await tail.arrayBuffer());
  let end = t.byteLength - 22;
  while (end >= 0 && u32(t, end) !== 0x06054b50) end--;
  if (end < 0) throw new Error("not a zip");
  const size = u32(t, end + 12), start = u32(t, end + 16), d = new DataView(await blob.slice(start, start + size).arrayBuffer());
  const files = new Map();
  for (let o = 0; o + 46 <= d.byteLength && u32(d, o) === 0x02014b50; ) {
    const n = u16(d, o + 28), name = new TextDecoder().decode(new Uint8Array(d.buffer, o + 46, n));
    files.set(name, { method: u16(d, o + 10), size: u32(d, o + 20), at: u32(d, o + 42) });
    o += 46 + n + u16(d, o + 30) + u16(d, o + 32);
  }
  return {
    names: [...files.keys()],
    async read(name) {
      const f = files.get(name);
      if (!f) return null;
      const h = new DataView(await blob.slice(f.at, f.at + 30).arrayBuffer()), from = f.at + 30 + u16(h, 26) + u16(h, 28);
      const raw = blob.slice(from, from + f.size);
      return f.method === 0 ? raw : new Response(raw.stream().pipeThrough(new DecompressionStream("deflate-raw"))).blob();
    },
  };
}

// A page that is too big to send often carries a whole program inside, like a Python for its "run" buttons. The
// Kindle can't run that, so the big lumps that are neither its text nor its own code stay behind, then its fonts.
export function slim(html, most) {
  const size = (s) => new Blob([s]).size, before = size(html);
  const code = /^(text\/(javascript|babel|jsx|plain|html|template|x-template|markdown|csv)|application\/(javascript|ecmascript|json|ld\+json)|module|importmap)?$/i;
  for (const [what, by] of [[/(<script\b([^>]*)>)([^<]{100000,})(?=<\/script>)/gi, (all, open, attrs) => (code.test((attrs.match(/\btype\s*=\s*["']?([^"'\s>]*)/i)?.[1] ?? "").trim()) ? all : open)], [/url\(\s*["']?data:(font|application)\/[^)]{20000,}\)/gi, () => "url(data:,)"]]) if (size(html) > most) html = html.replace(what, by);
  return { html, left: before - size(html), fits: size(html) <= most };
}

const PICTURE = /\.(jpe?g|png|webp|gif|avif)$/i;
export const inOrder = (a, b) => a.localeCompare(b, "en", { numeric: true, sensitivity: "base" });

// The picture on the front: an EPUB says which one it is, a comic starts with it.
export async function findCover(file) {
  const zip = await unzip(file);
  const container = await (await zip.read("META-INF/container.xml"))?.text();
  const pictures = zip.names.filter((n) => PICTURE.test(n) && !/(^|\/)(\._|__MACOSX)/.test(n)).sort(inOrder);
  if (!container) return { cover: pictures[0] && (await zip.read(pictures[0])), pages: pictures.length };
  const at = container.match(/full-path="([^"]+)"/)?.[1], opf = await (await zip.read(at))?.text() ?? "", base = at?.includes("/") ? at.replace(/[^/]+$/, "") : "";
  const tag = (re) => opf.match(re)?.[0], attr = (s, k) => s?.match(new RegExp(`\\b${k}="([^"]*)"`))?.[1];
  const items = [...opf.matchAll(/<(?:opf:)?item\b[^>]*>/g)].map((m) => m[0]);
  const named = attr(tag(/<(?:opf:)?meta\b[^>]*name="cover"[^>]*>/), "content");
  const item = items.find((i) => /properties="[^"]*cover-image/.test(i)) ?? items.find((i) => attr(i, "id") === named && /image\//.test(i));
  const href = item && new URL(attr(item, "href"), "http://x/" + base).pathname.slice(1);
  const name = (href && zip.names.find((n) => n === decodeURIComponent(href))) ?? pictures.find((n) => /cover/i.test(n));
  const text = (k) => opf.match(new RegExp(`<dc:${k}[^>]*>([^<]*)<`))?.[1]?.replace(/&amp;/g, "&").trim();
  return { cover: name && (await zip.read(name)), title: text("title"), author: text("creator") };
}

// A zip with nothing pressed smaller: pictures already are.
const CRC = Uint32Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n; });
export async function pack(files) {
  const parts = [], index = [], head = (sig, size, set) => { const b = new Uint8Array(size), v = new DataView(b.buffer); v.setUint32(0, sig, true); set(v); return b; };
  let at = 0, listed = 0;
  for (const { name, blob } of files) {
    const n = new TextEncoder().encode(name), d = new Uint8Array(await blob.arrayBuffer()), start = at;
    let c = -1;
    for (let i = 0; i < d.length; i++) c = CRC[(c ^ d[i]) & 255] ^ (c >>> 8);
    const common = (v, o) => { v.setUint16(o, 20, true); v.setUint16(o + 2, 0x800, true); v.setUint16(o + 8, 0x21, true); v.setUint32(o + 10, ~c >>> 0, true); v.setUint32(o + 14, d.length, true); v.setUint32(o + 18, d.length, true); v.setUint16(o + 22, n.length, true); };
    parts.push(head(0x04034b50, 30, (v) => common(v, 4)), n, blob); at += 30 + n.length + d.length;
    index.push(head(0x02014b50, 46, (v) => { v.setUint16(4, 20, true); common(v, 6); v.setUint32(42, start, true); }), n); listed += 46 + n.length;
  }
  return new Blob([...parts, ...index, head(0x06054b50, 22, (v) => { v.setUint16(8, files.length, true); v.setUint16(10, files.length, true); v.setUint32(12, listed, true); v.setUint32(16, at, true); })], { type: "application/vnd.comicbook+zip" });
}

// Is it what its name says? Told by how the file begins.
export async function sound(file) {
  const b = new Uint8Array(await file.slice(0, 8).arrayBuffer()), text = String.fromCharCode(...b), kind = file.name.split(".").pop().toLowerCase();
  if (!file.size) return false;
  if (["cbz", "epub", "docx"].includes(kind)) return text.startsWith("PK");
  if (kind === "cbr") return text.startsWith("Rar!") || text.startsWith("PK");
  if (kind === "pdf") return text.startsWith("%PDF");
  return true;
}

// The pages of a comic, a list for each chapter in it. A volume often holds several, told by the names
// of its folders or files ("c012", "Chapter 12"). Without that it stays in one piece. A cover or a few
// pages before the first chapter go with that one.
export function chapters(names) {
  const pages = names.filter((n) => PICTURE.test(n) && !/(^|\/)(\._|__MACOSX)/.test(n)).sort(inOrder), found = new Map(), before = [];
  let last = null;
  for (const n of pages) {
    last = n.match(/(?:^|[\s_\-./([])(?:chapter|ch|c)[\s._-]*0*(\d{1,4}(?:\.\d{1,2})?)(?=$|[\s_\-./)\]])/i)?.[1] ?? last;
    if (last === null) before.push(n); else if (found.has(last)) found.get(last).push(n); else found.set(last, [n]);
  }
  if (found.size < 2 || before.length > 8) return [{ label: null, pages }];
  const out = [...found].map(([label, list]) => ({ label, pages: list })).sort((a, b) => a.label - b.label);
  out[0].pages.unshift(...before);
  return out;
}
