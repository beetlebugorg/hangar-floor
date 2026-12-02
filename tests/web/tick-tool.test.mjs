// SPDX-License-Identifier: MIT
//
// The update tool (skills/hangar-floor/assets/tick.tcl) with a fake gh
// (the option --gh) and files in a new folder. It needs ztcl on the PATH.
// No request leaves the machine. The data branch is not tested here
// (tests/web/data-writer.test.mjs tests data.tcl with a local git repo).
// Run: node tests/web/tick-tool.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, rmSync, utimesSync } from "node:fs";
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
  *"acme/other"*) echo "unknown: $*" >&2; exit 1 ;;
  *) ;;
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
const run = (...args) => { const r = spawnSync("ztcl", ["--allow", "file,channels,exec,clock", "--tclsh", TOOL, "--gh", join(dir, "gh"), "--file", join(dir, "tick.json"), "--now", "2026-12-02T10:00:00Z", ...args], { encoding: "utf8", cwd: dir }); return { code: r.status, out: (r.stdout || "") + (r.stderr || ""), stdout: r.stdout || "", stderr: r.stderr || "" }; };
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
  // --print-patch: the keys that changed since the last update only.
  writeFileSync(join(dir, "gate.log"), "ok unit\nok lint\nok e2e\n");
  const pp = run("--print-patch", "--now", "2026-12-02T10:15:00Z");
  let pj = null; try { pj = JSON.parse(pp.stdout); } catch (_) {}
  check("--print-patch prints one JSON object with the changed keys only", pp.code === 0 && pj && JSON.stringify(Object.keys(pj.floor).sort()) === '["burn_sample","gates","lamp_notes","lamps","updated"]' && pj.floor.gates[0].lamp === "green" && pj.floor.lamps.gate === "green" && pj.floor.lamp_notes.gate === "the gate: lumen passed" && JSON.stringify(pj.main) === '{"updated":"2026-12-02T10:15:00Z"}' && /merged 1/.test(pp.stderr), pp);
  // burn_sample: only the samples of burn changed; the store keeps the
  // first "at" samples and adds the new ones.
  const before = JSON.parse(readFileSync(join(dir, "state", "floor.json"), "utf8"));
  const p3 = run("--print-patch", "--now", "2026-12-02T10:20:00Z");
  const after = JSON.parse(readFileSync(join(dir, "state", "floor.json"), "utf8"));
  let s3 = null; try { s3 = JSON.parse(p3.stdout).floor.burn_sample; } catch (_) {}
  const applied = s3 && { ...before.burn, samples: [...before.burn.samples.slice(0, s3.at), ...s3.samples] };
  check("burn_sample applied to the old burn gives the new burn", p3.code === 0 && applied && JSON.stringify(applied) === JSON.stringify(after.burn), [p3.stdout.slice(0, 300)]);
  const p4 = run("--print-patch", "--patch-skip", "burn", "--now", "2026-12-02T10:25:00Z");
  let j4 = null; try { j4 = JSON.parse(p4.stdout).floor; } catch (_) {}
  check("--patch-skip burn leaves burn out of the patch", p4.code === 0 && j4 && !("burn" in j4) && !("burn_sample" in j4) && j4.updated === "2026-12-02T10:25:00Z", p4.stdout.slice(0, 300));
  // The board, a gate log as a glob (the newest file wins) with its own
  // patterns, and the weather command.
  const t5 = JSON.parse(readFileSync(join(dir, "tick.json"), "utf8"));
  mkdirSync(join(dir, "k1")); mkdirSync(join(dir, "k2"));
  writeFileSync(join(dir, "k1", "gate.out"), "build=1\n");
  writeFileSync(join(dir, "k2", "gate.out"), "build=0\nstyle=0\nend\n");
  utimesSync(join(dir, "k1", "gate.out"), new Date(2026, 0, 1), new Date(2026, 0, 1));
  t5.gates.push({ id: "web", start: "2026-12-02T10:00:00Z", log: join(dir, "k*", "gate.out"), patterns: { done: "^[a-z]+=0$", failed: "^([a-z]+)=[1-9]", end: "^end$" } });
  writeFileSync(join(dir, "wx.sh"), "#!/bin/sh\necho 'a note' >&2\necho '{\"kind\": \"rain\", \"text\": \"Rain\"}'\n", { mode: 0o755 });
  t5.config.weather_cmd = ["sh", join(dir, "wx.sh")];
  writeFileSync(join(dir, "tick.json"), JSON.stringify(t5));
  const d5 = run("--dry", "--now", "2026-12-02T10:30:00Z");
  let f5 = null; try { f5 = JSON.parse(d5.stdout); } catch (_) {}
  check("the board has the merges of each repo and the issues of the milestone", f5 && JSON.stringify(f5.board) === '[{"label":"MERGED TODAY","value":"1 LUMEN"},{"label":"ISSUES OF V0.4.0","value":"1 CLOSED, 2 OPEN"}]', f5 && f5.board);
  check("a glob log: the newest file, its own patterns, and green at its end line", f5 && f5.gates[1].lamp === "green" && !f5.gates[1].failed && f5.lamps.gate === "green", f5 && f5.gates);
  check("the weather comes from config.weather_cmd", f5 && f5.weather.kind === "rain", f5 && f5.weather);
  t5.config.weather_cmd = ["sh", "-c", "exit 3"];
  writeFileSync(join(dir, "tick.json"), JSON.stringify(t5));
  const d6 = run("--dry", "--now", "2026-12-02T10:30:00Z");
  check("a failed weather command keeps the weather and says so", d6.code === 0 && /weather command failed/.test(d6.stderr), d6.stderr);
  delete t5.config.weather_cmd; t5.gates.pop();
  writeFileSync(join(dir, "tick.json"), JSON.stringify(t5));
  // --init: a first tick.json from the files of the setup.
  const ti = join(dir, "tick2.json");
  writeFileSync(join(dir, "state", "main.json"), JSON.stringify({ repos: { lumen: "acme/lumen" }, tz: "Europe/Berlin", queue: { W: [{ s: "now", t: "x" }] } }));
  const it = run("--init", "--file", ti, "--main", join(dir, "state", "main.json"), "--floor", join(dir, "state", "floor.json"));
  const tj = JSON.parse(readFileSync(ti, "utf8"));
  check("--init writes tick.json from the plan and the floor", it.code === 0 && /check config.milestone \(v0.4.0\)/.test(it.stdout) && tj.config.repos.lumen === "acme/lumen" && tj.config.shift.work_end === "20:00" && tj.config.shift.start === "09:00" && tj.gates[0].prs[0] === "lumen/41" && tj.work.W.repo === "lumen" && tj.queue.W[0].t === "x", [it, tj]);
  check("--init keeps a tick.json that is there", run("--init", "--file", ti, "--main", join(dir, "state", "main.json"), "--floor", join(dir, "state", "floor.json")).code === 1, "");
  // The data branch: a bare repository is the remote, through a path.
  const ENV = { PATH: process.env.PATH, GIT_CONFIG_NOSYSTEM: "1", GIT_CONFIG_GLOBAL: "/dev/null", HOME: "/nonexistent" };
  const git = (cwd, ...a) => { const r = spawnSync("git", a, { cwd, encoding: "utf8", env: ENV }); if (r.status !== 0) throw new Error("git " + a.join(" ") + ": " + r.stderr); return r.stdout.trim(); };
  const remote = join(dir, "remote.git"), clone = join(dir, "clone");
  git(dir, "init", "-q", "--bare", "-b", "main", remote);
  git(dir, "init", "-q", "-b", "main", clone);
  git(clone, "config", "user.name", "Test Coordinator");
  git(clone, "config", "user.email", "coordinator@example.invalid");
  git(clone, "remote", "add", "origin", remote);
  writeFileSync(join(clone, "README.md"), "x\n");
  git(clone, "add", "README.md");
  git(clone, "commit", "-q", "-m", "Start");
  git(clone, "push", "-q", "origin", "main");
  writeFileSync(join(dir, "tick.json"), JSON.stringify({ ...tick, config: { ...tick.config, stores: { ...tick.config.stores, github: { clone, branch: "floor-data" } } } }));
  const g = run("--now", "2026-12-02T10:30:00Z");
  const files = git(remote, "ls-tree", "-r", "--name-only", "floor-data");
  const pub = JSON.parse(git(remote, "show", "floor-data:state/floor.json"));
  check("the data branch gets the floor with its public keys only, in one run", g.code === 0 && /pushed [0-9a-f]+ to origin floor-data: 1 documents/.test(g.out) && files === "state/floor.json" && pub.updated === "2026-12-02T10:30:00Z" && !("talk" in pub) && pub.prs.length === 3, [g, files]);
  check("the branch has no plan, and the work tree of the clone stays clean", !files.includes("main") && git(clone, "status", "--porcelain") === "", "");
  const ex = run("--check", "--file", join(dirname(TOOL), "tick.example.json"));
  check("the example tick.json is ready: it reads, and its check has no fault", ex.code === 0 && /check: 0 faults/.test(ex.out), ex);
  check("no tick.json gives a clear fault", /no .*nothing.json/.test(run("--file", join(dir, "nothing.json")).out), "");
} finally {
  rmSync(dir, { recursive: true, force: true });
}
console.log(`tests/web/tick-tool.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
