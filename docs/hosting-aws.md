# Host the status page on AWS

This page tells how to serve the status page from an S3 bucket through CloudFront, with its data from a branch on GitHub. You make the AWS account, the bucket, the distribution, the certificate, and the domain. The tools of this repository create nothing in AWS.

Each price and each fact about AWS or GitHub on this page that was not checked against the documentation of today has the mark **(to verify)**. Check each one before you depend on it.

## What you get

- A static page: `index.html` and the folder `a/`. No server runs.
- The data comes from a branch of your repository, through `api.github.com` (see "Data from a GitHub branch" in [the status page](../skills/hangar-floor/assets/site/README.md)).
- The coordinator writes the data with `hangar-floor data put` and `hangar-floor data push`.
- A public repository needs no token. A private repository needs a token of the reader, which the browser keeps (see the last section).
- With a token that may write, the owner answers on the page, and each answer is a commit. Else the page is read-only, and the owner answers in chat.

## 1. Build the folder

Write a settings file, for example `floor-home.json`, outside the repository:

```json
{"title": "Lumen floor",
 "home": {"github": {"repo": "OWNER/NAME", "branch": "hangar-floor-data"}}}
```

Then build:

```sh
ztcl --allow file,channels,exec --tclsh tools/build-app.tcl static build/static --home floor-home.json
```

The folder has `index.html` and the folder `a/`. Each file of `a/` has the start of the hash of its content in its name, such as `a/ztk.e68b658e5ea0.js`. A new version of a file gets a new name, so a cache can keep each file of `a/` for a long time. `index.html` keeps its name and names the files of `a/`. It has no inline script and no inline style, so the content security policy below can be strict.

## 2. Make the bucket

- One bucket for the page, in one region.
- Block all public access. CloudFront reads the bucket through origin access control (OAC). The bucket policy permits `s3:GetObject` only to the service `cloudfront.amazonaws.com`, on the condition that the source is your distribution (to verify).
- No static website hosting on the bucket. CloudFront uses the REST endpoint of the bucket.
- Versioning is optional. The deploy does not delete old files of `a/`, so a page that is open keeps working.

## 3. Make the distribution

| Setting | Value |
|---|---|
| Origin | The bucket, with origin access control |
| Viewer protocol | Redirect HTTP to HTTPS |
| Certificate | A certificate of ACM in us-east-1 for your domain (to verify) |
| Default root object | `index.html` |
| Compression | On. CloudFront compresses files from 1,000 bytes to 10,000,000 bytes (to verify). `ztk.wasm` is near that size. |
| Cache policy | One that follows the `Cache-Control` of the origin, such as the managed policy CachingOptimized, with a minimum TTL of 0 or 1 second (to verify) |
| Allowed methods | GET and HEAD |
| Response headers policy | The headers below |

The deploy sets the `Cache-Control` of each file:

| Files | Cache-Control |
|---|---|
| `a/*` | `public, max-age=31536000, immutable` |
| `index.html` and the other files | `public, max-age=60, must-revalidate` |

### Security headers

Put these headers in a response headers policy of the distribution:

| Header | Value |
|---|---|
| `Content-Security-Policy` | `default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; img-src 'self' data: blob:; font-src 'self'; connect-src 'self' https://api.github.com; worker-src blob:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'` |
| `Strict-Transport-Security` | `max-age=31536000` |
| `X-Content-Type-Options` | `nosniff` |
| `Referrer-Policy` | `no-referrer` |
| `X-Frame-Options` | `DENY` |

The policy permits:

- scripts and styles of the site only, and the compile of WebAssembly (`'wasm-unsafe-eval'`);
- data from the site and from `https://api.github.com` only, so GitHub is the one data host;
- a worker from a blob: the clock of the sound runs in it;
- no frame of the page in another site.

`index.html` also has the same policy in a meta element, with no `frame-ancestors`, because a meta element cannot set it. `lib/static.tcl` has the policy (`hangar::static::csp`), and a test checks it.

## 4. Deploy

The deploy script prints the commands of the AWS CLI and runs nothing. That is the default:

```sh
ztcl --allow file,channels --tclsh tools/deploy-aws.tcl BUCKET DISTRIBUTION_ID --dir build/static
```

Read the commands. Then run them yourself, or run the script with `--apply` in a tclsh that has the login of the AWS CLI:

