# Hangar Floor

Hangar Floor is a skill for Claude Code. It sets up a small team of AI coding sessions on your project and runs it with you as the owner.

One session is the coordinator. It plans the work, runs the tests before each merge, merges, and makes the releases. The other sessions are workers: each one writes changes and opens pull requests. You set the goals and make the decisions.

The skill also gives you a status page. The page shows the plan, the open questions for you, and a factory floor: each pull request is a crate that moves from a bench through the gate and the CI to the shipping bay.

## What you get

- **Roles:** one coordinator, one worker for each platform, and the owner. Only the coordinator merges.
- **A gate:** one script that runs every check before a merge.
- **A work loop:** workers open small pull requests, and the coordinator merges all ready ones each hour.
- **Milestones:** one milestone for each day or release is the plan.
- **A release routine:** a QA window, a version change, a green CI, and a tag.
- **The status page:** a static site that reads one JSON file, or a Claude artifact with a data store.

## Install

Copy the folder `skills/hangar-floor` into the skills folder of Claude Code:

```sh
git clone https://github.com/beetlebugorg/hangar-floor
mkdir -p ~/.claude/skills
cp -r hangar-floor/skills/hangar-floor ~/.claude/skills/
```

Then start Claude Code in your project and say: "Set up Hangar Floor for this project."

## The status page alone

The page is in `skills/hangar-floor/assets/site/`. Serve that folder from any static host:

```sh
cd skills/hangar-floor/assets/site
python3 -m http.server 8000 --bind 127.0.0.1
```

Open <http://127.0.0.1:8000/>. The page reads `data.json` in the same folder; `README.md` in that folder has the format.

## Contents

| Path | What it is |
|---|---|
| `skills/hangar-floor/SKILL.md` | The instructions of the skill |
| `skills/hangar-floor/references/` | The gate, the milestones, the briefs for workers, the release routine, the data format, and help for faults |
| `skills/hangar-floor/assets/` | Templates for the process file and the gate, a milestone tool, and the status page |

The status page runs on [ztk](https://github.com/beetlebugorg/ztk), a Tk on WebAssembly.

## License

BSD-2-Clause. See [LICENSE](LICENSE).
