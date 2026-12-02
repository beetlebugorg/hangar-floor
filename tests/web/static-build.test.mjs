// SPDX-License-Identifier: MIT
//
// The static build for S3 (tools/build-app.tcl static) and the dry run of
// tools/deploy-aws.tcl. Only the dry run: no AWS command runs. It needs
// ztcl and git on the PATH. Run: node tests/web/static-build.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, writeFileSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };
const ztcl = (allow, ...a) => { const r = spawnSync("ztcl", ["--allow", allow, "--tclsh", ...a], { cwd: ROOT, encoding: "utf8" }); return { code: r.status, out: (r.stdout || "") + (r.stderr || "") }; };

const top = mkdtempSync(join(tmpdir(), "hf-static-"));
try {
  const out = join(top, "out"), home = join(top, "home.json");
  writeFileSync(home, '{"title": "Lumen floor",\n "home": {"github": {"repo": "acme/lumen"}}}\n');
  const b = ztcl("file,channels,exec", "tools/build-app.tcl", "static", out, "--home", home);
  check("the build runs", b.code === 0, b);
  const a = readdirSync(join(out, "a")).sort();
  check("a/ has the eight files, each with a hash in its name", a.length === 8 && ["app", "share", "river", "webgpu", "ztk"].every(k => a.some(f => new RegExp("^" + k + "\\.[0-9a-f]{12}\\.").test(f))), a);
  const html = readFileSync(join(out, "index.html"), "utf8");
  const ztk = readFileSync(join(out, "a", a.find(f => /^ztk\..*\.js$/.test(f))), "utf8");
  const app = readFileSync(join(out, "a", a.find(f => /^app\..*\.js$/.test(f))), "utf8");
  check("index.html has no inline script or style, and its policy", !/<script type="module">/.test(html) && !/<style>/.test(html) && /<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self' 'wasm-unsafe-eval';[^"]*connect-src 'self' https:\/\/api\.github\.com;/.test(html) && /<script type="module" src="a\/app\.[0-9a-f]{12}\.js"><\/script>/.test(html), html.slice(0, 400));
  const floor = readFileSync(join(out, "floor.html"), "utf8");
  const share = readFileSync(join(out, "a", a.find(f => /^share\..*\.js$/.test(f))), "utf8");
  check("floor.html is the shared floor, with its own script, no inline script, and the policy", /<script type="module" src="a\/share\.[0-9a-f]{12}\.js"><\/script>/.test(floor) && !/<script type="module">/.test(floor) && floor.includes('id="snapshot"') && floor.includes("Content-Security-Policy") && /import\("\.\/ztk\.[0-9a-f]{12}\.js"\)/.test(share) && share.includes('only: ["floor"]'), floor.slice(0, 300));
  check("index.html has the settings", html.includes('<script type="application/json" id="home">{"github": {"repo": "acme/lumen"}}</script>') && html.includes("<title>Lumen floor</title>"), "");
  check("ztk.js names the hashed engine files", /"\.\/webgpu\.[0-9a-f]{12}\.js"/.test(ztk) && (ztk.match(/"\.\/ztk\.[0-9a-f]{12}\.wasm"/g) || []).length === 2 && !ztk.includes('"./ztk.wasm"'), "");
  check("the page script names the hashed ztk.js and river.tcl", /import\("\.\/ztk\.[0-9a-f]{12}\.js"\)/.test(app) && /fetch\("a\/river\.[0-9a-f]{12}\.tcl"\)/.test(app), "");
  check("a second build into the same folder is refused", ztcl("file,channels,exec", "tools/build-app.tcl", "static", out, "--home", home).code === 1, "");

  const d = ztcl("file,channels", "tools/deploy-aws.tcl", "floor-bucket", "E1ABCDEF2GHIJK", "--dir", out);
  const lines = d.out.trim().split("\n");
  check("the dry run is the default and runs nothing", d.code === 0 && lines[0].startsWith("# A dry run") && lines.length === 8, d);
  check("the files of a/ go first, with a cache time of a year", lines.slice(1, 5).every(l => l.startsWith("aws s3 sync " + out + "/a s3://floor-bucket/a ") && l.includes("immutable")), lines);
  check("the pages then, with 60 seconds, and one invalidation last", lines[5].startsWith("aws s3 cp " + out + "/floor.html s3://floor-bucket/floor.html") && lines[6].startsWith("aws s3 cp " + out + "/index.html s3://floor-bucket/index.html") && lines[6].includes("max-age=60") && lines[7] === "aws cloudfront create-invalidation --distribution-id E1ABCDEF2GHIJK --paths /floor.html /index.html /", lines);
  check("a bad bucket is refused", ztcl("file,channels", "tools/deploy-aws.tcl", "Bad_Bucket", "E1ABCDEF2GHIJK", "--dir", out).code === 1, "");
  check("a folder that is no build is refused", ztcl("file,channels", "tools/deploy-aws.tcl", "floor-bucket", "E1ABCDEF2GHIJK", "--dir", top).code === 1, "");
} finally {
  rmSync(top, { recursive: true, force: true });
}
console.log(`tests/web/static-build.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
