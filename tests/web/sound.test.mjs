// SPDX-License-Identifier: MIT
//
// The plan of web/sound.mjs with a fake AudioContext (fake-audio.mjs):
// a hidden page with a slow timer keeps notes planned for 30 seconds,
// for the music, the ambience, and the sounds of the floor; each level
// changes with a fade; and no note starts or ends with a jump. Run:
// node tests/web/sound.test.mjs
import { FakeAudio } from "./fake-audio.mjs";
import { Chip, AHEAD, LEVELS } from "../../web/sound.mjs";
import { seeded } from "../../web/music.mjs";

let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };

// A page that is hidden from the start: its timer runs once each second,
// as a browser runs the timers of a hidden page.
let hidden = true, nowMs = 0, tick = null;
const chip = new Chip({ hidden: () => hidden, now: () => nowMs, timer: fn => { tick = fn; return () => { tick = null; }; }, random: seeded(9) });
const ctx = new FakeAudio();
chip.start(ctx);
chip.mood = () => ({ variant: "night", quiet: false, weather: "rain", wind: 12, work: 2, crates: 3, gate: "amber", release: "building" });
const log = [];
chip.onvoice = v => log.push(v);
chip.on = true;
chip.setMusic(true);
check("the music starts a clock", typeof tick === "function", "");
const floor0 = { prs: [{ repo: "lumen", n: 41, who: "W", stage: "bench" }, { repo: "lumen", n: 43, who: "M", stage: "gate" }], talk: [] };
const floor1 = { prs: [{ repo: "lumen", n: 41, who: "W", stage: "gate" }, { repo: "lumen", n: 43, who: "M", stage: "back" }], talk: [{ at: "x", text: "lumen 43 back" }] };
chip.watch(floor0);
let ahead = Infinity, fxAt = [];
for (let s = 1; s <= 30; s++) {
  ctx.advance(s); nowMs = s * 1000;
  tick();
  ahead = Math.min(ahead, chip.horizon - ctx.currentTime);
  if (s === 12) fxAt = chip.watch(floor1);
}
check("a hidden page plans " + AHEAD.hidden + " s ahead at each tick", ahead >= AHEAD.hidden - 0.001, ahead);
const music = log.filter(v => v.layer === "music").sort((a, b) => a.t - b.t);
const amb = log.filter(v => v.layer === "amb");
const fx = log.filter(v => v.layer === "fx");
check("the music has notes planned past 30 s", music.length > 50 && music[music.length - 1].t >= 30, music.length && music[music.length - 1].t);
// The music sounds all the time: the longest time with no note is the rest
// of two bars between two tunes (8 s at most at the slowest tempo).
let end = 0, gap = 0;
for (const v of music) { if (v.t < 30) { gap = Math.max(gap, v.t - end); end = Math.max(end, v.t + v.len); } }
gap = Math.max(gap, 30 - end);
check("no gap in the music longer than the rest between two tunes", gap <= 8, gap);
check("the ambience has work sounds in each 10 s of the 30", [0, 10, 20].every(a => amb.some(v => v.t >= a && v.t < a + 10)), amb.length);
check("the live count of nodes falls as notes end", chip.live < 400, chip.live);
check("the changes of the floor at 12 s play while the page is hidden", fxAt.join(",") === "belt,reject,msg" && fx.some(v => v.t >= 12 && v.t <= 13.5), fxAt);
// The room tone, the wind, and the rain are loops that do not stop, and
// their levels change only with fades.
const loops = ctx.starts.filter(s => s.node.kind === "buffer" && s.node.t1 == null);
const loopGain = s => { let x = s.node; while (x.kind !== "gain") x = x.out[0]; return x.gain; };
check("the room tone, the wind, and the rain run as loops", loops.length === 3, loops.length);
check("the loops change their levels only with fades", loops.every(s => loopGain(s).calls.every(c => c[0] === "hold" || c[0] === "target")), "");
// No note starts or ends with a jump: each envelope starts near zero and
// falls to near zero before its source stops.
let bad = 0;
for (const { node } of ctx.starts) {
  if (node.t1 == null) continue;
  let x = node;
  while (x && x.kind !== "gain" && x.out && x.out.length) x = x.out[0];
  if (!x || x.kind !== "gain" || !x.out.length || !x.out[0].kind) continue;
  const c = x.gain.calls;
  if (!c.length) { if (x.gain.value > 0.001) bad++; continue; }
  const last = c[c.length - 1];
  if (c[0][0] !== "set" || c[0][1] > 0.001 || last[0] !== "exp" || last[1] > 0.001 || (node.t1 != null && node.t1 < last[2])) bad++;
}
check("each note starts and ends near zero", bad === 0 && ctx.starts.length > 100, bad);
// The volume, a stop of the music, and a new style each make a fade.
const fades = p => { const c = p.calls.slice(-2); return c.length === 2 && c[0][0] === "hold" && c[1][0] === "target" && c[1][3] > 0; };
chip.setVolume(1);
check("a change of the volume is a fade", fades(chip.master.gain), chip.master.gain.calls.slice(-2));
chip.setMusic(false);
const mc = chip.mbus.gain.calls.slice(-2);
check("the music stops with a fade of a second or so", fades(chip.mbus.gain) && mc[1][1] <= 0.001 && mc[1][3] >= 0.5, mc);
chip.setStyle("16bit");
check("a new style cross-fades its sends", fades(chip.revSend.gain) && fades(chip.echoSend.gain) && chip.style === "16bit", "");
check("an unknown style is smooth", (chip.setStyle("loud"), chip.style === "smooth"), chip.style);
check("the music is louder than the ambience, and the ambience louder than nothing", LEVELS.music > LEVELS.amb && LEVELS.amb > 0, LEVELS);

// A page that shows: the plan looks ahead only a short time.
hidden = false;
ctx.advance(31); tick();
check("a page that shows plans " + AHEAD.shown + " s ahead", Math.abs(chip.horizon - 31 - AHEAD.shown) < 1e-9, chip.horizon);
// The 16-bit style plays its notes from the wave tables.
const c2 = new FakeAudio(), chip2 = new Chip({ hidden: () => true, timer: fn => { chip2.t = fn; return () => {}; }, random: seeded(3) });
chip2.style = "16bit"; chip2.start(c2); chip2.setMusic(true);
check("the 16-bit style uses the wave tables", c2.starts.some(s => s.node.kind === "buffer" && s.node.buffer && s.node.buffer.length === 32), "");
// The watch of a page that shows plays nothing: the app plays those sounds.
const chip3 = new Chip({ hidden: () => false, random: seeded(1) });
chip3.start(new FakeAudio()); chip3.on = true;
chip3.watch(floor0);
check("a page that shows leaves the sounds of the floor to the app", chip3.watch(floor1).length === 0, "");

console.log(`tests/web/sound.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
