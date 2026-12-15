# The lander, the gate, and the tick (v2)

Version 1 merged pull requests in an hourly batch. That was too slow for many sessions: each branch waited for a test tree, and the gate took hours. Version 2 uses a lander. The example project (ztcl) has it as `./dev land`, `./dev gate`, `./dev coord`, and `./dev queue`.

## The lander

The lander is the only way to `main`. No session pushes to `main`, and there are no pull requests.

1. A session pushes a branch `land/NAME`. Each commit names its issue: `#N` for a part, `Closes #N` for the last part.
2. The lander takes the branches one at a time, in order.
3. It rebases the branch on `main`. A conflict keeps the branch and tells its owner.
4. It runs the checks of the areas that the branch changes. A table maps each file to its areas, and each area to its checks. A change to the source needs a test and a doc, or a commit line that gives the reason for none.
5. It moves `main` forward with a fast-forward. No merge commits.
6. It comments on each issue of the commits with the commit and the milestone, and closes each issue of `Closes #N`.
7. It deletes the branch. A failed land keeps the branch and comments on the issue with the failed checks.

Rules:

- **Fast lands.** A land takes minutes, not hours. The slow checks run in the hourly gate.
- **A dry run before the push.** Each session runs the checks of the lander on its own branch before the push. On the lander host, a dry run must not hold the lock of the lander while others wait.
- **Restart a hung lander.** A live PID is not proof of health. When a branch waits and the log of the lander has no new line for 10 minutes, look at the process. Restart it by PID.
- **The lander is code.** Its rules live in the repo with tests, not in a shell script on one host. A rule change lands like any other change.

## The hourly gate

The gate builds and tests `main` fully each hour: all targets (native, the cross builds of the other platforms, wasm), the unit tests, and the CI workflows of `main`.

- A green gate records the commit. A release takes the last green commit.
- A red gate writes a **freeze file**. While it exists, the lander lands only a branch with a commit line `Fixes main: TEXT`, where TEXT matches the freeze file.
- While red, the gate runs more often (for example each 10 minutes), so the freeze ends soon after the fix.
- The suites and the long runs go to a nightly gate, not to the hourly gate.

## A red main

1. **Freeze.** The gate does it. No other land.
2. **Fix first.** Send the failure to the session that caused it, as a direct message with the log lines. That session stops its other work. When that session is gone, the coordinator fixes it.
3. **Postmortem.** Answer one question: how did the fault pass the checks of the land?
4. **Lock it in.** Add a check, a test, or a rule to the lander or the gate that catches this kind of fault. Land it.
5. **Tell all.** One line to every session: the fault, the new check, and what to run before a push.

Each red `main` makes the process stronger. Examples from the example project: the gate added cross builds for Windows and macOS after a change broke Windows; it added the wasm builds after a core change broke them; the lander started to read the CI of `main` after a red CI went past the hourly gate.

Use a `fix-` branch name only for a branch that fixes the red. Do not use it to go past the freeze.

## The tick

A loop runs each minute. It reads the new lines of the events log of the lander and the gate, and gives one action for each:

- **send**: a failed land goes to the worker that owns the branch.
- **next**: after a land, move the queue, and send the next item to its worker.
- **wake**: a decision for the coordinator, such as a red `main`, a failed branch that no session owns, or a session with fewer than 2 items.

Only a wake needs a model. The rest is code. The tick keeps its place in the log, so it reads each line one time.

The tick writes a report line only when something changed. Silence means that all is well.

## The queues

- The queues are a data file, with one tool to read and change them.
- Each worker and each crew holds 3 to 4 items. When one item waits for a box, a land, or an answer, the session works on the next one.
- Each message to a session names its next items. A session never waits for the coordinator.
- When an item waits for the owner, give the session another item in the same message.
- Check the queues at each wake. Nobody idles.
