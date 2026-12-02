# Limits

This page lists what Hangar Floor does not do, so that you know what stays your work.

- **It acts with your login.** The coordinator merges, tags, and changes issues with the login of `gh`. A narrow token and branch rules limit it. [GitHub access](../skills/hangar-floor/references/github.md) has the steps.
- **It does not replace CI.** The gate runs on the machine of the coordinator before a merge. CI still runs on each push, and a release needs a green CI.
- **It does not decide for you.** A question that is yours goes on the status page, and the team continues with the work that does not depend on it.
- **It has no memory across a lost context.** A session that loses its context reads `PROCESS.md`, the status page, and the issues again. [Faults and fixes](../skills/hangar-floor/references/troubleshooting.md) has the steps.
- **The sessions cost tokens.** The pace of about one pull request for each worker each hour keeps the cost even. The estimates show the tokens of each issue.
- **The data branch is public.** The writer keeps only the public keys of the floor. Questions, answers, the river, and the token numbers stay in the private store.
- **The status page reads data; it calls no service.** The weather, the counts, and the crates come from the coordinator.

Next: [a first team in ten minutes](first-team.md).
