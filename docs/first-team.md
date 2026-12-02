# A first team in ten minutes

This page takes you from nothing to a coordinator session that has a plan, a gate, and a status page for your project.

You need Claude Code, the GitHub CLI `gh` with your login, a `tclsh` of Tcl 8.6 or later, and a repository.

1. [Install the skill](install.md).
2. Read [GitHub access](../skills/hangar-floor/references/github.md). The team merges pull requests and makes tags under the login of `gh`.
3. Start Claude Code in the folder of your project, and say: "Set up Hangar Floor for this project."
4. The coordinator reads the repository and asks six questions in one message: the repositories, the sessions, the gate, the hours, the releases, and the rules of engagement. Most answers are proposals: confirm or change them.
5. The coordinator shows its plan: `PROCESS.md`, `tools/gate.tcl`, the milestones, and the status page. Say yes when the plan is right. Nothing changes on GitHub before your yes.
6. The coordinator runs the gate one time on `main`. A check that fails on `main` is the first item of work.
7. Open the status page. Start a worker session on each other machine, and give it the first message that the coordinator writes for it.

Next: [the update with tick](guide-update.md), which keeps the floor true each 15 minutes.
