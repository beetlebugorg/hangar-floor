# Changes

## Unreleased

- Version 2 of the skill: the work model of a week with many sessions on one large project. New reference pages: `crews.md` (the roles, named crews of specialist agents, a plan review by a second model, and the brief of a crew), `lander.md` (the lander as the only way to the main branch, the hourly gate, the freeze and the postmortem of a red main branch, the tick each minute, and queues of 3 to 4 items), `build-boxes.md` (builds, tests, and benchmarks on Spot instances, one for each run, with caps and a spend report), `measure.md` (the speed ledger, runs of base and change on one box, the before and after table, and no bench gaming), and `status-page.md` (the plan of the next status page). `SKILL.md` marks each changed part with (v2). The PR mode of version 1 stays.
- The docs site has the top bar of the beetlebug site kit of Flight Manual 1.0.0-alpha.3: the search field at the center, the links of the site in a sub-bar under it, and the GitHub mark. `docs/style/kit/` has a copy of the kit of Flight Manual. The workflows pin the action of release `v1.0.0-alpha.3`.
- Flight Manual builds the docs site from `site.fm`, in place of `tools/build-site.tcl` and `lib/markdown.tcl`. Each page keeps its URL, and each old anchor of a heading stays. The site has the search panel of Flight Manual: the filters `in:Start`, `in:Guides`, `in:Reference`, and `in:Explanation`, completion, and the search by meaning. The plugin `docs/fm.tcl` makes the page of the tools from the header of each tool.
- The menu of the beetlebug projects comes from the site kit at run time: the head loads `menu.js` from beetlebug.org/kit/, which puts the one menu of the kit in the header. The header keeps a short menu, the home link and the link of Hangar Floor, for a page with no script.
- The docs site uses the shared sizes of the beetlebug sites: the copy of the site kit in `brand/kit/` gets the size properties, and `tools/site.css` uses them for the frame, the side margin, the width of the text, the body text, and the headings. A click from another beetlebug site moves nothing. The colors stay.

## v0.4.0 (2026-12-02)

New:

- `hangar-floor tick` (the tool `tick.tcl`): the update of the coordinator in one command. It makes the floor and the plan from GitHub, from one small file `tick.json`, and from the logs of the gates, and writes them to each store. The crates, the numbers, the burn-down, the estimates, and the time of the update come from GitHub and the clock, not from a hand. It prints one line with the changes since the last update.
- `tick --check` finds a seat with no work, a gate with PRs and no start, a merged crate that is not shipped, and a plan older than the floor. `tick --print-patch` prints only the keys that changed, for a store that is updated by hand. `tick --init` writes a first `tick.json` from the files of a running setup, and `assets/tick.example.json` is a full example.
- `tick` keeps the seat of each crate from the floor before the update, and `tick.json` can set a seat with `who`. This matters when all sessions use one GitHub login. `hide` keeps an old PR off the floor, and only the newest shipped crates stay (`config.shipped`, 12 by default).
- `tick` also makes the `board` rows, the `lamps` and their notes from the gates, and the `weather` from `config.weather_cmd`. A gate log can be a glob pattern, with its own patterns and an `end` line. `--print-patch` sends `burn_sample` when only the samples of the burn-down changed, and `--patch-skip KEY` leaves a key out.
- `tick --init` lists each item to check, gives each seat of the plan a status, and copies no made key (`est_min`, `start`) into the work. `config.gh` names the `gh` program. A test runs the update routine from `--init` to `--check` with 0 faults.
- The doc site has four groups: Start, Guides, Reference, and Explanation, with new guides and a page of the limits. The page of the tools comes from the header of each tool. The examples of the guides run in CI against the sample data and a fake `gh`. `milestones.tcl` takes `--gh`.
- `tick` reads a path of `tick.json` (a store or a log) in the folder of `tick.json`, reports a log that matches no file, makes a missing store with its folder, and writes `data.json` for a page in a static folder (`config.stores.data`). The patterns of `--init` read the output of the gate of the skill. A guide shows how to run the tools with a fake `gh`.
- A frame benchmark of the largest day, with a test of the budget of a frame and of a paint. A run over the budget runs two more times, and the median of the three counts, so one slow run on a busy machine does not fail it.
- Estimates and actuals: each issue gets three comment lines, `estimate:`, `actual:`, and `gate:`. The tool `estimates.tcl` reads them for a milestone and prints a table for each session, kind, and size, and the correction factor of each session. `tokens.tcl --mark` and `--actual` print the `actual:` line from a start mark.
- The floor shows the time used of the estimate of the work of now ("55/40 min"), with a mark ▲ when the work is over its estimate. The bench tag marks a crate over its estimate, and the crate card shows the estimate and the real time.
- The burn-down forecasts in hours when the data has the estimates: the open work times the correction factor against the time of the sessions that remain. `counts.tcl --estimates` writes the keys, and the card of the chart names the open issues with no estimate.
- A helper of the coordinator (a build agent that it starts) is a small worker beside the gate, with a tag of its issue and a card. The floor shows 3 helpers at most.
- A bubble says the age of data that is more than 20 minutes old.
- A logo for Hangar Floor and one for Flight Manual, as one family: a wide hangar with its door open and an open book, each with the same gold light. `tools/logo.tcl` writes the SVG files; the favicons, the social picture, the README, the doc site, and the status page use them.
- Each tool of the skill prints its header on `--help`, the same text as the page of the tools. A test checks that the two agree.
- Each page of the docs and of the skill was checked against the code: each command, option, key, and number. CI also runs the examples of the gate page against the gate template, and the examples of the server and the data writer of the site README.
- `tools/check.tcl` reports a seat whose work on the floor and in the queue of the plan name a different issue or PR.

