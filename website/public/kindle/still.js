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
// Ink on paper? Everything but the valley, which has its colours here.
export const isPaper = (look) => get(lua().Looks, "get")(look).raw("colour") !== true;

// { far: [height by column, ...], weeks: [...] }
export function lines(o) {
  size.W = 1264 * o.k;
  const { v: [far, weeks] } = get(lua().Scene, "shape")(plain(o));
  return { far: far.a.map((p) => p.a), weeks: weeks.a.map((p) => p.a) };
}

// The page as such a look draws it: how light every pixel is.
export function drawn(o) {
  const { Looks, Scene, BB } = lua();
  size.W = 1264 * o.k;
  const t = plain(o), { v: [far, weeks] } = get(Scene, "shape")(t), W = Math.floor(o.W), H = Math.floor(o.H), bb = BB.new(W, H);
  bb.d.fill(255);
  get(get(Looks, "get")(o.look), "paint")(bb, t, weeks, far);
  return { W, H, tone: bb.d };
}
