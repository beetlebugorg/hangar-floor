# Estimates

This page shows how the sessions estimate each issue, record the actual time, and learn a correction factor, and how the floor shows the result.

## The three lines

Each issue gets three comment lines, each at the start of a line:

1. At the start: `estimate: 40 min to the PR, 120K output tokens, size S`.
2. When the pull request is ready: `actual: 65 min to the PR, 180K output tokens, 1 rework`.
3. At the merge, the coordinator writes: `gate: 48 min wait, 1 run`.

The sizes are XS (under 15 min), S (under 1 h), M (under 3 h), L (under 1 day), and XL. `PROCESS.md` of the project has the same rules.

## The token numbers

A session runs `assets/tokens.tcl --mark FILE` when it starts an issue. At the pull request it runs `assets/tokens.tcl --actual FILE`, which prints the `actual:` line with the minutes and the output tokens since the mark.

## The correction factor

<!-- run -->
```sh
tclsh assets/estimates.tcl -R lumen=example-org/lumen --milestone v0.4.0
```

The tool prints a table for each session, kind, and size, and the factor of each session: the median of actual / estimate. A session multiplies its next estimate by its factor.

## On the floor

`tick` reads the lines. The bubble of a seat shows "25 min of 40 min", and "▲ over" past the estimate. The burn-down chart gives the forecast in hours: the sum of the open estimates times the factor of the team, against the minutes that the seats have left to the end of the work hours and of QA. Give `config.history` in `tick.json` (older milestones) so the factor has enough issues.

Next: [a second repository](guide-second-repo.md).
