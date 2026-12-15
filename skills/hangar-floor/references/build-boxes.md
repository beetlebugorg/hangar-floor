# Build boxes (v2)

Many agents that build on one host make the host slow for all of them. In the example project, the load of an 8-core host went to 15-25, and one build took more than 40 minutes. The fix: each run gets its own rented box, and the host only edits and sends.

## The rules

- **All builds, tests, suites, and benchmarks run on boxes.** This includes the work of each crew and each agent. Nothing comes back to the host to run. A run returns only its log and the files that it names (tables, profiles).
- **Spot boxes only.** A Spot box costs a small part of an On-Demand box. A GPU box only for work that needs a GPU.
- **One box for each run.** The box starts with a snapshot of the worktree (the head commit plus the changes that are not committed). It runs the command, sends the log back, and terminates.
- **arm64 by default.** It costs less. Use x86_64 only for work on x86 code (such as the x86 JIT) or for an x86 table. A change to code that is shared by both runs on both.
- **A big box only for proved parallel work,** such as a full suite with one job for each core. A sequential job gets a small box. Measure the CPU use of a box type before you call it good.
- **A warm cache.** Each box starts from a saved build cache, so a run does not compile everything again.

## The share and the caps

- **A fair share for each agent:** at most N runs at once for each agent name (5 in the example). A run past the share waits.
- **A vCPU cap** for all boxes together. A run past the cap waits and tries again.
- **A daily USD cap.** The box tool refuses a run past the cap for the day. Only the owner raises a cap.
- **A spend ledger.** The box tool writes one row for each run: the day, the time, the box type, the USD, the exit code, the worktree, the command, and the agent.
- **A spend report.** One command gives the USD of the day, the boxes that are up, and one line for each agent. Put the spend of the day in each report to the owner.
- **A reaper.** A loop each few minutes terminates each box that has no live run on the host. A box younger than 5 minutes stays. A box that nobody ends costs money all night.

## The build box tool

One command with an agent name:

```text
AGENT=<name> build-box-tool [options] WORKTREE 'COMMAND'
AGENT=<name> build-box-tool -bench BASE WORKTREE            # the standard bench set: BASE against the worktree
```

Options: the architecture, a big box, the files to bring back, the time limit. A dry run makes the snapshot and starts no box.

The box tool reads its cloud account, its prices, and its caps from a config file. Put no account id, profile name, or host name in a brief, an issue, or this skill. Refer to the config by its role.

## Where to start

1. Make a box image with the compilers and the tools of the project.
2. Write the box tool: snapshot, start, run, copy back, terminate, ledger.
3. Write the spend report and the reaper. Start the reaper as a loop.
4. Do one dry run and one real run on `main`. Compare the time and the USD with a local run.
5. Tell each agent the tool, its name, its share, and the rule "nothing comes back to run here".
