// SPDX-License-Identifier: MIT
//
// The data source "GitHub branch" (web/github.mjs) with a fake fetch: the
// settings, the places of the files, one request for each poll with the
// ETag, blobs from the cache, the last good data after a failure, the
// rate limit, and the token only in the header of api.github.com.
// Run: node tests/web/github.test.mjs
import { ghConfig, ghPlace, ghDocs, GitHubSource, GH_API } from "../../web/github.mjs";
import { stateOf, shareFloor, floorState } from "../../web/data.mjs";

let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };

// The settings.
check("a good setting with defaults", JSON.stringify(ghConfig({ github: { repo: "acme/lumen" } })) === '{"repo":"acme/lumen","branch":"hangar-floor-data","folder":"","poll":60,"write":false}', ghConfig({ github: { repo: "acme/lumen" } }));
check("folder and poll are cleaned", JSON.stringify(ghConfig({ github: { repo: "a/b", branch: "data/x", folder: "/floor/", poll: 3 } })) === '{"repo":"a/b","branch":"data/x","folder":"floor","poll":15,"write":false}', ghConfig({ github: { repo: "a/b", branch: "data/x", folder: "/floor/", poll: 3 } }));
check("bad settings give null", [{}, { github: 1 }, { github: { repo: "a" } }, { github: { repo: "a/../b" } }, { github: { repo: "a/b", branch: "../x" } }, { github: { repo: "a/b", branch: "x?y" } }, { github: { repo: "a/b", folder: "a/../b" } }, { github: { repo: "https://evil/a/b" } }].every(h => ghConfig(h) === null), "");

// The places.
check("the places of the files", JSON.stringify(["f/state/main.json", "f/state/floor.json", "f/river/2026-12-02.json", "f/questions/q1.json", "f/inbox/m1.json", "f/state/other.json", "state/main.json", "f/river/a b.json", "f/README.md"].map(p => ghPlace(p, "f"))) === '[["main"],["floor"],["river","2026-12-02"],["questions","q1"],["inbox","m1"],null,null,null,null]', "");

// A fake GitHub: a tree with an ETag and blobs; each call is recorded.
function fakeGitHub() {
  const g = { files: {}, calls: [], down: false, status: 0, headers: {} };
  const sha = s => { let h = 0; for (const c of s) h = (h * 31 + c.charCodeAt(0)) >>> 0; return h.toString(16).padStart(8, "0").repeat(5); };
  const res = (status, body, headers = {}) => ({ status, ok: status >= 200 && status < 300, headers: { get: k => headers[k.toLowerCase()] ?? null }, json: async () => JSON.parse(body), text: async () => body });
  g.fetch = async (url, opts) => {
    g.calls.push({ url, headers: { ...opts.headers } });
    if (g.down) throw new TypeError("network");
    if (g.status) return res(g.status, "{}", g.headers);
    const tree = Object.entries(g.files).map(([path, body]) => ({ path, type: "blob", sha: sha(path + body), size: body.length }));
    const etag = '"' + sha(JSON.stringify(tree)) + '"';
    if (url.includes("/git/trees/")) return opts.headers["If-None-Match"] === etag ? res(304, "") : res(200, JSON.stringify({ sha: "t", tree, truncated: false }), { etag });
    const m = /\/git\/blobs\/([0-9a-f]+)$/.exec(url);
    const hit = tree.find(e => m && e.sha === m[1]);
    return hit ? res(200, g.files[hit.path]) : res(404, "{}");
  };
  return g;
}

