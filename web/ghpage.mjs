// SPDX-License-Identifier: MIT
//
// The start of the data source "GitHub branch" in a page, for both pages
// (the full page and the shared floor): the token of step A (the panel
// #ghbox, web/ghtoken.mjs), the sign-in of step B (web/signin.mjs, with
// the setting "signin" of #home), and the poll of web/github.mjs. A token
// of the sign-in comes before a token of step A. The page gives only what
// differs: which documents it reads (only), what it does with new data
// (onData) and with a line about old data (onState), and what it does
// when the token changes (onAccess, for example a new check of the right
// to write).
import { GitHubSource } from "./github.mjs";
import { ghTokenStore, ghTokenPanel } from "./ghtoken.mjs";
import { signinConfig, SignIn } from "./signin.mjs";

export async function ghStart(GH, home, opts) {
  const onAccess = opts.onAccess || (async () => {});
  let storage = null;
  try { storage = window.localStorage; } catch (_) {}
  const tokens = ghTokenStore(storage, GH.repo);
  const SI = signinConfig(home);
  let signin = null;
  if (SI) {
    let session = null;
    try { session = window.sessionStorage; } catch (_) {}
    if (session) {
      signin = new SignIn(SI, { fetch: (u, o) => fetch(u, o), crypto: window.crypto, session, origin: location.origin, go: u => location.assign(u), now: () => Date.now(), timer: (f, ms) => setTimeout(f, ms) });
      const res = await signin.finish(location.href, u => history.replaceState(null, "", u));
      if (res === "none") await signin.refresh();
      else if (res) opts.onState(res);
    }
  }
  const token = () => (signin && signin.token()) || tokens.get();
  let panel = { show() {} };
  const src = new GitHubSource(GH, {
    fetch: (u, o) => fetch(u, o),
    token,
    only: opts.only,
    onData: opts.onData,
    onState: t => { opts.onState(t); if (/needs a token|cannot read|did not accept/.test(t)) panel.show(true); },
  });
  const again = async () => { src.etag = ""; await onAccess(src); await src.poll(); };
  panel = ghTokenPanel(document, tokens, GH.repo, async kind => {
    // Forget: a new start, so no data of the private repository stays in memory.
    if (kind === "forget") { location.reload(); return; }
    await again();
  });
  if (signin) {
    const box = document.getElementById("ghbox"), part = box && box.querySelector("[data-signin]");
    if (part) {
      part.hidden = false;
      part.querySelector("[data-repo2]").textContent = GH.repo;
      const msg = part.querySelector("[data-signin-msg]");
      const show = () => { msg.textContent = signin.signedIn() ? "You are signed in." : "You are not signed in."; };
      part.querySelector("[data-signin-go]").addEventListener("click", () => signin.start());
      part.querySelector("[data-signout]").addEventListener("click", () => signin.signout());
      show();
      signin.onChange = async () => { show(); await again(); };
    }
  }
  await onAccess(src);
  await src.poll();
  setInterval(() => src.poll(), GH.poll * 1000);
  return { src, token };
}
