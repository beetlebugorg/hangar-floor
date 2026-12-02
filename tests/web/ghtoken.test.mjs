// SPDX-License-Identifier: MIT
//
// Step A of a private repository: the token store of web/ghtoken.mjs,
// and the writes of web/github.mjs (an answer and a message as commits
// through the contents API) with a fake fetch. The token goes only to
// api.github.com, only in the header Authorization.
// Run: node tests/web/ghtoken.test.mjs
import { ghTokenOK, ghTokenStore } from "../../web/ghtoken.mjs";
import { ghConfig, GitHubSource, GH_API } from "../../web/github.mjs";

let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };
const TOK = "github_pat_" + "1".repeat(22) + "_" + "a".repeat(59);

// The forms of a token.
check("the forms of a token", [TOK, "ghp_" + "A".repeat(36), "ghu_" + "b".repeat(36)].every(ghTokenOK) && !["", "ghp_short", "github_pat_x y", "Bearer " + TOK, TOK + "\n", 42, null].some(ghTokenOK), "");

// A fake storage: one key for each repository; Forget removes it.
const mem = new Map();
const storage = { getItem: k => mem.has(k) ? mem.get(k) : null, setItem: (k, v) => mem.set(k, String(v)), removeItem: k => mem.delete(k) };
const a = ghTokenStore(storage, "acme/private"), b = ghTokenStore(storage, "acme/other");
check("no token at the start", a.get() === "", "");
check("a bad token is not kept", a.set("not a token") === false && mem.size === 0, [...mem]);
check("a good token is kept for its one repository", a.set("  " + TOK + " ") && a.get() === TOK && b.get() === "" && [...mem.keys()].join() === "floor-gh-token:acme/private", [...mem.keys()]);
mem.set("floor-gh-token:acme/other", "<script>");
check("a bad value of the storage gives no token", b.get() === "", "");
a.forget();
check("Forget removes the token", a.get() === "" && !mem.has("floor-gh-token:acme/private"), "");
const broken = ghTokenStore({ getItem() { throw new Error("blocked"); }, setItem() { throw new Error("blocked"); }, removeItem() { throw new Error("blocked"); } }, "a/b");
check("a blocked storage gives no token and no error", broken.get() === "" && broken.set(TOK) === false && (broken.forget(), true), "");
check("no storage gives no token", ghTokenStore(null, "a/b").get() === "", "");

// A fake GitHub with a private repository: it needs the token, and the
// contents API makes a commit for each PUT.
function fakeGitHub(push) {
  const g = { files: { "state/main.json": '{"title":"Private"}', "questions/q1.json": '{"text":"Ship?","options":["yes","no"]}' }, calls: [], puts: [], conflictOnce: false, deny: false };
  let n = 0;
  const sha = () => (++n).toString(16).padStart(40, "0");
  const shas = {};
  for (const p in g.files) shas[p] = sha();
  const res = (status, body, headers = {}) => ({ status, ok: status >= 200 && status < 300, headers: { get: k => headers[k.toLowerCase()] ?? null }, json: async () => JSON.parse(body), text: async () => body });
  g.fetch = async (url, o) => {
    g.calls.push({ url, method: o.method || "GET", auth: o.headers.Authorization || "" });
    if (o.headers.Authorization !== "Bearer " + TOK) return res(404, "{}");
    if (url === GH_API + "/repos/acme/private") return res(200, JSON.stringify({ permissions: { pull: true, push } }));
    if (url.includes("/git/trees/")) return res(200, JSON.stringify({ tree: Object.keys(g.files).map(p => ({ path: p, type: "blob", sha: shas[p], size: g.files[p].length })) }), { etag: '"' + Object.values(shas).join("") + '"' });
    const m = /\/git\/blobs\/([0-9a-f]+)$/.exec(url);
    if (m) { const p = Object.keys(shas).find(k => shas[k] === m[1]); return p ? res(200, g.files[p]) : res(404, "{}"); }
    const c = /\/contents\/(.+)$/.exec(url);
    if (c && o.method === "PUT") {
      const path = decodeURIComponent(c[1]), body = JSON.parse(o.body);
      if (g.deny) return res(403, "{}");
      if (g.conflictOnce) { g.conflictOnce = false; shas[path] = sha(); return res(409, "{}"); }
      if ((shas[path] || "") !== (body.sha || "")) return res(409, "{}");
      g.files[path] = Buffer.from(body.content, "base64").toString("utf8");
      shas[path] = sha();
      g.puts.push({ path, message: body.message, branch: body.branch });
      return res(shas[path] && body.sha ? 200 : 201, "{}");
    }
    return res(404, "{}");
  };
  return g;
}

const g = fakeGitHub(true);
const cfg = ghConfig({ github: { repo: "acme/private" } });
let state = "";
const none = new GitHubSource(cfg, { fetch: g.fetch, onState: t => { state = t; } });
check("with no token a private repository says that it needs one", (await none.poll()) === false && /private repository needs a token/.test(state) && (await none.canWrite()) === false, state);
let got = null;
const src = new GitHubSource(cfg, { fetch: g.fetch, token: () => TOK, onData: d => { got = d; } });
check("with the token the page reads the private repository", (await src.poll()) === true && got.main.title === "Private", got);
check("the token may write", (await src.canWrite()) === true, "");
check("an answer is a commit that changes the file of its question", (await src.answer("q1", "yes", "2026-12-02T12:00:00Z")) === "" && g.puts.at(-1).path === "questions/q1.json" && g.puts.at(-1).branch === "hangar-floor-data" && g.puts.at(-1).message === "Answer the question q1" && JSON.parse(g.files["questions/q1.json"]).answer === "yes" && JSON.parse(g.files["questions/q1.json"]).options.length === 2 && !("id" in JSON.parse(g.files["questions/q1.json"])), g.puts);
check("the page reads the answer back", got.questions[0].answer === "yes", got.questions);
g.conflictOnce = true;
check("a conflict reads the branch again and tries one more time", (await src.answer("q1", "no", "2026-12-02T12:05:00Z")) === "" && JSON.parse(g.files["questions/q1.json"]).answer === "no", g.puts.length);
check("a message is a new file of inbox/", (await src.message("Ship at noon", "2026-12-02T12:10:00Z", "m1")) === "" && JSON.parse(g.files["inbox/m1.json"]).text === "Ship at noon" && g.puts.at(-1).message === "Add a message of the owner", g.files);
check("a question that is not on the branch is not written", /not on the branch/.test(await src.answer("q9", "x", "t")) && /bad question id/.test(await src.answer("../x", "x", "t")), "");
g.deny = true;
check("a refused write gives denied", (await src.answer("q1", "maybe", "t")) === "denied", "");
check("each call went to api.github.com, and the token only in the header", g.calls.every(c => c.url.startsWith(GH_API + "/repos/acme/private") && !c.url.includes(TOK)), g.calls.map(c => c.url));
const ro = new GitHubSource(cfg, { fetch: fakeGitHub(false).fetch, token: () => TOK });
check("a token of a reader with no push right may not write", (await ro.canWrite()) === false, "");

console.log(`tests/web/ghtoken.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
