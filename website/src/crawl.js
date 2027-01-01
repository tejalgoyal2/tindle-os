// Some artifacts are whole courses: a page for every lesson, too many for pages that look like the screen. They come as
// a book. This runs inside the artifact, next to press.js: it opens every page the artifact links to, keeps what's
// there to read, and leaves chapters behind for book.js to bind. Like press.js it's sent as text, so it stands alone.
export function crawl() {
  const { now: clock, later } = window.tindleClock, wait = (ms) => new Promise((r) => later(r, ms));
  const esc = (s) => s.replace(/[\x00-\x08\x0b\x0c\x0e-\x1f\ufffe\uffff]/g, "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
  const key = (id) => "i-" + id.replace(/[^\w-]/g, (c) => "_" + c.charCodeAt(0).toString(16)), tidy = (s) => s.replace(/\s+/g, " ").trim(), undo = (s) => { try { return decodeURIComponent(s); } catch { return s; } };
  const goal = (a) => undo((a.getAttribute("href") ?? "").slice(1));
  const routes = () => new Set([...document.querySelectorAll('a[href^="#"]')].map(goal).filter((id) => id && id !== "/" && !document.getElementById(id)));
  async function settle(quiet = 24, most = 900) {
    const from = clock(); let last = from;
    const o = new MutationObserver(() => { last = clock(); });
    o.observe(document.documentElement, { subtree: true, childList: true, characterData: true });
    do await wait(8); while (clock() - last < quiet && clock() - from < most);
    o.disconnect();
  }

  // Pictures: whatever is drawn becomes a PNG, whatever is linked is fetched.
  const pictures = [], jobs = [];
  function picture(n) {
    const r = n.getBoundingClientRect(), name = `p${pictures.length + 1}`;
    if (r.width < 60 || r.height < 40 || pictures.length >= 200) return "";
    const at = pictures.push(null) - 1, img = (data) => { const m = data?.match(/^data:image\/(png|jpeg|gif|webp);base64,(.+)$/); if (m) pictures[at] = { name, type: "image/" + m[1], data: m[2] }; };
    const white = (from) => { const c = document.createElement("canvas"), k = Math.min(2, 1200 / r.width), x = c.getContext("2d"); c.width = Math.round(r.width * k); c.height = Math.round(r.height * k); x.fillStyle = "#fff"; x.fillRect(0, 0, c.width, c.height); x.drawImage(from, 0, 0, c.width, c.height); return c.toDataURL("image/png"); };
    const load = (src) => new Promise((yes, no) => { const i = new Image(); i.onload = () => yes(i); i.onerror = no; i.src = src; });
    if (n.tagName === "CANVAS") { try { img(white(n)); } catch {} } else if (n.tagName === "IMG") jobs.push(fetch(n.currentSrc || n.src).then((a) => a.blob()).then((b) => load(URL.createObjectURL(b))).then((i) => img(white(i))).catch(() => {}));
    else {
      const c = n.cloneNode(true), a = [n, ...n.querySelectorAll("*")], b = [c, ...c.querySelectorAll("*")];
      a.forEach((x, i) => { const s = getComputedStyle(x); for (const k of ["fill", "stroke", "stroke-width", "stroke-dasharray", "font-size", "font-family", "font-weight", "text-anchor", "opacity", "display"]) b[i].style.setProperty(k, s.getPropertyValue(k)); });
      c.setAttribute("xmlns", "http://www.w3.org/2000/svg"); c.setAttribute("width", r.width); c.setAttribute("height", r.height);
      jobs.push(load("data:image/svg+xml;charset=utf-8," + encodeURIComponent(new XMLSerializer().serializeToString(c))).then((i) => img(white(i))).catch(() => {}));
    }
    return `<p class="pic"><img src="${name}" alt="${esc(n.getAttribute("alt") ?? n.getAttribute("aria-label") ?? "")}"/></p>`;
  }

  // Reading a page: everything in it, as the few kinds of blocks a book has.
  const GONE = /^(SCRIPT|STYLE|NOSCRIPT|TEMPLATE|IFRAME|BUTTON|SELECT|INPUT|NAV|DIALOG|OBJECT|EMBED|AUDIO|VIDEO|LINK|META|TITLE|DATALIST|SUMMARY)$/;
  const hidden = (n, s) => s.display === "none" || s.visibility === "hidden" || n.getAttribute("role") === "navigation";
  const turner = (n) => { const a = [...n.querySelectorAll("a")]; return a.length > 0 && a.length < 4 && a.some((x) => /^\W*([Pp]rev(ious)?|[Nn]ext|[Bb]ack)(?![a-z])/.test(x.innerText)) && tidy(a.map((x) => x.textContent).join("")).length > tidy(n.textContent).length - 8; };
  function reader(moved) {
    const ends = []; // answers, for the end of the chapter
    const answer = (title, word, body) => { const k = ends.push({ title, body }); return `<a id="b-${k}" href="#a-${k}">${esc(word)}</a>`; };
    const mark = (n) => (n.id ? `<span id="${key(n.id)}"></span>` : "");
    const rows = (n, s) => /flex|grid/.test(s.display);
    // One element inside a line.
    function bit(c, code, up) {
      if (GONE.test(c.tagName) || c.tagName === "TEXTAREA") return "";
      const s = getComputedStyle(c), tag = c.tagName.toUpperCase();
      if (hidden(c, s) || /^(SVG|CANVAS|IMG)$/.test(tag)) return "";
      if (tag === "BR") return code ? "\n" : "<br/>";
      const body = inline(c, code || tag === "PRE");
      if (!body.trim()) return body ? " " : mark(c);
      const bold = s.fontWeight >= 600 && up.fontWeight < 600, lean = s.fontStyle !== "normal" && up.fontStyle === "normal", href = tag === "A" ? c.getAttribute("href") : null, low = tag.toLowerCase();
      const [a, z] = href?.[0] === "#" ? [`<a href="~${esc(goal(c))}~">`, "</a>"] : href && /^https?:/.test(c.href) ? [`<a href="${esc(c.href)}">`, "</a>"]
        : /^(CODE|KBD|SAMP)$/.test(tag) && !code ? ["<code>", "</code>"] : /^SU[BP]$/.test(tag) ? [`<${low}>`, `</${low}>`]
        : bold || (code && /\b(k|kw|keyword|hljs-keyword)\b/.test(c.className)) ? ["<b>", "</b>"] : lean || (code && /\b(c|comment|hljs-comment)\b/.test(c.className)) ? ["<i>", "</i>"] : ["", ""];
      return mark(c) + a + body + z;
    }
    const gap = (x) => { const k = getComputedStyle(x); return !/^inline/.test(k.display) || parseFloat(k.marginLeft) + parseFloat(k.marginRight) > 3; };
    function inline(n, code) {
      const up = getComputedStyle(n), side = !code && rows(n, up);
      let out = "", last = false;
      for (const c of n.childNodes) {
        if (c.nodeType === 3) { if (!code && c.data.trim() && /\S$/.test(out) && !/^[\s.,:;!?)]/.test(c.data) && c.previousElementSibling && gap(c.previousElementSibling)) out += " "; out += esc(code ? c.data : c.data.replace(/\s+/g, " ")); last ||= !!c.data.trim(); continue; }
        if (c.nodeType !== 1) continue;
        const b = bit(c, code, up), t = tidy(b.replace(/<[^>]+>/g, ""));
        if (side && /^0\s*\/\s*\d+$/.test(t)) continue; // how far you are, before you've begun
        if (last && t && code && !/^inline/.test(getComputedStyle(c).display) && !out.endsWith("\n")) out += "\n";
        if (last && t && !code && !side && /^inline/.test(getComputedStyle(c).display) && !/\s$/.test(out) && (gap(c) || (c.previousSibling === c.previousElementSibling && c.previousElementSibling && gap(c.previousElementSibling)))) out += " ";
        if (last && t) out += side ? (/[.,:;!?]\s*$/.test(out.replace(/<[^>]+>/g, "")) ? " " : ", ") : !code && !/^inline/.test(getComputedStyle(c).display) ? "<br/>" : "";
        if (t) last = true;
        out += b;
        if (t && code && !/^inline/.test(getComputedStyle(c).display) && c.nextSibling && !b.endsWith("\n")) out += "\n";
      }
      return out;
    }
    function blocks(n) {
      const out = []; let line = "";
      const flush = () => { if (tidy(line.replace(/<[^>]+>/g, ""))) out.push(`<p>${line.trim()}</p>`); else if (line.includes("<span id=")) out.push(line.match(/<span id="[^"]+"><\/span>/g).join("")); line = ""; };
      const inner = (c) => { const b = blocks(c); return b.length === 1 ? b[0].replace(/^<p>([\s\S]*)<\/p>$/, "$1") : b.join("\n"); };
      const side = n.nodeType === 1 && rows(n, getComputedStyle(n));
      for (const c of n.childNodes) {
        if (c.nodeType === 3) { line += esc(c.data.replace(/\s+/g, " ")); continue; }
        if (c.nodeType !== 1) continue;
        if (moved.has(c)) { const m = moved.get(c); if (!m.told) { m.told = true; flush(); out.push(`<p>${answer(m.title, m.word, () => m.nodes.flatMap((x) => { moved.delete(x); return blocks({ childNodes: [x] }); }))}</p>`); } continue; }
        const tag = c.tagName.toUpperCase(), s = getComputedStyle(c);
        if (GONE.test(tag) || hidden(c, s)) continue;
        if (tag === "TEXTAREA") { const twin = c.parentElement.querySelector("pre"); if (!(twin && tidy(twin.textContent) === tidy(c.value)) && c.value.trim()) { flush(); out.push(`<pre>${esc(c.value.trimEnd())}</pre>`); } continue; }
        if (/^(SVG|CANVAS|IMG)$/.test(tag)) { const p = picture(c); if (p) { flush(); out.push(p); } continue; }
        if (tag === "PRE") { flush(); const t = inline(c, true).replace(/\s+$/, "").replace(/(\S) {3,}(?=(<i>)?(#|\/\/))/g, "$1  "); if (t.trim()) out.push(`<pre${/\b(out|output|result|console|stdout)\b/i.test(c.className) ? ' class="out"' : ""}>${t}</pre>`); continue; }
        if (/^H[1-6]$/.test(tag)) { flush(); const t = inline(c).trim(); if (t) out.push(`<${tag.toLowerCase()}>${mark(c)}${t}</${tag.toLowerCase()}>`); continue; }
        if (tag === "HR") { flush(); out.push("<hr/>"); continue; }
        if (tag === "TABLE") { flush(); out.push(`<table>${[...c.rows].map((r) => `<tr>${[...r.cells].map((d) => { const t = d.tagName.toLowerCase(), b = blocks(d).map((x) => x.replace(/^<p>([\s\S]*)<\/p>$/, "$1")).join("<br/>"); return `<${t}${d.colSpan > 1 ? ` colspan="${d.colSpan}"` : ""}${d.rowSpan > 1 ? ` rowspan="${d.rowSpan}"` : ""}>${b}</${t}>`; }).join("")}</tr>`).join("")}</table>`); continue; }
        if (/^(UL|OL)$/.test(tag)) { flush(); const items = [...c.children].map((i) => (GONE.test(i.tagName) || moved.has(i) ? "" : inner(i))).filter(Boolean); if (items.length) out.push(`<${tag.toLowerCase()}>${mark(c)}${items.map((i) => `<li>${i}</li>`).join("")}</${tag.toLowerCase()}>`); continue; }
        if (tag === "DETAILS") {
          flush();
          const q = c.querySelector("summary"), name = q ? inline(q).trim() : "", rest = () => { c.open = true; return blocks(c); };
          // A question is more use when its answer isn't right below it.
          if (/\?\s*(<\/\w+>)*$/.test(name)) out.push(`<p class="q">${mark(c)}${name} ${answer(name, "Answer", rest)}</p>`); else out.push(...(name ? [`<p>${mark(c)}<b>${name.replace(/<\/?b>/g, "")}</b></p>`] : []), ...rest());
          continue;
        }
        if (/^inline/.test(s.display) && ![...c.children].some((x) => !/^(inline|none|contents)/.test(getComputedStyle(x).display))) { line += bit(c, false, getComputedStyle(c.parentElement)); continue; }
        if (side && /^(SPAN|A|B|STRONG|EM|I|SMALL|CODE|LABEL|TIME)$/.test(tag) && !c.querySelector("p, div, pre, ul, ol, table")) { const b = bit(c, false, getComputedStyle(n)), t = (x) => tidy(x.replace(/<[^>]+>/g, "")); line += (t(b) && t(line) && !/(^[\d.]+|[.,:;!?])$/.test(t(line)) ? ", " : " ") + b; continue; }
        if (turner(c)) continue;
        flush();
        const links = rows(c, s) && c.children.length > 2 && [...c.children].every((x) => x.tagName === "A" || x.querySelectorAll("a").length === 1) ? [...c.children].map((x) => `<li>${bit(x, false, s)}</li>`) : null;
        if (links) { out.push(`<ul>${links.join("")}</ul>`); continue; }
        const plain = ![...c.querySelectorAll("*")].some((x) => !/^(inline|none|contents)/.test(getComputedStyle(x).display)) || (rows(c, s) && c.children.length < 9 && ![...c.children].some((x) => x.querySelector("p, pre, ul, ol, table, h1, h2, h3, h4, div, li") || /^(P|PRE|UL|OL|TABLE|H\d)$/.test(x.tagName)));
        const b = plain ? [inline(c).trim()].filter((t) => tidy(t.replace(/<[^>]+>/g, ""))).map((t) => `<p>${t}</p>`) : blocks(c);
        if (!b.length) { if (c.id) out.push(mark(c)); continue; }
        const box = tag === "BLOCKQUOTE" || /\b(note|warn|warning|tip|adm|callout|alert|info|hint)\b/i.test(c.className) || (parseFloat(s.borderLeftWidth) >= 3 && parseFloat(s.borderRightWidth) < 2);
        if (c.id) b[0] = mark(c) + b[0];
        out.push(...(box ? [`<div class="box">${b.join("\n")}</div>`] : b));
      }
      flush();
      return out;
    }
    return { blocks, ends };
  }
  function read(top, moved = new Map()) {
    const r = reader(moved), out = r.blocks(top);
    if (r.ends.length) {
      const tail = ["<h2>Answers</h2>"];
      for (let i = 0; i < r.ends.length; i++) { const e = r.ends[i], body = e.body(); tail.push(`<div class="a"><p id="a-${i + 1}"><b>${e.title.replace(/<\/?(b|a|span)\b[^>]*>/g, "")}</b></p>${body.join("\n")}<p><a href="#b-${i + 1}">Back to the question</a></p></div>`); }
      out.push(tail.join("\n"));
    }
    return { blocks: out, answers: r.ends.length };
  }
  // The part with the words, without what stands around it on every page.
  function main() {
    const all = document.body.innerText.length, best = [...document.querySelectorAll("main, [role=main], article")].filter((n) => n.innerText.length > all * 0.45).at(-1);
    return best ?? document.body;
  }
  const words = (n) => tidy(n.innerText);

  // What a button hides: solutions, answers, hints. Some ask twice.
  async function reveal(top, till) {
    const moved = new Map(), list = [...top.querySelectorAll("button, [role=button]")].filter((b) => /\b(show|reveal|solution|answer|hint|explain|expand|see)\b/i.test(b.innerText) && !/\b(run|reset|hide|all)\b/i.test(b.innerText)).slice(0, 30);
    for (const b of list) {
      if (clock() > till) break;
      const said = tidy(b.innerText), head = [...top.querySelectorAll("h1, h2, h3, h4, h5")].filter((h) => h.compareDocumentPosition(b) & 4).at(-1), added = new Set(); let gone = 0;
      const o = new MutationObserver((all) => { for (const m of all) for (const n of m.addedNodes) if (n.nodeType === 1 && !b.contains(n)) added.add(n);
        for (const m of all) for (const n of m.removedNodes) if (n !== b && !n.contains?.(b)) gone += tidy(n.textContent).length; });
      o.observe(top, { subtree: true, childList: true });
      for (let i = 0; i < 2 && !added.size && b.isConnected; i++) { b.click(); await wait(4); }
      o.disconnect();
      const fresh = [...added].filter((n) => n.isConnected && !GONE.test(n.tagName) && ![...added].some((m) => m !== n && m.contains(n)));
      if (gone > 40 || tidy(fresh.map((n) => n.innerText).join("")).length < 12) continue; // drawn anew, or nothing to speak of
      const m = { title: esc(tidy([...(head?.childNodes ?? [])].filter((n) => n.tagName !== "SMALL").map((n) => n.textContent).join(" ")) || said), word: /solution/i.test(said) ? "Solution" : /answer/i.test(said) ? "Answer" : /hint/i.test(said) ? "Hint" : said, nodes: fresh };
      for (const n of fresh) moved.set(n, m);
    }
    return moved;
  }
  // The heading a link stands under in the contents is the part of the book it belongs to.
  function part(a) {
    for (let n = a.parentElement; n && n !== document.body; n = n.parentElement) {
      if (n.querySelectorAll('a[href^="#"]').length < 2) continue;
      const h = [...n.children].find((c) => /^(H\d|BUTTON|SUMMARY|STRONG|B|P)$/.test(c.tagName) && !c.querySelector("a")) ?? (/^(H\d|BUTTON|SUMMARY)$/.test(n.previousElementSibling?.tagName) ? n.previousElementSibling : null);
      if (h) return tidy(h.textContent).replace(/\s*\(?\d+\s*(\/\s*\d+)?\)?$/, "");
      if (n.matches("nav")) break;
    }
    return "";
  }

  function finish(chapters, where, report) {
    // What stands on most pages isn't part of any, and a label said fifty times says nothing.
    const on = new Map(), times = new Map();
    for (const c of chapters) { for (const b of new Set(c.blocks)) on.set(b, (on.get(b) ?? 0) + 1); for (const b of c.blocks) times.set(b, (times.get(b) ?? 0) + 1); }
    chapters.forEach((c, i) => { c.blocks = c.blocks.filter((b) => !(chapters.length > 3 && on.get(b) > chapters.length / 2 && (i > 0 || b.length < 60)) && !(b.length < 60 && times.get(b) > 40)); });
    const ids = new Map(chapters.flatMap((c, i) => [...c.blocks.join("").matchAll(/<span id="(i-[^"]+)">/g)].map((m) => [m[1], i])).reverse());
    const to = (id) => (where.has(id) ? `c${where.get(id).n + 1}.xhtml` : ids.has(key(id)) ? `c${ids.get(key(id)) + 1}.xhtml#${key(id)}` : null);
    chapters.forEach((c, i) => { c.n = i; });
    const un = (s) => s.replace(/&quot;/g, '"').replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&");
    const out = chapters.map((c) => ({ title: c.title, part: c.part, html: c.blocks.join("\n").replace(/<a href="~([^~]*)~">([\s\S]*?)<\/a>/g, (_, id, body) => { const t = to(un(id)); return t ? `<a href="${t}">${body}</a>` : body; }) }));
    let room = 12e6; // no more pictures than can be carried
    return { chapters: out, pictures: pictures.filter((p) => p && (room -= p.data.length) > 0), report: { ...report, chapters: out.length, answers: chapters.reduce((n, c) => n + c.answers, 0) } };
  }

  // How many pages its links lead to. A mock-up may have links that do nothing, so a few are tried.
  async function leads(few) {
    const all = [...routes()];
    if (all.length <= few) return 0;
    const before = words(main());
    for (const id of all.slice(0, 4)) { location.hash = id; await settle(); if (words(main()) !== before) return all.length; }
    return 0;
  }
  // Every page there is a link to, in the order of the contents.
  async function walk(till, report) {
    const chapters = [], where = new Map(), asked = new Set(), line = [], texts = new Map();
    const more = () => { for (const a of document.querySelectorAll('a[href^="#"]')) { const id = goal(a); if (id && !asked.has(id)) { asked.add(id); line.push({ id, name: tidy(a.textContent), part: part(a) }); } } };
    async function keep(id, name, part) {
      const top = main(), text = words(top);
      if (texts.has(text)) { if (id) where.set(id, texts.get(text)); return; }
      const moved = await reveal(top, till), { blocks, answers } = read(top, moved), said = tidy(blocks.join(" ").replace(/<[^>]+>/g, " "));
      // A page that is mostly buttons has nothing to read.
      if (said.length < 1000 && chapters.length && top.querySelectorAll("button").length > 3) return;
      const h = tidy(top.querySelector("h1")?.textContent ?? ""), c = { title: h || name || "Start", part, blocks, answers };
      chapters.push(c); texts.set(text, c); if (id) where.set(id, c);
    }
    await keep(undo(location.hash.slice(1)), "", ""); more();
    const held = new Set();
    for (let i = 0; i < line.length && chapters.length < 400; i++) {
      if (clock() > till) { report.more = true; break; }
      const { id, name, part } = line[i];
      if (where.has(id) || held.has(id) || document.getElementById(id)) { held.add(id); continue; }
      if (chapters.some((c) => c.blocks.some((b) => b.includes(`<span id="${key(id)}">`)))) continue;
      const a = [...document.querySelectorAll('a[href^="#"]')].find((x) => goal(x) === id);
      if (a) a.click(); else location.hash = id;
      await settle();
      await keep(id, name, part); more();
    }
    if (chapters.length < 2) { pictures.length = jobs.length = 0; return null; }
    await Promise.race([Promise.allSettled(jobs), wait(6000)]);
    return finish(chapters, where, report);
  }
  // The views press.js found by pressing buttons, when there are no links to follow.
  async function views(tops, names, report) {
    const chapters = tops.map((t, i) => { const { blocks, answers } = read(t); return { title: names[i] || tidy(t.querySelector("h1, h2, h3")?.textContent ?? "") || `Part ${i + 1}`, part: "", blocks, answers }; });
    await Promise.race([Promise.allSettled(jobs), wait(6000)]);
    return finish(chapters, new Map(), report);
  }
  window.tindleBook = { leads, walk, views };
}
