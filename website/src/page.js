// An HTML page of your own, printed by Cloudflare's browser into a PDF the size of the Kindle's screen.
// Its scripts run first, so pages that draw themselves come out drawn.
import { decode } from "./article.js";

export const MOST = 8 * 1024 * 1024;
const WAIT = 45000;
// The page size goes in as a style: the browser's own paper size would otherwise win.
// 4.24in less the margins, at this scale, lays the page out about 680 CSS pixels wide.
const PAPER = "@page{size:4.24in 5.65in;margin:0.2in 0.15in}";
const PRINT = {
  viewport: { width: 680, height: 905 },
  emulateMediaType: "screen",
  addStyleTag: [{ content: PAPER }],
  gotoOptions: { waitUntil: "networkidle0", timeout: 30000 },
  bestAttempt: true, // a page that never goes quiet is printed as it is
  actionTimeout: WAIT,
  pdfOptions: { width: "4.24in", height: "5.65in", preferCSSPageSize: true, printBackground: true, scale: 0.56, timeout: 30000 },
};

export const titleOf = (html) => decode(html.match(/<title[^>]*>([^<]{0,300})<\/title>/i)?.[1] ?? "");

const fail = (status, error) => ({ status, error });

export async function printPage(env, html) {
  if (!env.BROWSER?.quickAction) return fail(503, "This website has no page printer set up yet.");
  let timer;
  try {
    const work = (async () => {
      const r = await env.BROWSER.quickAction("pdf", { html, ...PRINT });
      return { ok: r.ok, status: r.status, body: new Uint8Array(await r.arrayBuffer()) };
    })();
    const r = await Promise.race([work, new Promise((_, no) => { timer = setTimeout(() => no(new Error("slow")), WAIT + 5000); })]);
    const said = () => new TextDecoder().decode(r.body.subarray(0, 2000));
    if (r.status === 429) return fail(429, /for today/i.test(said())
      ? "The page printer has used up today's free time. Try again tomorrow."
      : "The page printer takes one page every ten seconds. Try again in a moment.");
    if (!r.ok || String.fromCharCode(...r.body.subarray(0, 4)) !== "%PDF") return fail(422, "Nothing came out of that page.");
    return { data: r.body };
  } catch (e) {
    if (/429|rate limit|time limit/i.test(e.message)) return fail(429, "The page printer is busy or has used up today's free time. Try again later.");
    return fail(502, "That page took too long or couldn't be printed.");
  } finally {
    clearTimeout(timer);
  }
}
