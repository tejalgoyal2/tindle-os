// Runs inside an artifact, in Cloudflare's browser, just before it's printed. A Kindle can't run a page that does
// things, but it can follow a link to another page. So every button is pressed here, every view it leads to becomes
// pages of its own, and the button becomes a link to them. Then colours become ink, and what scrolls is unrolled.
// It's sent over as text, so it can't lean on anything outside itself.
export async function press(W, H, TIME, book) {
  const { now: clock, later } = window.tindleClock, MOST = 24, CLICKS = 220, began = clock(), left = () => TIME - (clock() - began), { max, min, abs, round } = Math;
  const wait = (ms) => new Promise((r) => later(r, ms)), root = document.documentElement, report = { views: 1, opened: 0, dead: 0 };
  const style = (n, props) => { for (const [k, v] of Object.entries(props)) n.style.setProperty(k, v, "important"); };
  const hurry = () => { for (const a of document.getAnimations()) try { a.effect.getComputedTiming().endTime === Infinity ? a.cancel() : a.finish(); } catch {} };
  // Waits until nothing has changed for a moment.
  async function settle(quiet, most) {
    const from = clock(); let last = from;
    const o = new MutationObserver(() => { last = clock(); });
    o.observe(document.body, { subtree: true, childList: true, attributes: true, characterData: true });
    do { await wait(12); hurry(); } while (clock() - last < quiet && clock() - from < most);
    o.disconnect();
    if (document.querySelector("canvas")) await wait(140); // what's drawn in there can't be seen changing
  }
  const shown = (n) => { const r = n.getBoundingClientRect(); return r.width > 3 && r.height > 3 && getComputedStyle(n).visibility !== "hidden"; };

  // What can be pressed: real buttons, and anything that shows a hand.
  const REAL = 'button, [role="tab"], [role="button"], [role="menuitem"], [role="option"], [onclick], a[href^="#"], a:not([href]), input[type="radio"]';
  // These do something that makes no sense on paper, or spoil the page.
  const NEVER = /^(copy|copied|download|share|print|save|export|import|upload|submit|send|sign|log ?(in|out)|delete|remove|clear|reset|restart|refresh|shuffle|play|pause|mute|dark|light|(toggle )?(theme|dark|light))\b/i;
  const opened = new WeakSet(), folds = new Set(), label = (n) => plain((n.innerText || n.getAttribute("aria-label") || "").trim()); let box = null;
  function buttons() {
    const list = [];
    for (const n of (box ?? document.body).querySelectorAll("*")) {
      if (n.closest("svg") && n.tagName !== "svg" && !n.matches("[onclick], [role]")) continue;
      const real = n.matches(REAL);
      if (!real && (n.matches("a[href], input, select, textarea, label, summary, option, html, body") || getComputedStyle(n).cursor !== "pointer" || getComputedStyle(n.parentElement).cursor === "pointer")) continue;
      if (n.disabled || n.closest("summary, [inert]") || !shown(n) || NEVER.test((n.innerText || n.getAttribute("aria-label") || n.title || "").trim())) continue;
      list.push(n);
    }
    // The keys of a calculator lead nowhere but to more sums.
    return list.some((n) => n.innerText?.trim() === "=") ? list.filter((n) => !/^[\d\s+\-−*/×÷=.,%()±√^²πA-Z⌫←]{1,3}$/.test(n.innerText?.trim() ?? "")) : list;
  }
  const dialog = () => [...document.querySelectorAll('dialog[open], [role="dialog"], [aria-modal="true"]')].filter(shown).at(-1)
    ?? [...document.body.querySelectorAll("*")].filter((n) => { if (getComputedStyle(n).position !== "fixed") return false; const r = n.getBoundingClientRect(); return r.width >= innerWidth * 0.9 && r.height >= innerHeight * 0.9 && shown(n) && n.innerText?.trim(); }).at(-1) ?? null;
  const lines = (text) => text.split("\n").map((l) => l.trim()).filter(Boolean), plain = (text) => text.replace(/[\d.,:%+\-−]+/g, "#");

  // Where we are: what can be read, what's drawn, and which buttons look picked.
  const views = [], known = new Map();
  function look() {
    box = dialog();
    const text = (box ?? document.body).innerText, list = buttons(), marks = list.map((n) => [n.getAttribute("class"), n.getAttribute("style"), n.ariaSelected, n.ariaPressed, n.ariaCurrent, n.checked].join());
    const drawn = [...(box ?? document.body).querySelectorAll("svg, img, canvas")].map((n) => (n.tagName === "CANVAS" ? n.width : n.tagName === "IMG" ? n.src : n.outerHTML)).join("").replace(/id="[^"]*"/g, "");
    return { list, marks, names: list.map(label), said: list.map((n) => (n.innerText || n.getAttribute("aria-label") || "").trim().split("\n")[0]), box, text: lines(text), full: text + drawn, sign: (box ? "over " : "") + lines(text).map(plain).join("\n") + "\n" + marks.join("|") };
  }
  function add(at) {
    const v = { n: views.length, to: at.list.map((n) => (opened.has(n) ? null : undefined)), ...at, page: copy(at), hops: [] };
    views.push(v); known.set(at.sign, v);
    return v;
  }
  // A still copy, with what scripts drew or you'd have typed written into it.
  function copy({ list, box }) {
    const from = box ?? document.body, to = from.cloneNode(true), a = [from, ...from.querySelectorAll("*")], b = [to, ...to.querySelectorAll("*")], twin = new Map(a.map((n, i) => [n, b[i]]));
    for (const [n, c] of twin) {
      if (n.tagName === "CANVAS") {
        const img = document.createElement("img"), r = n.getBoundingClientRect();
        try { img.src = flat(n); } catch { continue; }
        img.className = n.className; img.style.cssText = n.style.cssText; style(img, { width: round(r.width) + "px", height: round(r.height) + "px" });
        c.replaceWith(img); twin.set(n, img);
      } else if (n.tagName === "INPUT") { if (/^(checkbox|radio)$/.test(n.type)) c.toggleAttribute("checked", n.checked); else c.setAttribute("value", n.value); }
      else if (n.tagName === "TEXTAREA") c.textContent = n.value;
      else if (n.tagName === "OPTION") c.toggleAttribute("selected", n.selected);
    }
    for (const n of to.querySelectorAll("script, noscript, template, iframe, audio, object, embed, link")) n.remove();
    return { to, twin, taps: list.map((n) => twin.get(n)) };
  }
  // A canvas of a dark page has light lines on nothing: turned round, like everything else will be.
  function flat(n) {
    const c = document.createElement("canvas"), x = c.getContext("2d"); c.width = n.width; c.height = n.height;
    if (dark) x.filter = "invert(1)";
    x.drawImage(n, 0, 0);
    return c.toDataURL();
  }

  // Colours ------------------------------------------------------------------------------------
  const pot = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d", { willReadFrequently: true }), mixed = new Map();
  function ink(css) { // [how light it is, how much of it, how colourful]
    if (!mixed.has(css)) {
      pot.clearRect(0, 0, 1, 1); pot.fillStyle = "#000"; pot.fillStyle = css; pot.fillRect(0, 0, 1, 1);
      const [r, g, b, a] = pot.getImageData(0, 0, 1, 1).data;
      mixed.set(css, [(0.299 * r + 0.587 * g + 0.114 * b) / 255, a / 255, (max(r, g, b) - min(r, g, b)) / 255]);
    }
    return mixed.get(css);
  }
  const grey = (v) => { const n = round(max(0, min(1, v)) * 255); return `rgb(${n},${n},${n})`; };
  const COLOR = /(?:rgba?|hsla?|oklch|oklab|lab|lch|color)\([^()]*\)|#[0-9a-f]{3,8}\b/gi;
  function back(s) { // a gradient counts as the middle of its colours
    const g = s.backgroundImage.includes("gradient(") && s.backgroundImage.match(COLOR)?.map(ink);
    if (!g?.length) return ink(s.backgroundColor);
    const a = g.reduce((t, c) => t + c[1], 0) / g.length;
    return [g.reduce((t, c) => t + c[0], 0) / g.length, a, max(...g.map((c) => c[2]))];
  }
  function behind(x, y) { let v = 1; for (const n of document.elementsFromPoint(x, y).reverse()) { const [l, a] = back(getComputedStyle(n)); v = v * (1 - a) + l * a; } return v; }
  let dark = false, series = new Map();
  const turn = (v) => (dark ? 1 - v : v);
  // A chart's colours can be just as light as each other. They're spread out, so they stay apart.
  function spread() {
    const found = new Map();
    for (const n of document.body.querySelectorAll("*")) {
      const s = getComputedStyle(n), svg = n.ownerSVGElement;
      const take = (css) => { const c = ink(css); if (c[1] > 0.1 && c[2] > 0.16) found.set(css, c[0]); };
      if (svg) { if (svg.getBoundingClientRect().width > 48 && !/^(text|tspan)$/.test(n.tagName)) { if (n.tagName === "stop") take(s.stopColor); else { if (!s.fill.startsWith("url")) take(s.fill); take(s.stroke); } } } else if (!n.textContent.trim() && !n.querySelector("svg, img")) take(s.backgroundColor);
    }
    const by = [...found].sort((a, b) => a[1] - b[1]);
    series = new Map(by.map(([css], i) => [css, by.length === 1 ? 0.25 : 0.08 + (0.66 * i) / (by.length - 1)]));
  }
  // What an element should look like in ink, on a page that is now as light as `on`.
  function inked(s, on, words, big, tall) {
    const out = {}, [l, a] = back(s), clip = s.webkitBackgroundClip === "text" || s.backgroundClip === "text";
    let now = on;
    if (clip) { out["background-image"] = "none"; out["background-color"] = "transparent"; out["-webkit-text-fill-color"] = grey(on > 0.6 ? 0 : 1); } else if (a > 0.04) {
      const m = turn(l) * a + (dark && a > 0.9 ? 0 : on) * (1 - a);
      now = !words && series.has(s.backgroundColor) ? series.get(s.backgroundColor) : m > 0.96 ? 1 : m > 0.82 ? max(m, 0.91) : m > 0.52 ? 0.86 : 0.12;
      if (big || (now > 0.9 && big === false)) { if (now !== on && big !== 2) out.outline = "1px solid " + grey(0.62), out["outline-offset"] = "-1px"; if (now !== 1 && big === 2 && !tall) out["border-bottom"] = "1px solid " + grey(0.62); now = 1; }
      out["background-color"] = grey(now);
      if (s.backgroundImage.includes("gradient(")) out["background-image"] = "none";
    }
    const c = ink(s.color), t = turn(c[0]);
    out.color = grey(now > 0.6 ? ((t < 0.3 && c[1] > 0.8) || (a > 0.04 && t > turn(l)) || parseFloat(s.fontSize) > 19 || s.fontWeight >= 600 ? 0 : 0.27) : 1);
    if (s.webkitTextFillColor !== s.color && !clip) out["-webkit-text-fill-color"] = out.color;
    let edge = false;
    for (const side of ["top", "right", "bottom", "left"]) {
      if (!parseFloat(s[`border-${side}-width`]) || /none|hidden/.test(s[`border-${side}-style`])) continue;
      const b = ink(s[`border-${side}-color`]);
      if (b[1] < 0.05) continue;
      edge = true;
      if (/outset|inset/.test(s[`border-${side}-style`])) { out[`border-${side}-style`] = "solid"; out[`border-${side}-width`] = "1px"; }
      out[`border-${side}-color`] = grey(on > 0.6 ? min(turn(b[0]), b[1] < 0.5 ? 0.62 : 0.66) : 0.6);
    }
    if (s.boxShadow !== "none") { out["box-shadow"] = "none"; if (!edge && now > 0.6 && abs(now - on) < 0.05 && !/^rgba\(0, 0, 0, 0\)[^,]*$/.test(s.boxShadow)) { out.outline = "1px solid " + grey(0.62); out["outline-offset"] = "-1px"; } }
    if (s.textShadow !== "none") out["text-shadow"] = "none";
    for (const k of ["filter", "backdrop-filter", "mask-image"]) if (s[k] && s[k] !== "none") out[k] = "none";
    if (s.mixBlendMode !== "normal") out["mix-blend-mode"] = "normal";
    return [out, now, edge];
  }
  function paint(n, on, rules) {
    const s = getComputedStyle(n);
    if (s.display === "none") return;
    if (n.tagName === "svg" || n.ownerSVGElement) {
      const word = /^(text|tspan)$/.test(n.tagName), small = (n.ownerSVGElement ?? n).getBoundingClientRect().width <= 48, now = (css, top) => { const c = ink(css); return grey(!word && series.has(css) ? series.get(css) : on < 0.6 ? 1 : word || small ? (turn(c[0]) < 0.9 || word ? 0 : 1) : min(turn(c[0]), top)); };
      for (const c of n.children) paint(c, on, rules); // first, or they'd inherit ink that's been turned round already
      if (n.tagName === "stop") n.style.setProperty("stop-color", now(s.stopColor, 1), "important");
      else if (n.tagName !== "svg" || n.getAttribute("fill") || n.getAttribute("stroke")) {
        if (s.fill !== "none" && !s.fill.startsWith("url") && ink(s.fill)[1]) n.style.setProperty("fill", now(s.fill, 1), "important");
        if (s.stroke !== "none" && !s.stroke.startsWith("url") && ink(s.stroke)[1]) n.style.setProperty("stroke", now(s.stroke, 0.72), "important");
      }
      if (n.tagName === "svg") n.style.setProperty("color", grey(on > 0.6 ? 0 : 1), "important");
      if (s.filter !== "none") n.style.setProperty("filter", "none");
      return;
    }
    // Anything as wide as the page is paper, however it was coloured; a card is paper with a line around it.
    const full = n.offsetWidth > W * 0.97, wide = full || (n.offsetWidth > W * 0.8 && n.offsetHeight > 60), words = n.textContent.trim() || n.querySelector("svg, img");
    const [out, now, edge] = inked(s, on, words, !words ? undefined : wide ? (full || n.offsetHeight > H * 0.7 ? 2 : 1) : n.offsetHeight > 60 ? false : undefined, n.offsetHeight > H * 0.4);
    if (edge) delete out.outline;
    if (/^(system-ui|ui-sans-serif|-apple-system|BlinkMacSystemFont|sans-serif)/.test(s.fontFamily)) out["font-family"] = 'Inter, Roboto, "Open Sans", Lato, "Noto Sans", Arial, sans-serif'; // what a computer without a system font falls back to isn't pretty
    for (const at of ["::before", "::after"]) {
      const p = getComputedStyle(n, at);
      if (p.content === "none" || p.content === "normal" || p.display === "none") continue;
      const key = (n.dataset.ink ??= String(rules.length)), [o] = inked(p, now, p.content !== '""');
      rules.push(`[data-ink="${key}"]${at}{${Object.entries(o).map(([k, v]) => `${k}:${v}!important`).join(";")}}`);
    }
    if ((edge || now !== on || out.outline) && n.offsetHeight < H * 0.6) out["break-inside"] = "avoid";
    for (const c of n.children) paint(c, now, rules);
    style(n, out);
  }

  // Room ---------------------------------------------------------------------------------------
  function unroll(top) {
    const all = [...top.querySelectorAll("*")].filter((n) => !n.ownerSVGElement);
    for (const n of all) if (n.tagName === "DETAILS") n.open = true;
    for (const n of all) {
      const s = getComputedStyle(n);
      if (s.display === "none") continue;
      if (s.position === "fixed" || s.position === "sticky") style(n, { position: n.querySelector("*") || n.textContent.trim() ? "relative" : "static", inset: "auto" });
      if (parseFloat(s.minHeight) >= H * 0.85) style(n, { "min-height": "0" });
      // Folded up without being gone: an answer in a box of no height.
      if (n.clientHeight < 3 && n.scrollHeight > 10 && /hidden|clip/.test(s.overflowY) && n.textContent.trim()) { style(n, { height: "auto", "max-height": "none", overflow: "visible", opacity: "1", visibility: "visible" }); if (getComputedStyle(n.parentElement).display === "grid") style(n.parentElement, { "grid-template-rows": "auto" }); report.opened++; }
      else if (s.overflowY !== "visible" && n.clientHeight > 40 && n.scrollHeight > n.clientHeight + 6 && !n.matches("textarea, select")) style(n, { height: "auto", "max-height": "none", "overflow-y": "visible", ...(s.overflowX === "hidden" ? {} : { "overflow-x": "visible" }) });
      // Waiting for you to scroll to it before it fades in.
      if (Number(s.opacity) < 0.9 && !/absolute|fixed/.test(s.position) && n.textContent.trim()) style(n, { opacity: "1", transform: "none" });
      if (n.tagName === "PRE") style(n, { "white-space": "pre-wrap", "overflow-wrap": "anywhere" });
    }
    // Whatever is still too wide is made smaller, tables first.
    for (const pass of ["table, img, svg, video", "*"]) for (const n of top.querySelectorAll(pass)) {
      if (n.ownerSVGElement || !n.getClientRects().length) continue;
      const r = n.getBoundingClientRect(), hold = n.tagName === "TABLE" ? n.parentElement : null, over = r.right - min(top.getBoundingClientRect().left + W, hold ? hold.getBoundingClientRect().right - parseFloat(getComputedStyle(hold).paddingRight) : 1e9);
      if (over < 2 || r.left > W) continue;
      if (n.matches("img, svg, video")) { if (r.width > W * 0.5) style(n, { "max-width": "100%", height: "auto" }); } else if (pass !== "*" || (r.width > W && n.children.length > 1)) { if (hold) style(hold, { "overflow-x": "visible" }); style(n, { zoom: String(max(0.45, (r.width - over) / r.width).toFixed(3)) }); }
    }
  }

  // ---------------------------------------------------------------------------------------------
  const done = () => { document.title = "tindle:" + btoa(unescape(encodeURIComponent(JSON.stringify(report)))) + "~".repeat(480); root.dataset.tindle = "done"; };
  const bound = (b) => { const s = Object.assign(document.createElement("script"), { type: "application/json", id: "tindle-book" }); s.textContent = JSON.stringify(b).replace(/</g, "\\u003c"); document.head.replaceChildren(); document.body.replaceChildren(s); root.dataset.tindle = "done"; };
  try {
    if (document.readyState !== "complete") await Promise.race([new Promise((r) => addEventListener("load", r, { once: true })), wait(9000)]);
    await Promise.race([Promise.allSettled([window.tindleReady, document.fonts.ready]), wait(min(12000, left() / 2))]);
    await settle(300, 2500);
    // A course with a page for every lesson is a book. Otherwise a few pages can look the way they do.
    const far = await window.tindleBook.leads(book ? 2 : MOST), chapters = book && far ? await window.tindleBook.walk(began + TIME, report) : null;
    if (chapters) return bound(chapters);
    if (!book && far) { report.long = far; return done(); }
    // Some pages wait with drawing until you get there.
    for (let y = 0, n = 0; y < root.scrollHeight && n < 40; y += innerHeight * 0.7, n++) { scrollTo(0, y); await wait(25); }
    scrollTo(0, 0); await settle(150, 1200);
    const dots = [0.06, 0.3, 0.5, 0.7, 0.94].flatMap((x) => [0.05, 0.2, 0.4, 0.6, 0.8, 0.95].map((y) => behind(x * innerWidth, y * innerHeight))).sort((a, b) => a - b);
    dark = dots[15] < 0.45; if (dark) report.light = true;

    // Press everything once.
    let hop = null, clicks = 0, lost = 0;
    Element.prototype.scrollIntoView = function () { hop = this; };
    document.addEventListener("submit", (e) => e.preventDefault(), true);
    document.addEventListener("click", (e) => { const a = e.target.closest?.("a[href]"); if (a && !a.getAttribute("href").startsWith("#")) e.preventDefault(); }, true);
    const push = async (n) => { clicks++; hop = null; for (const type of ["pointerdown", "mousedown", "pointerup", "mouseup"]) n.dispatchEvent(new (type.startsWith("p") ? PointerEvent : MouseEvent)(type, { bubbles: true, cancelable: true, button: 0, pointerType: "mouse" })); n.click ? n.click() : n.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true })); await settle(36, 420); };
    const whole = (v) => { while (v?.more) v = v.more; return v; }, room = () => left() > 2500 && clicks < CLICKS;
    let here = add(look()), at = here;
    const arrive = () => { const now = look(), v = known.get(now.sign); at = now; here = v ?? here; return v; };
    while (room() && lost < 4) {
      const open = here.more ? [] : [...here.to.keys()].filter((k) => here.to[k] === undefined), i = open.find((k) => at.list[k]?.ariaExpanded === "false" || (at.list[k] && folds.has(label(at.list[k])))) ?? open.find((k) => !/^(prev|back|[‹«←<])/i.test(at.names[k] ?? "")) ?? open[0] ?? -1;
      if (i < 0) { // all done here: the shortest way to a view that isn't
        const from = new Map([[here, null]]), line = [here]; let goal = null;
        while (line.length && !goal) { const v = line.shift(); if (!v.more && v.to.includes(undefined)) { goal = v; break; } v.to.forEach((t, k) => { if (t && !from.has(t)) { from.set(t, [v, k]); line.push(t); } }); }
        if (!goal) break;
        const way = []; for (let v = goal; from.get(v); v = from.get(v)[0]) way.unshift(from.get(v));
        for (const [v, k] of way) { if (here !== v || !at.list[k]) break; await push(at.list[k]); arrive(); }
        if (here !== goal) { lost++; if (here.more || !here.to.includes(undefined)) goal.to = goal.to.map((t) => t ?? null); }
        continue;
      }
      const was = at, n = at.list[i];
      if (!n?.isConnected) { here.to[i] = null; continue; }
      await push(n);
      if (hop) { here.hops[i] = hop; here.to[i] = null; }
      const now = look(), old = known.get(now.sign);
      if (old) { if (old !== here) { here.to[i] = old; if (folds.has(label(n)) && !now.box && whole(old) !== here && here.text.every((l) => old.text.includes(l))) here.more = old; } else here.to[i] ??= null; at = now; here = old; continue; }
      const a = new Set(was.text.map(plain)), b = new Set(now.text.map(plain)), more = now.text.filter((l) => !a.has(plain(l))), less = was.text.filter((l) => !b.has(plain(l)));
      if (!more.length && !less.length) { // the same words: worth a page only when another button is picked now and something else changed with it
        const moved = now.marks.length !== was.marks.length || now.marks.filter((m, k) => m !== was.marks[k]).length > 1;
        if (!(moved && now.full !== was.full)) { here.to[i] = null; known.set(now.sign, here); at = now; continue; }
      } else if (!now.box && (!more.length || !less.length) && n.isConnected) {
        // Something opened or closed. When the same button undoes it, it's left open and needs no page.
        await push(n);
        const undone = look().sign === was.sign;
        if (undone && !more.length) { here.to[i] = null; arrive(); continue; }
        if (undone) {
          await push(n); opened.add(n); if (!folds.has(label(n))) report.opened++; folds.add(label(n));
          const v = look(), next = known.get(v.sign) ?? add(v);
          here.to[i] = next; if (next !== here) here.more = next;
          at = v; here = next; continue;
        }
        const v = look(); // it did something else the second time; go on from there
        if (known.has(v.sign)) { here.to[i] = null; at = v; here = known.get(v.sign); continue; }
        if (views.length >= MOST) { report.more = true; break; }
        here.to[i] = add(v); here = here.to[i]; at = v; continue;
      }
      if (views.filter((v) => !v.more).length >= MOST) { report.more = true; here.to[i] = null; break; }
      here.to[i] = add(now); here = here.to[i]; at = now;
    }
    if (!room()) report.more = true;
    for (let id = setTimeout(() => {}, 0); id > 0; id--) { clearTimeout(id); clearInterval(id); }

    // Lay the views out one after the other.
    // The same view with something still closed, when there's one with it open, needs no pages either.
    for (const v of views) if (!v.more && !v.box && v.names.some((x) => folds.has(x))) {
      const rest = (x) => x.marks.filter((_, i) => !folds.has(x.names[i])), mine = rest(v), twin = views.find((u) => u !== v && !u.box && whole(u) !== v && u.text.length > v.text.length && v.text.every((l) => u.text.includes(l)) && mine.every((m) => rest(u).includes(m)) && u.names.filter((x) => folds.has(x)).length);
      if (twin) v.more = twin;
    }
    const first = (p) => views.find((v) => whole(v) === p).n, pages = views.filter((v) => !v.more).sort((x, y) => first(x) - first(y)), b = getComputedStyle(document.body), keep = {};
    for (const k of ["display", "flex-direction", "align-items", "justify-content", "gap", "grid-template-columns", "padding", "max-width", "text-align"]) keep[k] = b.getPropertyValue(k);
    report.views = pages.length;
    const live = pages.length === 1 && [...document.querySelectorAll("*")].some((n) => n.shadowRoot), tops = [];
    for (const n of document.body.querySelectorAll("style, link[rel=stylesheet]")) document.head.append(n);
    if (live) tops.push(document.body);
    else {
      for (const v of pages) {
        const top = document.createElement("section"); top.className = "tindle-view"; top.id = "tindle-" + v.n;
        if (v.box) { style(v.page.to, { position: "static", inset: "auto", transform: "none", width: "auto", height: "auto", "max-height": "none", "max-width": "none", margin: "0", display: "block" }); if (v.page.to.tagName === "DIALOG") v.page.to.setAttribute("open", ""); style(v.page.to, { background: "none" }); for (let c = v.page.to; c.children.length === 1;) { c = c.firstElementChild; style(c, { position: "static", transform: "none", width: "auto", "max-width": "none", "max-height": "none", margin: "0", border: "0", "box-shadow": "none" }); } top.append(v.page.to); } else { top.append(...v.page.to.childNodes); if (/flex|grid/.test(keep.display)) style(top, keep); else style(top, { padding: keep.padding, "max-width": keep["max-width"] }); }
        tops.push(top);
      }
      document.body.replaceChildren(...tops);
      style(document.body, { display: "block", padding: "0", margin: "0", "max-width": "none" });
    }
    const sheet = document.createElement("style");
    sheet.textContent = `html,body{background:#fff!important;height:auto!important;min-height:0!important;overflow:visible!important;print-color-adjust:exact;-webkit-print-color-adjust:exact}
*,*::before,*::after{animation:none!important;transition:none!important}::placeholder{color:#444!important}input:not([type=range],[type=checkbox],[type=radio]),textarea,select{border:1px solid #777!important}
.tindle-view{display:block;background:none!important}.tindle-view+.tindle-view{break-before:page}.tindle-tap{position:absolute!important;inset:-5px!important;display:block!important;background:none!important;border:0!important}
h1,h2,h3,h4{break-after:avoid}tr,img,svg,figure,blockquote,li,p{break-inside:avoid}`;
    document.head.append(sheet);
    await Promise.race([wait(200), document.fonts.ready]);
    for (const t of tops) unroll(t);
    if (book) { const from = (v) => { for (const u of views) { const i = u.to.findIndex((t) => whole(t) === v && u !== v); if (i >= 0) return u.said[i]; } return ""; }; return bound(await window.tindleBook.views(tops, pages.map((v, i) => (i ? from(v) : "")), report)); }
    spread();
    const rules = [];
    for (const t of tops) for (const c of t.children) paint(c, 1, rules);
    sheet.textContent += rules.join("\n");

    // Just too long for one page: a touch smaller, and it fits.
    for (const t of tops) { const h = t.getBoundingClientRect().height; if (h > H - 2 && h < H * 1.2) style(t, { zoom: ((H - 4) / h * 0.99).toFixed(3) }); }

    // And now the buttons lead somewhere.
    const tap = (n, id) => { if (!n || n.ownerSVGElement) return; const on = /^(svg|INPUT|IMG)$/.test(n.tagName) ? n.closest("label") ?? n.parentElement : n; if (getComputedStyle(on).position === "static") style(on, { position: "relative" }); on.append(Object.assign(document.createElement("a"), { href: "#" + id, className: "tindle-tap" })); };
    const mark = (n, id) => { if (n) n.prepend(Object.assign(document.createElement("span"), { id })); return id; };
    if (!live) for (const v of pages) {
      const top = document.getElementById("tindle-" + v.n);
      v.to.forEach((t, i) => {
        const to = whole(t), n = v.page.taps[i];
        if (to && to !== v) tap(n, "tindle-" + to.n);
        else if (v.hops[i]) { const goal = v.page.twin.get(v.hops[i]); if (goal) tap(n, mark(goal, `tindle-${v.n}-${i}`)); }
      });
      let k = 0;
      for (const a of top.querySelectorAll('a[href^="#"]:not(.tindle-tap)')) { const id = decodeURIComponent(a.getAttribute("href").slice(1)), goal = id && top.querySelector("#" + CSS.escape(id)); a.setAttribute("href", "#" + (goal ? mark(goal, `tindle-${v.n}-at-${k++}`) : top.id)); }
    }
    report.dead = [...document.body.querySelectorAll('input:not([type=hidden]), textarea, select, video, [contenteditable="true"], [draggable="true"]')].filter(shown).length;
    report.empty = !document.body.innerText.trim() && !document.body.querySelector("svg, img, canvas");
  } catch (e) { report.trouble = String(e?.message ?? e).slice(0, 200); }
  if (book) return bound({ chapters: [], pictures: [], report: { ...report, error: window.tindleTrouble } });
  if (window.tindleTrouble) report.error = String(window.tindleTrouble).slice(0, 200);
  done();
}
