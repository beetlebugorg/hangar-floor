# Hangar Floor

Hangar Floor is a skill for Claude Code. It sets up a small team of AI coding sessions on your project and runs it with you as the owner.

<div class="demo"><iframe src="demo/" title="The status page with sample data" loading="lazy"></iframe></div>

<p class="caption">The status page with sample data. Click a crate, or open it <a href="demo/">in its own tab</a>.</p>

## How the team works

- **You are the owner.** You set the goals and make the decisions.
- **One session is the coordinator.** It plans the work, runs the tests before each merge, merges, and makes the releases.
- **The other sessions are workers.** Each one writes changes and opens small pull requests.

Only the coordinator merges. A change reaches the main branch only after the gate passes.

## What you get

| Part | What it does |
|---|---|
| Roles | One coordinator, one worker for each platform, and the owner |
| The gate | One script that runs every check before a merge |
| The hourly loop | Workers open small pull requests; the coordinator merges all ready ones each hour |
| Milestones | One milestone for each day or release is the plan |
| The release routine | A QA window, a version change, a green CI, and a tag |
| The status page | The plan, the questions for you, and the floor: each pull request is a crate on its way to the shipping bay |

## It owns the repo

Hangar Floor is made to own the daily work of a repo. Through the GitHub CLI `gh` and your login, the team makes issues and milestones, opens pull requests, **merges them into the main branch**, and **tags releases**. Read [GitHub access](../skills/hangar-floor/references/github.md) first: it lists each action, the access that `gh` needs, and how to limit it to a narrow token and to protected branches.

## How we use it

The projects ztcl and ztk are run with Hangar Floor. ztcl is a sandboxed Tcl in Zig. ztk is Tk, made again in Zig on ztcl. One coordinator session on Linux and one worker session for each platform (Linux, macOS, and Windows) do the work. Each project writes its work model in its `PROCESS.md`.

| Project | Repository | Work model | Site |
|---|---|---|---|
| ztcl | [beetlebugorg/ztcl](https://github.com/beetlebugorg/ztcl) | [PROCESS.md](https://github.com/beetlebugorg/ztcl/blob/main/PROCESS.md) | [beetlebug.org/ztcl](https://beetlebug.org/ztcl/) |
| ztk | [beetlebugorg/ztk](https://github.com/beetlebugorg/ztk) | [PROCESS.md](https://github.com/beetlebugorg/ztk/blob/main/PROCESS.md) | [beetlebug.org/ztk](https://beetlebug.org/ztk/) |

## Start

1. Read [GitHub access](../skills/hangar-floor/references/github.md).
2. [Install the skill](install.md).
3. Start Claude Code in your project.
4. Say: "Set up Hangar Floor for this project."

The skill then asks you a few questions about the project, the platforms, and the tests, and it sets up the rest.
