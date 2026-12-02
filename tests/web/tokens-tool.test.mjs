// SPDX-License-Identifier: MIT
//
// The token tool (skills/hangar-floor/assets/tokens.tcl) run as the texts
// give it: ztcl --allow file,channels,clock --tclsh tokens.tcl. It needs
// ztcl on the PATH. ztcl test runs its files with no capability, so this
// run of the tool is here. Run: node tests/web/tokens-tool.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const TOOL = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "skills", "hangar-floor", "assets", "tokens.tcl");
const run = (allow, ...args) => { const r = spawnSync("ztcl", ["--allow", allow, "--tclsh", TOOL, ...args], { encoding: "utf8" }); return { code: r.status, out: (r.stdout || "") + (r.stderr || "") }; };
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };

const dir = mkdtempSync(join(tmpdir(), "hf-tokens-"));
const file = join(dir, "a.jsonl");
// An entry of a past day: out_today is 0 on each day of a run.
writeFileSync(file, JSON.stringify({ type: "assistant", timestamp: "2020-01-02T14:02:10Z", message: { id: "msg_01A", role: "assistant", usage: { input_tokens: 2, cache_creation_input_tokens: 578, cache_read_input_tokens: 336760, output_tokens: 212 } } }) + "\n");
try {
  const a = run("file,channels,clock", "--limit", "1000000", "--file", file);
  check("with clock and --file the tool prints the JSON line", a.code === 0 && /^\{"context": 0\.34, "limit": 1000000, "used": 337552, "out_today": 0, "at": "2020-01-02T14:02:10Z"\}\n$/.test(a.out), a);
  const b = run("file,channels,clock", "--dir", dir);
  check("with clock and --dir the tool reads the newest transcript", b.code === 0 && b.out.startsWith('{"context": 1.00, "limit": 200000, "used": 337552'), b);
  const c = run("file,channels", "--file", file);
  check("without clock the tool stops and names the full command", c.code === 1 && c.out.includes("ztcl --allow file,channels,clock --tclsh tokens.tcl"), c);
  const h = run("file,channels,clock", "--help");
  check("the help gives the full command", h.code === 0 && h.out.startsWith("usage: ztcl --allow file,channels,clock --tclsh tokens.tcl"), h);
} finally {
  rmSync(dir, { recursive: true, force: true });
}
console.log(`tests/web/tokens-tool.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