const g = fakeGitHub();
g.files = {
  "state/main.json": JSON.stringify({ title: "Lumen", updated: "2026-12-02T10:00:00Z" }),
  "state/floor.json": JSON.stringify({ prs: [{ repo: "lumen", n: 1, stage: "gate" }] }),
  "state/plan.json": JSON.stringify({ items: [{ th: "CLI", s: "now", t: "A" }] }),
  "river/a.json": JSON.stringify({ t: "2026-12-02T09:00:00Z", k: "merge", h: "one" }),
  "questions/q1.json": JSON.stringify({ text: "Ship?", options: ["yes", "no"] }),
  "notes.txt": "not a document",
};
let got = null, state = "x";
const src = new GitHubSource(ghConfig({ github: { repo: "acme/lumen" } }), { fetch: g.fetch, onData: d => { got = d; }, onState: t => { state = t; } });
check("the first poll reads the tree and each document", await src.poll() === true && got.main.title === "Lumen" && got.floor.prs.length === 1 && got.river.length === 1 && got.questions[0].id === "q1" && got.plan.items.length === 1 && g.calls.length === 6 && state === "", g.calls.map(c => c.url));
check("the data has the shape of data.json", stateOf(got).plan.length === 1 && stateOf(got).questions[0].text === "Ship?", stateOf(got));
check("each URL is of api.github.com, and no token goes with a public repo", g.calls.every(c => c.url.startsWith(GH_API + "/repos/acme/lumen/") && !c.headers.Authorization), g.calls);
g.calls = [];
check("a poll with no change is one request with the ETag, and an answer 304", await src.poll() === false && g.calls.length === 1 && /^"/.test(g.calls[0].headers["If-None-Match"]), g.calls);
g.files["state/floor.json"] = JSON.stringify({ prs: [] });
g.calls = [];
check("a change reads only the new blob", await src.poll() === true && g.calls.length === 2 && got.floor.prs.length === 0 && got.main.title === "Lumen", g.calls.map(c => c.url));

// Failures keep the last good data.
const before = got;
g.files["state/main.json"] = "{ bad";
check("a bad document keeps the last data and says why", await src.poll() === false && got === before && /not JSON: main/.test(state), state);
g.files["state/main.json"] = JSON.stringify({ title: "Lumen 2" });
g.down = true;
check("no network keeps the last data", await src.poll() === false && got === before && /cannot be reached/.test(state), state);
g.down = false;
g.status = 404;
check("a 404 says that a private repository needs a token", await src.poll() === false && /private repository needs a token/.test(state), state);
g.status = 403; g.headers = { "x-ratelimit-remaining": "0", "x-ratelimit-reset": String(Math.floor(Date.now() / 1000) + 600) };
check("a rate limit waits until the reset", await src.poll() === false && /limits the requests/.test(state) && src.waitUntil > Date.now() + 500000, state);
g.calls = [];
check("no request while the limit lasts", await src.poll() === false && g.calls.length === 0, g.calls);
src.waitUntil = 0; g.status = 0; g.headers = {};
check("the source comes back with the new data", await src.poll() === true && got.main.title === "Lumen 2" && state === "", state);

// A folder, a token, and a branch with no main.
const g2 = fakeGitHub();
g2.files = { "floor/state/main.json": "{}", "state/main.json": JSON.stringify({ title: "wrong" }) };
let got2 = null;
const tok = "github_pat_" + "A".repeat(30);
const src2 = new GitHubSource(ghConfig({ github: { repo: "acme/private", branch: "data", folder: "floor" } }), { fetch: g2.fetch, token: () => tok, onData: d => { got2 = d; } });
await src2.poll();
check("the folder of the settings is the root of the documents", got2 && JSON.stringify(got2.main) === "{}", got2);
check("the token goes only in the header Authorization, never in a URL", g2.calls.length === 2 && g2.calls.every(c => c.headers.Authorization === "Bearer " + tok && !c.url.includes(tok)), g2.calls);
const src3 = new GitHubSource(ghConfig({ github: { repo: "a/b" } }), { fetch: g2.fetch, token: () => "bad token\nX-Evil: 1" });
g2.calls = [];
await src3.poll();
check("a token with bad characters is not sent", !g2.calls[0].headers.Authorization, g2.calls[0]);
const g3 = fakeGitHub();
g3.files = { "river/a.json": "{}" };
let st3 = "";
await new GitHubSource(ghConfig({ github: { repo: "a/b" } }), { fetch: g3.fetch, onState: t => { st3 = t; } }).poll();
check("a branch with no state/main.json gives no data", /no state\/main.json/.test(st3), st3);
check("ghDocs skips a document that is not an object", ghDocs([[["river", "a"], [1]], [["main"], "x"]]).river.length === 0 && ghDocs([[["main"], "x"]]).main === null, "");

// The shared floor reads only state/floor, and needs no state/main.json.
const g4 = fakeGitHub();
g4.files = { "state/floor.json": JSON.stringify({ prs: [], tokens: { L: { context: 0.5 } } }), "state/main.json": "{ not read", "river/a.json": "{}" };
let got4 = null, st4 = "";
const src4 = new GitHubSource(ghConfig({ github: { repo: "a/b" } }), { fetch: g4.fetch, only: ["floor"], onData: d => { got4 = d; }, onState: t => { st4 = t; } });
check("only floor: one tree and one blob, and a bad main.json does not matter", await src4.poll() === true && g4.calls.length === 2 && Array.isArray(got4.floor.prs) && got4.main === null && got4.river.length === 0, g4.calls.map(c => c.url));
const g5 = fakeGitHub();
g5.files = { "state/main.json": "{}" };
const src5 = new GitHubSource(ghConfig({ github: { repo: "a/b" } }), { fetch: g5.fetch, only: ["floor"], onState: t => { st4 = t; } });
check("only floor with no state/floor.json gives no data and says so", await src5.poll() === false && /no state\/floor.json/.test(st4), st4);
check("the shared floor drops the token numbers with tokens false", JSON.stringify(shareFloor(got4.floor, false)) === '{"prs":[]}' && shareFloor(got4.floor, true).tokens.L.context === 0.5 && shareFloor([], true) === null && shareFloor(null, false) === null, "");

// The branch holds public data: write is off unless the setting is true.
check("write is off by default and on only with true", ghConfig({ github: { repo: "a/b" } }).write === false && ghConfig({ github: { repo: "a/b", write: "yes" } }).write === false && ghConfig({ github: { repo: "a/b", write: true } }).write === true, "");
check("floorState gives the floor and an empty main, or null", JSON.stringify(floorState({ floor: { prs: [] }, main: { title: "x" }, questions: [{ id: "q" }] })) === '{"main":{},"floor":{"prs":[]},"plan":[],"river":[],"questions":[],"inbox":[]}' && floorState({ main: {} }) === null && floorState(null) === null, "");

console.log(`tests/web/github.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
