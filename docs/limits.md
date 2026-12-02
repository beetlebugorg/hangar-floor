# Limits

This page lists what Hangar Floor does not do, so that you know what stays your work.

- **It acts with your login.** The coordinator merges, tags, and changes issues with the login of `gh`. A narrow token and branch rules limit it. [GitHub access](../skills/hangar-floor/references/github.md) has the steps.
- **It does not replace CI.** The gate runs on the machine of the coordinator before a merge. CI still runs on each push, and a release needs a green CI.
- **It does not decide for you.** A question that is yours goes on the status page, and the team continues with the work that does not depend on it.
- **It has no memory across a lost context.** A session that loses its context reads `PROCESS.md`, the status page, and the issues again. [Faults and fixes](../skills/hangar-floor/references/troubleshooting.md) has the steps.
- **The sessions cost tokens.** The limit of pull requests for each worker each hour keeps the cost even. The `estimate:` and `actual:` lines of each issue record its output tokens.
- **The data branch is public.** The writer keeps only the public keys of the floor. Questions, answers, the river, and the token numbers stay in the private store.
- **The status page shows data; it makes none.** The weather, the counts, and the crates come from the coordinator. The page talks only to its own host, and to `api.github.com` when it reads its data from a GitHub branch.

Next: [a first team in ten minutes](first-team.md).
