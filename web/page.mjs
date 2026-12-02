// SPDX-License-Identifier: MIT
//
// The parts of the page that both pages (the full page and the shared
// floor) use: the element #home, the note while the app loads, the theme,
// a window for a link, and the sound of the floor with its saved settings
// and the mood of the floor for the music and the ambience.
import { Chip } from "./sound.mjs";
import { partOfDay } from "./data.mjs";

// The settings of this copy of the page (#home); a bad element gives {}.
export const HOME = (() => { try { const x = JSON.parse(document.getElementById("home").textContent); return x && typeof x === "object" && !Array.isArray(x) ? x : {}; } catch (_) { return {}; } })();
export const HOME_TITLE = document.title;
export const note = document.getElementById("note"), stage = document.getElementById("stage");
export const say = t => { note.textContent = t; note.hidden = false; };
export const dark = () => document.documentElement.dataset.theme ? document.documentElement.dataset.theme === "dark" : matchMedia("(prefers-color-scheme: dark)").matches;
export const reducedMotion = () => matchMedia("(prefers-reduced-motion: reduce)").matches;

// Opens an address of floorURL in a new window. A blocked window: a link
// that the page clicks, and last the address as text in the app.
export function openURL(url, app) {
  let w = null;
  try { w = window.open(url, "_blank", "noopener,noreferrer"); } catch (_) {}
  if (w) return;
  try {
    const a = document.createElement("a");
    a.href = url; a.target = "_blank"; a.rel = "noopener noreferrer";
    document.body.appendChild(a); a.click(); a.remove();
  } catch (_) {
    try { app.eval("set ::finfo {" + url + "}; finfoshow"); } catch (_) {}
  }
}

// The sound of the floor with the settings of an earlier visit. Nothing
// plays before a click or a key of the person, as the browsers require.
export const sound = new Chip();
export const saved = { music: false };
try { sound.on = localStorage.getItem("floor-sound") === "1"; } catch (_) {}
try { saved.music = localStorage.getItem("floor-music") === "1"; } catch (_) {}
try { const v = Number(localStorage.getItem("floor-volume")); if (v >= 1 && v <= 4) sound.vol = v; } catch (_) {}
try { sound.style = localStorage.getItem("floor-style") === "16bit" ? "16bit" : "smooth"; } catch (_) {}
const wake = () => {
  if (!sound.on && !saved.music) return;
  try { sound.start(); Promise.resolve(sound.ctx.resume()).then(() => { if (saved.music && !sound.music) sound.setMusic(true); }); } catch (_) {}
};
addEventListener("pointerdown", wake, { capture: true });
addEventListener("keydown", wake, { capture: true });
// The sound goes on while the page is hidden: at the change, the plan
// looks further ahead at once (web/sound.mjs).
document.addEventListener("visibilitychange", () => {
  if (!sound.ctx) return;
  try { if (sound.on || sound.music) { sound.ctx.resume(); sound.tick(); } } catch (_) {}
});

// The mood of the sound from the floor (the document state/floor): the part
// of the day from the real sky, a quiet floor when all three seats are
// off, the weather, the wind, the count of seats at work, the count of
// crates on the floor, the lamp of the gate, and the state of the release.
export function moodOf(floor) {
  const f = floor && typeof floor === "object" && !Array.isArray(floor) ? floor : {};
  const o = x => x && typeof x === "object" && !Array.isArray(x) ? x : {};
  const st = o(f.status), wx = o(f.weather), prs = Array.isArray(f.prs) ? f.prs : [];
  return {
    variant: partOfDay(Date.now()),
    quiet: ["W", "M", "L"].every(k => st[k] === "off"),
    weather: typeof wx.kind === "string" ? wx.kind : "",
    wind: typeof wx.wind_mph === "number" ? wx.wind_mph : 0,
    work: ["W", "M", "L"].filter(k => st[k] !== "off").length,
    crates: prs.filter(p => p && typeof p === "object" && ["bench", "gate", "back"].includes(p.stage)).length,
    gate: o(f.lamps).gate || "",
    release: typeof f.release_state === "string" ? f.release_state : "",
  };
}

// The requests of the app about the sound: true when req was one.
export function soundRequest(req) {
  if (req.op === "sfx") { sound.play(String(req.name), req); return true; }
  if (req.op === "sound") { sound.set(req.on === "1"); return true; }
  if (req.op === "music") { saved.music = req.on === "1"; sound.setMusicOn(saved.music); return true; }
  if (req.op === "volume") { sound.setVolumeSaved(Number(req.v)); return true; }
  if (req.op === "style") { sound.setStyleSaved(String(req.v)); return true; }
  return false;
}

// The first script of the app: the theme, reduced motion, and the sound.
export const startTcl = () => "set ::DARK " + (dark() ? 1 : 0) + "\nset ::REDUCED " + (reducedMotion() ? 1 : 0) + "\nset ::fsound " + (sound.on ? 1 : 0) + "\nset ::fmusic " + (saved.music ? 1 : 0) + "\nset ::fvol " + sound.vol + "\nset ::fstyle " + (sound.style === "16bit" ? "16bit" : "smooth") + "\n";
