# The update with tick

This page shows how the coordinator updates the floor and the plan with one command, `tick`, so that no session types a count, a crate, or a time.

`tick` reads the pull requests and the issues of the milestone from GitHub, the logs of the gates, and one small file of the coordinator, `tick.json`. It writes the floor and the plan to each store, and prints one line with the numbers of the day.

## Start

1. In a running setup, write a first `tick.json` from the files of the page:

   <!-- run -->
   ```sh
   tclsh assets/tick.tcl --init --main state/main.json --floor state/floor.json
   ```

   For a new setup, copy `assets/tick.example.json` to `tick.json`.
2. Do each step that `--init` prints: the title of the milestone of today, the work of each seat that has none, and the log of each gate. A log can be a glob pattern, such as `~/gates/run*.out`. The newest file that matches is the log. A relative path in `tick.json` is in the folder of `tick.json`.
3. When all sessions push with one GitHub login, give the seat of a pull request in `who`, such as `"lumen/41": "W"`.

## Each 15 minutes, and after each merge

1. Change `tick.json` when a fact changes: the work of a seat, a gate that starts or ends, a crate that a gate sent back, the queue.
2. Run the update:

   <!-- run -->
   ```sh
   tclsh assets/tick.tcl
   ```

   The line has the time, the merges, and the open and closed issues of the milestone. A number in brackets, such as `(+2)`, is the change since the last update.
3. Run the check before a report to the owner:

   <!-- run -->
   ```sh
   tclsh assets/tick.tcl --check
   ```

   It finds a seat with no work, a gate with crates and no start, a merged crate that is not shipped, and a plan older than the floor. The exit code is 1 with a fault.

## Stores

- `config.stores.floor` and `config.stores.main` are JSON files. The tool keeps each key that it does not make, such as the talk and the tokens.
- `config.stores.data` is one `data.json` for a page in a static folder. The tool writes its floor and plan, and keeps the plan items, the river, and the questions.
- With `config.stores.github`, the tool also puts the public keys of the floor on the data branch of a clone, and pushes it.
- For a store that you update by hand, such as an artifact, run `tick --print-patch`. It prints only the keys that changed. When only the samples of the burn-down changed, the patch has `burn_sample`: keep the first `at` samples and add `samples`.

Each run reads GitHub, also `--check` and `--dry`. In a test, give a fake program with `--gh` or `config.gh`.

Next: [the data format](../skills/hangar-floor/references/data-shapes.md#the-tick-settings), with each key of `tick.json`.
