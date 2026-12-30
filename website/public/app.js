// The frame around the pages: signing in, which page is up, and how things stand with the Kindle.
import { $, ago, api, start, state } from "./core.js";
import { front } from "./front.js";
import { help } from "./help.js";
import { library } from "./library.js";
import { copy, mine } from "./mine.js";
import { notes } from "./notes.js";
import { plan } from "./plan.js";
import { featuresOf } from "./rules.js";

const PAGES = ["home", "library", "todos", "notes", "kindle", "help"], ELSEWHERE = { mine: "kindle", today: "todos", words: "notes/words" };
let page = null;

// "#kindle/reading" is a page and a part of it. Older addresses, like bookmarks from before, still work.
function where() { const [p, sub] = (ELSEWHERE[location.hash.slice(1)] ?? location.hash.slice(1)).split("/"); return PAGES.includes(p) ? [p, sub] : ["home"]; }

function drawStatus() {
  const { kindle } = state.about, { unsent, trouble, refused } = state;
  $("#status").textContent = trouble ? (unsent ? "Offline. Your changes are kept and will be sent." : "Can't reach the website right now.") : refused ? "One change couldn't be kept." : !kindle ? "No Kindle yet" : kindle.seen ? `Synced ${ago(kindle.seen)}` : "Waiting for the first sync";
  $("#status").classList.toggle("trouble", !!(trouble || refused));
}
let late = false; // something is new, but a list of choices is open right now
const busy = () => { try { return !!document.querySelector("select:open"); } catch { return false; } };
function draw(what) {
  $("#lost").hidden = state.ready || !state.trouble; $("#lost p").textContent = state.trouble;
  if (state.ready && !$("#login").hidden) return;
  $("#app").hidden = !state.ready;
  if (!state.ready) return;
  drawStatus();
  if (what === "time" && !late) return front.tick();
  if (busy()) { late = true; return; }
  late = false;
  // Lists are made afresh, so whoever is on the keyboard is put back where they were.
  const held = document.activeElement?.dataset?.f, [now, sub] = where(), on = featuresOf(state.book), other = now !== page;
  if (other) { if (page === "home") front.gone(); if (page === "kindle") mine.left(); }
  page = now;
  document.body.dataset.page = page;
  for (const m of document.querySelectorAll("main")) m.hidden = m.id !== page;
  for (const a of document.querySelectorAll("header a:not(.name)")) if (a.hash === "#" + page) a.setAttribute("aria-current", "page"); else a.removeAttribute("aria-current");
  $("#copy").hidden = page !== "home" && page !== "kindle"; $("#copy").classList.remove("off");
  if (page === "home") { front.draw(); copy.show("home"); }
  if (page === "library") library.draw(); else library.redraw();
  if (page === "todos") plan.draw(on.habits !== "off");
  if (page === "notes") notes.draw(sub);
  if (page === "kindle") mine.draw(sub);
  if (page === "help") help.draw();
  if (held && !document.activeElement?.dataset?.f) document.querySelector(`[data-f="${CSS.escape(held)}"]`)?.focus({ preventScroll: true });
}
state.draw = draw;
state.turned = (was) => plan.turned(was);
state.out = () => { $("#app").hidden = true; $("#lost").hidden = true; $("#login").hidden = false; for (const d of document.querySelectorAll("dialog[open]")) d.close(); };

$("#login").onsubmit = async (e) => {
  e.preventDefault();
  $("#login .problem").textContent = "";
  try { await api("login", "POST", { password: $("#password").value }); $("#login").reset(); $("#login").hidden = true; await start(); } catch (x) { $("#login .problem").textContent = x.message; }
};
$("#lost button").onclick = async (e) => { e.target.disabled = true; await start(); e.target.disabled = false; };

// An article brought along by the bookmark button: into the box, and nothing is sent before you say so.
function brought() {
  if (!location.hash.startsWith("#send=")) return;
  let link = ""; try { link = decodeURIComponent(location.hash.slice(6)); } catch {}
  history.replaceState(null, "", "#home");
  if (/^https?:\/\//i.test(link)) { const box = $("#give-text"); box.value = link; box.dispatchEvent(new Event("input")); requestAnimationFrame(() => box.focus()); }
}
addEventListener("hashchange", () => { brought(); for (const d of document.querySelectorAll("dialog[open]")) d.close(); draw(); scrollTo(0, 0); });
for (const b of document.querySelectorAll("[data-close]")) b.onclick = () => b.closest("dialog").close();
matchMedia("(max-width: 56.24rem)").addEventListener("change", () => draw());

// The land here has the colours of the month, as on the homepage.
document.body.dataset.season = ["winter", "winter", "spring", "spring", "spring", "summer", "summer", "summer", "autumn", "autumn", "autumn", "winter"][new Date().getMonth()];
front.start(); library.start(); plan.start(); notes.start(); mine.start();
brought();
start();
