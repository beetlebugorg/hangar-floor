// SPDX-License-Identifier: MIT
//
// The data source "GitHub branch": the page reads its documents as JSON
// files from a branch of a repository through the GitHub REST API, at
// api.github.com only. The layout of the branch, below the folder of the
// settings:
//
//   state/main.json  state/plan.json  state/floor.json
//   river/NAME.json  questions/NAME.json  inbox/NAME.json
//
// A file holds one document; NAME is the id of a question or a message.
//
// One poll is one request: the tree of the branch (git/trees, recursive),
// with the ETag of the last tree in If-None-Match. An answer 304 means no
// change. A new tree names the blob of each file by its SHA; a blob with a
// known SHA comes from the cache, and only a new SHA costs a request. A
// failed request, a bad file, or a bad tree keeps the last good data: the
// source gives new data only when each file of the tree was read.
//
// With a token that may write the contents of the repository, the
// answers and the messages of the owner go to the branch as commits
// through the contents API (PUT /repos/OWNER/NAME/contents/PATH): an
// answer changes the file of its question, and a message is a new file
// of inbox/. canWrite asks GitHub one time; a refused write turns the
// page read-only.
//
// The token is optional: a public repository needs none. A function gives
// it at each request, so step A (a token that the reader gives) and step B
// (a token of the sign-in) use this same code. The token goes only into
// the header Authorization of a request to api.github.com, never into a
// URL and never into a log line.

export const GH_API = "https://api.github.com";
const GH_REPO = /^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})\/[A-Za-z0-9._-]{1,100}$/;
const GH_PATH = /^(?:[A-Za-z0-9._-]+\/)*[A-Za-z0-9._-]+$/;

// The settings of the source from #home: "github": { "repo": "owner/name",
// "branch": "hangar-floor-data", "folder": "", "poll": 60, "write": false }.
// poll is the time between two polls in seconds, 15 to 3600 (default 60).
// The branch holds public data only, so by default a page reads only the
// floor from it and writes nothing; "write": true (and only true) turns on
// the full documents and the answers through the contents API. A bad
// setting gives null, and the page uses its other sources.
export function ghConfig(home) {
  const g = home && typeof home.github === "object" && home.github && !Array.isArray(home.github) ? home.github : null;
  if (!g) return null;
  const repo = typeof g.repo === "string" && GH_REPO.test(g.repo) && !g.repo.includes("..") ? g.repo : "";
  const branch = g.branch === undefined ? "hangar-floor-data" : g.branch;
  if (!repo || typeof branch !== "string" || branch.length > 100 || !GH_PATH.test(branch) || branch.includes("..")) return null;
  let folder = g.folder === undefined ? "" : g.folder;
  if (typeof folder !== "string") return null;
  folder = folder.replace(/^\/+|\/+$/g, "");
  if (folder && (folder.length > 200 || !GH_PATH.test(folder) || folder.split("/").includes(".."))) return null;
  const poll = Number.isFinite(g.poll) ? Math.min(3600, Math.max(15, Math.round(g.poll))) : 60;
  return { repo, branch, folder, poll, write: g.write === true };
}

// The place of a path of the tree: ["main"], ["river", "NAME"], ... or
// null for a file that is not a document.
export function ghPlace(path, folder) {
  const pre = folder ? folder + "/" : "";
  if (!path.startsWith(pre) || !path.endsWith(".json")) return null;
  const rest = path.slice(pre.length, -5);
  const m = /^state\/(main|plan|floor)$/.exec(rest);
  if (m) return [m[1]];
  const c = /^(river|questions|inbox)\/([A-Za-z0-9_-]{1,80})$/.exec(rest);
  return c ? [c[1], c[2]] : null;
}

// The documents of the files as one object in the shape of data.json:
// main, plan, floor, river, questions (each with its id), inbox. The
// order of a collection is the order of its file names.
export function ghDocs(files) {
  const d = { main: null, plan: null, floor: null, river: [], questions: [], inbox: [] };
  for (const [place, doc] of [...files].sort((a, b) => a[0].join("/") < b[0].join("/") ? -1 : 1)) {
    if (!doc || typeof doc !== "object" || Array.isArray(doc) && place[0] !== "plan") continue;
    if (place.length === 1) d[place[0]] = doc;
    else d[place[0]].push(place[0] === "river" ? doc : { ...doc, id: place[1] });
  }
  return d;
}

