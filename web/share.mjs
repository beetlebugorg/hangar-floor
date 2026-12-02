// SPDX-License-Identifier: MIT
//
// The shared floor: the floor of the project, read-only. The page reads one
// document, state/floor, from the artifact store, or from a GitHub branch
// with the setting "github" of #home (web/ghpage.mjs: the same data source
// as the full page, with the token of a private repository); without
// either, or when the store gives no document within 8 seconds, it shows
// the snapshot in the element #snapshot. The app only shows the floor: the page writes
// nothing, and it knows no answer, message, or question. Its settings come
// from the element #home only: title (default: the <title> of the page
// with no word "floor" at its end), repos, tz, place, and tokens (false
// keeps the token numbers of the sessions off this page).
import { settings, plainText, tq, tl, floorTcl, shareFloor, floorURL, fmtTime, fmtDay, tzLabel, skyTcl, cfg } from "./data.mjs";
import { HOME, HOME_TITLE, stage, note, say, dark, openURL, sound, soundRequest, startTcl, moodOf } from "./page.mjs";
import { ghConfig } from "./github.mjs";
import { ghStart } from "./ghpage.mjs";

settings({}, HOME);
const TITLE = plainText(HOME.title, 60) || plainText(HOME_TITLE.replace(/\s+floor$/, ""), 60) || "Hangar Floor";
const SHOW_TOKENS = HOME.tokens !== false;
const D = { doc: null, live: false, snap: null };
let app = null, tcl = null, timer = 0, starting = false, again = false;

sound.mood = () => moodOf(D.doc);

// A line of the app that starts with "@@" is a request to the page. This
// page has the sound requests and a link to open.
function onLog(text) {
  for (const line of String(text).split("\n")) {
    if (!line.startsWith("@@")) { if (line.trim()) console.log(line); continue; }
    let req; try { req = JSON.parse(line.slice(2)); } catch (_) { continue; }
    if (soundRequest(req)) continue;
    // The sentence of the burn-down, for a screen reader.
    if (req.op === "status") { const el = document.getElementById("a11y"); if (el) el.textContent = String(req.text || "").slice(0, 300); continue; }
    if (req.op === "open") { const url = floorURL(req); if (url) openURL(url, app); }
  }
}

// The data: the live document, or the snapshot of the page.
function readSnapshot() {
  try {
    const el = document.getElementById("snapshot");
    const x = JSON.parse(el ? el.textContent : "{}");
    return x && typeof x === "object" && !Array.isArray(x) ? x : {};
  } catch (_) { return {}; }
}
function useSnapshot() {
  if (D.live) return;
  D.snap = readSnapshot();
  D.doc = floorOf(D.snap) || {};
  later();
}
function data() {
  let now = new Date(Date.now()), label = "";
  if (!D.live) {
    const t = Date.parse(D.snap && D.snap.snapshot_at);
    now = Number.isFinite(t) ? new Date(t) : new Date();
    label = Number.isFinite(t) ? (fmtDay(now) + ", " + fmtTime(now) + " " + tzLabel(now)).trim() : "an unknown time";
  }
  return "set ::TITLE " + tq(TITLE) + "\nset ::REPOS " + tl([...cfg.REPOS.keys()].map(tq)) + "\nset ::TZLABEL " + tq(tzLabel(now)) + "\nset ::READONLY 1\nset ::FLOOR " + floorTcl(D.doc, now, label, { tokens: SHOW_TOKENS }) + "\n";
}
async function apply() {
  try { sound.watch(D.doc); } catch (_) {}
  if (D.doc == null || tcl == null) return;
  let text;
  try { text = data(); } catch (e) { console.warn("the floor was not read", e); return; }
  if (!app) {
    if (starting) { again = true; return; }
    starting = true;
    try {
      const { mount } = await import("./ztk.js");
      app = await mount(stage, { script: startTcl() + "set ::SHARE 1\n" + text + tcl, size: "fill", theme: dark() ? "dark" : "light", log: onLog });
      note.hidden = true;
      fit();
      addEventListener("resize", fit);
      // The live floor moves its clock each minute; a snapshot keeps its time.
      setInterval(() => { if (!D.live) return; try { const t = Date.now(); app.eval("floornow " + Math.floor(t / 1000) + " {" + fmtTime(new Date(t)).replace(/[^0-9a-z: ]/g, "") + "} " + skyTcl(t)); } catch (_) {} }, 60000);
    } catch (e) { say("The floor did not start: " + (e && e.message ? e.message : e)); }
    starting = false;
    if (again) { again = false; later(); }
    return;
  }
  try { app.eval(text + "refresh\n"); } catch (e) { console.warn("refresh failed", e); }
  fit();
}
// The size of the last fit: a call with the same size does nothing.
let lastFit = "";
function fit() {
  if (!app) return;
  const r = stage.getBoundingClientRect();
  if (!(r.width > 0 && r.height > 0)) return;
  const w = Math.round(r.width), h = Math.round(r.height);
  if (w + "x" + h === lastFit) return;
  lastFit = w + "x" + h;
  app.resize(w, h - 1);
  app.resize(w, h);
  try { app.eval("wm geometry . " + w + "x" + h + "; after 150 floordraw"); } catch (_) {}
}
const later = () => { clearTimeout(timer); timer = setTimeout(apply, 80); };

fetch("river.tcl").then(r => { if (!r.ok) throw new Error("river.tcl " + r.status); return r.text(); }).then(t => { tcl = t; later(); }).catch(e => say("The floor did not load: " + e.message));

// The floor of a document: with "tokens": false the token numbers go
// before the floor reaches the app or the sound.
const floorOf = f => shareFloor(f, SHOW_TOKENS);
const GH_SHARE = ghConfig(HOME);
const srcLine = document.getElementById("src");
let db = null;
try { db = window.claude && window.claude.use ? await window.claude.use("db") : null; } catch (_) { db = null; }
if (db) {
  // The store: the live floor. No document in 8 seconds: the snapshot.
  const wait = setTimeout(useSnapshot, 8000);
  try {
    db.doc("state/floor").onSnapshot(s => {
      if (!s.exists) return;
      clearTimeout(wait);
      D.live = true;
      D.doc = floorOf(s.data());
      later();
    }, () => { clearTimeout(wait); useSnapshot(); });
  } catch (_) { clearTimeout(wait); useSnapshot(); }
} else if (GH_SHARE) {
  // The live floor of a GitHub branch: only state/floor. No data in 8
  // seconds: the snapshot, until the branch gives the floor.
  const wait = setTimeout(useSnapshot, 8000);
  await ghStart(GH_SHARE, HOME, {
    only: ["floor"],
    onData: d => { const f = floorOf(d.floor); if (!f) return; clearTimeout(wait); D.live = true; D.doc = f; later(); },
    onState: t => { if (srcLine) srcLine.textContent = t; },
  });
} else {
  useSnapshot();
}
