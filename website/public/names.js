// What a file name says about itself. The Kindle has the same rules in tindle/library.lua, and
// both are checked against test/names.json.
const NUM = "(\\d+(?:\\.\\d+)?)(?:\\s*[-–~]\\s*(?:c|ch|v)?\\.?(\\d+(?:\\.\\d+)?))?";
const CHAPTER = new RegExp(`(?:^|[^a-z])(?:chapters?|chap|ch|c|episode|ep|#)[\\s.]*${NUM}`, "i");
const VOLUME = new RegExp(`(?:^|[^a-z])(?:volumes?|vol|v|tome|book)[\\s.]*${NUM}`, "i");
const LAST = new RegExp(`(?:^|[\\s-])${NUM}$`);

export const isComic = (name) => /\.(cbz|cbr|cbt|cb7)$/i.test(name);

export function readName(file, folder = "") {
  const plain = file.replace(/\.[a-z0-9]{2,5}$/i, "").replace(/_/g, " ").replace(/\[[^\]]*\]|\{[^}]*\}|\([^)]*\)/g, " ").replace(/\s+/g, " ").trim();
  const ch = plain.match(CHAPTER), vol = plain.match(VOLUME), end = !ch && !vol && plain.match(LAST);
  const hit = ch ?? vol ?? end;
  if (!hit) return { series: folder || plain, title: plain };
  const from = Math.min(...[ch, vol, end].filter(Boolean).map((m) => m.index));
  const series = plain.slice(0, from).replace(/[\s\-–:,.]+$/, "").trim();
  const number = Number(hit[1]), to = hit[2] && Number(hit[2]);
  return { series: series || folder || plain, number, kind: ch ? "chapter" : vol ? "volume" : "part",
    label: to && to > number ? `${number}–${to}` : String(number), volume: ch && vol ? Number(vol[1]) : undefined, title: plain };
}

// Where a dropped file belongs. A folder of comics is one series, whatever the files are called.
export function place(file, folder = "") {
  if (isComic(file)) {
    const n = readName(file, folder);
    return { shelf: "manga", series: folder || n.series, number: n.number, label: n.label, volume: n.volume };
  }
  return { shelf: "books" };
}
