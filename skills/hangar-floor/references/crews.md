# Roles and crews (v2)

## The roles

| Role | Count | Model | What it does |
|---|---|---|---|
| Owner | 1 | a person | Sets the goals and the order. Makes the design, security, money, and public-text decisions. |
| Coordinator | 1 | the most capable model | Plans, assigns, keeps the lander and the gate healthy, reviews, and reports. |
| Platform worker | 1 for each platform | a capable model | Does the work that needs a real machine of its platform (macOS, Windows, a small ARM board). |
| Crew | 1 for each line of work | a capable model at high effort | Owns one line of specialist work, such as speed or memory. |
| Reviewer | on demand | a different model | Reviews a plan or a diff with eyes that the author model does not have. |

Only the lander moves `main`. The coordinator owns the issues, the milestones, and the queues.

## Crews

A crew is an agent with one line of work, a persona name, and a fixed scope. The name makes the work easy to follow in the events and on the status page. The persona gives the crew a point of view: it knows what it owns and what it does not own.

Rules for a crew:

- One crew for each line of work. Two crews never own the same files.
- The crew owns its line from the plan to the land: the issue, the branch, the numbers, and the note on the issue.
- The crew holds 3 to 4 items, so that a box run on one item never stops it.
- The crew lands its own work with the lander. The coordinator reads its reports and checks its numbers.
- A crew ends when its line of work ends. Do not keep a crew alive with no work.

### Example crews

These crews are examples of roles, from the work on a language runtime. Use them as a pattern. Give each new crew a name of the same kind: a short word for a person who does one craft.

| Persona | Line of work |
|---|---|
| Loopwright | The interpreter: the dispatch loop, the bytecode, and the hot paths with no JIT. |
| Heapsmith | The allocator and the memory count of values. |
| Scorekeeper | The benchmarks: the program set, the speed ledger, and the tables on the issues. |
| Tinker | Invention: new ideas for speed, tried as small experiments with numbers. Most of them get parked. |
| Classact | The caches of method and command lookup, and the speed of the object system. |
| Regwrangler | The register allocator of the JIT. |
| Boxwright | The build boxes: the box tool, the images, the warm caches, and the spend report. |
| Hawkeye | Review: reads the diffs of the other crews against their plans, and finds the faults. |
| Chronicler | The status page: its data files, its sections, and its style. |
| Codifier | The process: turns a rule that worked into a tool, a check, or a text such as this skill. |

## The review by a second model

Before a crew starts a large plan, a different model reviews the plan. For example, when the crews run on Opus, a Fable model reviews their plans.

1. The crew writes its plan on the issue: the goal, the steps, the files, the measure, and the risks.
2. The reviewer reads the plan and the code that the plan names. It writes its findings, one line each, with the place and the fix.
3. The crew answers each finding: changed, or not changed with a reason.
4. The coordinator reads the answers. Then the crew starts.

The reason: a model reviews its own plan with the same blind spots that wrote it. A second model finds other faults. Hawkeye does the same for the diffs.

## The brief of a crew

The brief is the only context that the crew has. Write it short and complete.

```text
you are: <persona> - <line of work, one sentence>
goal: <the result, not the steps>
items: <3 to 4 issue numbers, in order>
scope: <files and areas that you own>; not yours: <files of other crews>
rules that differ: <only these; the rest is in PROCESS.md and the safety file>
  - builds, tests, and benchmarks only on boxes: the build box tool, with your name as the agent
  - a speed change lands only with the before/after table on its issue
  - <a rule of the owner for this line, such as "no new language syntax">
land: push land/<name>; unsure work goes to park/<N>-<name> with a note on the issue
report: 1-5 lines at the end of each item: issue, branch or commit, state, checks that ran, not run, spend
```

Repeat the safety rules that a crew breaks most often: the `fix-` name only for a red `main`, a test and docs with each change to the source, no generated files, the owner's identity on commits, and no attribution lines.

## Reports

- One line for each item: the issue, the commit, the state.
- One report at the end of an item, or when the crew cannot continue. No acknowledgments and no progress chatter.
- The coordinator relays to the owner only results, failures, and decisions.
