// SPDX-License-Identifier: MIT
//
// The data writer (skills/hangar-floor/assets/data.tcl) with git on local
// repositories only: a bare repository is the remote, through a path. It
// needs ztcl and git on the PATH. ztcl test runs its files with no
// capability, so this run of the writer is here.
// Run: node tests/web/data-writer.test.mjs
import { spawnSync } from "node:child_process";
import { mkdtempSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const TOOL = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "skills", "hangar-floor", "assets", "data.tcl");
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };
// git with no config of the user: each value is in the repository.
const ENV = { PATH: process.env.PATH, GIT_CONFIG_NOSYSTEM: "1", GIT_CONFIG_GLOBAL: "/dev/null", HOME: "/nonexistent" };
const git = (cwd, ...a) => { const r = spawnSync("git", a, { cwd, encoding: "utf8", env: ENV }); if (r.status !== 0) throw new Error("git " + a.join(" ") + ": " + r.stderr); return r.stdout.trim(); };
const tool = (cwd, ...a) => { const r = spawnSync("ztcl", ["--allow", "file,channels,exec", "--tclsh", TOOL, ...a], { cwd, encoding: "utf8" }); return { code: r.status, out: (r.stdout || "") + (r.stderr || "") }; };

const top = mkdtempSync(join(tmpdir(), "hf-data-"));
try {
  const remote = join(top, "remote.git"), work = join(top, "work"), docs = join(top, "docs");
  git(top, "init", "-q", "--bare", "-b", "main", remote);
  git(top, "init", "-q", "-b", "main", work);
  git(work, "config", "user.name", "Test Coordinator");
  git(work, "config", "user.email", "coordinator@example.invalid");
  git(work, "remote", "add", "origin", remote);
  writeFileSync(join(work, "README.md"), "project\n");
  git(work, "add", "README.md");
  git(work, "commit", "-q", "-m", "Start");
  git(work, "push", "-q", "origin", "main");
  spawnSync("mkdir", [docs]);
  writeFileSync(join(docs, "main.json"), JSON.stringify({ title: "Lumen" }) + "\n");
  writeFileSync(join(docs, "floor.json"), JSON.stringify({ prs: [], dock: 2, tokens: { L: { context: 0.4 } }, talk: [{ from: "L", to: "M", text: "a" }], note: "x" }) + "\n");
  writeFileSync(join(docs, "bad.json"), "not json\n");

  // The branch holds public data only: each other document is refused.
  check("a bad path is refused", tool(work, "put", "state/other", join(docs, "main.json")).code === 1, "");
  for (const p of ["state/main", "state/plan", "river/2026-12-02", "questions/q1", "inbox/m1"]) {
    const r = tool(work, "put", p, join(docs, "main.json"));
    check("put " + p + " is refused as not public", r.code === 1 && /is not public data/.test(r.out), r);
  }
  check("a file that is not JSON is refused", tool(work, "put", "state/floor", join(docs, "bad.json")).code === 1, "");
  check("push with nothing kept does nothing", /nothing to push/.test(tool(work, "push").out), "");
  let r = tool(work, "put", "state/floor", join(docs, "floor.json"));
  check("put state/floor removes each key that is not public", r.code === 0 && /removed the keys that are not public: tokens, talk, note/.test(r.out) && /kept state\/floor.json/.test(r.out), r);
  const st = tool(work, "status");
  check("status lists the one document", st.out.split("\n").filter(Boolean).length === 1, st);
  r = tool(work, "push");
  check("the first push makes the branch with one commit", r.code === 0 && /pushed [0-9a-f]{12} to origin hangar-floor-data: 1 document/.test(r.out), r);
  check("the branch has only the floor", git(remote, "ls-tree", "-r", "--name-only", "hangar-floor-data") === "state/floor.json", git(remote, "ls-tree", "-r", "--name-only", "hangar-floor-data"));
  check("the commit has the author of the git config and the message", git(remote, "log", "-1", "--format=%an|%s", "hangar-floor-data") === "Test Coordinator|Update the floor data: state/floor", git(remote, "log", "-1", "--format=%an|%s", "hangar-floor-data"));
  const pub = JSON.parse(git(remote, "show", "hangar-floor-data:state/floor.json"));
  check("the floor on the branch has only the public keys", JSON.stringify(pub) === '{"prs":[],"dock":2}', pub);
  check("the work tree, the index, and main stay as they were", git(work, "status", "--porcelain") === "" && git(work, "rev-parse", "--abbrev-ref", "HEAD") === "main" && git(remote, "rev-list", "--count", "main") === "1", "");
  check("the list is empty after the push", /nothing to push/.test(tool(work, "status").out), "");

  // A second update is one more commit on top.
  writeFileSync(join(docs, "floor.json"), JSON.stringify({ prs: [{ repo: "lumen", n: 1, stage: "gate" }] }) + "\n");
  tool(work, "put", "state/floor.json", join(docs, "floor.json"));
  r = tool(work, "push");
  check("the second push is one commit with the first as its parent", r.code === 0 && git(remote, "rev-list", "--count", "hangar-floor-data") === "2" && git(remote, "show", "hangar-floor-data:state/floor.json").includes('"gate"'), r);

  // The same content again: no commit.
  tool(work, "put", "state/floor", join(docs, "floor.json"));
  r = tool(work, "push");
  check("a push with no change makes no commit", /no change/.test(r.out) && git(remote, "rev-list", "--count", "hangar-floor-data") === "2", r);

  // The branch moved on the remote, with an old document that is not
  // public: the push makes its commit on the new head and names it.
  const other = join(top, "other");
  git(top, "clone", "-q", "-b", "hangar-floor-data", remote, other);
  git(other, "config", "user.name", "Other");
  git(other, "config", "user.email", "other@example.invalid");
  writeFileSync(join(other, "state", "plan.json"), "[]\n");
  git(other, "add", "state/plan.json");
  git(other, "commit", "-q", "-m", "Plan");
  git(other, "push", "-q", "origin", "hangar-floor-data");
  writeFileSync(join(docs, "floor.json"), JSON.stringify({ prs: [], dock: 5 }) + "\n");
  tool(work, "put", "state/floor", join(docs, "floor.json"));
  r = tool(work, "push", "--folder", "", "--message", "Five issues");
  check("a push after a change of the remote keeps that change and names a document that is not public", r.code === 0 && git(remote, "rev-list", "--count", "hangar-floor-data") === "4" && /not public: state\/plan.json/.test(r.out) && git(remote, "log", "-1", "--format=%s", "hangar-floor-data") === "Five issues", r);

  // A list of an older writer with a document that is not public.
  const list = join(work, ".git", "hangar-floor-data.list");
  writeFileSync(list, "questions/q1.json " + "0".repeat(40) + "\n");
  r = tool(work, "push");
  check("push refuses a kept document that is not public", r.code === 1 && /not public data/.test(r.out), r);
  rmSync(list);

  // A remote that writes "remote:" lines to stderr: the push works, and
  // the writer says so and empties its list.
  writeFileSync(join(remote, "hooks", "post-receive"), "#!/bin/sh\necho 'remote: Resolving deltas: 100%' >&2\necho 'hello from the remote' >&2\nexit 0\n", { mode: 0o755 });
  writeFileSync(join(docs, "floor.json"), JSON.stringify({ prs: [], dock: 6, updated: "2026-12-02T18:00:00Z" }) + "\n");
  tool(work, "put", "state/floor", join(docs, "floor.json"));
  r = tool(work, "push");
  check("a push with output on stderr is a success", r.code === 0 && /pushed [0-9a-f]{12}/.test(r.out) && /hello from the remote/.test(r.out) && !/stay in the list/.test(r.out) && /nothing to push/.test(tool(work, "status").out), r);
  check("the key updated is public", JSON.parse(git(remote, "show", "hangar-floor-data:state/floor.json")).updated === "2026-12-02T18:00:00Z", "");
  rmSync(join(remote, "hooks", "post-receive"));

  // A folder of the branch.
  tool(work, "put", "state/floor", join(docs, "floor.json"));
  r = tool(work, "push", "--branch", "data2", "--folder", "floor/x");
  check("--branch and --folder put the files below the folder of a new branch", r.code === 0 && git(remote, "ls-tree", "-r", "--name-only", "data2") === "floor/x/state/floor.json", r);
  check("a bad branch is refused", tool(work, "push", "--branch", "a..b").code === 1, "");
} finally {
  rmSync(top, { recursive: true, force: true });
}
console.log(`tests/web/data-writer.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
