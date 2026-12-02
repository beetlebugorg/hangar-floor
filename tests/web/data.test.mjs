// SPDX-License-Identifier: MIT
//
// The checks of the settings and the Tcl text of web/data.mjs, with
// hostile data. Run: node tests/web/data.test.mjs
import { cfg, reposOf, placeOf, settings, plainText, tq, floorTcl, countsTcl, burnTcl, tokensTcl, gatesTcl, mainTcl, floorURL, PLACE0, tzLabel } from "../../web/data.mjs";

let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };
console.debug = () => {};

// The repos: only checked parts; at most 12.
const r = reposOf({ lumen: "example-org/lumen", "Bad Name": "a/b", web: "x/../y", dot: ".hidden/x", num: 7, ok2: "a-b/c.d" });
check("reposOf keeps only the checked entries", [...r.keys()].join(",") === "lumen,ok2", [...r.keys()]);
check("reposOf of a list or of nothing", reposOf([1]).size === 0 && reposOf(null).size === 0, "");
check("at most 12 repos", reposOf(Object.fromEntries(Array.from({ length: 20 }, (_, i) => ["r" + i, "o/r" + i]))).size === 12, "");
// The place: numbers for lat and lon, else Washington.
check("a place with no numbers is the default", placeOf({ name: "X", lat: "n", lon: 999 }) === PLACE0, "");
check("a place keeps its name and zone", placeOf({ name: "Berlin", lat: 52.5, lon: 13.4, tz: "Europe/Berlin" }).tz === "Europe/Berlin", "");
// The settings: main first, then #home; the zone of the place.
settings({ place: { name: "Berlin", lat: 52.5, lon: 13.4, tz: "Europe/Berlin" } }, { repos: { lumen: "example-org/lumen" } });
check("the zone comes from the place", cfg.TZ === "Europe/Berlin" && cfg.REPOS.has("lumen"), cfg.TZ);
settings({ tz: "Mars/Olympus" }, {});
check("an unknown zone gives the zone of the place", cfg.TZ === PLACE0.tz, cfg.TZ);
check("the label of a zone", tzLabel(new Date("2026-12-02T17:00:00Z")) === "ET", tzLabel(new Date()));
// Plain text and Tcl words: nothing of the data runs as code.
check("plainText drops tags and control characters", plainText("a<b>\u0001c", 10) === "a b c", plainText("a<b>\u0001c", 10));
check("tq quotes each special character", tq('[exec rm] $x {y} "z" \\') === '"\\[exec rm\\] \\$x \\{y\\} \\"z\\" \\\\"', tq('[exec rm] $x {y} "z" \\'));
// The floor of hostile data still gives one Tcl dict, and skips bad entries.
const hostile = { prs: [5, null, [1], { repo: "zz", n: {}, who: "Z", stage: "orbit", t: [1] }], issues: "x", lamps: { gate: "purple", ci: 5 }, status: { W: "dancing" }, weather: { kind: "hail", cloud: "lots" }, release_state: "flying", talk: [{ from: "Q", kind: "fax" }, 5], board: [{ label: "<b>X</b>", value: {} }, "bad"], dock: "many" };
const ft = floorTcl(hostile, new Date("2026-12-02T17:00:00Z"), "");
check("a hostile floor gives a dict with one PR", (ft.match(/\[dict create repo /g) || []).length === 1, ft.slice(0, 80));
check("an unknown weather kind is clear, and an unknown status is work", ft.includes(" kind clear ") && ft.includes("status [dict create W work"), "");
check("an unknown release state is empty", ft.includes(" release_state {}"), "");
check("a board label is plain text", ft.includes('label "b X /b"'), ft.match(/label "[^"]*"/));
// The tokens: a seat with a number context or used and limit; the rest has no entry.
const tk = tokensTcl({ L: { context: 0.41, limit: 1000000, out_today: 228000, at: "2026-12-02T17:00:00Z" }, M: { used: 150000, limit: 200000, out_today: "[exec]" }, W: { context: "full" }, Z: { context: 0.1 } });
check("the tokens of L and M, none of W and Z", tk.startsWith('[dict create L [dict create context 0.41 limit "1000000" used "" out_today "228000"') && tk.includes(" M [dict create context 0.75 ") && !tk.includes(" W ") && !tk.includes(" Z ") && !tk.includes("exec"), tk);
check("a context above 1 stops at 1; hostile tokens give an empty dict", tokensTcl({ L: { context: 3 } }).includes("context 1 ") && tokensTcl("x") === "[dict create ]" && tokensTcl([1]) === "[dict create ]", tokensTcl({ L: { context: 3 } }));
const withT = { tokens: { L: { context: 0.5 } } };
check("the floor has the tokens, and none when the owner keeps them off", floorTcl(withT, new Date(), "").includes(" tokens [dict create L ") && floorTcl(withT, new Date(), "", { tokens: false }).includes(" tokens [dict create] ") && floorTcl({}, new Date(), "").includes(" tokens [dict create ] "), "");
// The gates: 4 at most, checked ids, lamps, and numbers; bad entries skipped.
const gt = gatesTcl([{ id: "ztcl", label: "ztcl", lamp: "amber", note: "5 PRs", since: "2026-12-02T17:00:00Z", checks: { done: 25, total: 41 } }, 7, { id: "bad id!", lamp: "purple", checks: { done: 50, total: 41 }, failed: "<b>suite</b>" }, { id: "c" }, { id: "d" }, { id: "e" }]);
check("the gates keep 4 entries and skip a bad one", (gt.match(/\[dict create id /g) || []).length === 4 && gt.includes('id "ztcl" label "ztcl" lamp amber note "5 PRs" since_s 1796230800 done "25" total "41"'), gt.slice(0, 160));
check("a bad id, lamp, count, and failed name are made safe", gt.includes('id "g1" label "g1" lamp {}') && gt.includes('done "41" total "41" failed "b suite /b"') && gt.includes('id "d"') && !gt.includes('"e"'), gt);
check("no gates key gives an empty list, and a crate keeps its gate", gatesTcl(undefined) === "[list ]" && floorTcl({ prs: [{ repo: "a", n: 1, stage: "gate", gate: "ztcl" }] }, new Date(), "").includes(' gate "ztcl" '), "");
// The whole page: a title, read-only without a store, and the zone label.
const out = mainTcl({ main: { title: "<i>Shop</i>", repos: { lumen: "example-org/lumen" } }, river: [{ k: "release", t: "2026-12-02T01:00:00Z", r: "x", b: {} }, 7], plan: {}, questions: [{ options: "x" }], inbox: null, floor: null }, { home: {}, homeTitle: "T", store: false });
check("the title is plain text", out.title === "i Shop /i", out.title);
check("no store: read-only", out.tcl.includes("set ::READONLY 1"), "");
check("one river entry, kind release", (out.tcl.match(/kind "release"/g) || []).length === 1, "");
check("with no title and no store the title is Hangar Floor", mainTcl({ main: {} }, { home: {}, homeTitle: "Live", store: false }).title === "Hangar Floor", "");
check("with a store the title is the <title> of the page", mainTcl({ main: {} }, { home: {}, homeTitle: "Live", store: true }).title === "Live", "");
// The addresses: only checked repos and integer numbers.
settings({ repos: { lumen: "example-org/lumen" } }, {});
check("a PR address", floorURL({ kind: "pr", repo: "lumen", n: "44" }) === "https://github.com/example-org/lumen/pull/44", floorURL({ kind: "pr", repo: "lumen", n: "44" }));
check("no address for an unknown repo, kind, or number", ["zz", "lumen"].every(repo => floorURL({ kind: "pr", repo: repo === "zz" ? "zz" : repo, n: repo === "zz" ? "1" : "1.5" }) === "") && floorURL({ kind: "x", repo: "lumen", n: "1" }) === "", "");
// The numbers of the day: only whole numbers from 0, and only the repos of the setting.
settings({ repos: { lumen: "acme/lumen" } }, {});
check("counts keeps the good numbers and the known repos", countsTcl({ merged: 70, issues_open: 20, issues_closed: -1, merged_by_repo: { lumen: 52, other: 3, "lumen x": 1 } }) === "[dict create merged 70 issues_open 20 merged_by_repo [dict create lumen 52]]" && countsTcl("x") === "[dict create ]" && countsTcl({ merged: "70" }) === "[dict create ]", countsTcl({ merged: 70, issues_open: 20, merged_by_repo: { lumen: 52 } }));
check("the floor passes the counts to the app", floorTcl({ counts: { merged: 7 } }, new Date(), "").includes(" counts [dict create merged 7] "), "");

// The burn-down: the times in seconds and as words, good samples only, and no chart without a shift.
const bt = burnTcl({ start: "2026-12-02T08:00:00Z", work_end: "2026-12-02T20:00:00Z", qa_end: "2026-12-02T22:00:00Z", samples: [{ t: "2026-12-02T08:00:00Z", open: 5, closed: 1, merged: 2 }, { t: "x", open: 1, closed: 1 }, { t: "2026-12-02T09:00:00Z", open: -1, closed: 0 }], candidates: [{ repo: "lumen", n: 3, t: "a <b>b</b>" }] });
check("burn gives the shift, the good samples, and the candidates", bt.startsWith("[dict create start_s " + Date.parse("2026-12-02T08:00:00Z") / 1000 + " work_end_s " + Date.parse("2026-12-02T20:00:00Z") / 1000 + " qa_end_s " + Date.parse("2026-12-02T22:00:00Z") / 1000 + " ") && bt.includes(" samples [list [dict create t " + Date.parse("2026-12-02T08:00:00Z") / 1000 + " open 5 closed 1 merged 2]] ") && bt.includes('t "a b"') && burnTcl({ samples: [] }) === "[dict create]" && burnTcl(null) === "[dict create]", bt);
check("the floor passes burn to the app", floorTcl({}, new Date(), "").includes(" burn [dict create] "), "");

// The work of now: a text, or an object that names its issue or PR.
const wkt = floorTcl({ work: { W: { t: "Long paths", repo: "lumen", n: 45 }, M: "Fonts", L: { t: "x", repo: "lumen", n: -1 } } }, new Date(), "");
check("work takes a text or an object, and workref names the PR", wkt.includes(' work [dict create W "Long paths" M "Fonts" L "x"] ') && wkt.includes(' workref [dict create W [dict create repo "lumen" n 45] M {} L {}] '), wkt.slice(wkt.indexOf(" work "), wkt.indexOf(" status ")));

const est = floorTcl({ work: { W: { t: "a", est_min: 40, start: "2026-12-02T10:00:00Z" }, M: { t: "b", est_min: 0 }, L: "c" }, prs: [{ repo: "lumen", n: 1, who: "W", stage: "bench", est_min: 40, actual_min: 65 }, { repo: "lumen", n: 2, who: "W", stage: "bench", est_min: "x" }] }, new Date(), "");
check("workest has the estimate and the start; a bad estimate is none", est.includes(" workest [dict create W [dict create est_min 40 start_s " + Date.parse("2026-12-02T10:00:00Z") / 1000 + "] M {} L {}] "), est.slice(est.indexOf(" workest "), est.indexOf(" status ")));
check("a PR keeps its estimate and actual time; a bad one is {}", est.includes(" est_min 40 actual_min 65]") && est.includes(" est_min {} actual_min {}]"), est.slice(0, 400));
const bh = burnTcl({ start: "2026-12-02T08:00:00Z", work_end: "2026-12-02T20:00:00Z", qa_end: "2026-12-02T22:00:00Z", open_min: 540, factor: 1.4, seats: 3 });
const bx = burnTcl({ start: "2026-12-02T08:00:00Z", work_end: "2026-12-02T20:00:00Z", qa_end: "2026-12-02T22:00:00Z", open_min: -5, factor: 99, seats: 3 });
check("burn keeps open_min, factor, and seats when they are good", bh.endsWith(" open_min 540 factor 1.4 seats 3 no_estimate [dict create count 0 list [list ]]]") && !bx.includes("open_min") && !bx.includes("factor"), [bh.slice(-60), bx.slice(-60)]);

const bn = burnTcl({ start: "2026-12-02T08:00:00Z", work_end: "2026-12-02T20:00:00Z", qa_end: "2026-12-02T22:00:00Z", open_min: 60, no_estimate: [{ repo: "lumen", n: 5, t: "x" }, "bad", { repo: "web", n: 6 }] });
check("burn counts and lists the open issues with no estimate", bn.endsWith(' no_estimate [dict create count 2 list [list [dict create repo "lumen" n "5"] [dict create repo "web" n "6"]]]]'), bn.slice(-120));

const hp = floorTcl({ work: { L: { t: "Gate", helpers: [{ t: "Build <b>x</b>", repo: "lumen", n: 47 }, { t: "Docs", n: -2 }, "bad", { t: "a" }, { t: "b" }] }, W: "text" } }, new Date(), "");
check("helpers: at most 3 objects of text, repo, and a good number", hp.includes(' helpers [dict create W {} M {} L [list [dict create t "Build x" repo "lumen" n 47] [dict create t "Docs" repo "" n {}] [dict create t "a" repo "" n {}]]] '), hp.slice(hp.indexOf(" helpers "), hp.indexOf(" status ")));
check("updated_s is the time of the floor data", floorTcl({ updated: "2026-12-02T10:00:00Z" }, new Date(), "").includes(" updated_s " + Date.parse("2026-12-02T10:00:00Z") / 1000 + " "), "");

console.log(`tests/web/data.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
