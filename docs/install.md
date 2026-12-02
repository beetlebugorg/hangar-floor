# Install

This page installs the skill into Claude Code, from a release or from the repository.

## From a release

1. Download `hangar-floor.skill` from the [latest release](https://github.com/beetlebugorg/hangar-floor/releases/latest).
2. Unpack it into the skills folder of Claude Code:

```sh
mkdir -p ~/.claude/skills
unzip hangar-floor.skill -d ~/.claude/skills/
```

The file is a zip archive with one folder, `hangar-floor`.

## From the repo

```sh
git clone https://github.com/beetlebugorg/hangar-floor
mkdir -p ~/.claude/skills
cp -r hangar-floor/skills/hangar-floor ~/.claude/skills/
```

## For one project only

Put the folder into `.claude/skills/` of the project in place of the folder in your home.

## Check

Start Claude Code and type `/skills`. The list shows `hangar-floor`.

Then say: "Set up Hangar Floor for this project."

## The status page alone

The status page needs no skill. Download `hangar-floor-site.zip` from the release, unpack it, and serve the folder from any static host. See [The status page](../skills/hangar-floor/assets/site/README.md).

Next: [a first team in ten minutes](first-team.md).
