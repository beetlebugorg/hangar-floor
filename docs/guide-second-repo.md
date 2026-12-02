# A second repository

This page shows how to add a repository to a running team, so that its pull requests, issues, and gate show on the same floor.

1. Choose a short name of 1 to 40 characters of `a-z 0-9 _ -`, such as `lumen-web`.
2. Add it to `repos` of the plan (`state/main`) and to `config.repos` of `tick.json`:

   ```json
   "repos": { "lumen": "example-org/lumen", "lumen-web": "example-org/lumen-web" }
   ```

3. Make the same milestones in the new repository. Each repository of a day uses the same milestone title:

   <!-- run -->
   ```sh
   tclsh assets/milestones.tcl create -R example-org/lumen-web --start 2026-12-02 --days 5 --title "v0.{n}.0" --first 4
   ```

   The tool makes a dry run. Show the output to the owner, then run it again with `--apply`.
4. Give the new repository its gate: copy `assets/gate.template.tcl` to `tools/gate.tcl` in that repository, and put its checks in the list.
5. Add a gate to `gates` of `tick.json` when it runs, with its own `id`, `log`, and `prs`. The floor shows up to 4 gates.
6. Run `tclsh assets/tick.tcl`, then `--check`.

Next: [a helper agent](guide-helper.md).
