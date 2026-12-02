// SPDX-License-Identifier: MIT
//
// The sign-in of the status page with a GitHub App (step B of a private
// repository): one AWS Lambda function in Node.js, with no npm package.
// CloudFront sends the paths /auth/* of the site to it, so its cookie is
// of the site. It is a file that is ready to deploy; this repository
// deploys nothing. docs/hosting-aws.md has the settings.
//
// The flow (OAuth 2 with PKCE):
//   1. The page (web/signin.mjs) makes a random state and a PKCE verifier,
//      keeps both in sessionStorage, and sends the person to GitHub.
//   2. GitHub sends the person back to the page with a code and the state.
//      The page checks the state.
//   3. POST /auth/token {code, verifier}: this function gives the code,
//      the verifier, and the client secret of the app to GitHub, and gets
//      a user access token (8 hours) and a refresh token (6 months) (to
//      verify). The page gets only the access token and its end time, and
//      keeps it in memory. The refresh token goes into a cookie: Secure,
//      HttpOnly, SameSite=Strict, Path=/auth/, encrypted with AES-256-GCM.
//   4. POST /auth/refresh: the cookie gives a new access token (and a new
//      refresh token), for example after a reload.
//   5. POST /auth/signout {access_token}: the cookie goes, and the
//      function asks GitHub to revoke the token (to verify).
//
// Rules: only POST; the header Origin must be the site; the body is JSON
// of at most 4 KB; each answer has Cache-Control: no-store. The function
// logs only the method, the path, the status, and the time: never a code,
// a token, a cookie, or a body. An error of GitHub gives 502 with no
// detail of GitHub.
//
// The settings come from the environment of the function:
//   CLIENT_ID     the client id of the GitHub App
//   SITE_ORIGIN   the origin of the site, such as https://floor.example.org
//   SECRET_PARAM  the name of a SecureString of Parameter Store with the
//                 client secret
//   KEY_PARAM     the name of a SecureString with the cookie key: 32 random
//                 bytes in base64
// The function reads the two parameters through the AWS Parameters and
// Secrets Lambda Extension on localhost:2773 (to verify), one time for
// each instance.

import { createCipheriv, createDecipheriv, randomBytes } from "node:crypto";

const COOKIE = "hf_refresh";
const GH_TOKEN_URL = "https://github.com/login/oauth/access_token";
const AAD = Buffer.from("hangar-floor refresh v1");

// The value of the cookie: base64url of iv (12 bytes), the cipher text,
// and the tag (16 bytes).
export function seal(key, text, rnd = randomBytes) {
  const iv = rnd(12);
  const c = createCipheriv("aes-256-gcm", key, iv);
  c.setAAD(AAD);
  const ct = Buffer.concat([c.update(text, "utf8"), c.final()]);
  return Buffer.concat([iv, ct, c.getAuthTag()]).toString("base64url");
}
// The text of a cookie value, or null when it is not a value of seal
// with this key.
export function open(key, value) {
  try {
    const b = Buffer.from(String(value), "base64url");
    if (b.length < 29) return null;
    const d = createDecipheriv("aes-256-gcm", key, b.subarray(0, 12));
    d.setAAD(AAD);
    d.setAuthTag(b.subarray(b.length - 16));
    return Buffer.concat([d.update(b.subarray(12, b.length - 16)), d.final()]).toString("utf8");
  } catch (_) { return null; }
}

// The cookie of a refresh token, or the cookie that removes it.
export function cookieOf(value, maxAge) {
  return COOKIE + "=" + (value || "") + "; Path=/auth/; Secure; HttpOnly; SameSite=Strict; Max-Age=" + (value ? Math.max(0, Math.floor(maxAge)) : 0);
}

// The value of the cookie in the cookies of a request (a list of
// "name=value", or a header "Cookie").
function cookieIn(event) {
  const list = Array.isArray(event.cookies) ? event.cookies : String((event.headers || {}).cookie || "").split(/;\s*/);
  for (const c of list) { const i = c.indexOf("="); if (i > 0 && c.slice(0, i).trim() === COOKIE) return c.slice(i + 1).trim(); }
  return "";
}

