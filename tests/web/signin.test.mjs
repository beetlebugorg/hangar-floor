// SPDX-License-Identifier: MIT
//
// Step B, the sign-in with a GitHub App: the function lambda/auth.mjs
// with a fake GitHub and fake parameters, and the side of the page
// (web/signin.mjs) against that function through a fake fetch with a jar
// of cookies. Nothing is deployed and no request leaves this process.
// Run: node tests/web/signin.test.mjs
import { makeHandler, seal, open, cookieOf } from "../../lambda/auth.mjs";
import { signinConfig, SignIn, challengeOf } from "../../web/signin.mjs";
import { randomBytes, createHash } from "node:crypto";

let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };

const SITE = "https://floor.example.org";
const KEY = randomBytes(32);
const SECRET = "client-secret-" + "s".repeat(20);
const ACCESS = "ghu_" + "A".repeat(36), ACCESS2 = "ghu_" + "B".repeat(36), REFRESH = "ghr_" + "R".repeat(70), REFRESH2 = "ghr_" + "S".repeat(70);

// The fake GitHub of the function.
const gh = { calls: [], down: false, refreshOK: true };
const ghFetch = async (url, o) => {
  gh.calls.push({ url, method: o.method, body: String(o.body || ""), auth: (o.headers || {}).Authorization || "" });
  if (gh.down) throw new TypeError("network");
  const res = (status, body) => ({ status, ok: status < 300, json: async () => body });
  if (url === "https://github.com/login/oauth/access_token") {
    const f = new URLSearchParams(o.body);
    if (f.get("client_secret") !== SECRET || f.get("client_id") !== "Iv1.abcdef123456") return res(200, { error: "incorrect_client_credentials" });
    if (f.get("grant_type") === "refresh_token") return f.get("refresh_token") === REFRESH && gh.refreshOK ? res(200, { access_token: ACCESS2, expires_in: 28800, refresh_token: REFRESH2, refresh_token_expires_in: 15811200 }) : res(200, { error: "bad_refresh_token" });
    const verifier = f.get("code_verifier"), challenge = createHash("sha256").update(verifier).digest("base64url");
    return f.get("code") === "code123" && challenge === gh.challenge && f.get("redirect_uri") === SITE + "/" ? res(200, { access_token: ACCESS, expires_in: 28800, refresh_token: REFRESH, refresh_token_expires_in: 15811200 }) : res(200, { error: "bad_verification_code" });
  }
  if (url.startsWith("https://api.github.com/applications/")) return res(204, {});
  return res(404, {});
};
const logs = [];
let now = Date.parse("2026-12-02T12:00:00Z");
const handler = makeHandler({ fetch: ghFetch, env: { CLIENT_ID: "Iv1.abcdef123456", SITE_ORIGIN: SITE, SECRET_PARAM: "/floor/secret", KEY_PARAM: "/floor/key" }, getParam: async name => name === "/floor/secret" ? SECRET : name === "/floor/key" ? KEY.toString("base64") : "", now: () => now, log: l => logs.push(l), rnd: randomBytes });
const ev = (path, body, extra = {}) => ({ rawPath: path, requestContext: { http: { method: extra.method || "POST" } }, headers: { origin: extra.origin || SITE, "content-type": "application/json" }, cookies: extra.cookies || [], body: typeof body === "string" ? body : JSON.stringify(body), isBase64Encoded: false });

// The cookie: sealed, and only with the key.
const sealed = seal(KEY, REFRESH);
check("a sealed cookie opens with its key only, and hides the token", open(KEY, sealed) === REFRESH && open(randomBytes(32), sealed) === null && !sealed.includes("ghr_") && open(KEY, sealed.slice(0, -2) + "AA") === null && open(KEY, "x") === null, sealed);
check("the cookie has the safe attributes", cookieOf("v", 100) === "hf_refresh=v; Path=/auth/; Secure; HttpOnly; SameSite=Strict; Max-Age=100" && cookieOf("", 0).endsWith("Max-Age=0"), "");

// The rules of a request.
check("an unknown path is 404", (await handler(ev("/auth/other", {}))).statusCode === 404, "");
check("GET is 405", (await handler(ev("/auth/token", {}, { method: "GET" }))).statusCode === 405, "");
check("a request of another site is 403", (await handler(ev("/auth/token", { code: "code123", verifier: "v".repeat(43) }, { origin: "https://evil.example" }))).statusCode === 403, "");
check("a large body is 413", (await handler(ev("/auth/token", "x".repeat(5000)))).statusCode === 413, "");
check("a bad code or verifier is 400", (await handler(ev("/auth/token", { code: "a b", verifier: "short" }))).statusCode === 400, "");
gh.challenge = "nothing";
const bad = await handler(ev("/auth/token", { code: "code123", verifier: "v".repeat(43) }));
check("a code that GitHub refuses is 502 with no detail of GitHub", bad.statusCode === 502 && !bad.body.includes("bad_verification") && !bad.cookies, bad);
check("each answer has no-store", bad.headers["Cache-Control"] === "no-store", bad.headers);

