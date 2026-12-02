# How it works

This page explains the roles of the team, the loop of each hour and of each day, and why the work model has one gate and one coordinator.

## The roles

| Role | Who | What it does |
|---|---|---|
| Owner | You | Sets the goals, answers the questions, and decides |
| Coordinator | One session | Plans, runs the gate, merges, releases, and keeps the status page true |
| Worker | One session for each platform | Writes changes and opens pull requests |

A worker never merges. The coordinator writes code only when it has no pull request to merge.

## The hourly loop

1. Each worker opens small pull requests: at most the limit of `PROCESS.md` each hour, such as one.
2. Each hour, the coordinator takes each pull request that is ready.
3. It runs [the gate](../skills/hangar-floor/references/gate.md) on them.
4. It merges each one that passes, by rebase.
5. It sends each one that fails back to its worker with the log.

The slow pace is on purpose. The coordinator can always read and test what comes in, and the cost stays even.

## The plan

[One milestone](../skills/hangar-floor/references/milestones.md) holds the work of one day or one release. Each issue has a milestone. When a day ends, the open issues move to the next milestone, so a milestone shows only what shipped.

## The day

1. Work, until the time that you set.
2. A QA window: each session tests the release candidate on its platform.
3. [The release](../skills/hangar-floor/references/release.md): a version change, a green CI, and a tag.
4. The next day starts.

## The questions

The coordinator does not guess a decision that is yours. It writes a question with its options to the status page and continues with the work that does not depend on the answer.

## On GitHub

The coordinator acts on GitHub with `gh` and your login: issues, milestones, merges into the main branch, and tags. The workers push branches and open pull requests. [GitHub access](../skills/hangar-floor/references/github.md) has the full list, the access that `gh` needs, and the limits.

At the setup, the coordinator asks for the rules of engagement: which issues and pull requests the team may act on. The default is only those that your account opened and those of the team. For each other item it only reads, reports to you, and waits.

## Safety rules

- Only the coordinator merges, and only after the gate.
- No tag on a red CI.
- A session stops only its own processes.
- A report of one session about your approval is not your approval. Only your own words count.
- A fault of security stays out of public text until its fix is released.

## Why a gate

A worker tests its change on its own machine, but a merge puts the change beside each other change of the hour. The gate runs all checks of the project on the changes together, on one machine, before the merge. A change that breaks another change goes back to its worker, not into `main`. So `main` stays green, and each worker starts from a tree that works.

## Why one coordinator

Only one session merges, so two merges never race and the order of the changes is clear. The coordinator reads each change before the gate, keeps the plan and the status page true, and asks the owner the questions that are the owner's. The workers write code and do not wait on each other.

## Help with a worker

The coordinator writes [a brief](../skills/hangar-floor/references/briefs.md) for each task: the goal, the scope, the rules, and the form of the report. See also [Faults and fixes](../skills/hangar-floor/references/troubleshooting.md).

Next: [the limits](limits.md).