```sh
tclsh tools/deploy-aws.tcl BUCKET DISTRIBUTION_ID --dir build/static --apply
```

The order of the commands:

1. `aws s3 sync` of `a/`, one command for each kind of file, so each file has its `Content-Type` and its long cache time.
2. `aws s3 cp` of `index.html` with a cache time of 60 seconds.
3. One `aws cloudfront create-invalidation` of `/index.html` and `/`.

The files of `a/` go first, so a new `index.html` never names a file that is not there yet. The sync does not delete: remove old files of `a/` from time to time, for example the files older than 30 days.

## Cost

An estimate for 250 readers and 1,000 repositories, each reader with 4 page loads each day. A page load sends about 10 MB the first time (`ztk.wasm`); the browser keeps the files of `a/`, so a later load sends about 100 KB. The data does not go through AWS: the browser reads it from GitHub.

| Part | Amount each month | Price | Cost each month |
|---|---|---|---|
| S3 storage | under 1 GB | about $0.023 for each GB (to verify) | under $0.03 |
| S3 requests from CloudFront | about 30,000 GET | about $0.0004 for each 1,000 (to verify) | about $0.01 |
| CloudFront data out | about 6 GB (250 first loads of 10 MB, then 30,000 loads of about 100 KB) | the first 1 TB each month has no charge in the free tier of CloudFront (to verify) | $0 |
| CloudFront requests | about 300,000 HTTPS | the first 10,000,000 each month have no charge (to verify) | $0 |
| Invalidations | under 1,000 paths | the first 1,000 paths each month have no charge (to verify) | $0 |
| Route 53 hosted zone | 1 | $0.50 (to verify) | $0.50 |
| ACM certificate | 1 | no charge for a public certificate (to verify) | $0 |
| Domain | 1 | about $12 to $15 each year for a .com or .org (to verify) | about $1.25 |
| **Total** | | | **about $1.80** |

The count of repositories changes only the data on GitHub, not the cost on AWS. GitHub limits a reader with no token to about 60 requests of the API each hour (to verify). The page reads one tree each minute, and GitHub says that an answer 304 does not count against the limit (to verify).

## Private repositories and the token

A private repository needs a token in the browser. In step A the reader makes a fine-grained personal access token for the one repository, with the right Contents (read-only, or read and write to answer), and pastes it into the panel **GitHub token** of the page. Step B, a sign-in with a GitHub App, will give the same kind of token to the same code; it needs a small server part and is a later step.

What the page does with the token:

- It keeps the token in `localStorage` of the browser, on that device only, under a key for the one repository.
- It sends the token only to `https://api.github.com`, only in the header `Authorization`. The address of each request starts with that host in the code (`GH_API` of `web/github.mjs`), and a test checks each request.
- It never puts the token into a URL, a log line, an error text, or the data of the app.
- The control Forget removes the token and starts the page again.

### Threat model

| Threat | What stops it, or what is left |
|---|---|
| A script of another site reads the token | No third-party script: the policy permits scripts of the site only (`script-src 'self'`), and the page has no inline script. |
| An injected text of the data runs as code | The app shows each text of the data as text, and the policy permits no inline script, so an injected `<script>` does not run. |
| A script of the page sends the token to another host | `connect-src` permits only the site and `https://api.github.com`. |
| The page shows in a frame of another site (clickjacking of the panel) | `frame-ancestors 'none'` and `X-Frame-Options: DENY`. |
| The token is in a URL, so it goes into a log of a proxy, of CloudFront, or of the history | The token is only in a header. The page reads no token from a URL. |
| The token is in the console or in a report of an error | The code writes no header and no token into a log line or an error text. |
| A person with the device reads `localStorage` | Left: the storage of a browser is not secret from the user of the device. Use a token with the least rights and a short expiry, and click Forget on a shared device. |
| An extension of the browser reads the page | Left: an extension with access to the site can read the page and the storage. |
| The token has more rights than the page needs | The panel asks for a fine-grained token for the one repository and the right Contents only. GitHub makes the token, so the page cannot check its rights before a write (to verify). |
| A stolen token writes to the repository | Left for the time of the token. A read-only token cannot write. Revoke a token on GitHub at once when the device is lost. |
| A write of the page drops a change of the coordinator | Each write gives the SHA of the file that the page read; GitHub refuses a write on a changed file, and the page reads the branch again and tries one more time. The writer of the coordinator keeps an answer of the owner. |
