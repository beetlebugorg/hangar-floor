// SPDX-License-Identifier: MIT
//
// The update routine of SKILL.md, from the files of a running setup to a
// correct floor: tick --init, the edits that --init asks for, one
// update, and --check with 0 faults. It uses the sample data of the
// skill and a fake gh, and stays offline.
// Run: node tests/web/tick-routine.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const TOOL = join(ROOT, "skills", "hangar-floor", "assets", "tick.tcl");
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got).slice(0, 600)); } };

const dir = mkdtempSync(join(tmpdir(), "hf-routine-"));
const NOW = "2026-12-02T15:00:00Z", D = "2026-12-02";
writeFileSync(join(dir, "gh"), `#!/bin/sh
case "$*" in
  *"pr list -R example-org/lumen --state merged"*) printf '40\\t${D}T08:00:00Z\\tVersion flag\\tbeetle\\n38\\t${D}T07:00:00Z\\tExit code\\tbeetle\\n' ;;
  *"pr list -R example-org/lumen --state open"*) printf '45\\tLong paths\\tfalse\\t${D}T09:00:00Z\\tbeetle\\t45\\n44\\tFont fallback\\tfalse\\t${D}T09:10:00Z\\tbeetle\\t44\\n41\\tColor fix\\tfalse\\t${D}T08:30:00Z\\tbeetle\\t39\\n43\\tWatch flag\\tfalse\\t${D}T08:40:00Z\\tbeetle\\t42\\n' ;;
  *"pr list -R example-org/lumen-web --state open"*) printf '17\\tDark theme\\tfalse\\t${D}T08:00:00Z\\tbeetle\\t\\n15\\tLanding page\\tfalse\\t${D}T07:00:00Z\\tbeetle\\t\\n' ;;
  *"issue list -R example-org/lumen --milestone v0.4.0"*"number,state"*) printf '45\\tOPEN\\t${D}T06:00:00Z\\t\\tLong paths\\n44\\tOPEN\\t${D}T06:00:00Z\\t\\tFont fallback\\n37\\tCLOSED\\t${D}T06:00:00Z\\t${D}T08:00:00Z\\tVersion\\n' ;;
esac
exit 0
`, { mode: 0o755 });
const tick = (...args) => { const r = spawnSync("ztcl", ["--allow", "file,channels,exec,clock", "--tclsh", TOOL, "--now", NOW, ...args], { encoding: "utf8", cwd: dir }); return { code: r.status, out: (r.stdout || "") + (r.stderr || "") }; };
try {
  // A running setup: the plan and the floor of the sample data.
  const sample = JSON.parse(readFileSync(join(ROOT, "skills", "hangar-floor", "assets", "sample-data.json"), "utf8"));
  mkdirSync(join(dir, "state")); mkdirSync(join(dir, "gates"));
  writeFileSync(join(dir, "state", "main.json"), JSON.stringify(sample.main));
  writeFileSync(join(dir, "state", "floor.json"), JSON.stringify(sample.floor));
  // The output of tools/gate.tcl (assets/gate.template.tcl).
  writeFileSync(join(dir, "gates", "lumen.log"), "ok    unit             12 s\nok    lint             3 s\n");
  writeFileSync(join(dir, "gates", "lumen-web.log"), "ok    unit             2 s\nFAIL  links            1 s   a broken link\ngate: 1 ok, 1 failed, 0 skipped\n");

  // 1. --init, and the list of what to check.
  const i = tick("--init");
  check("--init lists the old start and note of the gates", /the start and the note of each gate come from the old floor/.test(i.out), i.out);
  check("--init writes tick.json and names each item to check", i.code === 0 && /config.milestone is v0.4.0/.test(i.out) && /work.L is missing/.test(i.out) && /log of the gate lumen\b/.test(i.out), i.out);
  const t = JSON.parse(readFileSync(join(dir, "tick.json"), "utf8"));
  check("--init keeps no made key in the work", !("est_min" in t.work.W) && !("start" in t.work.W), t.work);
  check("--init gives each seat of the plan a status", JSON.stringify(Object.keys(t.status).sort()) === '["L","M","W"]' && t.config.seats === 3, t.status);

  // 2. The edits that --init asks for: the work of L and the logs. The
  // fake gh goes in config.gh, so no run reads the real GitHub.
  t.config.gh = join(dir, "gh");
  t.work.L = { t: "Gate of three PRs, then merge" };
  for (const g of t.gates) g.log = "gates/" + g.id + ".log";
  writeFileSync(join(dir, "tick.json"), JSON.stringify(t, null, 2));

  // 3. The check before the first update finds the old floor.
  const c0 = tick("--check");
  check("--check before the update finds the stale floor", c0.code === 1 && /lumen\/40 is merged and not shipped/.test(c0.out), c0.out);

  // 4. One update, then the check has no fault.
  const u = tick();
  check("the update writes the floor and the plan", u.code === 0 && /wrote \S*state\/floor.json/.test(u.out) && /wrote \S*state\/main.json/.test(u.out), u.out);
  const c1 = tick("--check");
  check("--check after the update: 0 faults", c1.code === 0 && /check: 0 faults/.test(c1.out), c1.out);
  const f = JSON.parse(readFileSync(join(dir, "state", "floor.json"), "utf8"));
  check("the floor: crates from GitHub, gates from the logs, and the work of L", f.prs.length === 8 && f.gates[1].lamp === "red" && f.gates[1].failed === "links" && f.work.L.t.startsWith("Gate") && f.updated === NOW, [f.prs.length, f.gates]);

  // 5. From another folder: the paths of tick.json are beside it, a log
  // that matches no file is reported, and stores.data makes data.json
  // for a page in a static folder.
  t.config.stores.data = "page/data.json";
  t.gates[0].log = "gates/none-*.log";
  writeFileSync(join(dir, "tick.json"), JSON.stringify(t, null, 2));
  const r = spawnSync("ztcl", ["--allow", "file,channels,exec,clock", "--tclsh", TOOL, "--now", NOW, "--file", join(dir, "tick.json")], { encoding: "utf8", cwd: tmpdir() });
  const out = (r.stdout || "") + (r.stderr || "");
  let data = null; try { data = JSON.parse(readFileSync(join(dir, "page", "data.json"), "utf8")); } catch (_) {}
  check("from another folder the stores are beside tick.json", r.status === 0 && new RegExp("wrote " + dir.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "/state/floor.json").test(out), out);
  check("a log that matches no file is reported", /no file matches the log of the gate lumen: gates\/none-\*\.log/.test(out), out);
  check("stores.data makes data.json with the floor, the plan, and empty lists", data && data.floor.updated === NOW && data.main.updated === NOW && Array.isArray(data.plan) && Array.isArray(data.river) && Array.isArray(data.questions), data && Object.keys(data));
} finally {
  rmSync(dir, { recursive: true, force: true });
}
console.log(`tests/web/tick-routine.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