// The source. opts: fetch (the fetch of the page, or a fake in a test),
// token (a function that gives a token or ""), onData (gets the object of
// ghDocs when the data changes), onState (gets one short line of text for
// the person: "", or why the data is old), now (the time in ms), and only
// (a list of the documents to read, such as ["floor"] for the shared
// floor; then the branch needs no state/main.json).
export class GitHubSource {
  constructor(cfg, opts) {
    this.cfg = cfg;
    this.fetch = opts.fetch;
    this.token = opts.token || (() => "");
    this.onData = opts.onData || (() => {});
    this.onState = opts.onState || (() => {});
    this.now = opts.now || (() => Date.now());
    this.only = Array.isArray(opts.only) ? opts.only : null;
    this.etag = "";
    this.blobs = new Map();
    this.waitUntil = 0;
    this.state = null;
    this.good = false;
    this.paths = new Map();
  }
  url(path) {
    const [owner, name] = this.cfg.repo.split("/");
    return GH_API + "/repos/" + encodeURIComponent(owner) + "/" + encodeURIComponent(name) + path;
  }
  headers(accept, etag) {
    const h = { Accept: accept, "X-GitHub-Api-Version": "2022-11-28" };
    const t = this.token();
    if (typeof t === "string" && /^[A-Za-z0-9_.-]{20,400}$/.test(t)) h.Authorization = "Bearer " + t;
    if (etag) h["If-None-Match"] = etag;
    return h;
  }
  say(text) {
    if (text === this.state) return;
    this.state = text;
    try { this.onState(text); } catch (_) {}
  }
  // A failed answer: the text for the person, and a wait for a rate limit.
  failed(r) {
    const left = r.headers.get("x-ratelimit-remaining");
    if ((r.status === 403 || r.status === 429) && (left === "0" || r.headers.get("retry-after"))) {
      const reset = Number(r.headers.get("x-ratelimit-reset")) * 1000;
      const after = Number(r.headers.get("retry-after")) * 1000;
      this.waitUntil = reset > this.now() ? reset : this.now() + (after > 0 ? after : 60000);
      return "GitHub limits the requests now; the page shows the last data and tries again later.";
    }
    if (r.status === 401) return "GitHub did not accept the token; the page shows the last data.";
    if (r.status === 403 || r.status === 404) return this.token() ? "The token cannot read " + this.cfg.repo + " or its branch " + this.cfg.branch + "." : "No access to " + this.cfg.repo + " or its branch " + this.cfg.branch + ": a private repository needs a token.";
    return "GitHub answered " + r.status + "; the page shows the last data.";
  }
  // One poll. Returns true when the data changed.
  async poll() {
    if (this.now() < this.waitUntil) return false;
    let r;
    try {
      r = await this.fetch(this.url("/git/trees/" + encodeURIComponent(this.cfg.branch) + "?recursive=1"), { headers: this.headers("application/vnd.github+json", this.etag), cache: "no-store", credentials: "omit", referrerPolicy: "no-referrer" });
    } catch (_) { this.say("GitHub cannot be reached; the page shows the last data."); return false; }
    if (r.status === 304) { this.say(""); return false; }
    if (!r.ok) { this.say(this.failed(r)); return false; }
    let tree;
    try { tree = await r.json(); } catch (_) { this.say("The tree of the branch is not JSON."); return false; }
    if (!tree || !Array.isArray(tree.tree)) { this.say("The branch has no tree."); return false; }
    const want = [];
    for (const e of tree.tree) {
      if (!e || e.type !== "blob" || typeof e.path !== "string" || typeof e.sha !== "string" || !/^[0-9a-f]{40,64}$/.test(e.sha)) continue;
      const place = ghPlace(e.path, this.cfg.folder);
      if (place && (!this.only || this.only.includes(place.join("/")))) want.push([place, e.sha, e.size, e.path]);
    }
    if (want.length > 500) { this.say("The branch has more than 500 documents; the page reads none."); return false; }
    const files = [];
    for (const [place, sha, size] of want) {
      if (!this.blobs.has(sha)) {
        if (size > 1048576) { this.say("A document is larger than 1 MB: " + place.join("/")); return false; }
        let b;
        try {
          b = await this.fetch(this.url("/git/blobs/" + sha), { headers: this.headers("application/vnd.github.raw+json", ""), credentials: "omit", referrerPolicy: "no-referrer" });
        } catch (_) { this.say("GitHub cannot be reached; the page shows the last data."); return false; }
        if (!b.ok) { this.say(this.failed(b)); return false; }
        let doc;
        try { doc = JSON.parse(await b.text()); } catch (_) { this.say("A document is not JSON: " + place.join("/") + "; the page shows the last data."); return false; }
        this.blobs.set(sha, doc);
      }
      files.push([place, this.blobs.get(sha)]);
    }
    const d = ghDocs(files);
    if (this.only) {
      if (this.only.every(k => !d[k])) { this.say("The branch has no " + this.only.map(k => "state/" + k + ".json").join(" or ") + "."); return false; }
    } else if (!d.main || typeof d.main !== "object" || Array.isArray(d.main)) { this.say("The branch has no state/main.json."); return false; }
    // The cache keeps only the blobs of this tree.
    const live = new Set(want.map(w => w[1]));
    for (const k of [...this.blobs.keys()]) if (!live.has(k)) this.blobs.delete(k);
    this.etag = r.headers.get("etag") || "";
    this.good = true;
    this.paths = new Map(want.map(w => [w[0].join("/"), { path: w[3], sha: w[1] }]));
    this.say(tree.truncated ? "The tree of the branch is too large; some documents are missing." : "");
    this.onData(d);
    return true;
  }

