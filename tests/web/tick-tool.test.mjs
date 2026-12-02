// SPDX-License-Identifier: MIT
//
// The update tool (skills/hangar-floor/assets/tick.tcl) with a fake gh
// (the option --gh) and files in a new folder. It needs ztcl on the PATH.
// No request leaves the machine. The data branch is not tested here
// (tests/web/data-writer.test.mjs tests data.tcl with a local git repo).
// Run: node tests/web/tick-tool.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const TOOL = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "skills", "hangar-floor", "assets", "tick.tcl");
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };

const dir = mkdtempSync(join(tmpdir(), "hf-tick-"));
const log = join(dir, "gh.log");
writeFileSync(join(dir, "gh"), `#!/bin/sh
echo "$*" >> "${log}"
case "$*" in
  *"pr list -R acme/lumen --state merged"*) printf '38\\t2026-12-02T08:00:00Z\\tExit code\\twinbot\\n30\\t2026-11-30T08:00:00Z\\tOld\\twinbot\\n' ;;
  *"pr list -R acme/lumen --state open"*) printf '46\\tLong paths\\tfalse\\t2026-12-02T09:00:00Z\\tsomeone\\t45\\n41\\tColor\\ttrue\\t2026-12-02T08:30:00Z\\twinbot\\t\\n' ;;
  *"--json number,state"*) printf '45\\tOPEN\\t2026-12-01T10:00:00Z\\t\\tLong paths\\n44\\tOPEN\\t2026-12-01T10:00:00Z\\t\\tFonts\\n40\\tCLOSED\\t2026-12-01T10:00:00Z\\t2026-12-02T09:00:00Z\\tVer\\n' ;;
  *"--milestone v0.4.0"*"labels,comments"*) printf '45\\t\\tW\\testimate: 40 min, size S\\t2026-12-02T09:00:00Z\\n40\\t\\tW\\testimate: 30 min\\t2026-12-01T10:00:00Z\\n40\\t\\tW\\tactual: 45 min\\t2026-12-02T09:00:00Z\\n' ;;
  *) echo "unknown: $*" >&2; exit 1 ;;
esac
`, { mode: 0o755 });
const tick = {
  config: { repos: { lumen: "acme/lumen" }, milestone: "v0.4.0", tz: "Europe/Berlin", shift: { start: "09:00", work_end: "20:00", qa_end: "00:00" }, seats: 2, authors: { winbot: "W" },
    stores: { floor: join(dir, "state", "floor.json"), main: join(dir, "state", "main.json") }, release: "v0.4.0" },
  work: { W: { t: "Long paths", repo: "lumen", n: 45 }, M: "Fonts", L: { t: "Gate", helpers: [{ t: "Docs" }] } },
  gates: [{ id: "lumen", note: "one PR", start: "2026-12-02T09:50:00Z", checks: 3, log: join(dir, "gate.log"), prs: ["lumen/41"] }],
  queue: { "Windows session": [{ s: "now", t: "Long paths (lumen 45)" }] },
};
writeFileSync(join(dir, "tick.json"), JSON.stringify(tick));
writeFileSync(join(dir, "gate.log"), "ok unit\nFAIL lint: a long line\n");
const run = (...args) => { const r = spawnSync("ztcl", ["--allow", "file,channels,exec,clock", "--tclsh", TOOL, "--gh", join(dir, "gh"), "--file", join(dir, "tick.json"), "--now", "2026-12-02T10:00:00Z", ...args], { encoding: "utf8", cwd: dir }); return { code: r.status, out: (r.stdout || "") + (r.stderr || "") }; };
try {
  // A floor of the last update with keys that the tool does not make.
  mkdirSync(join(dir, "state"));
  writeFileSync(join(dir, "state", "floor.json"), JSON.stringify({ talk: [{ from: "L", to: "W", text: "hi" }], counts: { merged: 0, issues_open: 3, issues_closed: 0 }, updated: "2026-12-02T09:00:00Z", prs: [{ repo: "lumen", n: 38, stage: "gate" }] }));
  writeFileSync(join(dir, "state", "main.json"), JSON.stringify({ title: "T", updated: "2026-12-02T07:00:00Z", queue: {} }));
  const c = run("--check");
  check("--check reports the merged crate that is not shipped and the old plan, and writes nothing", c.code === 1 && /lumen\/38 is merged and not shipped/.test(c.out) && /the plan .* is older than the floor/.test(c.out) && /check: 2 faults/.test(c.out) && JSON.parse(readFileSync(join(dir, "state", "floor.json"), "utf8")).prs.length === 1, c);
  const a = run();
  const f = JSON.parse(readFileSync(join(dir, "state", "floor.json"), "utf8"));
  check("the line has the time, the numbers, and the changes", a.code === 0 && /11:00 am  ·  merged 1 \(\+1\)  ·  open 2 \(-1\)  ·  closed 1 \(\+1\)/.test(a.out), a);
  check("the floor keeps its own keys and has updated from the clock", f.talk.length === 1 && f.updated === "2026-12-02T10:00:00Z" && f.release === "v0.4.0", f);
  check("the crates come from GitHub: the gate, the seats, the draft, and the shipped crate of today", JSON.stringify(f.prs.map(p => [p.n, p.who, p.stage, p.note])) === '[[46,"W","bench",""],[41,"W","gate","draft"],[38,"W","shipped",""]]' && f.prs[0].est_min === 40, f.prs);
  check("the gate has the checks and the failed check from its log", f.gates[0].lamp === "red" && f.gates[0].checks.done === 1 && f.gates[0].checks.total === 3 && f.gates[0].failed === "lint: a long line", f.gates);
  check("the work gets the estimate and its start; helpers stay", f.work.W.est_min === 40 && f.work.W.start === "2026-12-02T09:00:00Z" && f.work.L.helpers[0].t === "Docs" && f.work.M === "Fonts", f.work);
  check("counts and burn with the forecast in hours", f.counts.merged === 1 && f.dock === 2 && f.burn.open_min === 40 && f.burn.factor === 1.5 && f.burn.seats === 2 && f.burn.no_estimate.length === 1 && f.shift.work_end === "2026-12-02T19:00:00Z", f.burn);
  const mn = JSON.parse(readFileSync(join(dir, "state", "main.json"), "utf8"));
  check("the plan gets the queue and the same updated; its other keys stay", mn.title === "T" && mn.updated === "2026-12-02T10:00:00Z" && mn.queue["Windows session"][0].t.startsWith("Long paths"), mn);
  const c2 = run("--check");
  check("after the update the check has no fault", c2.code === 0 && /check: 0 faults/.test(c2.out), c2);
  const d = run("--dry");
  check("--dry prints the floor", d.code === 0 && JSON.parse(d.out).updated === "2026-12-02T10:00:00Z", d.out.slice(0, 200));
  check("no tick.json gives a clear fault", /no .*nothing.json/.test(run("--file", join(dir, "nothing.json")).out), "");
} finally {
  rmSync(dir, { recursive: true, force: true });
}
console.log(`tests/web/tick-tool.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
