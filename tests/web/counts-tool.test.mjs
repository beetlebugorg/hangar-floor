// SPDX-License-Identifier: MIT
//
// The counts tool (skills/hangar-floor/assets/counts.tcl) with a fake gh
// (the option --gh): a shell script that prints rows of @tsv for the PR
// list and for the issue list, and writes its arguments to a log. It
// needs ztcl on the PATH. No request leaves the machine.
// Run: node tests/web/counts-tool.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, writeFileSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const TOOL = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "skills", "hangar-floor", "assets", "counts.tcl");
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };

const dir = mkdtempSync(join(tmpdir(), "hf-counts-"));
const log = join(dir, "gh.log");
writeFileSync(join(dir, "gh"), `#!/bin/sh
echo "$*" >> "${log}"
case "$1 $2 $4 $6" in
  "pr list acme/lumen merged") printf '41\\t2026-12-02T08:00:00Z\\n40\\t2026-12-02T07:59:59Z\\n39\\t2026-12-02T22:00:00Z\\n' ;;
  "pr list acme/lumen-web merged") printf '17\\t2026-12-02T12:00:00Z\\n' ;;
  "pr list acme/lumen open") printf '2\\n' ;;
  "pr list acme/lumen-web open") ;;
  "issue list acme/lumen v0.4.0") printf '1\\tCLOSED\\t2026-12-01T10:00:00Z\\t2026-12-02T09:00:00Z\\ta\\n2\\tOPEN\\t2026-12-01T10:00:00Z\\t\\tThe exit "code"\\\\tnow\\n3\\tCLOSED\\t2026-12-01T10:00:00Z\\t2026-12-02T10:00:00Z\\tb\\n' ;;
  "issue list acme/lumen-web v0.4.0") printf '5\\tOPEN\\t2026-12-02T09:30:00Z\\t\\td\\n' ;;
  *) echo "unknown: $*" >&2; exit 1 ;;
esac
`, { mode: 0o755 });
const run = (...args) => { const r = spawnSync("ztcl", ["--allow", "file,channels,exec,clock", "--tclsh", TOOL, "--gh", join(dir, "gh"), ...args], { encoding: "utf8" }); return { code: r.status, out: (r.stdout || "") + (r.stderr || "") }; };
try {
  const base = ["-R", "lumen=acme/lumen", "-R", "lumen-web=acme/lumen-web", "--milestone", "v0.4.0", "--tz", "Europe/Berlin", "--day", "2026-12-02"];
  const a = run(...base);
  let j = null; try { j = JSON.parse(a.out); } catch (_) {}
  // The day of Berlin starts at 2026-12-01T23:00:00Z, so 40 counts too.
  check("the merges of the day, by repo", a.code === 0 && j && j.counts.merged === 4 && j.counts.merged_by_repo.lumen === 3 && j.counts.merged_by_repo["lumen-web"] === 1, a);
  check("the issues: closed, open, the dock, and the boxes", j && j.counts.issues_closed === 2 && j.counts.issues_open === 2 && j.dock === 2 && j.issues.length === 2 && j.issues[0].t === 'The exit "code"\tnow' && j.issues[1].repo === "lumen-web", j);
  const calls = readFileSync(log, "utf8");
  check("the PR list with mergedAt, not the search", /pr list -R acme\/lumen --state merged --limit 300 --json number,mergedAt/.test(calls) && !/search/.test(calls), calls);
  check("the issue list of the milestone, open and closed", /issue list -R acme\/lumen --milestone v0.4.0 --state all/.test(calls), calls);
  const floor = join(dir, "floor.json");
  writeFileSync(floor, JSON.stringify({ prs: [], dock: 19, release: "v0.4.0" }));
  const b = run(...base, "--into", floor);
  const f = JSON.parse(readFileSync(floor, "utf8"));
  check("--into writes the keys and keeps the others", b.code === 0 && f.dock === 2 && f.release === "v0.4.0" && Array.isArray(f.prs) && f.counts.merged === 4, [b, f]);
  const d = run(...base, "--start", "09:00", "--work-end", "20:00", "--qa-end", "00:00", "--now", "2026-12-02T10:00:00Z");
  let k = null; try { k = JSON.parse(d.out); } catch (_) {}
  check("with the shift the tool writes burn: samples from the start of work to now, and the candidates", d.code === 0 && k && k.burn.start === "2026-12-02T08:00:00Z" && k.burn.qa_end === "2026-12-02T23:00:00Z" && k.burn.samples.length === 5 && k.burn.samples[3].open === 3 && JSON.stringify(k.burn.samples[4]) === '{"t":"2026-12-02T10:00:00Z","open":2,"closed":2,"merged":2}' && k.burn.candidates.length === 1 && k.burn.candidates[0].n === 5, d);
  check("the open PRs give the closed issues", /pr list -R acme\/lumen --state open --limit 200 --json closingIssuesReferences/.test(readFileSync(log, "utf8")), "");
  check("the burn-down needs all three times", run(...base, "--work-end", "20:00").code === 1, "");
  check("a bad -R is refused", run("-R", "acme/lumen", "--milestone", "x").code === 1, "");
  check("no milestone gives the usage", /usage/.test(run("-R", "lumen=acme/lumen").out), "");
  const c = run("-R", "lumen=acme/other", "--milestone", "x", "--day", "2026-12-02");
  check("a failed gh stops the tool", c.code === 1 && /gh pr list/.test(c.out), c);
} finally {
  rmSync(dir, { recursive: true, force: true });
}
console.log(`tests/web/counts-tool.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
