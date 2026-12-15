<h1><picture><source media="(prefers-color-scheme: dark)" srcset="brand/name-dark.svg"><img src="brand/name-light.svg" alt="Hangar Floor" height="64"></picture></h1>

Hangar Floor is a skill for Claude Code. It sets up a small team of AI coding sessions on your project and runs it with you as the owner.

One session is the coordinator. It plans the work, runs the tests before each merge, merges, and makes the releases. The other sessions are workers: each one writes changes and opens pull requests. You set the goals and make the decisions.

The skill also gives you a status page. The page shows the plan, the open questions for you, and a factory floor: each pull request is a crate that moves from a bench through the gate and the CI to the shipping bay.

## It owns the repo

Hangar Floor is made to own the daily work of a repo. Through the GitHub CLI `gh` and your login, the team makes issues and milestones, opens pull requests, **merges them into the main branch**, and **tags releases**. Read [What the team does on GitHub](skills/hangar-floor/references/github.md) before you start: it lists each action, the access that `gh` needs, how to limit it with a narrow token, and the branch rules that hold even after a mistake. At the setup, the coordinator asks which issues and pull requests it may act on. The default is only those that your account opened and those of the team.

## What you get

- **Roles:** one coordinator, one worker for each platform, the owner, and named crews: agents with one line of specialist work each, such as speed, memory, or the build tools. A second model reviews each large plan.
- **A lander:** the only way to the main branch. It rebases a branch, runs the checks of the areas that the branch changes, and moves the main branch forward with a fast-forward. No session pushes to the main branch.
- **An hourly gate:** a full build and test of the main branch each hour. A red main branch freezes the lander until a fix lands. Each red main branch gets a postmortem and a new check.
- **A tick:** a loop each minute that sends the next items and wakes the coordinator only for a decision. Each session holds 3 to 4 items, so nobody waits.
- **Build boxes:** builds, tests, and benchmarks run on rented Spot instances, one for each run, with a fair share for each agent, a vCPU cap, a daily cap in USD, and a spend report.
- **A speed ledger:** one fixed set of programs on one box type, with output equal to a reference. A speed change lands only with a before and after table on its issue.
- **A PR mode:** workers open small pull requests, and the coordinator merges all ready ones each hour, for a team that keeps pull requests.
- **Milestones:** one milestone for each day or release is the plan.
- **A release routine:** a version change, a green gate, and a tag.
- **The status page:** a static site that reads one JSON file, or a Claude artifact with a data store. The skill has the plan of the next page.

## Install

Copy the folder `skills/hangar-floor` into the skills folder of Claude Code:

```sh
git clone https://github.com/beetlebugorg/hangar-floor
mkdir -p ~/.claude/skills
cp -r hangar-floor/skills/hangar-floor ~/.claude/skills/
```

Then start Claude Code in your project and say: "Set up Hangar Floor for this project."

## The status page alone

The page is in `skills/hangar-floor/assets/site/`. Serve that folder from any static host. For a look on your own machine:

```sh
tclsh skills/hangar-floor/assets/serve.tcl
```

Open <http://127.0.0.1:8000/>. The page reads `data.json` in the same folder; `README.md` in that folder has the format.

## Requirements

