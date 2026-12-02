# Design: Hangar Floor as a website, stage 1

This page is the design of issue 1. It is a design only: nothing here exists yet. The owner makes the AWS account, the domain, and the GitHub App, or approves each of them.

The goal: a person installs Hangar Floor on a repository, signs in with GitHub, and sees the status page of each of their repositories, all in one place or one at a time. The cost target is less than $10 each month on AWS for 250 users and 1,000 repositories. No server runs all the time.

Each fact about GitHub or AWS and each price on this page has the mark **(to verify)** when this design could not check it against the documentation or the price page of today. Check each one before the build.

## Stage 1 in short

```text
coordinator session ──gh (its own login)──▶ repository: branch hangar-floor, file data.json
                                                    ▲
browser ──static files──▶ CloudFront ──▶ S3 (the page, ztk.wasm)
   │                          └──/auth/*──▶ Lambda (function URL): the code exchange
   └──GitHub API, with the token of the user: read data.json, list the repositories, post an answer
```

1. **The repository holds the state.** The coordinator writes `data.json` to the branch `hangar-floor` with the access that it has today. It needs no new key. A person who can read the repository can read its status.
2. **The site** is the static page and the wasm build, on S3 behind CloudFront.
3. **Sign-in** is a GitHub App. One Lambda does the code exchange. The client secret of the app is in Parameter Store.
4. **The browser reads the data** from the GitHub API with the token of the user. It asks again each 10 seconds with a conditional request.
5. **An answer of the owner** goes from the browser to GitHub as the user.
6. **The list of repositories** of a user comes from the installations of the app that the user can see.

Stage 2 is out of scope: a webhook that copies the state to S3 for a fast first paint and a read-only share page, and a push of changes over MQTT on AWS IoT Core.

## The decisions

Each decision has the options, a recommendation, and the reason. The owner decides.

### 1. The place of the state

| Option | For | Against |
|---|---|---|
| A branch `hangar-floor` with no common history (an orphan branch) | The contents API reads it with `?ref=hangar-floor`. `gh` and `git` write it with no special step. A person sees it in the branch list. | It shows in the branch list. A careless merge of it is possible. |
| A ref outside the branches, such as `refs/hangar-floor/state` | It stays out of the branch list and out of pull requests. | A push of a custom ref and its read through the API need checks **(to verify)**. Tools and people find it less easily. |

**Recommendation: the orphan branch `hangar-floor`.** It works with the tools of today, and the read path is a documented API. To keep it safe:

- The branch holds only `data.json` and a short `README.md` that says what the branch is.
- A branch rule blocks a force push and a deletion. It needs no review, so the coordinator can write.
- The workflows of the repository skip the branch.

### 2. The permission of the app for answers

| Option | How an answer travels | Risk |
|---|---|---|
| Issues: write | An answer is a comment on one inbox issue (label `hangar-floor`). The coordinator reads the comments. | The site can write issues and comments in each repository of an installation. |
| Contents: write | An answer is a commit to the state branch. | The site can write code to each branch of each repository of an installation. |

**Recommendation: Issues: write, with Contents: read and Metadata: read.** A token that can write code is a much larger risk than a token that can write comments. The inbox issue also gives the owner a plain record of each answer.

The coordinator acts on a comment only when its author is the owner's login, by the rules of engagement of the skill. A comment of another person is information, never an answer.

### 3. Where the browser keeps the token

GitHub App user tokens expire after 8 hours, and a refresh token gives a new one for 6 months **(to verify)**.

| Option | For | Against |
|---|---|---|
| Memory only | A script on another page cannot read it. A closed tab forgets it. | A new tab or a reload asks for a sign-in again. |
| Stored (localStorage) | One sign-in for days. | Any script that runs on the page can read it, for 8 hours or, with the refresh token, for months. |
| Access token in memory, refresh token in an HttpOnly cookie of the Lambda | A reload gets a new access token from `/auth/refresh` with no sign-in. No script can read the refresh token. | The Lambda runs at each reload. The cookie must be `Secure`, `HttpOnly`, `SameSite=Strict`, and limited to the path `/auth/`. |

**Recommendation: the third option.** CloudFront serves the Lambda under `/auth/` on the domain of the site, so the cookie is first-party. The Lambda encrypts the refresh token in the cookie with a key from Parameter Store, so a copy of the cookie alone is of no use outside the site.

### 4. The language of the Lambda

