// SPDX-License-Identifier: MIT
//
// The token of the reader for a private repository (step A of the data
// source "GitHub branch"): a fine-grained personal access token that the
// reader makes on GitHub and gives to this page. The page keeps it in the
// storage of the browser (localStorage) on this device only, under a key
// for the one repository, and gives it to web/github.mjs, which sends it
// only in the header Authorization of a request to api.github.com. The
// token is never in a URL, in a log line, or in the data of the app. The
// control "Forget" removes it.
//
// The panel is plain HTML of the page (#ghbox), outside the ztk app, and
// the page script wires it: no inline handler, so the content security
// policy needs no 'unsafe-inline'.

// A token of the forms of GitHub: a fine-grained token (github_pat_...),
// a classic token (ghp_...), or a token of a GitHub App for a user
// (ghu_...) from the sign-in of step B (to verify).
export const ghTokenOK = t => typeof t === "string" && /^(?:github_pat_[A-Za-z0-9_]{20,255}|gh[pu]_[A-Za-z0-9]{20,255})$/.test(t);

// The store of the token of one repository. storage is localStorage, or
// null when the browser has none; each call catches its errors.
export function ghTokenStore(storage, repo) {
  const key = "floor-gh-token:" + repo;
  return {
    get() { try { const t = storage ? storage.getItem(key) || "" : ""; return ghTokenOK(t) ? t : ""; } catch (_) { return ""; } },
    set(t) { t = String(t || "").trim(); if (!ghTokenOK(t)) return false; try { storage.setItem(key, t); return true; } catch (_) { return false; } },
    forget() { try { storage && storage.removeItem(key); } catch (_) {} },
  };
}

// The address of the page of GitHub that makes a fine-grained token. The
// reader picks the one repository and the right "Contents": read-only to
// read, or read and write to answer from the page (to verify).
export const GH_TOKEN_PAGE = "https://github.com/settings/personal-access-tokens/new";

// Wires the panel #ghbox and its button #ghbtn: Save keeps a token, Forget
// removes it, and each change calls onChange("save" or "forget"). The
// field is a password field with no autocomplete, and it is empty after
// each save.
export function ghTokenPanel(doc, store, repo, onChange) {
  const btn = doc.getElementById("ghbtn"), box = doc.getElementById("ghbox");
  if (!btn || !box) return { show() {} };
  const field = box.querySelector("input"), msg = box.querySelector("[data-msg]");
  const repoName = box.querySelector("[data-repo]");
  if (repoName) repoName.textContent = repo;
  const link = box.querySelector("a[data-make]");
  if (link) link.href = GH_TOKEN_PAGE;
  const state = () => { msg.textContent = store.get() ? "A token for " + repo + " is kept in this browser." : "No token is kept."; };
  const show = open => { box.hidden = !open; btn.setAttribute("aria-expanded", String(open)); if (open) { state(); field.focus(); } };
  btn.hidden = false;
  btn.addEventListener("click", () => show(box.hidden));
  box.querySelector("[data-save]").addEventListener("click", () => {
    const ok = store.set(field.value);
    field.value = "";
    msg.textContent = ok ? "Kept. The page reads " + repo + " with it." : "That is not a GitHub token.";
    if (ok) onChange("save");
  });
  box.querySelector("[data-forget]").addEventListener("click", () => { store.forget(); field.value = ""; state(); onChange("forget"); });
  box.querySelector("[data-close]").addEventListener("click", () => show(false));
  return { show };
}
