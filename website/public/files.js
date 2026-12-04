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
