// SPDX-License-Identifier: MIT
//
// The estimates tool (skills/hangar-floor/assets/estimates.tcl) with a
// fake gh (the option --gh): a shell script that prints rows of @tsv for
// the issue list and writes its arguments to a log. It needs ztcl on the
// PATH. No request leaves the machine.
// Run: node tests/web/estimates-tool.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, writeFileSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const TOOL = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "skills", "hangar-floor", "assets", "estimates.tcl");
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };

const dir = mkdtempSync(join(tmpdir(), "hf-est-"));
const log = join(dir, "gh.log");
writeFileSync(join(dir, "gh"), `#!/bin/sh
echo "$*" >> "${log}"
case "$1 $2 $4" in
  "issue list acme/lumen") printf '1\\t\\tW\\testimate: 40 min to the PR, 120K output tokens, size S\\n1\\t\\tW\\tactual: 60 min to the PR, 180K output tokens, 1 rework\\n1\\t\\tL\\tgate: 48 min wait, 1 run\\n2\\tbug,ui\\tW\\testimate: 1 h, size M\\n2\\tbug,ui\\tW\\tactual: 3 h\\n' ;;
  "issue list acme/web") printf '9\\tdocumentation\\tbot\\testimate: 20 min, size XS, by M\\n9\\tdocumentation\\tbot\\tactual: 10 min\\n' ;;
  *) echo "unknown: $*" >&2; exit 1 ;;
esac
`, { mode: 0o755 });
const run = (...args) => { const r = spawnSync("ztcl", ["--allow", "file,channels,exec", "--tclsh", TOOL, "--gh", join(dir, "gh"), ...args], { encoding: "utf8" }); return { code: r.status, out: (r.stdout || "") + (r.stderr || "") }; };
try {
  const base = ["-R", "acme/lumen", "-R", "acme/web", "--milestone", "v0.4.0"];
  const a = run(...base, "--json");
  let j = null; try { j = JSON.parse(a.out); } catch (_) {}
  check("the table has one row for each session, kind, and size", a.code === 0 && j && j.table.length === 3 && JSON.stringify(j.table[0]) === '{"session":"M","kind":"docs","size":"XS","count":1,"estimate":20,"actual":10,"ratio":0.5}', a);
  check("the factor of each session", j && j.factors.W.factor === 2.25 && j.factors.W.count === 2 && j.factors.M.factor === 0.5, j && j.factors);
  const calls = readFileSync(log, "utf8");
  check("the issue list of the milestone with the comments", /issue list -R acme\/lumen --milestone v0.4.0 --state all --limit 1000 --json number,labels,comments/.test(calls), calls);
  const b = run(...base);
  check("the text form has the header, the rows, and the factors", b.code === 0 && /^session +kind/.test(b.out) && /W: factor 2.25 from 2 issues/.test(b.out), b);
  check("no milestone gives the usage", run("-R", "acme/lumen").code === 1, "");
  check("a bad -R is refused", run("-R", "lumen", "--milestone", "x").code === 1, "");
  check("a failed gh stops the tool", run("-R", "acme/other", "--milestone", "x").code === 1, "");
} finally {
  rmSync(dir, { recursive: true, force: true });
}
console.log(`tests/web/estimates-tool.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
