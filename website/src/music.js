// Spotify, so the Kindle and the website can pause a song playing somewhere else. PKCE, so there is
// no client secret; the tokens stay here and never travel to a browser or the Kindle.
// (MUSIC_ACCOUNTS and MUSIC_API are only for the test, which plays Spotify itself.)

const accounts = (env) => env.MUSIC_ACCOUNTS || "https://accounts.spotify.com";
const player = (env) => (env.MUSIC_API || "https://api.spotify.com") + "/v1/me/player";
const SCOPE = "user-read-playback-state user-read-currently-playing user-modify-playback-state";
const AGAIN = "Connect Spotify again.";
const AWAY = "Couldn't reach Spotify.";
const FIRST = "Open Spotify on a phone or computer first.";
export const DOES = ["play", "pause", "next", "prev", "louder", "quieter"];

const kept = (box) => box.note("music") ?? {};
const random = () => btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(48)))).replace(/\+/g, "-").replace(/\//g, "_");
const challenge = async (v) => btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(v))))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const home = () => new Response(null, { status: 302, headers: { location: "/my#kindle", "cache-control": "no-store", "referrer-policy": "no-referrer" } });

export const linked = (box) => { const m = kept(box); return { app: !!m.app, linked: !!m.refresh }; };

// A different app id means a different set of tokens, so the old ones go.
export function setApp(box, id) {
  if (id !== "" && !/^[0-9a-f]{32}$/i.test(id ?? "")) return false;
  const m = kept(box);
  if (id !== m.app) box.note("music", id ? { app: id } : null);
  return true;
}
export function unlink(box) {
  const { app } = kept(box);
  box.note("music", app ? { app } : null);
  box.note("music-wait", null);
}

export async function start(box, url) {
  const { app } = kept(box);
  if (!app) return null;
  const state = random(), verifier = random(), back = url.origin + "/api/music/back";
  box.note("music-wait", { state, verifier, back, until: Date.now() + 6e5 });
  const q = new URLSearchParams({ client_id: app, response_type: "code", redirect_uri: back, scope: SCOPE, state, code_challenge_method: "S256", code_challenge: await challenge(verifier) });
  return new Response(null, { status: 302, headers: { location: `${accounts(box.env)}/authorize?${q}`, "cache-control": "no-store" } });
}

async function ask(env, form) {
  const r = await fetch(accounts(env) + "/api/token", { method: "POST", body: new URLSearchParams(form), signal: AbortSignal.timeout(8000) });
  return { ok: r.ok, data: await r.json().catch(() => ({})) };
}
const tokens = (data, before) => ({ access: data.access_token, until: Date.now() + (Number(data.expires_in) || 3600) * 1000, refresh: data.refresh_token || before });

// Spotify sends the browser here without our cookie, so the one-time state is all that is trusted.
export async function back(box, url) {
  const wait = box.note("music-wait"), state = url.searchParams.get("state");
  if (!wait || !state || state !== wait.state || Date.now() > wait.until) return null;
  box.note("music-wait", null);
  const code = url.searchParams.get("code"), { app } = kept(box);
  if (!code || !app) return home(); // said no, or changed their mind
  try {
    const { ok, data } = await ask(box.env, { grant_type: "authorization_code", code, redirect_uri: wait.back, client_id: app, code_verifier: wait.verifier });
    if (kept(box).app !== app) return home();
    box.note("music", ok && data.access_token && data.refresh_token ? { app, ...tokens(data) } : { app, error: "Spotify didn't let us in. Try connecting again." });
  } catch {
    box.note("music", { app, error: AWAY });
  }
  return home();
}

