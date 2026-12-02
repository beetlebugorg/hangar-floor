// SPDX-License-Identifier: MIT
//
// The tunes of web/music.mjs: each one is long, each one is valid text,
// no two tunes share a long run of the same notes, and the order never
// plays one tune two times in a row. Run: node tests/web/music.test.mjs
import { TUNES, tuneNotes, pickTune, melodyLine, seeded, formOf, melodyNotes } from "../../web/music.mjs";

let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };

// Each tune parses, lasts some minutes, and has all four parts.
for (const t of TUNES) {
  let res = null;
  try { res = tuneNotes(t, t.bpm, 1); } catch (e) { check(t.name + " parses", false, e.message); continue; }
  check(t.name + " lasts two minutes or more", res.length >= 120, res.length);
  check(t.name + " has a lead, a pad, and a bass", ["lead", "pad", "bass"].every(p => res.notes.some(x => x.part === p)), "");
  check(t.name + " changes key or tempo between sections", formOf(t).some(p => p.shift !== 0 || p.tempo !== 1), t.form);
  check(t.name + " has its notes in time order", res.notes.every((x, i) => i === 0 || res.notes[i - 1].t <= x.t), "");
}
// A bar with the wrong count of steps and a bad note are errors.
let err = "";
try { melodyNotes("1 - - | 2 - - -", 4, 60, "major"); } catch (e) { err = e.message; }
check("a short bar is an error", /bar 1 has 3 steps/.test(err), err);
err = "";
try { melodyNotes("1 9 - -", 4, 60, "major"); } catch (e) { err = e.message; }
check("a bad note is an error", /bad note/.test(err), err);

// Unique tunes: no two tunes share a run of 8 notes with the same steps
// between them, in any key. (One tune in another key has the same steps.)
const RUN = 7;
const steps = a => a.slice(1).map((x, i) => x - a[i]);
const longest = (a, b) => {
  let best = 0;
  for (let i = 0; i < a.length; i++) for (let j = 0; j < b.length; j++) { let k = 0; while (i + k < a.length && j + k < b.length && a[i + k] === b[j + k]) k++; if (k > best) best = k; }
  return best;
};
for (let i = 0; i < TUNES.length; i++) for (let j = i + 1; j < TUNES.length; j++) {
  const k = longest(steps(melodyLine(TUNES[i])), steps(melodyLine(TUNES[j])));
  check(TUNES[i].name + " and " + TUNES[j].name + " share no run of " + (RUN + 1) + " notes", k < RUN, k);
}
// The test itself finds a copy: one tune in another key fails it.
const copy = melodyLine(TUNES[0]).map(m => m + 5);
check("the check finds a tune in another key", longest(steps(melodyLine(TUNES[0])), steps(copy)) >= RUN, "");
// Each tune has its own chords and its own rhythm.
const chords = new Set(TUNES.map(t => Object.values(t.sections).map(s => s.chords).join("|")));
check("each tune has its own chords", chords.size === TUNES.length, chords.size);
const rhythm = t => Object.values(t.sections).map(s => s.mel.replace(/[b#]?[1-7][',]*/g, "x")).join("|");
check("each tune has its own rhythm", new Set(TUNES.map(rhythm)).size === TUNES.length, "");

// The order: never one tune two times in a row, and each tune plays.
const rnd = seeded(42), seen = new Set();
let prev = "", repeat = false;
for (let i = 0; i < 200; i++) {
  const mood = { variant: ["day", "dusk", "night"][i % 3], weather: i % 7 ? "clear" : "rain", release: i % 11 ? "idle" : "publishing" };
  const t = pickTune(prev, mood, rnd);
  if (t.name === prev) repeat = true;
  seen.add(t.name); prev = t.name;
}
check("no tune plays two times in a row", !repeat, "");
check("each tune plays", seen.size === TUNES.length, [...seen]);
// A repeat of a section is a variation: two plays differ, the same seed is the same.
const a = JSON.stringify(tuneNotes(TUNES[1], 60, 3).notes), b = JSON.stringify(tuneNotes(TUNES[1], 60, 3).notes), c = JSON.stringify(tuneNotes(TUNES[1], 60, 4).notes);
check("the same seed gives the same play, another seed another play", a === b && a !== c, "");

console.log(`tests/web/music.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
