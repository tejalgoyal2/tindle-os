// The numbers a small program on the owner's Mac sends about their Claude use: numbers and model
// names only, each held to its range. Times are unix seconds.

const whole = (x, hi) => (Number.isFinite(x) && x >= 0 && x <= hi ? Math.floor(x) : undefined);
const tokens = (x) => whole(x, 1e12);
const limit = (w) => {
  const used = Number.isFinite(w?.used) && w.used >= 0 && w.used <= 100 ? w.used : undefined, resets = whole(w?.resets, 4e9);
  return used === undefined || !resets || resets < 1.7e9 ? undefined : { used, resets };
};
const list = (x, most, each) => (Array.isArray(x) ? x.slice(0, most).map(each).filter(Boolean) : undefined);
const day = (d) => (/^\d{4}-\d\d-\d\d$/.test(d?.day) && tokens(d.tokens) !== undefined ? { day: d.day, tokens: tokens(d.tokens) } : null);
const model = (m) => (typeof m?.name === "string" && /^[\w.:\[\]-]{1,60}$/.test(m.name) && tokens(m.tokens) !== undefined ? { name: m.name, tokens: tokens(m.tokens) } : null);

export function usageFrom(body) {
  const b = body && typeof body === "object" ? body : {};
  const today = tokens(b.today?.tokens), messages = whole(b.today?.messages, 1e9);
  const out = {
    five: limit(b.five), week: limit(b.week), days: list(b.days, 14, day), models: list(b.models, 6, model),
    today: today === undefined || messages === undefined ? undefined : { tokens: today, messages },
  };
  return { at: Math.floor(Date.now() / 1000), ...Object.fromEntries(Object.entries(out).filter(([, v]) => v !== undefined)) };
}