Fixed:

- The bubble of a seat took the queue of the plan before the work of the floor, so a stale plan showed done work. The floor now comes first.
- A carried crate left the hands of its worker, and a worker turned on the way. The worker now walks to the crate, holds it at the center of the hands, and stops short of another worker.
- Texts and the edges of the stations stood at half pixels. They are now on whole pixels and on one grid.
- On a floor of about 600 to 1000 px, the glow of the office covered the left end of the flip board. The glow now stays under the board, and a test checks it at 600, 740, 1000, and 1400 px.

Known limits:

- `tick` reads at most 300 merged and 200 open PRs of each repo, and 1,000 issues of the milestone.
- A Tcl runner that starts a program with no PATH (such as ztcl) finds the real `gh`, not a fake one first on the PATH. Give a fake with `--gh` or `config.gh`.
- A full drawing of the floor on the largest day takes about 80 to 250 ms. It runs once for each change of the data, not for each frame.

## v0.3.0

New:

- The status page can read its data from a branch on GitHub, so it can live on a static host such as S3 with CloudFront. A public repository needs no token. A private repository needs a fine-grained token of the reader, which the browser keeps, or a sign-in with a GitHub App through one Lambda function. `docs/hosting-aws.md` has the setup, the costs, and the threat model.
- The branch holds public data only: the floor, with the public keys. Questions, answers, the river, and the token numbers stay in the private store. The data writer (`hangar-floor data put` and `push`) refuses each other document and removes each key that is not public.
- The shared floor page (`floor.html`) reads the same branch, and the static build writes both pages with a strict content security policy. `tools/deploy-aws.tcl` prints the upload commands, and runs them only with `--apply`.
- The numbers of the day come from the key `counts`: the PRs merged today, by repo, and the open and closed issues of the milestone. The dock shows "N closed, M open" and a bar. The tool `counts.tcl` of the skill computes `counts`, `dock`, and `issues` from GitHub, so no session types them.
- A burn-down chart on the wall shows the open issues, the scope, the ideal line, and a forecast at the pace of the last hours: on pace, at risk, or cut needed. When a cut is needed, its card lists the open issues with no PR. `counts.tcl` writes the data from the times of GitHub.
- Each gate of the floor has its own press, lamp, crates, and run.
- Each seat has a gauge of its context use and the output tokens of the day. A shared floor with `"tokens": false` shows none.
- The tag on the front of each bench says what is on it. The bubble of a worker says "now:" and names its issue or PR, and points at its crate.
- Smooth music and a hangar ambience, also while the page is hidden.
- A click on the burn-down chart opens a large chart under the board, with the sentence of the forecast, the times of the shift, and a key. A second click closes it.
- A bench with room for one crate shows the first crate with a badge of the count of the others.
- Before a bubble cuts its text, it drops the line of the name, so the coordinator bubble shows the full work of now.

Fixed:

- MERGED TODAY counted the crates of the list, not the merges of the day.
- The data writer reported a failure after a good push when git wrote to stderr.
- The bubbles and the plates of the gates cut less of their text, the numbers under the bench gauges stay in view, and the signal light of a gate no longer covers a crate.
- The feet of a worker no longer slide on a walk, and reduced motion stops the idle motion.

Known limits:

- `counts.tcl` reads at most 300 merged PRs of each repo, newest first, and uses the creation time of an issue, not the time it joined the milestone.
- On a narrow bench, the tag shows only the start of each title. The card has the full text.

## v0.2.0

- The floor has sound: one chip instrument for the workers, the board, and the planes, and background music that follows the time of day. Both are off until you turn them on.
- A split-flap board on the wall shows the counts of the day, the CI, the next release, and a line that turns.
- The floor draws at 60 frames a second while something moves and rests when nothing moves. It runs on the game loop of ztk.
- A bad value in the data no longer stops the page.
- The status page app is in `app/` as modules, with tests of its pure parts, and the page script is in `web/`. `tools/build-app.tcl` builds the page.
- A release has the program `hangar-floor` for Linux on x86_64.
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
