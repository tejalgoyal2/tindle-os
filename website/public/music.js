// Spotify: connecting it once, and what's playing now. The keys to it never come to the browser.
const $ = (q, from = document) => from.querySelector(q);
let state, now = null, asked = 0;

function draw() {
  const about = state.about.music, problem = $("#music-more .problem");
  const linked = !!(now?.linked ?? about?.linked), app = !!(now?.app ?? about?.app);
  $("#music-setup").hidden = !about || linked;
  $("#music-off").hidden = !linked;
  $("#music-app input").placeholder = app ? "Client ID saved. Paste to change it" : "Client ID";
  $("#music-app input").required = !app;
  const song = now?.title && `${now.playing ? "Playing" : "Paused"}: ${now.title}${now.artist ? `, by ${now.artist}` : ""}${now.device ? `, on ${now.device}` : ""}`;
  $("#music-now").textContent = !about ? "This needs the newer website." : !linked ? "" : song || (now ? "Nothing is playing right now." : "Connected to Spotify.");
  problem.textContent = now?.error ?? problem.dataset.said ?? "";
}
async function load() {
  asked = Date.now();
  try { now = await state.api("music"); } catch (e) { now = { error: e.message }; }
  draw();
}

export const music = {
  draw(on) {
    $("#music-more").hidden = !on;
    if (!on) return;
    draw();
    if (state.about.music && Date.now() - asked > 19000) load();
  },
  start(s) {
    state = s;
    const problem = $("#music-more .problem");
    $("#music-back").textContent = `${location.origin}/api/music/back`;
    $("#music-app").onsubmit = async (e) => {
      e.preventDefault();
      const id = $("#music-app input").value.trim();
      delete problem.dataset.said; problem.textContent = "";
      if (id && !/^[0-9a-f]{32}$/i.test(id)) { problem.textContent = "A Client ID is 32 letters and numbers."; return; }
      try {
        if (id) await state.api("music/app", "PUT", { id: id.toLowerCase() });
        location.assign("/api/music/start");
      } catch (x) { problem.textContent = problem.dataset.said = x.message; }
    };
    $("#music-off").onclick = async () => {
      if (!confirm("Disconnect Spotify?")) return;
      try { state.took(await state.api("music", "DELETE")); now = null; delete problem.dataset.said; state.draw(); } catch (x) { problem.textContent = x.message; }
    };
  },
};