async function renew(box) {
  const m = kept(box);
  if (!m.refresh) return null;
  const { ok, data } = await ask(box.env, { grant_type: "refresh_token", refresh_token: m.refresh, client_id: m.app });
  const now = kept(box);
  if (now.refresh !== m.refresh) return now.access ?? null; // unlinked or linked anew meanwhile
  if (ok && data.access_token) {
    box.note("music", { app: m.app, ...tokens(data, m.refresh) });
    return data.access_token;
  }
  if (data.error === "invalid_grant") { box.note("music", { app: m.app, error: AGAIN }); return null; }
  throw new Error("refresh");
}
// One renewal at a time: a refresh token may work only once.
const renewed = (box) => (box.renewing ??= renew(box).finally(() => { box.renewing = null; }));

async function call(box, method, path, again = true) {
  const m = kept(box);
  const access = m.access && m.until - Date.now() > 6e4 ? m.access : await renewed(box);
  if (!access) return null;
  const r = await fetch(player(box.env) + path, { method, headers: { authorization: "Bearer " + access }, signal: AbortSignal.timeout(8000) });
  if (r.status === 401 && again) {
    await r.body?.cancel();
    if (kept(box).access === access) box.note("music", { ...kept(box), until: 0 });
    return call(box, method, path, false);
  }
  const text = await r.text();
  let data = null;
  try { data = text ? JSON.parse(text) : null; } catch {} // commands may answer with anything
  return { status: r.status, data };
}

const trouble = ({ status, data }) =>
  status === 401 ? AGAIN :
  status === 403 ? (/restriction/i.test(data?.error?.message ?? "") ? "Spotify won't do that just now." : "Spotify needs Premium for this.") :
  status === 404 ? FIRST :
  status === 429 ? "Spotify asks us to wait a moment." : AWAY;

function blank(box, error) {
  const m = kept(box), why = error ?? m.error;
  return { ...linked(box), playing: false, title: "", artist: "", album: "", art: false, at: 0, long: 0, device: "", volume: 0, ...(why ? { error: why } : {}) };
}
const text = (s) => (typeof s === "string" ? s.slice(0, 200) : "");

function read(box, p) {
  const item = p.item ?? {}, d = p.device ?? {};
  return {
    ...blank(box),
    playing: !!p.is_playing,
    title: text(item.name),
    artist: text(item.artists?.map((a) => a.name).join(", ") || item.show?.publisher),
    album: text(item.album?.name ?? item.show?.name),
    art: !!(item.album?.images ?? item.images)?.length,
    at: Math.floor((p.progress_ms || 0) / 1000),
    long: Math.floor((item.duration_ms || 0) / 1000),
    device: text(d.name),
    volume: Math.max(0, Math.min(100, Math.round(d.volume_percent || 0))),
  };
}

async function look(box) {
  const r = await call(box, "GET", "?additional_types=episode");
  if (!r) return { state: blank(box) };
  if (r.status === 204) return { state: blank(box) }; // nothing playing
  if (r.status !== 200 || !r.data) return { state: blank(box, trouble(r)) };
  return { state: read(box, r.data), device: r.data.device };
}

export async function state(box) {
  if (!kept(box).refresh) return blank(box);
  try { return (await look(box)).state; } catch { return blank(box, AWAY); }
}

export async function control(box, what) {
  if (!kept(box).refresh) return blank(box);
  try {
    let path = { play: "/play", pause: "/pause", next: "/next", prev: "/previous" }[what], volume;
    if (!path) {
      const { state: now, device } = await look(box);
      if (now.error || !device) return { ...now, error: now.error ?? FIRST };
      if (device.supports_volume === false) return { ...now, error: "That device sets its own volume." };
      volume = Math.max(0, Math.min(100, now.volume + (what === "louder" ? 10 : -10)));
      path = "/volume?volume_percent=" + volume;
    }
    const r = await call(box, what === "next" || what === "prev" ? "POST" : "PUT", path);
    if (!r) return blank(box);
    if (r.status >= 300) return { ...(await state(box)), error: trouble(r) };
    // Spotify takes a moment to notice its own orders.
    await new Promise((done) => setTimeout(done, 400));
    const after = await state(box);
    if (volume !== undefined) after.volume = volume;
    else if (what === "play" || what === "pause") after.playing = what === "play";
    return after;
  } catch {
    return blank(box, AWAY);
  }
}