  // 1 when the token may write: GitHub gives permissions.push for the
  // repository. The rights of a fine-grained token can be fewer than
  // those of its user (to verify), so a refused write also turns the
  // page read-only.
  async canWrite() {
    if (!this.headers("x", "").Authorization) return false;
    try {
      const r = await this.fetch(this.url(""), { headers: this.headers("application/vnd.github+json", ""), cache: "no-store", credentials: "omit", referrerPolicy: "no-referrer" });
      if (!r.ok) return false;
      const j = await r.json();
      return !!(j && j.permissions && j.permissions.push === true);
    } catch (_) { return false; }
  }
  // Writes one document as a commit on the branch. sha is the blob of the
  // file now, or "" for a new file. Gives "" when it worked, else the
  // reason.
  async putDoc(path, doc, sha, message) {
    const bytes = new TextEncoder().encode(JSON.stringify(doc, null, 2) + "\n");
    let bin = "";
    for (let i = 0; i < bytes.length; i += 8192) bin += String.fromCharCode(...bytes.subarray(i, i + 8192));
    const body = { message, content: btoa(bin), branch: this.cfg.branch };
    if (sha) body.sha = sha;
    let r;
    try {
      r = await this.fetch(this.url("/contents/" + path.split("/").map(encodeURIComponent).join("/")), { method: "PUT", headers: { ...this.headers("application/vnd.github+json", ""), "Content-Type": "application/json" }, body: JSON.stringify(body), credentials: "omit", referrerPolicy: "no-referrer" });
    } catch (_) { return "GitHub cannot be reached; nothing was saved."; }
    if (r.ok) return "";
    if (r.status === 409 || r.status === 422) return "conflict";
    if (r.status === 401 || r.status === 403 || r.status === 404) return "denied";
    return "GitHub answered " + r.status + "; nothing was saved.";
  }
  // The answer of the owner to question id: its file gets "answer" and
  // "answeredAt". A conflict reads the branch again and tries one more
  // time. Gives "" when it worked, "denied" when the token may not write,
  // or the reason.
  async answer(id, text, at) {
    if (!/^[A-Za-z0-9_-]{1,80}$/.test(id)) return "a bad question id";
    for (let k = 0; k < 2; k++) {
      const p = this.paths.get("questions/" + id);
      if (!p) return "the question " + id + " is not on the branch";
      const doc = this.blobs.get(p.sha);
      const next = { ...(doc && typeof doc === "object" ? doc : {}), answer: String(text).slice(0, 2000), answeredAt: at };
      delete next.id;
      const res = await this.putDoc(p.path, next, p.sha, "Answer the question " + id);
      if (res !== "conflict") { if (!res) await this.poll(); return res; }
      this.etag = "";
      await this.poll();
    }
    return "the question changed on the branch; try again";
  }
  // A message of the owner to the coordinator: a new file of inbox/.
  async message(text, at, id) {
    const name = id || "m" + Date.parse(at).toString(36) + Math.floor(Math.random() * 1e6).toString(36);
    if (!/^[A-Za-z0-9_-]{1,80}$/.test(name)) return "a bad message id";
    const path = (this.cfg.folder ? this.cfg.folder + "/" : "") + "inbox/" + name + ".json";
    const res = await this.putDoc(path, { text: String(text).slice(0, 4000), at, from: "owner", reply: "" }, "", "Add a message of the owner");
    if (!res) await this.poll();
    return res === "conflict" ? "a message with that name exists; try again" : res;
  }
}
