# Briefs and comments

Each message between sessions is short and complete. The reader has no other context. Point to an issue, a PR, or a file; do not copy its text. The angle-bracket parts below are slots to fill.

## A message to a worker

```text
goal: <one sentence; the result, not the steps>
items: <issue numbers, in order>
scope: <files or areas; what is out of scope>
rules: <only the rules that differ from PROCESS.md, such as "no new dependency">
test: <what to run on your platform before the push>
report: one line for each item: <PR number> <state> <checks that ran>
tokens: the output of `ztcl --allow file,channels,clock --tclsh <skill folder>/assets/tokens.tcl` in the project folder, as the last line
```

Example:

```text
goal: long paths work in the CLI on Windows
items: lumen 45, then lumen 47
scope: src/cli/ and its tests; no change to the library API
rules: none beyond PROCESS.md
test: the unit tests and one real run of `lumen render` on a path of 300 characters
report: one line for each item: PR, state, checks that ran
tokens: the output of tokens.tcl, as the last line
```

## A brief for an agent that this session starts

```text
goal: <one sentence>
worktree: <path in the scratch folder>, branch <name>, from <SHA>
scope: <files>; do not touch <files>
rules:
- commit locally only; do not push, do not open a PR
- no install, no network call beyond the build, no deletion outside the worktree
- stop only your own processes, by PID
- write scripts and logs in <scratch path>, not in the repo
done when: <the test that must pass>
report: the commit SHAs, one line each, and the checks that ran and did not run
```

After the report, read each commit, run the gate, and open the PR yourself.

## A review comment

One comment for each finding, with the place, the problem, and the fix:

```text
src/cli/path.rs:41: a path of exactly 260 characters takes the short branch, so the prefix is missing.
Fix: compare with >= 260, and add a test with a path of 260 characters.
```

End with a summary line: "2 findings; the other parts look correct" or "Ready after these two fixes".

## A merge comment

Write it on each PR before the merge. It says what ran and what did not run.

```text
Gate on the test tree <SHA> with lumen 41, lumen 43, lumen-web 17:
gate: 9 ok, 0 failed, 0 skipped
Ran on: Linux.
Did not run here: the Windows path tests (the Windows session ran them: see its report above), the web demo in a real browser.
Heads checked before the merge: no change.
```

Never write "tested" without the place and the checks. Never write that a platform ran when it did not.

## A message to the owner

```text
<result in one line>
<the open decisions, each as a question with options>
<the failures, each with the next step>
<what did not run>
```

Example:

```text
Merged lumen 41 and 43; lumen-web 17 waits for your answer on the dark theme.
Question: may lumen-web 17 merge with the next gate? (merge it / I want changes)
lumen-web 15 failed one test of the link format; the macOS session fixes it next.
No Windows run of the web demo here.
```

Next: [faults and fixes](troubleshooting.md).
