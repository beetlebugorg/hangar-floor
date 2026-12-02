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
  writeFileSync(join(docs, "floor.json"), JSON.stringify({ prs: [] }) + "\n");
  writeFileSync(join(docs, "river.json"), JSON.stringify({ t: "2026-12-02T10:00:00Z", k: "merge", h: "one" }) + "\n");
  writeFileSync(join(docs, "bad.json"), "not json\n");

  check("a bad path is refused", tool(work, "put", "state/other", join(docs, "main.json")).code === 1, "");
  check("a file that is not JSON is refused", tool(work, "put", "state/main", join(docs, "bad.json")).code === 1, "");
  check("push with nothing kept does nothing", /nothing to push/.test(tool(work, "push").out), "");
  for (const [p, f] of [["state/main", "main.json"], ["state/floor", "floor.json"], ["river/2026-12-02", "river.json"]]) {
    const r = tool(work, "put", p, join(docs, f));
    check("put " + p, r.code === 0 && r.out.startsWith("kept " + p + ".json"), r);
  }
  const st = tool(work, "status");
  check("status lists the three documents", st.out.split("\n").filter(Boolean).length === 3, st);
  let r = tool(work, "push");
  check("the first push makes the branch with one commit", r.code === 0 && /pushed [0-9a-f]{12} to origin hangar-floor-data: 3 documents/.test(r.out), r);
  check("the branch has the files of the documents", git(remote, "ls-tree", "-r", "--name-only", "hangar-floor-data") === "river/2026-12-02.json\nstate/floor.json\nstate/main.json", git(remote, "ls-tree", "-r", "--name-only", "hangar-floor-data"));
  check("the commit has the author of the git config and the message", git(remote, "log", "-1", "--format=%an|%s", "hangar-floor-data") === "Test Coordinator|Update the floor data: river/2026-12-02, state/floor, state/main", git(remote, "log", "-1", "--format=%an|%s", "hangar-floor-data"));
  check("the content is the file", git(remote, "show", "hangar-floor-data:state/main.json") === '{"title":"Lumen"}', "");
  check("the work tree, the index, and main stay as they were", git(work, "status", "--porcelain") === "" && git(work, "rev-parse", "--abbrev-ref", "HEAD") === "main" && git(remote, "rev-list", "--count", "main") === "1", "");
  check("the list is empty after the push", /nothing to push/.test(tool(work, "status").out), "");

  // A second update is one more commit on top, and keeps the other files.
  writeFileSync(join(docs, "floor.json"), JSON.stringify({ prs: [{ repo: "lumen", n: 1, stage: "gate" }] }) + "\n");
  tool(work, "put", "state/floor.json", join(docs, "floor.json"));
  r = tool(work, "push");
  check("the second push is one commit with the first as its parent", r.code === 0 && git(remote, "rev-list", "--count", "hangar-floor-data") === "2", r);
  check("the other files stay", git(remote, "ls-tree", "-r", "--name-only", "hangar-floor-data").split("\n").length === 3 && git(remote, "show", "hangar-floor-data:state/floor.json").includes('"gate"'), "");

  // The same content again: no commit.
  tool(work, "put", "state/floor", join(docs, "floor.json"));
  r = tool(work, "push");
  check("a push with no change makes no commit", /no change/.test(r.out) && git(remote, "rev-list", "--count", "hangar-floor-data") === "2", r);

  // The branch moved on the remote: the push makes its commit on the new head.
  const other = join(top, "other");
  git(top, "clone", "-q", "-b", "hangar-floor-data", remote, other);
  git(other, "config", "user.name", "Other");
  git(other, "config", "user.email", "other@example.invalid");
  writeFileSync(join(other, "state", "plan.json"), "[]\n");
  git(other, "add", "state/plan.json");
  git(other, "commit", "-q", "-m", "Plan");
  git(other, "push", "-q", "origin", "hangar-floor-data");
  tool(work, "put", "questions/q1", join(docs, "main.json"));
  r = tool(work, "push", "--folder", "", "--message", "Ask one question");
  check("a push after a change of the remote keeps that change", r.code === 0 && git(remote, "rev-list", "--count", "hangar-floor-data") === "4" && git(remote, "ls-tree", "-r", "--name-only", "hangar-floor-data").includes("state/plan.json") && git(remote, "log", "-1", "--format=%s", "hangar-floor-data") === "Ask one question", r);

  // An answer of the owner on the branch stays when the coordinator writes the question again.
  const own = join(top, "own");
  git(top, "clone", "-q", "-b", "hangar-floor-data", remote, own);
  git(own, "config", "user.name", "Owner");
  git(own, "config", "user.email", "owner@example.invalid");
  writeFileSync(join(own, "questions", "q1.json"), JSON.stringify({ title: "Lumen", answer: "yes", answeredAt: "2026-12-02T12:00:00Z" }) + "\n");
  git(own, "commit", "-q", "-am", "Answer the question q1");
  git(own, "push", "-q", "origin", "hangar-floor-data");
  tool(work, "put", "questions/q1", join(docs, "main.json"));
  tool(work, "put", "state/floor", join(docs, "river.json"));
  r = tool(work, "push");
  check("a push keeps the answer of the owner in its question", r.code === 0 && /kept the answer of the owner in questions\/q1.json/.test(r.out) && git(remote, "show", "hangar-floor-data:questions/q1.json").includes('"answer":"yes"') && git(remote, "show", "hangar-floor-data:state/floor.json").includes('"merge"'), r);

  // A folder of the branch.
  tool(work, "put", "state/main", join(docs, "main.json"));
  r = tool(work, "push", "--branch", "data2", "--folder", "floor/x");
  check("--branch and --folder put the files below the folder of a new branch", r.code === 0 && git(remote, "ls-tree", "-r", "--name-only", "data2") === "floor/x/state/main.json", r);
  check("a bad branch is refused", tool(work, "push", "--branch", "a..b").code === 1, "");
} finally {
  rmSync(top, { recursive: true, force: true });
}
console.log(`tests/web/data-writer.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
