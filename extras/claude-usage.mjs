#!/usr/bin/env node
// Counts how much you use Claude Code on this Mac and tells your own Tindle website, so the Kindle
// can show it. Numbers and model names only: no text, file paths or project names leave the Mac.
//
//   node claude-usage.mjs connect <site address> <CODE>   pair, send once, then every half hour
//   node claude-usage.mjs send | status | remove
//   node claude-usage.mjs line                            for Claude Code's status line
import { execFileSync } from "node:child_process";
import { createReadStream, realpathSync } from "node:fs";
import { chmod, copyFile, mkdir, readdir, readFile, rename, rm, stat, writeFile } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";

const LABEL = "com.tindle.usage";
const home = homedir();
const DIR = join(home, ".config", "tindle");
const CONFIG = join(DIR, "usage.json"), LIMITS = join(DIR, "limits.json"), COPY = join(DIR, "claude-usage.mjs");
const AGENT = join(home, "Library", "LaunchAgents", LABEL + ".plist");
const LOGS = join(home, ".claude", "projects");
const DAYS = 14;

const read = async (file) => { try { return JSON.parse(await readFile(file, "utf8")); } catch { return null; } };
// Written whole and then moved into place, readable by you alone.
async function keep(file, data) {
  await mkdir(DIR, { recursive: true, mode: 0o700 });
  const part = `${file}.${process.pid}`;
  await writeFile(part, JSON.stringify(data), { mode: 0o600 });
  await chmod(part, 0o600);
  await rename(part, file);
}

const local = (date) => `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;

async function* logs(dir) {
  let all = [];
  try { all = await readdir(dir, { withFileTypes: true }); } catch { return; }
  for (const e of all) {
    const at = join(dir, e.name);
    if (e.isDirectory()) yield* logs(at);
    else if (e.isFile() && e.name.endsWith(".jsonl")) yield at;
  }
}

// One entry for each answer. An answer is written several times while it streams, so the largest
// writing of it counts. Cache reads are NOT counted: they are the same words read again, many times
// over, and would drown everything else.
async function answers() {
  const found = new Map(), since = Date.now() - 15 * 864e5;
  for await (const file of logs(LOGS)) {
    try {
      if ((await stat(file)).mtimeMs < since) continue;
      for await (const line of createInterface({ input: createReadStream(file), crlfDelay: Infinity })) {
        if (!line.includes('"usage"')) continue;
        let row;
        try { row = JSON.parse(line); } catch { continue; }
        const m = row?.message, u = m?.usage, when = new Date(row?.timestamp);
        if (row.type !== "assistant" || !u || !m.id || Number.isNaN(when.getTime())) continue;
        const tokens = (u.input_tokens || 0) + (u.cache_creation_input_tokens || 0) + (u.output_tokens || 0);
        const id = `${m.id} ${row.requestId ?? ""}`, was = found.get(id);
        if (!was || tokens > was.tokens) found.set(id, { tokens, day: local(when), model: String(m.model ?? "") });
      }
    } catch { /* a file that vanished or can't be read is left out */ }
  }
  return found.values();
}

export async function count(now = new Date()) {
  const days = new Map(), models = new Map();
  for (let i = DAYS - 1; i >= 0; i--) days.set(local(new Date(now.getFullYear(), now.getMonth(), now.getDate() - i)), 0);
  const today = { tokens: 0, messages: 0 }, day = local(now);
  for (const a of await answers()) {
    if (!days.has(a.day) || !a.tokens) continue;
    days.set(a.day, days.get(a.day) + a.tokens);
    if (/^claude[\w.\[\]-]*$/.test(a.model)) models.set(a.model.slice(0, 60), (models.get(a.model) ?? 0) + a.tokens);
    if (a.day === day) { today.tokens += a.tokens; today.messages++; }
  }
  return {
    days: [...days].map(([day, tokens]) => ({ day, tokens })),
    today,
    models: [...models].sort((a, b) => b[1] - a[1]).slice(0, 6).map(([name, tokens]) => ({ name, tokens })),
  };
}

// A limit is only worth sending while its window is still running.
export async function fresh() {
  const kept = (await read(LIMITS)) ?? {}, now = Date.now() / 1000;
  return Object.fromEntries(["five", "week"].filter((k) => kept[k]?.resets > now).map((k) => [k, { used: kept[k].used, resets: kept[k].resets }]));
}

const numbers = async () => ({ ...(await fresh()), ...(await count()) });

export function address(typed) {
  const u = new URL(/^https?:\/\//i.test(typed) ? typed : "https://" + typed);
  if (u.protocol !== "https:" && !["localhost", "127.0.0.1"].includes(u.hostname)) throw new Error("The site address has to start with https.");
  return u.origin;
}

async function talk(url, method, body, headers = {}) {
  let r;
  try {
    r = await fetch(url, { method, body: JSON.stringify(body), headers: { "content-type": "application/json", ...headers }, redirect: "error", signal: AbortSignal.timeout(20000) });
  } catch { throw new Error("Couldn't reach your website."); }
  const data = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(r.status === 401 ? "This Mac isn't connected any more. Connect it again from your website." : data.error ?? `Your website said ${r.status}.`);
  return data;
}

async function send() {
  const config = await read(CONFIG);
  if (!config) throw new Error("Not connected yet. Use: connect <site address> <CODE>");
  await talk(config.site + "/api/usage", "PUT", await numbers(), { authorization: "Bearer " + config.key });
}

const xml = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
// Homebrew's node lives in a folder named after its version; the link to it survives an upgrade.
function node() {
  const real = (p) => { try { return realpathSync(p); } catch { return null; } };
  return ["/opt/homebrew/bin/node", "/usr/local/bin/node"].find((p) => real(p) === real(process.execPath)) ?? process.execPath;
}
export const plist = (runner, script) => `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>${LABEL}</string>
  <key>ProgramArguments</key><array><string>${xml(runner)}</string><string>${xml(script)}</string><string>send</string></array>
  <key>StartInterval</key><integer>1800</integer>
  <key>RunAtLoad</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>LowPriorityIO</key><true/>
  <key>Nice</key><integer>10</integer>
