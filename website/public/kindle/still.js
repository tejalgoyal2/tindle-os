// The lines of the land, asked of the Kindle's own code, for the website to paint in colour.
import { koreader } from "./koreader.js";
import { Table, get, toLua } from "./lua.js";
import { code, files, lookCode, looks } from "./tindle.js";
export { looks };

const size = { W: 1264 };
let made;
function lua() {
  if (made) return made;
  const none = () => undefined;
  const k = koreader({ W: 1264, H: 1696, size, code, lookCode, files: new Map(Object.entries(files).map(([n, data]) => ["/tindle/app/" + n, { data, at: 1 }])), draw: { width: () => 0, letters: () => ({ w: 0, h: 0 }), svg: none }, later: none, never: none, show: none, dialog: () => none });
  return (made = { Scene: k.G.require("tindle/scene"), Looks: k.G.require("tindle/looks"), BB: k.G.require("ffi/blitbuffer") });
}
const plain = (o) => toLua({ W: o.W, M: o.side ?? 0, H: o.H, k: o.k, look: o.look, year: o.year, month: o.month, weeks: o.weeks, first: o.first, pitch: o.pitch, tall: o.tall ?? 1, hour: o.hour, lead: o.lead, days: o.days, upto: o.upto, now: o.now });
// Drawn on black, with light writing?
export const isNight = (look) => get(lua().Looks, "get")(look).raw("ink") === 255;
export const isPaper = (look) => get(lua().Looks, "get")(look).raw("paper") === true;

// { far: [height by column, ...], weeks: [...] }
export function lines(o) {
  size.W = 1264 * o.k;
  const { v: [far, weeks] } = get(lua().Scene, "shape")(plain(o));
  return { far: far.a.map((p) => p.a), weeks: weeks.a.map((p) => p.a) };
}

// What a look draws besides its hills: how dark, and how much of the pixel it covers. Drawn once on
// white and once on black; the difference between the two says how see-through it is.
export function extras(o) {
  const { Looks, Scene, BB } = lua(), look = get(Looks, "get")(o.look), paper = look.raw("paper"), draw = look.raw(paper ? "paint" : "after");
  if (!draw) return null;
  size.W = 1264 * o.k;
  const t = plain(o), { v: [far, weeks] } = get(Scene, "shape")(t), W = Math.floor(o.W), H = Math.floor(o.H);
  const on = (grey) => { const bb = BB.new(W, H); bb.d.fill(grey); if (paper) draw(bb, t, weeks); else draw(bb, t, far, weeks, o.k); return bb.d; };
  const white = on(255);
  if (paper) return { paper: true, W, H, tone: white };
  const black = on(0), tone = new Uint8Array(W * H), cover = new Uint8Array(W * H);
  for (let i = 0; i < tone.length; i++) { const a = 255 - (white[i] - black[i]); cover[i] = a; tone[i] = a ? Math.min(255, (black[i] * 255) / a) : 0; }
  return { W, H, tone, cover };
}
