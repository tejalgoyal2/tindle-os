// Binds the chapters crawl.js found into an EPUB, with the contents in parts.
import { escape, zip } from "./article.js";

const CSS = `h1, h2, h3, h4 { text-align: left; text-indent: 0; } h1 { margin: 0 0 .6em; line-height: 1.2; } h2, h3, h4 { margin: 1.2em 0 .4em; line-height: 1.25; page-break-after: avoid; } p { margin: .5em 0; text-indent: 0; } a { color: #000; text-decoration: underline; }
li { text-align: left; } pre, code { hyphens: none; } pre { white-space: pre-wrap; font-family: monospace; font-size: .78em; line-height: 1.35; text-align: left; text-indent: 0; margin: .6em 0; padding: .5em .6em; border: 1px solid #888; } pre.out { border: 0; border-left: 3px solid #888; }
code { font-family: monospace; font-size: .88em; } table { border-collapse: collapse; font-size: .85em; margin: .8em 0; } td, th { border: 1px solid #888; padding: .25em .4em; text-align: left; vertical-align: top; }
.box { border-left: 4px solid #000; padding-left: .7em; margin: .9em 0; } .q { margin: .9em 0; } .a { margin: 0 0 1.4em; } .pic { text-align: center; text-indent: 0; } img { max-width: 100%; }`;
const bytes = (b64) => Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));

export function bindBook(title, { chapters, pictures }) {
  // All of this comes out of somebody's page, so nothing is taken at its word.
  chapters = chapters.map((c) => ({ title: String(c.title || title), part: String(c.part ?? ""), html: String(c.html ?? "") }));
  pictures = pictures.filter((p) => /^p\d+$/.test(p.name) && /^image\/(png|jpeg|gif|webp)$/.test(p.type));
  // One long page gets its headings as its contents.
  let heads = "";
  if (chapters.length === 1) { const h = /<h2>/.test(chapters[0].html) ? "h2" : "h3"; let n = 0; chapters[0].html = chapters[0].html.replace(new RegExp(`<${h}>([\\s\\S]*?)</${h}>`, "g"), (_, x) => { heads += `<li><a href="c1.xhtml#h-${++n}">${x.replace(/<[^>]+>/g, "")}</a></li>`; return `<${h} id="h-${n}">${x}</${h}>`; }); }
  const t = escape(title), names = new Map(pictures.map((p) => [p.name, `${p.name}.${p.type.slice(6)}`]));
  const page = (head, body) => `<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE html>\n<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"><head><title>${escape(head)}</title><link rel="stylesheet" type="text/css" href="book.css"/></head><body>${body}</body></html>`;
  const text = (c) => { const html = c.html.replace(/<p class="pic"><img src="([^"]+)"([^>]*)\/><\/p>/g, (_, n, rest) => (names.has(n) ? `<p class="pic"><img src="${names.get(n)}"${rest}/></p>` : "")); return /^(<span[^>]*><\/span>)*<h1/.test(html) ? html : `<h1>${escape(c.title)}</h1>\n${html}`; };
  const line = (c, i) => `<li><a href="c${i + 1}.xhtml">${escape(c.title)}</a></li>`;
  let toc = "", open = "";
  chapters.forEach((c, i) => {
    if (c.part !== open) { if (open) toc += "</ol></li>"; if (c.part) toc += `<li><a href="c${i + 1}.xhtml">${escape(c.part)}</a><ol>`; open = c.part; }
    toc += line(c, i);
  });
  if (open) toc += "</ol></li>";
  if (heads) toc = toc.replace(/<\/li>$/, `<ol>${heads}</ol></li>`);
  const item = (id, href, type, more = "") => `<item id="${id}" href="${href}" media-type="${type}"${more}/>`, X = "application/xhtml+xml";
  return zip([
    ["mimetype", "application/epub+zip"],
    ["META-INF/container.xml", `<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>`],
    ["book.opf", `<?xml version="1.0" encoding="utf-8"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="id">tindle:${t}</dc:identifier><dc:title>${t}</dc:title><dc:language>en</dc:language><meta property="dcterms:modified">${new Date().toISOString().slice(0, 19)}Z</meta></metadata><manifest>${item("nav", "nav.xhtml", X, ' properties="nav"')}${item("css", "book.css", "text/css")}${chapters.map((_, i) => item("c" + (i + 1), `c${i + 1}.xhtml`, X)).join("")}${pictures.map((p) => item(p.name, names.get(p.name), p.type)).join("")}</manifest><spine>${chapters.map((_, i) => `<itemref idref="c${i + 1}"/>`).join("")}</spine></package>`],
    ["nav.xhtml", page(title, `<nav epub:type="toc"><ol>${toc}</ol></nav>`)],
    ["book.css", CSS],
    ...chapters.map((c, i) => [`c${i + 1}.xhtml`, page(c.title, text(c))]),
    ...pictures.map((p) => [names.get(p.name), bytes(p.data)]),
  ]);
}
