// SPDX-License-Identifier: MIT
//
// The examples of the docs run, so that they cannot go out of date. Each
// ```sh block after a line <!-- run --> runs with sh, in the order of
// its page, in one new folder for each page. The folder has the tools of
// the skill in assets/, the sample data in state/, a focus.txt, and a
// tclsh that runs ztcl and gives the GitHub tools a fake gh. It also has
// the gate template as tools/gate.tcl, with a Makefile and a
// tools/web-test.mjs whose checks pass, so the example of gate.md runs
// the template as it is. The folder is work/ in a new temporary folder,
// so a path such as ../gate-logs stays in that temporary folder. No
// example reads the real GitHub. A block passes when it exits with 0.
// Run: node tests/web/doc-examples.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, readdirSync, cpSync, rmSync, symlinkSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname, relative } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const SKILL = join(ROOT, "skills", "hangar-floor");
const pages = [
  ...readdirSync(join(ROOT, "docs")).filter(f => f.endsWith(".md")).map(f => join(ROOT, "docs", f)),
  ...readdirSync(join(SKILL, "references")).filter(f => f.endsWith(".md")).map(f => join(SKILL, "references", f)),
  join(SKILL, "SKILL.md"), join(SKILL, "assets", "site", "README.md"),
];

// The blocks of a page after a <!-- run --> line.
export function blocks(text) {
  const lines = text.split("\n"), out = [];
  for (let i = 0; i < lines.length; i++) {
    if (!/^\s*<!--\s*run\s*-->\s*$/.test(lines[i])) continue;
    let j = i + 1;
    while (j < lines.length && lines[j].trim() === "") j++;
    if (j >= lines.length || !/^\s*```sh\s*$/.test(lines[j])) { out.push({ line: i + 1, error: "no ```sh block after <!-- run -->" }); continue; }
    const body = [];
    for (j++; j < lines.length && !/^\s*```\s*$/.test(lines[j]); j++) body.push(lines[j].trim());
    out.push({ line: i + 1, body: body.join("\n") });
  }
  return out;
}

function workspace() {
  const w = join(mkdtempSync(join(tmpdir(), "hf-docex-")), "work");
  mkdirSync(w);
  mkdirSync(join(w, "tools"));
  cpSync(join(SKILL, "assets", "gate.template.tcl"), join(w, "tools", "gate.tcl"));
  writeFileSync(join(w, "Makefile"), "all:\n\t@echo built\ntest:\n\t@echo tested\nlint:\n\t@echo linted\n");
  writeFileSync(join(w, "tools", "web-test.mjs"), "console.log('web ok');\n");
  cpSync(join(SKILL, "assets"), join(w, "assets"), { recursive: true, filter: s => !s.includes(join("assets", "site")) });
  cpSync(join(ROOT, "lib"), join(w, "assets", "lib"), { recursive: true });
  const sample = JSON.parse(readFileSync(join(SKILL, "assets", "sample-data.json"), "utf8"));
  sample.floor.work.L = { t: "Gate of three PRs, then merge" };
  mkdirSync(join(w, "state")); mkdirSync(join(w, "bin"));
  writeFileSync(join(w, "state", "main.json"), JSON.stringify(sample.main));
  writeFileSync(join(w, "state", "floor.json"), JSON.stringify(sample.floor));
  writeFileSync(join(w, "focus.txt"), "Long paths\nFont fallback\nThe release\nDocs\nQA\n");
  const gh = join(w, "bin", "fake-gh");
  writeFileSync(gh, `#!/bin/sh\necho "$*" >> "${join(w, "gh.log")}"\ncase "$*" in --version*) echo "gh version 2.0.0 (fake)" ;; *"/milestones?"*) printf 'v0.4.0\\t4\\topen\\t2\\t3\\t2026-12-02T16:00:00Z\\tDay one\\nv0.5.0\\t5\\topen\\t0\\t0\\t-\\tDay two\\n' ;; esac\nexit 0\n`, { mode: 0o755 });
  // The gate needs the environment in exec: ztcl gives it under the name
  // tclsh, so the gate runs through a link with that name.
  const ztcl = spawnSync("sh", ["-c", "command -v ztcl"], { encoding: "utf8" }).stdout.trim();
  mkdirSync(join(w, "..", "run"));
  symlinkSync(ztcl, join(w, "..", "run", "tclsh"));
  writeFileSync(join(w, "bin", "tclsh"), `#!/bin/sh
case "$1" in
  *gate.tcl) exec "${join(w, "..", "run", "tclsh")}" "$@" ;;
  *tick.tcl|*counts.tcl|*estimates.tcl|*milestones.tcl) exec ztcl --allow file,channels,exec,clock --tclsh "$@" --gh "${gh}" ;;
esac
exec ztcl --allow file,channels,exec,clock --tclsh "$@"
`, { mode: 0o755 });
  return w;
}

let fail = 0, n = 0;
for (const page of pages) {
  const bs = blocks(readFileSync(page, "utf8"));
  if (!bs.length) continue;
  const w = workspace();
  try {
    for (const b of bs) {
      n++;
      const where = relative(ROOT, page) + ":" + b.line;
      if (b.error) { fail++; console.log("FAIL " + where + ": " + b.error); continue; }
      const r = spawnSync("sh", ["-e", "-c", b.body], { cwd: w, encoding: "utf8", env: { ...process.env, PATH: join(w, "bin") + ":" + process.env.PATH } });
      if (r.status !== 0) { fail++; console.log("FAIL " + where + " (exit " + r.status + ")\n" + b.body + "\n" + ((r.stdout || "") + (r.stderr || "")).slice(0, 800)); }
    }
  } finally {
    rmSync(dirname(w), { recursive: true, force: true });
  }
}
console.log(`tests/web/doc-examples.test.mjs: ${n} examples, ${fail} failed`);
process.exit(fail || !n ? 1 : 0);
