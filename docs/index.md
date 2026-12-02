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

## Start

1. [Install the skill](install.md).
2. Start Claude Code in your project.
3. Say: "Set up Hangar Floor for this project."

The skill then asks you a few questions about the project, the platforms, and the tests, and it sets up the rest.