</dict></plist>
`;

const launchctl = (...args) => execFileSync("/bin/launchctl", args, { stdio: "ignore" });
const unload = () => { try { launchctl("bootout", `gui/${process.getuid()}/${LABEL}`); } catch { /* wasn't loaded */ } };

async function connect(typed, code) {
  if (!typed || !code) throw new Error("Use: connect <site address> <CODE>");
  const site = address(typed);
  const got = await talk(site + "/api/pair", "POST", { code: code.trim().toUpperCase(), for: "usage" });
  if (got.for !== "usage" || !got.key) throw new Error("That code is for something else.");
  await keep(CONFIG, { site, key: got.key });
  // The job runs a copy kept here: macOS doesn't let background jobs read Desktop or Downloads.
  await copyFile(fileURLToPath(import.meta.url), COPY);
  await send();
  console.log("Connected and sent.");
  if (process.platform !== "darwin") return console.log("Run send now and then: the timer is only set up on a Mac.");
  await mkdir(join(home, "Library", "LaunchAgents"), { recursive: true });
  await writeFile(AGENT, plist(node(), COPY));
  unload();
  launchctl("bootstrap", `gui/${process.getuid()}`, AGENT);
  console.log("It will send every half hour.");
}

async function remove() {
  if (process.platform === "darwin") unload();
  for (const file of [AGENT, CONFIG, LIMITS, COPY]) await rm(file, { force: true });
  console.log("Removed from this Mac. To forget the numbers, disconnect it on your website too.");
}

async function status() {
  const config = await read(CONFIG), all = await numbers();
  console.log(config ? `Connected to ${config.site}` : "Not connected.");
  console.log("Tokens are input, cache writing and output. Cache reads are not counted.");
  console.log("This is all that would be sent:");
  console.log(JSON.stringify(all, null, 1));
}

// Claude Code hands its status line a JSON on stdin; the limits are only ever said there.
export async function line(text) {
  let said = null;
  try { said = JSON.parse(text); } catch { /* still print a line */ }
  const was = (await read(LIMITS)) ?? {}, next = { ...was };
  for (const [k, from] of [["five", "five_hour"], ["week", "seven_day"]]) {
    const w = said?.rate_limits?.[from], used = w?.used_percentage;
    const resets = typeof w?.resets_at === "string" ? Math.floor(Date.parse(w.resets_at) / 1000) : w?.resets_at;
    if (Number.isFinite(used) && Number.isFinite(resets)) next[k] = { used, resets };
  }
  if (JSON.stringify(next) !== JSON.stringify(was)) await keep(LIMITS, next).catch(() => {});
  const now = await fresh(), parts = [["5 hours", now.five], ["week", now.week]].filter(([, w]) => w).map(([name, w]) => `${name} ${Math.round(w.used)}%`);
  return parts.length ? "Used: " + parts.join(", ") : "Claude";
}

async function stdin() {
  let text = "";
  for await (const piece of process.stdin) if ((text += piece).length > 1e6) break;
  return text;
}

const COMMANDS = { connect, send, status, remove, line: async () => console.log(await line(await stdin())) };
const run = () => { try { return realpathSync(process.argv[1]) === fileURLToPath(import.meta.url); } catch { return false; } };
if (run()) {
  const [what, ...rest] = process.argv.slice(2);
  if (!Object.hasOwn(COMMANDS, what)) { console.log("Use: connect <site address> <CODE> | send | status | line | remove"); process.exitCode = 1; }
  else await COMMANDS[what](...rest).catch((e) => { console.error(e.message); process.exitCode = 1; });
}
