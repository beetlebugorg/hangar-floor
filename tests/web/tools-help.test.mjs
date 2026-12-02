// SPDX-License-Identifier: MIT
//
// The page of the tools of the doc site and the --help of each tool say
// the same: both come from the comment at the top of the tool. The test
// builds the site, takes the block of each tool from tools.html, and
// compares it with the output of --help.
// Run: node tests/web/tools-help.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const ASSETS = join(ROOT, "skills", "hangar-floor", "assets");
const TOOLS = ["tick", "counts", "estimates", "tokens", "milestones", "data", "serve", "gate.template"];
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got).slice(0, 600)); } };
const unescape = s => s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&amp;/g, "&");

const out = mkdtempSync(join(tmpdir(), "hf-tools-"));
try {
  const b = spawnSync("ztcl", ["--allow", "file,channels", "--tclsh", join(ROOT, "tools", "build-site.tcl"), out], { encoding: "utf8" });
  check("the site builds", b.status === 0, b.stderr);
  const page = readFileSync(join(out, "tools.html"), "utf8");
  for (const t of TOOLS) {
    const m = page.match(new RegExp("assets/" + t.replace(".", "\\.") + "\\.tcl</h2>\\s*<pre><code>([\\s\\S]*?)</code></pre>"));
    const r = spawnSync("ztcl", ["--allow", "file,channels,exec,clock", "--tclsh", join(ASSETS, t + ".tcl"), "--help"], { encoding: "utf8", cwd: out });
    check(t + ": --help exits with 0", r.status === 0, r.stderr);
    check(t + ": the page and --help agree", m && unescape(m[1]).trim() === (r.stdout || "").trim(), [m && m[1].slice(0, 120), (r.stdout || "").slice(0, 120)]);
  }
} finally {
  rmSync(out, { recursive: true, force: true });
}
console.log(`tests/web/tools-help.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
