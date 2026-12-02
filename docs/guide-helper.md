# A helper agent

This page shows how the coordinator starts a build agent for one task, and how the floor shows it.

1. Give the agent a brief: the goal, the scope, the rules that differ from the project rules, and the form of the report. [Briefs for workers](../skills/hangar-floor/references/briefs.md) has a template.
2. Keep the scope narrow: one issue, one branch, and local commits. The coordinator reviews and gates the work of the agent like a pull request of a worker.
3. Add the agent to the work of its seat in `tick.json`:

   ```json
   "L": { "t": "Gate of three PRs", "helpers": [{ "t": "The page of each flag", "repo": "lumen-docs", "n": 12 }] }
   ```

   The floor shows the helpers of the coordinator, seat `L`, and at most 3 of them. Each helper is a small worker beside the gate, with a tag of its issue and a card.
4. Remove the helper from `tick.json` when its report comes in, and run the update.

Next: [the release](../skills/hangar-floor/references/release.md).