The tools of the skill are Tcl scripts. They need a `tclsh` of Tcl 8.6 or later, or [ztcl](https://github.com/beetlebugorg/ztcl) with a link of the name `tclsh`. The team works through the GitHub CLI `gh`, so it needs `gh` with a login that can write to the repos of the project.

## Contents

| Path | What it is |
|---|---|
| `skills/hangar-floor/SKILL.md` | The instructions of the skill |
| `skills/hangar-floor/references/` | The crews, the lander, the build boxes, the speed ledger, the gate, the milestones, the briefs for workers, the release routine, the status page, the data format, and help for faults |
| `skills/hangar-floor/assets/` | A template for the process file, the gate, the milestone tool, and the status page |

The status page runs on [ztk](https://github.com/beetlebugorg/ztk), a Tk on WebAssembly.

## The program

The repo is a [ztcl project](https://beetlebug.org/ztcl/). `ztcl build` makes `build/hangar-floor`: one file with the Tcl runtime, the skill, and the status page inside.

```sh
hangar-floor install          # put the skill into ~/.claude/skills
hangar-floor site DIR         # write the status page to a new folder
hangar-floor serve            # serve the status page with its sample data
```

`hangar-floor gate` and `hangar-floor milestones` wait for a change in ztcl: a built program cannot yet give the environment of your user to the programs that it starts. Use `tclsh` for those two tools until then.

## Work on this repo

The repo is a ztcl project, in the form that ztcl recommends:

```text
ztcl.project          the project file: the name, the start script, the files, the capabilities
main.tcl              the start of the program; it has no logic
lib/                  the logic, with no host access
  cli.tcl             the command line of the program
  data.tcl            the document paths and the trees of the data writer
  dates.tcl           dates with no clock
  static.tcl          the hashed names, the content security policy, and the deploy commands of the static build
  milestones.tcl      the options and the plan of the milestone tool
  tokens.tcl          the token numbers of a session from its transcript
  http.tcl            the rules of a request of the small server
  markdown.tcl        the Markdown reader of the doc site
  skill.tcl           the rules of the check
  logo.tcl            the logos as SVG text; the pack and the install leave it out of the skill
app/                  the status page app
  files.list          the app files in the order of the build
  model.tcl, sky.tcl, weather.tcl, traffic.tcl, exchange.tcl, board.tcl, layout.tcl, color.tcl
                      pure modules: no Tk and no clock; they take the time, the seed, and the size as arguments
  draw-*.tcl, tabs-*.tcl, motion*.tcl, sound.tcl, ...
                      the files that draw with Tk and use the pure modules
web/                  the page: the shells (page.html, share.html) and the JavaScript modules (sun, data, github, ghtoken, signin, music, sound, page)
lambda/               auth.mjs: the sign-in function for a GitHub App (Node.js, no package), deployed by the owner
tests/                the tests of lib/ and of the pure modules of app/ (app-*.test); they run with no capability
tests/web/            the tests of the JavaScript modules, for node with no dependency (fake-audio.mjs is a fake Web Audio for them), and runs of assets/tokens.tcl and assets/data.tcl (on local git repositories) with ztcl
skills/hangar-floor/  the skill as Claude Code reads it: SKILL.md, references/, assets/
  assets/*.tcl        the tools: thin scripts that use lib/ and touch the host
  assets/site/        the status page, built from app/ and web/ by tools/build-app.tcl
tools/                the tools of this repo: check, pack, build-app (with the static build for S3), deploy-aws (a dry run by default), logo
docs/                 the pages of the doc site that are not part of the skill
```

The rule of the layout: a file of `lib/` opens no file, starts no program, and reads no clock. So each rule has a test that gives the same result on each machine, and the scripts that touch the host stay short.

```sh
ztcl test                                                        # the tests of lib/ and app/, with no capability
for t in tests/web/*.test.mjs; do node $t || break; done         # the tests of the page modules and of the token tool
ztcl --allow file,channels --tclsh tools/build-app.tcl site      # build the status page from app/ and web/
ztcl run version                                                 # run the program from the sources
ztcl build                                                       # build/hangar-floor (needs ztcl 1.0.0-beta.7)
ztcl --allow file,channels --tclsh tools/check.tcl               # the checks of the CI
ztcl --allow file,channels,exec --tclsh tools/pack.tcl           # the two files of a release, in dist/
flight-manual build -strict _site                                # the doc site (site.fm)
ztcl --allow file,channels --tclsh tools/logo.tcl KEY DIR        # the SVG files of a logo
```

The PNG and ICO files of a logo come from its SVG files through the local programs `rsvg-convert` and ImageMagick, one time, and stay in the repo as files. The commands are in the header of `tools/logo.tcl`.

The packed skill and `hangar-floor install` put a copy of `lib/` beside the tools of the skill, so the skill folder needs nothing else.

The doc site is at <https://beetlebug.org/hangar-floor/>.

## License

MIT. See [LICENSE](LICENSE).

The status page includes the ztk engine (`ztk.wasm`, `ztk.js`, and `webgpu.js` in `skills/hangar-floor/assets/site/`). ztk has the BSD-2-Clause license; see [NOTICE.md](NOTICE.md).