| Option | For | Against |
|---|---|---|
| A ztcl program on a custom runtime (`provided.al2023`) | One language for the whole project. | The built program of this repo is about 190 MB, near the limit of 250 MB for an unzipped package **(to verify)**, and a large package makes a slow cold start. The HTTPS client of ztcl for the call to GitHub needs a check. |
| Node.js on a managed runtime, with no package | `fetch` and `crypto` are built in. The code is about 150 lines. A cold start is short. AWS patches the runtime. | A second language in the project. |

**Recommendation: Node.js, with no npm package.** Move to ztcl when ztcl has a small build for Lambda; the API of the function stays the same.

### 5. The limits

**The rate limit of GitHub.** A user token has 5,000 requests each hour **(to verify)**. A conditional request with `If-None-Match` that gets `304 Not Modified` does not count **(to verify)**.

| Case | Requests each hour, worst case |
|---|---|
| One status page open, a read each 10 s | 360 |
| An overview of 20 repositories, a read each 10 s | 7,200: over the limit if each read changed |
| An overview of 20 repositories, a read each 60 s | 1,200 |

The rules of the page:

- The open status page reads each 10 seconds. The overview reads each 60 seconds, and only the repositories that show on the screen.
- Each read is conditional. Most reads give `304`, so the real cost is the count of changes.
- A hidden page reads each 60 seconds.
- The page reads `x-ratelimit-remaining`. Below 500, it reads each 5 minutes and says so on the page.

**The size of the data.** The contents API gives a file of up to 1 MB as JSON, and larger files only as raw data **(to verify)**. The page asks for the raw form (`Accept: application/vnd.github.raw+json`). The skill keeps `data.json` under 256 KB: the river keeps the last 200 entries, and older entries go to `river-YYYY-MM.json` on the same branch. The page reads no file over 1 MB.

## The flows

### Sign-in

1. The page makes a random `state` and a PKCE verifier, keeps both in sessionStorage, and sends the person to `https://github.com/login/oauth/authorize` with the client id, `state`, the challenge, and the fixed callback address. Support of PKCE for GitHub Apps needs a check **(to verify)**; without it the flow uses `state` only.
2. GitHub returns to `/auth/callback?code=…&state=…`.
3. The page checks `state`, then posts the code and the verifier to the Lambda.
4. The Lambda reads the client secret from Parameter Store (and keeps it in memory for the life of the instance), exchanges the code, sets the refresh cookie, and returns the access token and its expiry time.
5. The page keeps the access token in memory only.

### The list of repositories

`GET /user/installations`, then `GET /user/installations/{id}/repositories` for each installation **(to verify)**. The result is the set of repositories that the app is installed on and that the user can see. The page keeps the list in memory and reads it again at each sign-in.

### The status of a repository

`GET /repos/{owner}/{repo}/contents/data.json?ref=hangar-floor`, raw, with `If-None-Match` of the last `ETag`. A `404` means "Hangar Floor is not set up here", with a link to the setup text. The JSON goes to the same checks as the `data.json` of today (`web/data.mjs`): each value is plain text in the app, and nothing of the data runs.

### An answer

`POST /repos/{owner}/{repo}/issues/{n}/comments` on the inbox issue, as the user. The body has a fixed form: `answer <question id>: <text>`. The page knows the number of the inbox issue from `data.json` (`main.inbox_issue`).

## The setup command

`hangar-floor setup OWNER/REPO` (a new command of the program; it runs `gh` with the login of the person):

1. Makes the orphan branch `hangar-floor` with `data.json` (the sample shape with no content) and `README.md`, if the branch is not there.
2. Makes the label `hangar-floor` and the inbox issue "Hangar Floor inbox", and writes its number into `main.inbox_issue`.
3. Asks for a branch rule on `hangar-floor` (no force push, no deletion). The skill rule stands: a change of a rule is a step for the owner, so the command prints the `gh` command and does not run it.
4. Adds the workflow `.github/workflows/hangar-floor-check.yml` on the branch `hangar-floor` only. It runs on a push to that branch and checks that `data.json` is valid JSON under 256 KB, so a bad write fails where the coordinator sees it.
5. Prints the address to install the GitHub App on the repository.

A dry run is the default, as in `milestones.tcl`: the command prints each change, and `--apply` makes them.

## The threat model

**What to protect:** the token of each user, the client secret of the app, the trust of the owner in the answers, and the AWS bill.

