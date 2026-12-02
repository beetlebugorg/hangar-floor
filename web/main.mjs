// SPDX-License-Identifier: MIT
//
// The full page. It holds no content of its own: it reads the data of the
// artifact's store, of a GitHub branch (#home "github", web/github.mjs),
// or of the file data.json next to it, gives it to the ztk app as a Tcl
// script (mainTcl), and writes the answers and the messages of the app
// back to the store.
import { mainTcl, stateOf, floorURL, fmtTime, skyTcl } from "./data.mjs";
import { ghConfig, GitHubSource } from "./github.mjs";
import { ghTokenStore, ghTokenPanel } from "./ghtoken.mjs";
import { signinConfig, SignIn } from "./signin.mjs";
import { HOME, HOME_TITLE, note, stage, say, dark, openURL, sound, soundRequest, startTcl, moodOf } from "./page.mjs";

note.textContent = "Loading " + HOME_TITLE + ".";
const S = { main: null, river: [], plan: [], questions: [], inbox: [], floor: null };
let app = null, tcl = null, db = null, timer = 0, starting = false, again = false;
const GH = ghConfig(HOME);
// The GitHub source, and 1 when its token may write the answers.
let ghSrc = null, ghWrite = false, ghToken = () => "";
const srcLine = document.getElementById("src");

// The mood of the music and of the ambience follows the floor.
sound.mood = () => moodOf(S.floor);

// A line of the app that starts with "@@" is a request to the page.
function onLog(text) {
  for (const line of String(text).split("\n")) {
    if (!line.startsWith("@@")) { if (line.trim()) console.log(line); continue; }
    let req; try { req = JSON.parse(line.slice(2)); } catch (_) { continue; }
    if (soundRequest(req)) continue;
    if (req.op === "open") { const url = floorURL(req); if (url) openURL(url, app); continue; }
    if (!db) {
      // With a token that may write, an answer and a message are commits.
      if (!ghSrc || !ghWrite) continue;
      const at = new Date().toISOString();
      const done = res => {
        if (!res) return;
        if (res === "denied") { ghWrite = false; later(); }
        const line = document.getElementById("src");
        if (line) line.textContent = res === "denied" ? "GitHub refused the write: the page is read-only now." : res;
      };
      if (req.op === "answer" && /^[A-Za-z0-9_-]{1,80}$/.test(req.id || "")) ghSrc.answer(req.id, String(req.text), at).then(done);
      else if (req.op === "say") ghSrc.message(String(req.text), at).then(done);
      continue;
    }
    const at = new Date().toISOString();
    if (req.op === "answer" && /^[A-Za-z0-9_-]{1,80}$/.test(req.id || "")) db.doc("questions/" + req.id).update({ answer: String(req.text).slice(0, 2000), answeredAt: at }).catch(e => console.warn("answer not saved", e));
    else if (req.op === "say") db.collection("inbox").add({ text: String(req.text).slice(0, 4000), at, from: "owner", reply: "" }).catch(e => console.warn("message not saved", e));
  }
}

async function apply() {
  // The sounds of the changes of the floor while the page is hidden.
  try { sound.watch(S.floor); } catch (_) {}
  if (!S.main || tcl == null) return;
  let data;
  try {
    const out = mainTcl(S, { home: HOME, homeTitle: HOME_TITLE, store: !!db || ghWrite, roText: !db && GH ? "This page reads the GitHub branch " + GH.branch + " of " + GH.repo + " and is read-only. " + (ghToken() ? "The token cannot write the repository: answer in chat." : "To answer here, keep a token with write access (the button GitHub token).") : "" });
    document.title = out.title;
    data = out.tcl;
  } catch (e) { console.warn("the data was not read", e); return; }
  if (!app) {
    if (starting) { again = true; return; }
    starting = true;
    try {
      const { mount } = await import("./ztk.js");
      app = await mount(stage, { script: startTcl() + data + tcl, size: "fill", theme: dark() ? "dark" : "light", log: onLog });
      note.hidden = true;
      fit();
      addEventListener("resize", fit);
      // The shift bar of the floor shows the time: the page gives it each minute.
      setInterval(() => { try { const t = Date.now(); app.eval("floornow " + Math.floor(t / 1000) + " {" + fmtTime(new Date(t)).replace(/[^0-9a-z: ]/g, "") + "} " + skyTcl(t)); } catch (_) {} }, 60000);
    } catch (e) { say("The app did not start: " + (e && e.message ? e.message : e)); }
    starting = false;
    if (again) { again = false; later(); }
    return;
  }
  try { app.eval(data + "refresh\n"); } catch (e) { console.warn("refresh failed", e); }
  fit();
}
// The window of the app takes the size of the page. A call with the size of
// the last fit does nothing, so a change of the data costs no second
// drawing. The same size two times does nothing in ztk, so the page sets
// another size first.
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
  try { app.eval("wm geometry . " + w + "x" + h + "; after 150 {floordraw; set ::tabstale {.nb.plan .nb.done .nb.r .nb.q .nb.p}; tabfresh}"); } catch (_) {}
}
const later = () => { clearTimeout(timer); timer = setTimeout(apply, 80); };