// A handler with its parts given, so a test can give fakes. deps: fetch,
// env, getParam (name -> text), now (ms), log (one line), rnd (bytes).
export function makeHandler(deps) {
  const env = deps.env;
  let params = null;
  const config = async () => {
    if (params) return params;
    const secret = await deps.getParam(env.SECRET_PARAM);
    const key = Buffer.from(await deps.getParam(env.KEY_PARAM), "base64");
    if (!secret || key.length !== 32) throw new Error("the parameters are not set");
    params = { secret, key };
    return params;
  };
  const reply = (status, body, cookie) => ({
    statusCode: status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" },
    ...(cookie ? { cookies: [cookie] } : {}),
    body: JSON.stringify(body),
  });
  // The answer of GitHub for a form; null for an error of any kind.
  const github = async form => {
    try {
      const r = await deps.fetch(GH_TOKEN_URL, { method: "POST", headers: { Accept: "application/json", "Content-Type": "application/x-www-form-urlencoded" }, body: new URLSearchParams(form).toString() });
      if (!r.ok) return null;
      const j = await r.json();
      return j && typeof j.access_token === "string" && !j.error ? j : null;
    } catch (_) { return null; }
  };
  const tokens = (j, key) => {
    const now = deps.now();
    const out = { access_token: j.access_token, expires_at: new Date(now + (Number(j.expires_in) > 0 ? Number(j.expires_in) : 28800) * 1000).toISOString() };
    const cookie = j.refresh_token ? cookieOf(seal(key, j.refresh_token, deps.rnd), Number(j.refresh_token_expires_in) > 0 ? Number(j.refresh_token_expires_in) : 15552000) : cookieOf("", 0);
    return [out, cookie];
  };
  return async event => {
    const t0 = deps.now();
    const method = (event.requestContext && event.requestContext.http && event.requestContext.http.method) || event.httpMethod || "";
    const path = String(event.rawPath || event.path || "");
    let res;
    try { res = await route(method, path, event); } catch (_) { res = reply(500, { error: "the sign-in failed" }); }
    deps.log(method + " " + path.slice(0, 40) + " " + res.statusCode + " " + (deps.now() - t0) + "ms");
    return res;
  };
  async function route(method, path, event) {
    if (!["/auth/token", "/auth/refresh", "/auth/signout"].includes(path)) return reply(404, { error: "no such path" });
    if (method !== "POST") return reply(405, { error: "only POST" });
    const h = event.headers || {};
    if ((h.origin || h.Origin) !== env.SITE_ORIGIN) return reply(403, { error: "a request of another site" });
    let raw = event.body || "";
    if (event.isBase64Encoded) raw = Buffer.from(raw, "base64").toString("utf8");
    if (raw.length > 4096) return reply(413, { error: "the body is too large" });
    const { secret, key } = await config();
    if (path === "/auth/token") {
      let b;
      try { b = JSON.parse(raw); } catch (_) { return reply(400, { error: "the body is not JSON" }); }
      if (!b || typeof b.code !== "string" || !/^[A-Za-z0-9_-]{4,200}$/.test(b.code) || typeof b.verifier !== "string" || !/^[A-Za-z0-9._~-]{43,128}$/.test(b.verifier)) return reply(400, { error: "a code and a verifier are needed" });
      const j = await github({ client_id: env.CLIENT_ID, client_secret: secret, code: b.code, code_verifier: b.verifier, redirect_uri: env.SITE_ORIGIN + "/" });
      if (!j) return reply(502, { error: "GitHub did not give a token" });
      const [out, cookie] = tokens(j, key);
      return reply(200, out, cookie);
    }
    if (path === "/auth/refresh") {
      const value = cookieIn(event);
      const refresh = value ? open(key, value) : null;
      if (!refresh) return reply(401, { error: "no sign-in" }, value ? cookieOf("", 0) : undefined);
      const j = await github({ client_id: env.CLIENT_ID, client_secret: secret, grant_type: "refresh_token", refresh_token: refresh });
      if (!j) return reply(401, { error: "the sign-in ended" }, cookieOf("", 0));
      const [out, cookie] = tokens(j, key);
      return reply(200, out, cookie);
    }
    // Sign out: the cookie goes, and GitHub revokes the access token that
    // the page gives in the body, with DELETE /applications/CLIENT_ID/token
    // (to verify). A failure there still signs out on this site.
    let b = null;
    try { b = JSON.parse(raw || "{}"); } catch (_) {}
    if (b && typeof b.access_token === "string" && /^gh[u]_[A-Za-z0-9]{20,255}$/.test(b.access_token)) {
      try {
        await deps.fetch("https://api.github.com/applications/" + encodeURIComponent(env.CLIENT_ID) + "/token", { method: "DELETE", headers: { Accept: "application/vnd.github+json", Authorization: "Basic " + Buffer.from(env.CLIENT_ID + ":" + secret).toString("base64"), "Content-Type": "application/json" }, body: JSON.stringify({ access_token: b.access_token }) });
      } catch (_) {}
    }
    return reply(200, { signedOut: true }, cookieOf("", 0));
  }
}

// A parameter of Parameter Store through the extension of Lambda.
async function getParam(name) {
  const r = await fetch("http://localhost:2773/systemsmanager/parameters/get?name=" + encodeURIComponent(name) + "&withDecryption=true", { headers: { "X-Aws-Parameters-Secrets-Token": process.env.AWS_SESSION_TOKEN || "" } });
  if (!r.ok) throw new Error("parameter " + r.status);
  const j = await r.json();
  return j && j.Parameter ? String(j.Parameter.Value) : "";
}

// The handler of Lambda. It is made at the first call, so a test can
// import this file with no environment.
let live = null;
export const handler = event => {
  if (!live) live = makeHandler({ fetch: (u, o) => fetch(u, o), env: process.env, getParam, now: () => Date.now(), log: line => console.log(line), rnd: randomBytes });
  return live(event);
};
