# Changes

## Next

- The license is MIT. The engine files of the status page keep the BSD-2-Clause license of ztk; `NOTICE.md` names them.
- The code is in the form of a ztcl project: the logic in `lib/` with no host access, thin start scripts, and tests in `tests/` that run with no capability.
- A page on what the team does on GitHub: each action, the access that `gh` needs, how to limit it, and what stays with the owner. The setup now shows it and waits for a yes.
- Rules of engagement: the coordinator asks which issues and pull requests the team may act on. The default is those of the owner's account and of the team; for each other item it only reads and reports.
- The repo is a ztcl project. `ztcl build` makes the program `hangar-floor` with the Tcl runtime, the skill, and the status page inside: `install`, `site`, and `serve` work; `gate` and `milestones` wait for a change in ztcl.

## v0.1.0

The first release.

- The skill `hangar-floor` for Claude Code: the roles, the gate, the hourly loop, the milestones, the release routine, and the briefs for workers.
- The status page as a static site that reads one JSON file, with the plan, the questions, and the floor: a hangar with a bench for each worker, the gate, the CI, and a cargo plane on the tarmac that leaves with each release.
- The floor shows which worker is at work, in the QA pass, or gone for the day. Its sky follows the real sun of a place that you set, with the weather that you write into the data.
- All tools are Tcl scripts: the gate, the milestone tool, and a small server for the status page.
- Two files to download: `hangar-floor.skill` and `hangar-floor-site.zip`.