| Threat | Defense |
|---|---|
| Text in `data.json` runs as code in the page (a person with write access to a repository writes the data) | The page never runs data. Each text goes to the app as one quoted Tcl word (`tq` in `web/data.mjs`) and shows as text. The page removes HTML tags. The tests of `tests/web/data.test.mjs` cover hostile data. |
| A script on the page reads the token | A strict Content Security Policy from CloudFront: scripts only from the site, no inline script except the hashed module, `connect-src` only the site and `api.github.com`. No third-party script, font, or analytics. The access token stays in memory; the refresh token is in an HttpOnly cookie. |
| A forged sign-in (login CSRF) or a code for another site | A random `state` checked on return, PKCE where GitHub supports it, and one fixed callback address in the app settings. |
| An open redirect after the sign-in | The Lambda redirects only to fixed paths of the site, never to an address from the request. |
| A stolen refresh cookie | `Secure`, `HttpOnly`, `SameSite=Strict`, path `/auth/`, encrypted with a key in Parameter Store. A sign-out deletes the cookie and revokes the token at GitHub **(to verify)**. |
| A forged answer (a comment of another person on the inbox issue) | The coordinator acts only on comments of the owner's login. Other comments go to the owner as a report. |
| The Lambda logs a secret | The Lambda logs only the path, the status code, and the time. It never logs a code, a token, a cookie, or a body. The log group keeps logs for 14 days. |
| The client secret leaks | It is a `SecureString` in Parameter Store. Only the role of the Lambda can read it. The owner rotates it in the app settings. |
| A large bill from abuse of the Lambda or of CloudFront | A reserved concurrency of 5 for the Lambda, an AWS Budgets alarm at $5 and at $10, and CloudFront in front of the function URL. The data reads go to GitHub, not to AWS. |
| A repository with a huge or deep `data.json` | The page reads at most 1 MB, and the checks of `web/data.mjs` cap the lists (for example 20 talk entries and 6 board rows). |

## The cost for 250 users and 1,000 repositories

The assumptions: each user opens the site 30 times each month, the first load moves 4 MB (the page and `ztk.wasm`), and later loads come from the browser cache. Each user signs in once each day and gets a new access token 3 times each day. The data reads go to GitHub and cost nothing on AWS.

| Item | Use each month | Price | Cost each month |
|---|---|---|---|
| CloudFront, data out | 250 × 30 × 4 MB ≈ 30 GB | Free tier of 1 TB and 10 million requests each month **(to verify)** | $0.00 |
| CloudFront, requests | about 0.2 million | in the free tier **(to verify)** | $0.00 |
| S3, storage of the site | about 20 MB | $0.023 for each GB-month **(to verify)** | $0.01 |
| S3, requests from CloudFront | about 10,000 GET | $0.0004 for each 1,000 GET **(to verify)** | $0.01 |
| Lambda | 250 × 4 × 30 = 30,000 calls, 128 MB, 300 ms | Free tier of 1 million calls and 400,000 GB-seconds **(to verify)** | $0.00 |
| Parameter Store | 2 standard parameters | no charge for standard parameters **(to verify)** | $0.00 |
| CloudWatch Logs | under 0.1 GB | $0.50 for each GB of ingestion **(to verify)** | $0.05 |
| Route 53 | 1 hosted zone, under 1 million queries | $0.50 for each zone, $0.40 for each million queries **(to verify)** | $0.90 |
| Certificate (ACM) | 1 | no charge for a public certificate **(to verify)** | $0.00 |
| Domain | 1 `.com` | about $14 each year **(to verify)** | $1.17 |
| AWS Budgets | 2 alarms | first budgets free **(to verify)** | $0.00 |
| **Sum** | | | **about $2.15** |

Without the free tiers of CloudFront and Lambda, the sum is about $5 **(to verify)**: 30 GB at about $0.085 for each GB, and the Lambda at a few cents. Both are under the target of $10.

## What the owner makes

1. The AWS account, with the Budgets alarms first.
2. The domain, and its hosted zone in Route 53.
3. The GitHub App: the name, the callback address `https://<domain>/auth/callback`, the permissions Metadata: read, Contents: read, and Issues: write, "Expire user authorization tokens" on, and no webhook in stage 1.
4. The client secret in Parameter Store.

## Open points for the build

- Check each **(to verify)** mark on this page.
- The shape of `main.inbox_issue` and of a comment answer in `references/data-shapes.md`.
- The page of the overview: a grid of small floors, or a list with the lamps of each repository.
