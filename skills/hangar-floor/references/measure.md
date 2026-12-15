# Measure (v2)

Speed work without numbers is a guess. In the example project, three speed changes landed with only correctness checks. Nobody could say if they helped. Another change was measured, showed no gain, and was parked. Since then, a speed change lands only with numbers.

## The program set

- **One fixed set of programs** for all speed work. The example uses the 14 programs of Are We Fast Yet, ported to Tcl, plus the scripts of `bench/`.
- **A reference implementation.** Each program also runs on the reference (for ztcl: tclsh). A time counts only when the output equals the output of the reference. A fast wrong answer is not a result.
- **Real programs.** Prefer a known outside suite to programs that the team wrote for itself. Change the set only with a note in the ledger, and record a new base row.

## The speed ledger of main

- **One fixed box type** for all rows, so the rows compare. Use a type that has the CPU counters (PMU); a small box often has none.
- **Two numbers for each program:** user instructions (stable, the main number) and wall time (the median or the best of N runs).
- **One row for each commit of main** that the ledger measures, such as each hour or each speed land. Keep the summary: the geometric mean of the set.
- The ledger runs on its own share of boxes, so it does not take the share of the crews.

## An experiment

1. Build the base commit and the change **on one box**, at the same time, in the release mode of the project. Two boxes add noise between them.
2. Run the same program set on both. The box tool has one option for this (`-bench BASE`).
3. Run each program N times (5 in the example). Use the median for time, and the median of instructions.
4. Check that the output of each program equals the reference, for both builds.
5. Run the targeted programs plus a control program that the change must not slow down.
6. Give both architectures when the change is in shared code.

## The table on the issue

A speed change lands only with this table on its issue, before the land:

```text
program      base instr  new instr  change   base ms  new ms  change  output
fib            1234.5      1100.2   -10.9%     98.0    88.1   -10.1%  equal
richards       ...
geomean                              -4.2%                     -3.9%
box: <type> (<arch>), pmu yes, 5 runs, base <sha>, new <sha>
```

The coordinator checks the table before it accepts the land. No table, no land.

## No bench gaming

- Speed comes from plain programs as users write them. No new syntax, command, option, pragma, or type hint that a program must use to get the speed.
- No special case for the name or the shape of a benchmark program.
- No change to the program set, the run count, or the box type in the same change as a speed claim.
- A result that differs from the reference is a failure, not a time.
- Report a loss as plainly as a gain. A change with no gain gets parked with its table on the issue.