fetch("river.tcl").then(r => { if (!r.ok) throw new Error("river.tcl " + r.status); return r.text(); }).then(t => { tcl = t; later(); }).catch(e => say("The app did not load: " + e.message));

const wait = setTimeout(() => { if (!S.main) say(db ? "No data arrived. Open this page signed in to claude.ai." : GH ? "No data arrived from the branch " + GH.branch + " of " + GH.repo + "." + (srcLine && srcLine.textContent ? " " + srcLine.textContent : "") : "No data arrived. This page reads the file data.json next to it."); }, 10000);
const fail = e => console.warn("store", e);
db = window.claude && window.claude.use ? await window.claude.use("db") : null;
if (db) {
  db.doc("state/main").onSnapshot(s => { S.main = s.exists ? s.data() : null; if (S.main) clearTimeout(wait); later(); }, fail);
  // The plan is one document with a list of items.
  db.doc("state/plan").onSnapshot(s => { S.plan = s.exists && Array.isArray(s.data().items) ? s.data().items : []; later(); }, fail);
  // The floor is one document: crates, dock, lamps, release, and shift.
  db.doc("state/floor").onSnapshot(s => { S.floor = s.exists ? s.data() : null; later(); }, fail);
  // A river document is one entry, or a block of older entries in `entries`.
  db.collection("river").onSnapshot(q => { S.river = q.docs.flatMap(d => { const x = d.data(); return Array.isArray(x.entries) ? x.entries : [x]; }); later(); }, fail);
  for (const name of ["questions", "inbox"]) {
    db.collection(name).onSnapshot(q => { S[name] = q.docs.map(d => ({ id: d.id, ...d.data() })); later(); }, fail);
  }
} else if (GH) {
  // The documents of a GitHub branch, polled with the ETag of its tree. A
  // failed poll keeps the last good data and says why in #src.
  // A private repository: the token of the reader (web/ghtoken.mjs).
  let storage = null;
  try { storage = window.localStorage; } catch (_) {}
  const tokens = ghTokenStore(storage, GH.repo);
  // Step B: the sign-in with a GitHub App (web/signin.mjs, #home "signin").
  // Its token is in memory only and comes before a token of step A.
  const SI = signinConfig(HOME);
  let signin = null;
  if (SI) {
    let session = null;
    try { session = window.sessionStorage; } catch (_) {}
    if (session) {
      signin = new SignIn(SI, { fetch: (u, o) => fetch(u, o), crypto: window.crypto, session, origin: location.origin, go: u => location.assign(u), now: () => Date.now(), timer: (f, ms) => setTimeout(f, ms) });
      const res = await signin.finish(location.href, u => history.replaceState(null, "", u));
      if (res === "none") await signin.refresh();
      else if (res && srcLine) srcLine.textContent = res;
    }
  }
  ghToken = () => (signin && signin.token()) || tokens.get();
  let panel = { show() {} };
  const src = ghSrc = new GitHubSource(GH, {
    fetch: (u, o) => fetch(u, o),
    token: ghToken,
    onData: d => { const x = stateOf(d); if (!x) return; Object.assign(S, x); clearTimeout(wait); later(); },
    onState: t => { if (srcLine) srcLine.textContent = t; if (/needs a token|cannot read|did not accept/.test(t)) panel.show(true); },
  });
  panel = ghTokenPanel(document, tokens, GH.repo, async kind => {
    // Forget: a new start, so no data of the private repository stays in memory.
    if (kind === "forget") { location.reload(); return; }
    src.etag = "";
    ghWrite = await src.canWrite();
    await src.poll();
    later();
  });
  if (signin) {
    const box = document.getElementById("ghbox"), part = box && box.querySelector("[data-signin]");
    if (part) {
      part.hidden = false;
      part.querySelector("[data-repo2]").textContent = GH.repo;
      const msg = part.querySelector("[data-signin-msg]");
      const show = () => { msg.textContent = signin.signedIn() ? "You are signed in." : "You are not signed in."; };
      part.querySelector("[data-signin-go]").addEventListener("click", () => signin.start());
      part.querySelector("[data-signout]").addEventListener("click", () => signin.signout());
      show();
      signin.onChange = async () => { show(); src.etag = ""; ghWrite = await src.canWrite(); await src.poll(); later(); };
    }
  }
  ghWrite = await src.canWrite();
  await src.poll();
  setInterval(() => src.poll(), GH.poll * 1000);
} else {
  // Outside the Claude viewer, the page reads data.json next to it, and reads
  // it again every 10 seconds, so a person or a script can change the file. A
  // failed read keeps the last good data. The file holds the shapes of the
  // store in one object: main, plan, floor, river, questions, inbox. This
  // copy of the page is read-only (::READONLY).
  let last = "";
  const poll = async () => {
    try {
      const r = await fetch("data.json?t=" + Date.now(), { cache: "no-store" });
      if (!r.ok) throw new Error("data.json " + r.status);
      const text = await r.text();
      if (text === last) return;
      const x = stateOf(JSON.parse(text));
      if (!x) throw new Error("data.json has no object main");
      last = text;
      Object.assign(S, x);
      clearTimeout(wait);
      later();
    } catch (e) { console.debug("data.json not read", e && e.message); }
  };
  await poll();
  setInterval(poll, 10000);
}
