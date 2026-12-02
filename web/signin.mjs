// SPDX-License-Identifier: MIT
//
// The sign-in with a GitHub App (step B of a private repository), the
// side of the page. The other side is lambda/auth.mjs under /auth/ of the
// same site. The flow is OAuth 2 with PKCE:
//
//   start   a random state and a verifier go into sessionStorage; the
//           page goes to github.com/login/oauth/authorize with the client
//           id, the state, the challenge (SHA-256 of the verifier, S256),
//           and the page itself as the address of the return.
//   finish  GitHub comes back with ?code=...&state=...; the page removes
//           both from the address at once, checks the state, and posts
//           the code and the verifier to /auth/token. It gets an access
//           token and its end time.
//   refresh at a reload, and before the end time: POST /auth/refresh. The
//           refresh token stays in the HttpOnly cookie of /auth/, where no
//           script can read it.
//   signout POST /auth/signout with the access token, which GitHub then
//           revokes; the cookie goes.
//
// The access token is only in memory: never in a storage, a URL, or a log
// line. token() gives it to web/github.mjs, the same data source as the
// token of step A.

// The settings from #home: "signin": { "clientId": "Iv1.abc..." }. The
// path of the function is /auth on the site. A bad setting gives null.
export function signinConfig(home) {
  const s = home && typeof home.signin === "object" && home.signin && !Array.isArray(home.signin) ? home.signin : null;
  if (!s || typeof s.clientId !== "string" || !/^[A-Za-z0-9._-]{8,64}$/.test(s.clientId)) return null;
  return { clientId: s.clientId };
}

const b64url = bytes => btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

// The PKCE challenge of a verifier: base64url of its SHA-256.
export async function challengeOf(verifier, subtle) {
  return b64url(new Uint8Array(await subtle.digest("SHA-256", new TextEncoder().encode(verifier))));
}

// The sign-in of one page. env: fetch, crypto (getRandomValues and
// subtle), session (sessionStorage), origin (of the page), go (a function
// that opens an address), now (ms), timer (setTimeout).
export class SignIn {
  constructor(cfg, env) {
    this.cfg = cfg;
    this.env = env;
    this.access = "";
    this.until = 0;
    this.timer = 0;
    this.onChange = () => {};
  }
  token() { return this.access && this.env.now() < this.until - 60000 ? this.access : ""; }
  signedIn() { return !!this.token(); }
  // Goes to GitHub. The address has the client id, the state, and the
  // challenge, and no token.
  async start() {
    const rnd = n => b64url(this.env.crypto.getRandomValues(new Uint8Array(n)));
    const state = rnd(24), verifier = rnd(48);
    this.env.session.setItem("floor-signin", JSON.stringify({ state, verifier }));
    const q = new URLSearchParams({ client_id: this.cfg.clientId, redirect_uri: this.env.origin + "/", state, code_challenge: await challengeOf(verifier, this.env.crypto.subtle), code_challenge_method: "S256" });
    this.env.go("https://github.com/login/oauth/authorize?" + q.toString());
  }
  // The return from GitHub: url is the address of the page. clean removes
  // the code and the state from the address. Gives "" when the sign-in
  // worked, "none" when the address has no code, or the reason.
  async finish(url, clean) {
    const u = new URL(url);
    const code = u.searchParams.get("code"), state = u.searchParams.get("state");
    if (!code && !u.searchParams.get("error")) return "none";
    clean(u.origin + u.pathname + u.hash);
    let kept = null;
    try { kept = JSON.parse(this.env.session.getItem("floor-signin") || "null"); } catch (_) {}
    this.env.session.removeItem("floor-signin");
    if (!code) return "GitHub did not sign you in.";
    if (!kept || typeof kept.state !== "string" || kept.state !== state) return "The sign-in did not start on this page; try again.";
    return this.ask("/auth/token", { code, verifier: kept.verifier });
  }
  // A new access token from the cookie, for example after a reload.
  refresh() { return this.ask("/auth/refresh", {}); }
  async signout() {
    const access = this.access;
    this.access = ""; this.until = 0;
    clearTimeout(this.timer);
    try { await this.env.fetch("/auth/signout", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(access ? { access_token: access } : {}), credentials: "same-origin" }); } catch (_) {}
    this.onChange();
  }
  async ask(path, body) {
    let r;
    try { r = await this.env.fetch(path, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body), credentials: "same-origin", cache: "no-store" }); } catch (_) { return "The sign-in service cannot be reached."; }
    if (r.status === 401) { this.access = ""; this.until = 0; this.onChange(); return "no sign-in"; }
    if (!r.ok) return "The sign-in failed (" + r.status + ").";
    let j;
    try { j = await r.json(); } catch (_) { return "The sign-in gave no JSON."; }
    const until = Date.parse(j && j.expires_at);
    if (!j || typeof j.access_token !== "string" || !/^gh[u]_[A-Za-z0-9]{20,255}$/.test(j.access_token) || !Number.isFinite(until)) return "The sign-in gave no token.";
    this.access = j.access_token;
    this.until = until;
    // A new token five minutes before the end.
    clearTimeout(this.timer);
    this.timer = this.env.timer(() => this.refresh(), Math.max(60000, until - this.env.now() - 300000));
    this.onChange();
    return "";
  }
}
