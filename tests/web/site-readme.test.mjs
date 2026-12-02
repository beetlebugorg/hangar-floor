// SPDX-License-Identifier: MIT
//
// The examples of the site README (skills/hangar-floor/assets/site/README.md)
// that start the server and the data writer run here, so that they cannot
// go out of date. The test takes each ```sh block that names serve.tcl or
// data.tcl from the README and runs its lines as they are, with a tclsh
// that runs ztcl:
// - serve.tcl in a copy of the folder assets, on 127.0.0.1 only. The test
//   adds a free port to the command, because the default port 8000 can be
//   in use. It reads / and /data.json, and stops the server by its PID.
// - data.tcl in a clone of a bare repository, through a path: no network
//   and no login. It checks the branch on the bare repository.
// It needs ztcl and git on the PATH.
// Run: node tests/web/site-readme.test.mjs
import { spawn, spawnSync } from "node:child_process";
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, cpSync, rmSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const ASSETS = join(ROOT, "skills", "hangar-floor", "assets");
const README = readFileSync(join(ASSETS, "site", "README.md"), "utf8");

let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got).slice(0, 600)); } };

// Each ```sh block of the README with a line that runs the tool.
const blocksOf = tool => [...README.matchAll(/```sh\n([\s\S]*?)```/g)].map(m => m[1].trim()).filter(b => b.split("\n").some(l => l.startsWith("tclsh " + tool + " ")));

const ENV = { PATH: process.env.PATH, GIT_CONFIG_NOSYSTEM: "1", GIT_CONFIG_GLOBAL: "/dev/null", HOME: "/nonexistent" };
const git = (cwd, ...a) => { const r = spawnSync("git", a, { cwd, encoding: "utf8", env: ENV }); if (r.status !== 0) throw new Error("git " + a.join(" ") + ": " + r.stderr); return r.stdout.trim(); };

const freePort = () => new Promise(res => { const s = createServer(); s.listen(0, "127.0.0.1", () => { const p = s.address().port; s.close(() => res(p)); }); });
const sleep = ms => new Promise(r => setTimeout(r, ms));

// A folder bin/ with a tclsh that runs ztcl with the capabilities given.
function tclsh(dir, allow) {
  mkdirSync(join(dir, "bin"), { recursive: true });
  writeFileSync(join(dir, "bin", "tclsh"), `#!/bin/sh\nexec ztcl --allow ${allow} --tclsh "$@"\n`, { mode: 0o755 });
  return { ...ENV, PATH: join(dir, "bin") + ":" + ENV.PATH };
}

const top = mkdtempSync(join(tmpdir(), "hf-sitereadme-"));
try {
  // serve.tcl: the README runs it in the folder assets.
  const serve = blocksOf("serve.tcl");
  check("the README has one example of serve.tcl", serve.length === 1, serve);
  for (const b of serve) {
    const a = join(top, "assets");
    mkdirSync(join(a, "site"), { recursive: true });
    cpSync(join(ASSETS, "serve.tcl"), join(a, "serve.tcl"));
    cpSync(join(ROOT, "lib"), join(a, "lib"), { recursive: true });
    cpSync(join(ASSETS, "site", "index.html"), join(a, "site", "index.html"));
    cpSync(join(ASSETS, "site", "data.json"), join(a, "site", "data.json"));
    const env = tclsh(top, "file,channels,socket,event");
    const port = await freePort();
    const p = spawn("sh", ["-c", "exec " + b + " " + port], { cwd: a, env, stdio: ["ignore", "pipe", "pipe"] });
    let out = "";
    p.stdout.on("data", d => out += d); p.stderr.on("data", d => out += d);
    try {
      let page = null;
      for (let i = 0; i < 50 && page === null; i++) {
        await sleep(200);
        try { const r = await fetch(`http://127.0.0.1:${port}/`); page = r.ok ? await r.text() : ""; } catch (_) {}
      }
      check("serve.tcl serves index.html", page !== null && page.includes("Hangar Floor"), out);
      let data = null;
      try { data = await (await fetch(`http://127.0.0.1:${port}/data.json`)).json(); } catch (_) {}
      check("serve.tcl serves data.json", data && typeof data.main === "object", out);
    } finally {
      // sh and the tclsh wrapper both exec, so this PID is the server.
      p.kill("SIGTERM");
    }
  }

  // data.tcl: the README runs it in a clone, with floor.json beside it.
  const data = blocksOf("data.tcl");
  check("the README has one example of data.tcl", data.length === 1, data);
  for (const b of data) {
    const remote = join(top, "remote.git"), work = join(top, "work");
    git(top, "init", "-q", "--bare", "-b", "main", remote);
    git(top, "init", "-q", "-b", "main", work);
    git(work, "config", "user.name", "Test Coordinator");
    git(work, "config", "user.email", "coordinator@example.invalid");
    git(work, "remote", "add", "origin", remote);
    writeFileSync(join(work, "README.md"), "project\n");
    git(work, "add", "README.md");
    git(work, "commit", "-q", "-m", "Start");
    git(work, "push", "-q", "origin", "main");
    cpSync(join(ASSETS, "data.tcl"), join(work, "data.tcl"));
    cpSync(join(ROOT, "lib"), join(work, "lib"), { recursive: true });
    const sample = JSON.parse(readFileSync(join(ASSETS, "sample-data.json"), "utf8"));
    writeFileSync(join(work, "floor.json"), JSON.stringify(sample.floor));
    const env = tclsh(top, "file,channels,exec");
    const r = spawnSync("sh", ["-e", "-c", b], { cwd: work, env, encoding: "utf8" });
    check("the example of data.tcl exits with 0", r.status === 0, (r.stdout || "") + (r.stderr || ""));
    let floor = null;
    try { floor = JSON.parse(git(remote, "show", "hangar-floor-data:state/floor.json")); } catch (e) { floor = String(e); }
    check("the branch has the floor with its public keys", floor && typeof floor === "object" && "counts" in floor && "prs" in floor, floor);
    check("the branch has no token numbers", floor && typeof floor === "object" && !("tokens" in floor) && !("talk" in floor), floor && Object.keys(floor));
    check("the main branch did not move", git(remote, "rev-parse", "main") === git(work, "rev-parse", "main"), "");
  }
} finally {
  rmSync(top, { recursive: true, force: true });
}
console.log(`tests/web/site-readme.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail || !n ? 1 : 0);
