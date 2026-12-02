// SPDX-License-Identifier: MIT
//
// The data of the page as Tcl text for the app, and the checks of the
// settings. No function here reads the page or the network, so the tests
// of tests/web/ run them in node.
//
// The settings of the project come from main of the data. A key that main
// does not have comes from the element #home of the page (home), and last
// from the defaults. Each one is checked:
//   title  the heading, plain text, at most 60 characters
//   repos  a short name of the data -> "owner/name" on GitHub
//   tz     an IANA time zone for each time, such as "Europe/Berlin". The
//          default is the zone of place.
//   place  {name, lat, lon, tz}: the place of the sun and the weather. The
//          default is Washington, DC, in America/New_York.
//   seats  a label for each seat of the floor: L (the coordinator), M, W
// The text of the data is always plain text in the app: tq quotes each
// value as one Tcl word, so no value of the data runs as code.
import { sunAt, moonPhase } from "./sun.mjs";

export const PLACE0 = { name: "Washington, DC", lat: 38.9072, lon: -77.0369, tz: "America/New_York" };
// The settings of now: the zone, the place, and the checked repos.
export const cfg = { TZ: PLACE0.tz, PLACE: PLACE0, REPOS: new Map() };

export const zoneOK = z => { try { new Intl.DateTimeFormat("en-US", { timeZone: z }); return true; } catch (_) { return false; } };
export const plainText = (x, n) => typeof x === "string" ? x.replace(/[\u0000-\u001f\u007f<>]/g, " ").replace(/\s+/g, " ").trim().slice(0, n) : "";
// The repos: at most 12 entries; a short name of [a-z0-9_-], and an owner and a
// name of [A-Za-z0-9_.-] with no leading dot. Each other entry is ignored.
const SHORT = /^[a-z0-9_-]{1,40}$/, PART = /^(?!\.)[A-Za-z0-9_.-]{1,100}$/;
export function reposOf(r) {
  const out = new Map();
  if (!r || typeof r !== "object" || Array.isArray(r)) return out;
  for (const [k, v] of Object.entries(r)) {
    if (out.size >= 12) break;
    if (!SHORT.test(k) || typeof v !== "string") continue;
    const p = v.split("/");
    if (p.length !== 2 || !PART.test(p[0]) || !PART.test(p[1])) continue;
    out.set(k, [p[0], p[1]]);
  }
  return out;
}
// The place needs a number for lat and lon. Its zone, when it has none, is
// the zone of the browser.
export function placeOf(p) {
  if (!p || typeof p !== "object" || Array.isArray(p)) return PLACE0;
  const num = (x, lim) => typeof x === "number" && Number.isFinite(x) && Math.abs(x) <= lim;
  if (!num(p.lat, 90) || !num(p.lon, 180)) return PLACE0;
  const tz = typeof p.tz === "string" && p.tz.length <= 64 && zoneOK(p.tz) ? p.tz : Intl.DateTimeFormat().resolvedOptions().timeZone;
  return { name: plainText(p.name, 40), lat: p.lat, lon: p.lon, tz };
}
// The settings from main m, with home for the keys that m does not have.
export function settings(m, home) {
  const pick = k => Object.hasOwn(m, k) ? m[k] : home[k];
  cfg.REPOS = reposOf(pick("repos"));
  cfg.PLACE = placeOf(pick("place"));
  const tz = pick("tz");
  cfg.TZ = typeof tz === "string" && tz.length <= 64 && zoneOK(tz) ? tz : cfg.PLACE.tz;
}
// The short name of the zone at a time: "ET" or "CT" when Intl has a short
// generic name, else the short name, such as "GMT+1".
export function tzLabel(d) {
  const part = style => { try { return new Intl.DateTimeFormat("en-US", { timeZone: cfg.TZ, timeZoneName: style }).formatToParts(d).find(p => p.type === "timeZoneName").value; } catch (_) { return ""; } };
  const g = part("shortGeneric");
  return (/^[A-Z]{1,4}$/.test(g) ? g : part("short")).replace(/[^A-Za-z0-9+:-]/g, "");
}
// The text of the data as a Tcl word: a quoted string, or a list.
export const tq = s => '"' + String(s == null ? "" : s).replace(/[\u202f\u00a0\u2028\u2029]/g, " ").replace(/[\\\[\]$"{}]/g, m => "\\" + m) + '"';
export const tl = a => "[list " + a.join(" ") + "]";
export const strip = s => String(s == null ? "" : s).replace(/<(?!\/?code>)[^>]*>/g, "");
export const arr0 = x => Array.isArray(x) ? x : [];
export const obj = x => x && typeof x === "object" && !Array.isArray(x) ? x : {};
// Builds the Tcl text of each entry of a list. A bad entry is skipped with
// a debug line, so one bad document never stops the page.
export const each = (list, fn, what) => arr0(list).flatMap(x => {
  if (!x || typeof x !== "object" || Array.isArray(x)) { console.debug(what + ": an entry that is not an object is skipped"); return []; }
  try { return [fn(x)]; } catch (e) { console.debug(what + ": an entry is skipped", e && e.message); return []; }
});
export const fmtTime = d => d.toLocaleTimeString("en-US", { hour: "numeric", minute: "2-digit", hour12: true, timeZone: cfg.TZ }).toLowerCase().replace(/\s+/g, " ");
// A short time for the shift bar: "8 pm", "midnight", "7:30 pm".
export const shortTime = d => { const t = fmtTime(d); return t === "12:00 am" ? "midnight" : t === "12:00 pm" ? "noon" : t.replace(":00", ""); };
export const fmtDay = d => d.toLocaleDateString("en-US", { weekday: "long", month: "long", day: "numeric", timeZone: cfg.TZ });
export const epoch = s => { const t = Date.parse(s); return Number.isFinite(t) ? Math.floor(t / 1000) : 0; };

// The sky for Tcl at a time: the sun (elevation, azimuth, rise, noon, set),
// the moon (its phase; it is drawn every night, so moon_up is 1 at night),
// and the name of the place.
export function skyTcl(ms) {
  const s = sunAt(ms, cfg.PLACE.lat, cfg.PLACE.lon), ph = moonPhase(ms);
  const lab = t => "{" + fmtTime(new Date(t)).replace(/[^0-9a-z: ]/g, "") + "}";
  const sec = t => Math.floor(t / 1000);
  return "[dict create elev " + s.elev.toFixed(2) + " az " + s.az.toFixed(2) + " rise_s " + sec(s.rise) + " noon_s " + sec(s.noon) + " set_s " + sec(s.set) +
    " rise_et " + lab(s.rise) + " set_et " + lab(s.set) + " moon_phase " + ph.toFixed(3) + " moon_up " + (s.elev < -6 ? 1 : 0) + " place " + tq(cfg.PLACE.name) + "]";
}
// The part of the day for the music: day, dusk, or night, from the sun.
export function partOfDay(ms) {
  const e = sunAt(ms, cfg.PLACE.lat, cfg.PLACE.lon).elev;
  return e > 6 ? "day" : e > -8 ? "dusk" : "night";
}

// The tokens of each seat as a Tcl dict: context (the part of the context
// window in use, 0 to 1), limit, used, out_today, and at_et. Without a
// number context, a seat with used and limit gets used / limit. A seat
// with neither has no entry, so it shows no gauge.
export function tokensTcl(t) {
  const nat = x => typeof x === "number" && Number.isFinite(x) && x >= 0 && x < 1e13 ? Math.floor(x) : "";
  const out = [];
  for (const k of ["L", "M", "W"]) {
    const s = obj(obj(t)[k]);
    let ctx = typeof s.context === "number" && Number.isFinite(s.context) && s.context >= 0 ? s.context : NaN;
    if (Number.isNaN(ctx) && nat(s.used) !== "" && nat(s.limit) > 0) ctx = s.used / s.limit;
    if (Number.isNaN(ctx)) continue;
    const at = epoch(s.at);
    out.push(k + " [dict create context " + Math.min(1, Math.round(ctx * 1000) / 1000) + " limit " + tq(nat(s.limit)) + " used " + tq(nat(s.used)) + " out_today " + tq(nat(s.out_today)) + " at_et " + tq(at ? fmtTime(new Date(at * 1000)) : "") + "]");
  }
  return "[dict create " + out.join(" ") + "]";
}

// The gates of the floor as a Tcl list, 4 at most: id (1 to 40 of
// A-Z a-z 0-9 _ . -; else "g" and the place in the list), label (plain
// text, 16 characters; else the id), lamp (green, amber, red, or empty),
// note, since_s (the start of the run), done and total (the checks of the
// run, whole numbers, done at most total), and failed (the name of a
// failed check, plain text, 40 characters). An entry that is not an
// object is skipped, and does not count in the 4.
export function gatesTcl(list) {
  const nat = x => typeof x === "number" && Number.isInteger(x) && x >= 0 && x <= 1e6 ? x : "";
  const ok = arr0(list).filter(g => g && typeof g === "object" && !Array.isArray(g)).slice(0, 4);
  return tl(each(ok, g => {
    const i = ok.indexOf(g);
    const id = typeof g.id === "string" && /^[A-Za-z0-9_.-]{1,40}$/.test(g.id) ? g.id : "g" + i;
    const ck = obj(g.checks), total = nat(ck.total), done = nat(ck.done);
    return "[dict create id " + tq(id) + " label " + tq(plainText(g.label, 16) || id) + " lamp " + (["green", "amber", "red"].includes(g.lamp) ? g.lamp : "{}") + " note " + tq(strip(g.note)) +
      " since_s " + epoch(g.since) + " done " + tq(done !== "" && total !== "" ? Math.min(done, total) : done) + " total " + tq(total) + " failed " + tq(plainText(g.failed, 40)) + "]";
  }, "a gate"));
}

// The floor (the document state/floor) as a Tcl dict at the time now. A
// missing document gives an empty floor. snapLabel: the time of a
// snapshot, or "". opts.tokens false leaves out the key tokens (the
// shared floor of an owner who keeps the token data private).
// The numbers of the day of a floor (the key counts) as a Tcl dict: only
// the keys that are whole numbers from 0, and the merges of each repo of
// the setting repos. The app falls back to the lists for a missing key.
export function countsTcl(c) {
  const o = obj(c), n = v => Number.isInteger(v) && v >= 0 && v < 1e7;
  const parts = ["merged", "issues_open", "issues_closed"].filter(k => n(o[k])).map(k => k + " " + o[k]);
  const by = obj(o.merged_by_repo);
  const rs = [...cfg.REPOS.keys()].filter(r => n(by[r])).map(r => r + " " + by[r]);
  if (rs.length) parts.push("merged_by_repo [dict create " + rs.join(" ") + "]");
  return "[dict create " + parts.join(" ") + "]";
}

// The burn-down of the day (the key burn) as a Tcl dict: the times of the
// shift in seconds and as words, at most 400 samples with whole numbers
// from 0, and at most 40 candidates (open issues with no PR). No key
// burn, or no good shift: an empty dict, and the wall shows no chart.
export function burnTcl(b) {
  const o = obj(b), st = epoch(o.start), we = epoch(o.work_end), qe = epoch(o.qa_end);
  if (!st || !we || !qe) return "[dict create]";
  const n = v => Number.isInteger(v) && v >= 0 && v < 1e7;
  const samples = arr0(o.samples).slice(-400).flatMap(s => {
    const x = obj(s), t = epoch(x.t);
    return t && n(x.open) && n(x.closed) ? ["[dict create t " + t + " open " + x.open + " closed " + x.closed + " merged " + (n(x.merged) ? x.merged : 0) + "]"] : [];
  });
  const cand = each(arr0(o.candidates).slice(0, 40), p => "[dict create repo " + tq(p.repo) + " n " + tq(p.n) + " t " + tq(strip(p.t)) + "]", "a candidate of the burn-down");
  const w = s => tq(shortTime(new Date(s * 1000)));
  // The forecast in hours: the sum of the estimates of the open issues,
  // the correction factor, and the sessions that work.
  const fa = typeof o.factor === "number" && o.factor >= 0.05 && o.factor <= 20 ? " factor " + String(Math.round(o.factor * 100) / 100) : "";
  const se = Number.isInteger(o.seats) && o.seats >= 1 && o.seats <= 20 ? " seats " + o.seats : "";
  const ne = arr0(o.no_estimate).filter(p => p && typeof p === "object");
  const nel = " no_estimate [dict create count " + ne.length + " list " + tl(each(ne.slice(0, 8), p => "[dict create repo " + tq(p.repo) + " n " + tq(p.n) + "]", "an issue with no estimate")) + "]";
  const hrs = Number.isInteger(o.open_min) && o.open_min >= 0 && o.open_min <= 1e6 ? " open_min " + o.open_min + fa + se + nel : "";
  return "[dict create start_s " + st + " work_end_s " + we + " qa_end_s " + qe + " start_et " + w(st) + " work_end_et " + w(we) + " qa_end_et " + w(qe) + " samples " + tl(samples) + " candidates " + tl(cand) + hrs + "]";
}

// A count of minutes as Tcl: a whole number from 1 to 100000, else {}.
const mins = v => Number.isInteger(v) && v > 0 && v <= 100000 ? String(v) : "{}";

export function floorTcl(doc, now, snapLabel, opts = {}) {
  const f = obj(doc);
  const lamps = obj(f.lamps), sh = obj(f.shift);
  const we = epoch(sh.work_end), qe = epoch(sh.qa_end);
  const prs = each(f.prs, p => "[dict create repo " + tq(p.repo) + " n " + tq(p.n) + " who " + tq(p.who) + " stage " + tq(p.stage) + " gate " + tq(typeof p.gate === "string" ? p.gate.slice(0, 40) : "") + " t " + tq(strip(p.t)) + " since_s " + epoch(p.since) + " note " + tq(strip(p.note)) + " est_min " + mins(p.est_min) + " actual_min " + mins(p.actual_min) + "]", "a PR of the floor");
  const issues = each(f.issues, p => "[dict create repo " + tq(p.repo) + " n " + tq(p.n) + " t " + tq(strip(p.t)) + "]", "an issue of the floor");
  const notes = obj(f.lamp_notes), ms = obj(f.milestones);
  // The item in work of each session (the floor bubbles prefer ::QUEUE).
  // An item is a text, or an object { t, repo, n } that names its issue or PR.
  const wk = obj(f.work);
  const wt = x => x && typeof x === "object" && !Array.isArray(x) ? x.t : x;
  const wr = x => x && typeof x === "object" && !Array.isArray(x) && typeof x.repo === "string" && Number.isInteger(x.n) && x.n > 0 ? "[dict create repo " + tq(x.repo.slice(0, 40)) + " n " + x.n + "]" : "{}";
  const work = "[dict create W " + tq(strip(wt(wk.W))) + " M " + tq(strip(wt(wk.M))) + " L " + tq(strip(wt(wk.L))) + "]";
  const workref = "[dict create W " + wr(wk.W) + " M " + wr(wk.M) + " L " + wr(wk.L) + "]";
  // The estimate of the work of now and its start: { est_min, start }.
  const we1 = x => x && typeof x === "object" && !Array.isArray(x) && mins(x.est_min) !== "{}" ? "[dict create est_min " + mins(x.est_min) + " start_s " + epoch(x.start) + "]" : "{}";
  const workest = "[dict create W " + we1(wk.W) + " M " + we1(wk.M) + " L " + we1(wk.L) + "]";
  // The helpers of a seat (build agents of its session): { t, repo, n }, at most 3.
  const hl = x => x && typeof x === "object" && !Array.isArray(x) ? tl(arr0(x.helpers).filter(h => h && typeof h === "object" && !Array.isArray(h)).slice(0, 3).map(h => "[dict create t " + tq(strip(typeof h.t === "string" ? h.t : "")) + " repo " + tq(typeof h.repo === "string" ? h.repo.slice(0, 40) : "") + " n " + (Number.isInteger(h.n) && h.n > 0 ? h.n : "{}") + "]")) : "{}";
  const helpers = "[dict create W " + hl(wk.W) + " M " + hl(wk.M) + " L " + hl(wk.L) + "]";
  // The status of each session: work, qa, or off. Anything else is work.
  const stv = x => (x === "qa" || x === "off") ? x : "work";
  const stt = obj(f.status);
  const status = "[dict create W " + stv(stt.W) + " M " + stv(stt.M) + " L " + stv(stt.L) + "]";
  // The weather that the coordinator writes. No weather service is called.
  const wx = obj(f.weather);
  const wkinds = ["clear", "clouds", "rain", "snow", "fog", "storm"];
  const wnum = (x, lo, hi) => (typeof x === "number" && Number.isFinite(x) && x >= lo && x <= hi) ? String(Math.round(x * 100) / 100) : "";
  const wat = epoch(wx.at);
  const weather = Object.keys(wx).length === 0 ? "[dict create]" : "[dict create kind " + (wkinds.includes(wx.kind) ? wx.kind : "clear") + " text " + tq(strip(wx.text)) + " cloud " + tq(wnum(wx.cloud, 0, 1)) +
    " temp_f " + tq(wnum(wx.temp_f, -80, 140)) + " wind_mph " + tq(wnum(wx.wind_mph, 0, 200)) + " wind_dir " + tq(wnum(wx.wind_dir, 0, 360)) +
    " at_et " + tq(wat ? fmtTime(new Date(wat * 1000)) : "") + " place " + tq(strip(wx.place) || cfg.PLACE.name) + "]";
  const msl = [...cfg.REPOS.keys()].filter(r => Number.isInteger(ms[r]) && ms[r] > 0 && ms[r] < 1e6).map(r => r + " " + ms[r]).join(" ");
  // The custom rows of the flip board: a label and a value, plain text, clipped.
  const board = each(arr0(f.board).slice(0, 6), b => "[dict create label " + tq(plainText(typeof b.label === "string" ? b.label : "", 14)) + " value " + tq(plainText(typeof b.value === "string" || typeof b.value === "number" ? String(b.value) : "", 30)) + "]", "a board row");
  // The talk of the sessions: messages and files, newest first.
  const talk = each(arr0(f.talk).slice(0, 20), x => "[dict create from " + tq(x.from) + " to " + tq(x.to) + " text " + tq(strip(x.text)) + " at_et " + tq(x.at ? fmtTime(new Date(x.at)) : "") + " at_s " + epoch(x.at) + " kind " + tq(x.kind === "file" ? "file" : "msg") + "]", "a talk entry");
  return "[dict create prs " + tl(prs) + " gates " + gatesTcl(f.gates) + " dock " + tq(Math.max(0, Math.floor(Number(f.dock) || 0))) + " counts " + countsTcl(f.counts) + " burn " + burnTcl(f.burn) + " lamps [dict create gate " + tq(lamps.gate) + " ci " + tq(lamps.ci) + "] lamp_notes [dict create gate " + tq(strip(notes.gate)) + " ci " + tq(strip(notes.ci)) + "] tokens " + (opts.tokens === false ? "[dict create]" : tokensTcl(f.tokens)) + " milestones [dict create " + msl + "] issues " + tl(issues) + " talk " + tl(talk) + " board " + tl(board) + " work " + work + " workref " + workref + " workest " + workest + " helpers " + helpers + " status " + status + " sky " + skyTcl(now.getTime()) + " weather " + weather + " snapshot " + tq(snapLabel) + " release " + tq(f.release) + " release_state " + (["idle", "building", "publishing", "released"].includes(f.release_state) ? f.release_state : "{}") +
    " shift [dict create work_end " + tq(sh.work_end) + " qa_end " + tq(sh.qa_end) + " work_end_s " + we + " qa_end_s " + qe + " work_end_et " + tq(we ? shortTime(new Date(we * 1000)) : "") + " qa_end_et " + tq(qe ? shortTime(new Date(qe * 1000)) : "") + "]" +
    " updated_s " + epoch(f.updated) + " now " + Math.floor(now.getTime() / 1000) + " now_et " + tq(fmtTime(now)) + "]";
}

// The data S of a source that gives the floor only (the public data of a
// GitHub branch): an empty main and no other document. null with no floor.
export function floorState(d) {
  const f = d && d.floor;
  if (!f || typeof f !== "object" || Array.isArray(f)) return null;
  return { main: {}, floor: f, plan: [], river: [], questions: [], inbox: [] };
}

// The floor document of the shared floor: null when it is not an object,
// and with no key tokens when the page keeps the token numbers off.
export function shareFloor(f, showTokens) {
  if (!f || typeof f !== "object" || Array.isArray(f)) return null;
  if (showTokens) return f;
  const { tokens, ...rest } = f;
  return rest;
}

// The documents of one object in the shape of data.json (main, plan,
// floor, river, questions, inbox) as the fields of the state S of the
// full page. A list keeps only its objects; a river document with
// "entries" gives each entry. null when main is not an object.
export function stateOf(d) {
  if (!d || typeof d !== "object" || !d.main || typeof d.main !== "object" || Array.isArray(d.main)) return null;
  const list = x => arr0(x).filter(e => e && typeof e === "object" && !Array.isArray(e));
  return {
    main: d.main,
    floor: d.floor && typeof d.floor === "object" && !Array.isArray(d.floor) ? d.floor : null,
    plan: list(Array.isArray(d.plan) ? d.plan : d.plan && d.plan.items),
    river: list(d.river).flatMap(x => Array.isArray(x.entries) ? list(x.entries) : [x]),
    questions: list(d.questions),
    inbox: list(d.inbox),
  };
}

// The whole data S of the full page as a Tcl script: the settings, the
// time stamp, the queue, the themes, the plan, the river, the questions,
// the inbox, and the floor. ctx: home (the element #home), homeTitle (the
// <title> of the page), store (1 when a store saves answers), and
// roText (the words of a read-only page about where answers work; "" for
// the default). The result: { tcl, title }.
export function mainTcl(S, ctx) {
  const m = obj(S.main);
  settings(m, ctx.home);
  const hour = d => d.toLocaleTimeString("en-US", { hour: "numeric", hour12: true, timeZone: cfg.TZ }).toLowerCase();
  const up0 = new Date(m.updated || Date.now()), up = Number.isFinite(up0.getTime()) ? up0 : new Date(Date.now());
  const now = new Date(Date.now());
  const river = each([...arr0(S.river)].sort((a, b) => (String(a && a.t) < String(b && b.t) ? 1 : -1)), e => { const d = new Date(e.t); return "[dict create time " + tq(fmtTime(d)) + " day " + tq(fmtDay(d)) + " hour " + tq(hour(d)) + " kind " + tq(e.k) + " refs " + tl(arr0(e.r).map(x => tq(x))) + " head " + tq(strip(e.h)) + " body " + tl(arr0(e.b).map(p => tq(strip(p)))) + "]"; }, "a river entry");
  const order = { now: 0, next: 1, week: 2, later: 3, done: 4 };
  const plan = each([...arr0(S.plan)].sort((a, b) => ((order[a && a.s] ?? 9) - (order[b && b.s] ?? 9)) || ((Number(a && a.o) || 0) - (Number(b && b.o) || 0))), p => "[dict create th " + tq(p.th) + " s " + tq(p.s) + " d " + tq(p.d) + " who " + tq(p.who) + " t " + tq(strip(p.t)) + "]", "a plan item");
  const qs = each([...arr0(S.questions)].sort((a, b) => (String(a && a.at) < String(b && b.at) ? 1 : -1)), q => "[dict create id " + tq(q.id) + " from " + tq(q.from) + " time " + tq(fmtTime(new Date(q.at))) + " text " + tq(strip(q.text)) + " options " + tl(arr0(q.options).map(o => tq(o))) + " answer " + tq(q.answer || "") + "]", "a question");
  const inbox = each([...arr0(S.inbox)].sort((a, b) => (String(a && a.at) < String(b && b.at) ? 1 : -1)), x => "[dict create time " + tq(fmtTime(new Date(x.at))) + " from " + tq(x.from || "you") + " text " + tq(x.text) + " reply " + tq(x.reply || "") + "]", "an inbox entry");
  const queue = "[dict create " + Object.entries(obj(m.queue)).map(([who, items]) => tq(who) + " " + tl(arr0(items).filter(it => it && typeof it === "object").map(it => tl([tq(it.s), tq(strip(it.t))])))).join(" ") + "]";
  // The settings for the app: the title, the repos, the zone, the seats, and
  // read-only (1 with no store: no answer and no message can be saved).
  const seats = obj(Object.hasOwn(m, "seats") ? m.seats : ctx.home.seats);
  const seat = ["L", "M", "W"].filter(k => plainText(seats[k], 24)).map(k => k + " " + tq(plainText(seats[k], 24))).join(" ");
  const title = plainText(Object.hasOwn(m, "title") ? m.title : ctx.home.title, 60) || (ctx.store ? plainText(ctx.homeTitle, 60) : "") || "Hangar Floor";
  const project = "set ::TITLE " + tq(title) + "\nset ::REPOS " + tl([...cfg.REPOS.keys()].map(tq)) + "\nset ::TZLABEL " + tq(tzLabel(now)) + "\nset ::SEATS [dict create " + seat + "]\nset ::READONLY " + (ctx.store ? 0 : 1) + "\nset ::ROTEXT " + tq(plainText(ctx.roText || "", 200)) + "\n";
  const tcl = project + "set ::UPDATED " + tq((fmtDay(up) + ", " + fmtTime(up) + " " + tzLabel(up)).trim()) + "\nset ::NOW [dict create test " + tl(arr0(m.test).map(x => tq(strip(x)))) + "]\nset ::QUEUE " + queue + "\nset ::THEMES " + tl(arr0(m.themes).map(x => tq(x))) + "\nset ::PLAN " + tl(plan) + "\nset ::RIVER " + tl(river) + "\nset ::QUESTIONS " + tl(qs) + "\nset ::INBOX " + tl(inbox) + "\nset ::FLOOR " + floorTcl(S.floor, now, "") + "\n";
  return { tcl, title };
}

// The addresses that the floor can open: a pull request, an issue, or a
// milestone of one of the repos. The app sends only the parts, and the
// address comes only from the checked parts of the repos.
export function floorURL(req) {
  const kinds = { pr: "pull", issue: "issues", milestone: "milestone" };
  const n = Number(req.n);
  if (!Object.hasOwn(kinds, req.kind) || typeof req.repo !== "string" || !cfg.REPOS.has(req.repo) || !Number.isInteger(n) || n <= 0 || n >= 1000000 || String(req.n) !== String(n)) return "";
  const [owner, name] = cfg.REPOS.get(req.repo);
  return "https://github.com/" + encodeURIComponent(owner) + "/" + encodeURIComponent(name) + "/" + kinds[req.kind] + "/" + n;
}