// The page against the function: a fake fetch with a jar of cookies.
const jar = new Map();
const pageFetch = async (path, o) => {
  if (!path.startsWith("/auth/")) throw new Error("the page asked another host: " + path);
  const r = await handler(ev(path, o.body, { cookies: [...jar].map(([k, v]) => k + "=" + v) }));
  for (const c of r.cookies || []) { const [kv] = c.split(";"); const i = kv.indexOf("="); const v = kv.slice(i + 1); if (/Max-Age=0/.test(c)) jar.delete(kv.slice(0, i)); else jar.set(kv.slice(0, i), v); }
  return { status: r.statusCode, ok: r.statusCode < 300, json: async () => JSON.parse(r.body) };
};
const session = new Map();
const store = { getItem: k => session.has(k) ? session.get(k) : null, setItem: (k, v) => session.set(k, v), removeItem: k => session.delete(k) };
let went = "", cleaned = "";
const si = new SignIn(signinConfig({ signin: { clientId: "Iv1.abcdef123456" } }), { fetch: pageFetch, crypto: globalThis.crypto, session: store, origin: SITE, go: u => { went = u; }, now: () => now, timer: () => 0 });
check("a bad setting gives no sign-in", signinConfig({ signin: { clientId: "a b" } }) === null && signinConfig({}) === null, "");
await si.start();
const auth = new URL(went);
const kept = JSON.parse(session.get("floor-signin"));
gh.challenge = auth.searchParams.get("code_challenge");
check("start goes to GitHub with the state and an S256 challenge of the kept verifier, and no token", auth.origin + auth.pathname === "https://github.com/login/oauth/authorize" && auth.searchParams.get("client_id") === "Iv1.abcdef123456" && auth.searchParams.get("redirect_uri") === SITE + "/" && auth.searchParams.get("code_challenge_method") === "S256" && auth.searchParams.get("state") === kept.state && gh.challenge === await challengeOf(kept.verifier, globalThis.crypto.subtle) && kept.verifier.length >= 43 && !went.includes("ghu_"), went);
check("a return with another state is refused and the address is cleaned", /did not start on this page/.test(await si.finish(SITE + "/?code=code123&state=forged", u => { cleaned = u; })) && cleaned === SITE + "/" && !si.signedIn(), cleaned);
session.set("floor-signin", JSON.stringify(kept));
check("a page with no code does nothing", (await si.finish(SITE + "/", () => {})) === "none", "");
const res = await si.finish(SITE + "/?code=code123&state=" + kept.state + "#x", u => { cleaned = u; });
check("the return with the right state signs in", res === "" && si.signedIn() && si.token() === ACCESS && cleaned === SITE + "/#x" && !session.has("floor-signin"), res);
check("the refresh token is only in the cookie, sealed", jar.has("hf_refresh") && open(KEY, jar.get("hf_refresh")) === REFRESH && !JSON.stringify([...session]).includes("ghr_"), [...jar]);
check("the access token is in memory only, not in the session storage", !JSON.stringify([...session]).includes("ghu_"), [...session]);

// A reload: a new page with no token asks /auth/refresh with the cookie.
const si2 = new SignIn(signinConfig({ signin: { clientId: "Iv1.abcdef123456" } }), { fetch: pageFetch, crypto: globalThis.crypto, session: store, origin: SITE, go: () => {}, now: () => now, timer: () => 0 });
check("after a reload the cookie gives a new token", (await si2.refresh()) === "" && si2.token() === ACCESS2 && open(KEY, jar.get("hf_refresh")) === REFRESH2, si2.token());
now += 8 * 3600 * 1000;
check("a token near its end is not used", si2.token() === "", "");
gh.refreshOK = false;
check("a refused refresh signs out and removes the cookie", (await si2.refresh()) === "no sign-in" && !jar.has("hf_refresh"), [...jar]);
gh.refreshOK = true;
jar.set("hf_refresh", "tampered");
check("a changed cookie gives no sign-in", (await si2.refresh()) === "no sign-in" && !jar.has("hf_refresh"), "");

// Sign out: the cookie goes, and GitHub revokes the token of the page.
jar.set("hf_refresh", seal(KEY, REFRESH));
gh.calls = [];
await si.signout();
check("sign out removes the cookie, forgets the token, and revokes it at GitHub", !jar.has("hf_refresh") && !si.signedIn() && gh.calls.some(c => c.method === "DELETE" && c.url === "https://api.github.com/applications/Iv1.abcdef123456/token" && c.body.includes(ACCESS) && c.auth.startsWith("Basic ")), gh.calls);

// The log of the function: no code, token, cookie, secret, or body.
check("the log has only the method, the path, the status, and the time", logs.length > 10 && logs.every(l => /^(POST|GET) \/auth\/[a-z]+ \d{3} \d+ms$/.test(l)) && !logs.join("\n").match(/ghu_|ghr_|code123|client-secret|hf_refresh/), logs);
gh.down = true;
check("GitHub down gives 502", (await handler(ev("/auth/token", { code: "code123", verifier: "v".repeat(43) }))).statusCode === 502, "");

console.log(`tests/web/signin.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
