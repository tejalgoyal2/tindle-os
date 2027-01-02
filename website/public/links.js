// What's connected: the Kindle, your calendar, and this website itself.
import { $, ago, api, change, leave, make, plain, state, sync, took } from "./core.js";
import { asks, picks } from "./parts.js";

let code = null, replacing = false;

function drawPair() {
  const { kindle } = state.about;
  $("#code").textContent = kindle ? "Connect another" : "Connect a Kindle"; $("#code").classList.toggle("line-button", !!kindle);
  $("#paired").textContent = !kindle ? "Not connected yet." : kindle.seen ? `Connected, last synced ${ago(kindle.seen)}.` : "Connected. Tap Sync on the Kindle.";
  $("#cancel").hidden = !kindle;
  // The code stays up until it's used or has run out.
  if (code && ((kindle && !kindle.seen) || Date.now() - code.at > 6e5)) code = null;
  $("#shown").replaceChildren(...(code ? [make("p", { textContent: "On the Kindle: More, Connection, Connect your website. Type this within ten minutes:" }), make("strong", { className: "letters", textContent: `${code.code.slice(0, 4)} ${code.code.slice(4)}` })] : []));
  const auto = plain("sync").auto ?? 1;
  $("#sync-rows").hidden = !kindle;
  $("#sync-rows").replaceChildren(picks("Sync by itself", [["Never", 0], ["Every few hours", 4], ["Once a day", 1], ["Once a week", 7], ["Once a month", 30]], auto, (v) => change("sync", { auto: v }), "sync.auto", auto ? "Each time it turns on Wi-Fi for a moment. Tap Sync for one right away." : "Now only when you tap Sync on the Kindle. That saves a little battery."));
  const { build, version, device } = state.about;
  $("#version").textContent = build ? `Tindle OS, version ${version}. ${!device?.build ? "" : device.build < build ? `Your Kindle has ${device.version ? `version ${device.version}` : "an older one"} and updates with its next sync.` : "Your Kindle has it too."}` : "";
}
// The link is a secret: it is typed in once and never shown again.
function drawCalendar() {
  const c = state.about.calendar, at = c?.checked, when = at ? `, checked ${ago(at < 1e12 ? at * 1000 : at)}` : "", found = Number.isFinite(c?.events) ? `, ${c.events} event${c.events === 1 ? "" : "s"}` : "";
  $("#cal-state").textContent = c ? `Connected to ${c.host || "your calendar"}${when}${found}.` : "Your events next to your to-dos, here and on the Kindle.";
  $("#cal-have").hidden = !c;
  $("#cal-replace").textContent = replacing ? "Keep the old one" : "Replace";
  $("#calendar").hidden = !!c && !replacing;
  $("#cal-problem").textContent = c?.error ?? $("#cal-problem").dataset.said ?? "";
}
async function sendCalendar(url) {
  const problem = $("#cal-problem"), b = $("#calendar button");
  delete problem.dataset.said; problem.textContent = ""; b.disabled = true;
  try { took(await api("calendar", "POST", { url })); replacing = false; $("#calendar").reset(); } catch (e) { problem.dataset.said = e.message; }
  b.disabled = false; state.draw();
}

export const links = {
  says() { const { kindle, calendar } = state.about; return [kindle ? "Kindle" : "No Kindle yet", calendar && (calendar.error ? "calendar needs a look" : "calendar"), state.about.music?.linked && "Spotify"].filter(Boolean).join(", "); },
  draw() { drawPair(); drawCalendar(); },
  start() {
    asks($("#code"), $("#pair-problem"), async () => { code = { ...(await api("code", "POST", {})), at: Date.now() }; drawPair(); });
    asks($("#cancel"), $("#pair-problem"), async () => { if (!confirm("Disconnect the Kindle? It stops syncing until you connect it again. Nothing on it is lost.")) return; took({ kindle: null, ...(await api("kindle", "DELETE")) }); state.draw(); });
    $("#cal-replace").onclick = () => { replacing = !replacing; $("#calendar").reset(); drawCalendar(); if (replacing) $("#calendar input").focus(); };
    $("#cal-remove").onclick = () => { if (confirm("Stop showing this calendar?")) sendCalendar(""); };
    $("#calendar").onsubmit = (e) => { e.preventDefault(); sendCalendar($("#calendar input").value.trim()); };
    asks($("#backup"), $("#site-problem"), async () => {
      await sync();
      const all = await api("sync", "POST", { since: 0 }), a = make("a", { href: URL.createObjectURL(new Blob([JSON.stringify(all.changes, null, 1)], { type: "application/json" })), download: `tindle-${state.today}.json` });
      a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1e4);
    });
    asks($("#logout"), $("#site-problem"), () => leave("logout")); asks($("#logout-all"), $("#site-problem"), () => leave("logout?all"));
  },
};
