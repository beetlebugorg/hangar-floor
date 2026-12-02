# What the team does on GitHub

Hangar Floor is made to own the day-to-day work of a repo. The coordinator session acts through the GitHub CLI `gh`, with the login of the person who runs it. Each action on GitHub is an action of that account.

Read this page before the setup. The skill shows it to the owner and waits for a yes.

## What the sessions do

| Who | What it does on GitHub |
|---|---|
| The coordinator | Makes, edits, and closes issues. Makes, edits, and closes milestones, and moves issues between them. Comments on pull requests. **Merges pull requests into the main branch, by rebase.** Deletes the branch of a merged pull request. Pushes the version change of a release. **Makes tags and pushes them.** Reads the runs and the logs of the CI, and starts a run again. Edits the notes of a release. |
| A worker | Pushes branches. **Opens pull requests.** Pushes more commits to its own branches. Comments on issues and pull requests. |
| Each session | Reads the code, the issues, the pull requests, the checks, and the releases. |

A release workflow of the repo, started by a tag of the coordinator, publishes what that workflow publishes: release files, packages, a site.

## What `gh` needs

`gh auth status` shows the login and its scopes. The team needs these:

| Access | Why |
|---|---|
| Read and write of the code (`repo`, or **Contents: read and write** of a fine-grained token) | Branches, the merge, the version change, tags, and release notes |
| **Pull requests: read and write** | Open, comment, merge, close |
| **Issues: read and write** | Issues and milestones |
| **Actions: read and write** | Read the runs and the logs, start a run again |
| **Workflows: read and write** (`workflow`) | Only when a change edits a file of `.github/workflows/` |
| **Metadata: read** | Each call |

The team needs **no** access to the settings of the repo, to its secrets, to the members of the organization, or to other repos. A step that needs one of them is a step for the owner.

## Limit the access

The safest setup gives the team its own narrow login:

1. Make a fine-grained personal access token with the table above, for only the repos of the project. Or make a machine account that is a collaborator of only those repos.
2. Give it to `gh` in the sessions of the team: `gh auth login --with-token`, or the variable `GH_TOKEN`.
3. Keep your own login for the settings, the secrets, and the other repos.

With your own full login, the team can do on GitHub what you can do. The rules below then are the only limit.

## Protect the main branch

Rules of the repo hold even when a session makes a mistake. Good ones for this work model:

- Require the CI checks before a merge into the main branch.
- Allow only the rebase merge.
- Forbid a force push and a deletion of the main branch.
- Protect the tags of releases (`v*`) from a deletion and a move.
- Keep release secrets (signing keys, package tokens) in an environment that needs your approval, when a release must have your yes.

The owner sets these. The team does not change the settings of a repo.

## What the team does not do without the owner's word

- Change the settings, the visibility, the collaborators, the secrets, or the rules of a repo.
- Force push to the main branch, or move or delete a tag.
- Delete a repo, a release, an issue, or a branch that is not a merged branch of the team.
- Publish text that announces something, such as a home page headline.
- Use a signing key or a certificate by hand.
- Write in a repo that is not in the list of the setup.
- Disclose a fault of security in public text before its fix is released.

## The record

Each action is in the history of GitHub under the account of the login: the merge, the comment with the result of the gate, the tag. The status page lists the merges and the releases of the day, and the questions that wait for the owner.

## Stop the team

- Tell the coordinator to stop: it finishes no merge and sends the workers a stop.
- Or take the access away: revoke the token, or remove the machine account from the repo. Nothing on GitHub works for the team after that.
