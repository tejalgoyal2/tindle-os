// Reads a calendar link (the .ics text that Google, Apple and Outlook give out) and lists what
// happens on each day of a window, in the owner's own time zone.
//
// `home` is that zone: a name, or { name, turns } with the times it changes as the owner's browser knows them. Countries
// change their minds about summer time, and the tables here can be years behind a browser that's kept up to date.

const DAY = 864e5;
const WEEK = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"];
const iso = (ms) => new Date(ms).toISOString().slice(0, 10);

const clocks = new Map();
// Minutes ahead of UTC at that moment.
const ahead = (turns, ms) => { let n = turns[0][1]; for (const [from, minutes] of turns) if (from * 1000 <= ms) n = minutes; return n; };
function wall(ms, zone) {
  if (typeof zone === "object") {
    const there = new Date(ms + ahead(zone.turns, ms) * 6e4).toISOString();
    return { day: there.slice(0, 10), time: there.slice(11, 16) };
  }
  if (!clocks.has(zone)) {
    clocks.set(zone, new Intl.DateTimeFormat("en-CA", { timeZone: zone, hourCycle: "h23",
      year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit" }));
  }
  const p = Object.fromEntries(clocks.get(zone).formatToParts(ms).map((x) => [x.type, x.value]));
  return { day: `${p.year}-${p.month}-${p.day}`, time: `${p.hour}:${p.minute}` };
}
// The moment when clocks in `zone` show this day and time.
function moment(day, time, zone) {
  const want = Date.parse(`${day}T${time}:00Z`);
  let ms = want;
  for (let i = 0; i < 2; i++) {
    const w = wall(ms, zone);
    ms += want - Date.parse(`${w.day}T${w.time}:00Z`);
  }
  return ms;
}
const known = (zone) => { try { wall(0, zone); return true; } catch { return false; } };

function when(line, home) {
  const m = line.value.match(/^(\d{4})(\d\d)(\d\d)(?:T(\d\d)(\d\d)\d\d(Z)?)?/);
  if (!m) return null;
  const day = `${m[1]}-${m[2]}-${m[3]}`;
  if (!m[4]) return { day, whole: true };
  const named = line.args.TZID, zone = m[6] ? "UTC" : named && named !== home.name && known(named) ? named : home;
  return { day, time: `${m[4]}:${m[5]}`, zone, ms: moment(day, `${m[4]}:${m[5]}`, zone) };
}

function events(text) {
  const out = [];
  let now = null, depth = 0;
  for (const raw of text.replace(/\r?\n[ \t]/g, "").split(/\r?\n/)) {
    if (raw === "BEGIN:VEVENT") { now = {}; depth = 0; continue; }
    if (!now) continue;
    if (raw === "END:VEVENT") { out.push(now); now = null; continue; }
    if (raw.startsWith("BEGIN:")) depth++;         // alarms inside an event have fields too
    else if (raw.startsWith("END:")) depth--;
    else if (!depth) {
      const m = raw.match(/^([A-Z-]+)((?:;[^:;="]+=(?:"[^"]*"|[^;:]*))*):(.*)$/);
      if (!m) continue;
      const args = {};
      for (const a of m[2].matchAll(/;([^=]+)=("?)([^";]*)\2/g)) args[a[1]] = a[3];
      (now[m[1]] ??= []).push({ args, value: m[3] });
    }
  }
  return out;
}

// Does a repeating event land on this day? Asked once per day, which keeps every rule readable.
function repeats(rule, startDay) {
  const start = new Date(startDay + "T00:00Z");
  const every = Math.max(1, Math.floor(Number(rule.INTERVAL)) || 1);
  const days = rule.BYDAY?.split(",").map((d) => ({ nth: parseInt(d) || 0, wd: WEEK.indexOf(d.slice(-2)) }));
  const dates = rule.BYMONTHDAY?.split(",").map(Number);
  const months = rule.BYMONTH?.split(",").map(Number);
  const places = rule.BYSETPOS?.split(",").map(Number).filter(Boolean);
  const monday = (t) => Math.floor((t / DAY + 3) / 7);
  return (ms) => {
    const d = new Date(ms), wd = d.getUTCDay(), date = d.getUTCDate();
    const length = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)).getUTCDate();
    const inMonth = (date = d.getUTCDate(), wd = d.getUTCDay()) => {
      if (dates) return dates.some((n) => (n < 0 ? length + n + 1 : n) === date);
      if (days) return days.some((x) => x.wd === wd && (!x.nth ||
        (x.nth > 0 ? Math.ceil(date / 7) === x.nth : Math.ceil((length - date + 1) / 7) === -x.nth)));
      return date === start.getUTCDate();
    };
    // "The last working day": the so-manieth of all the days of the month that would do.
    const chosen = () => {
      if (!inMonth()) return false;
      if (!places) return true;
      const all = Array.from({ length }, (_, i) => i + 1).filter((n) => inMonth(n, (((wd + n - date) % 7) + 7) % 7));
      return places.some((n) => all.at(n < 0 ? n : n - 1) === date);
    };
    const month = d.getUTCMonth() + 1;
    if (months && !months.includes(month)) return false;
    switch (rule.FREQ) {
      case "DAILY": return Math.round((ms - start) / DAY) % every === 0 && (!days || days.some((x) => x.wd === wd));
      case "WEEKLY": return (monday(ms) - monday(+start)) % every === 0 && (days ? days.some((x) => x.wd === wd) : wd === start.getUTCDay());
      case "MONTHLY": return ((d.getUTCFullYear() - start.getUTCFullYear()) * 12 + month - start.getUTCMonth() - 1) % every === 0 && chosen();
      case "YEARLY": return (d.getUTCFullYear() - start.getUTCFullYear()) % every === 0 && (months || month === start.getUTCMonth() + 1) && chosen();
    }
    return false;
  };
}

export function readCalendar(text, home, from, to) {
  if (!/BEGIN:VCALENDAR/.test(text)) throw new Error("not a calendar");
  if (typeof home === "object" && !home.turns?.length) home = known(home.name) ? home.name : "UTC";
  const list = events(text), out = [], moved = new Set();
  const id = (w) => (w.whole ? w.day : w.ms);
  for (const e of list) {
    const r = e["RECURRENCE-ID"] && when(e["RECURRENCE-ID"][0], home);
    if (r) moved.add(e.UID?.[0].value + "|" + id(r));
  }
  for (const e of list) try { // one odd event doesn't cost you the others
    const start = e.DTSTART && when(e.DTSTART[0], home);
    if (!start || e.STATUS?.[0].value === "CANCELLED") continue;
    const uid = e.UID?.[0].value ?? "";
    const text = (e.SUMMARY?.[0].value ?? "Busy").replace(/\\n/gi, " ").replace(/\\(.)/g, "$1").trim().slice(0, 200);
    const end = e.DTEND && when(e.DTEND[0], home);
    const span = start.whole && end?.whole ? Math.min(31, Math.max(1, Math.round((Date.parse(end.day) - Date.parse(start.day)) / DAY))) : 1;
    const long = !start.whole && end?.ms ? end.ms - start.ms : 0;
    const add = (day) => {
      if (start.whole) {
        for (let i = 0; i < span; i++) {
          const d = iso(Date.parse(day) + i * DAY);
          if (d >= from && d <= to) out.push({ uid, text, day: d });
        }
      } else {
        const w = wall(moment(day, start.time, start.zone), home);
        if (w.day >= from && w.day <= to) out.push({ uid, text, day: w.day, time: w.time });
        // A day or longer: it's on every day it lasts.
        if (long >= DAY) {
          const last = wall(moment(day, start.time, start.zone) + Math.min(31 * DAY, long) - 6e4, home).day;
          for (let d = iso(Date.parse(w.day) + DAY); d <= last; d = iso(Date.parse(d) + DAY)) if (d >= from && d <= to) out.push({ uid, text, day: d });
        }
      }
    };
    if (!e.RRULE || e["RECURRENCE-ID"]) { add(start.day); continue; }
    const rule = Object.fromEntries(e.RRULE[0].value.split(";").map((p) => p.split("=")));
    const until = rule.UNTIL && when({ value: rule.UNTIL, args: {} }, home);
    const skip = new Set((e.EXDATE ?? []).flatMap((l) => l.value.split(",").map((value) => when({ args: l.args, value }, home))).filter(Boolean).map(id));
    const hits = repeats(rule, start.day);
    let left = rule.COUNT ? Number(rule.COUNT) : Infinity;
    const last = Date.parse(to) + DAY;
    for (let ms = Date.parse(start.day), n = 0; ms <= last && left > 0 && n < 20000; ms += DAY, n++) {
      if (!hits(ms)) continue;
      const day = iso(ms);
      const at = start.whole ? day : moment(day, start.time, start.zone);
      if (until && (until.whole ? day > until.day : at > until.ms)) break;
      left--;
      if (!skip.has(at) && !moved.has(uid + "|" + at) && day >= iso(Date.parse(from) - 32 * DAY)) add(day);
    }
  } catch { continue; }
  return out;
}
