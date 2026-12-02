// SPDX-License-Identifier: MIT
//
// The sound of the floor, made at run time with Web Audio. No sound file
// and no dependency. Three layers meet at the master gain (the volume),
// then a compressor as a limiter and a soft clipper, so nothing clips:
//   - The music: the tunes of web/music.mjs, in one of two styles.
//     smooth: soft waves (a sine lead, a bell from two sines in FM, pads
//       of detuned triangles, a sine bass), soft attacks, long releases,
//       a low-pass filter, and a reverb from a computed impulse.
//     16bit: in the manner of a 16-bit game console. Each instrument is a
//       short wave table that the code computes (one cycle of 32 samples
//       from a list of harmonics), looped at the pitch of the note, with
//       an envelope, a soft low-pass filter, and an echo with feedback.
//       No sample of a real console or of a game is copied.
//   - The ambience of the hangar: a low room tone, wind and rain from the
//     weather, and quiet work sounds that follow the floor (a tool at a
//     bench, a crate that slides, steps, the press of the gate). Random
//     drift and random gaps keep it from a loop that the ear finds.
//   - The event sounds of the app (the fixed table of fxlist), soft and
//     lower than the music.
// The music and the ambience each have a level. The volume sets all of
// them. Each change of a level, a start, or a stop is a ramp, so no
// change clicks.
//
// The plan: one tick puts the notes of the music and the sounds of the
// ambience on the audio clock up to a horizon: 0.8 s ahead while the page
// shows, 4 s ahead while it is hidden. The tick comes from a timer in a
// worker (a browser slows the timers of a hidden page, but not those of a
// worker so much), and from a timer of the page as a second source. A
// hidden page with a tick once each second still has notes planned for
// the next 3 seconds, so the sound has no gap. The page keeps the audio
// running while it is hidden. A browser can still stop the audio of a
// hidden page by its own rule; the README of the site says so.
//
// The app names an effect from the fixed table below with a few numbers
// (who, x, n, ...); no sound data comes from the store. A rate limit drops
// effects above eight in a second, and a cap on the count of live audio
// nodes drops new effects while the count is high. While the page is
// hidden, the app draws nothing, so the page gives each new floor to
// watch(), which plays the sounds of its changes.
import { tuneNotes, pickTune } from "./music.mjs";

const mtof = m => 440 * 2 ** ((m - 69) / 12);
const st = (f, k) => f * 2 ** (k / 12);
// The register of each seat, in semitones: W low, M middle, L high.
const REG = { W: -12, M: 0, L: 12 };
const FXNAMES = new Set(["stamp", "belt", "thunk", "reject", "ship", "start", "msg", "chime", "file", "letter", "keys", "pen", "ratchet", "flap", "truck", "air"]);
const VOL = [0.32, 0.5, 0.72, 0.95];
// The levels of the layers, under the volume.
export const LEVELS = { music: 0.7, amb: 0.25, fx: 0.55 };
// The look-ahead of the plan, in seconds, and the time between ticks.
export const AHEAD = { shown: 0.8, hidden: 4, tick: 0.2 };
// The moods: the tempo factor, the cutoff of the music filter, and the level.
const MOOD = { day: { tempo: 1, cut: 3200, gain: 1 }, dusk: { tempo: 0.95, cut: 2300, gain: 0.9 }, night: { tempo: 0.88, cut: 1500, gain: 0.75 } };
// The wave tables of the 16-bit style: the amplitude of each harmonic.
const TABLES = {
  lead: [1, 0.3, 0.12, 0.06, 0.03],
  keys: [1, 0.45, 0.2, 0.12, 0.06, 0.04],
  mallet: [1, 0, 0, 0.35, 0, 0, 0, 0, 0, 0.12],
  strings: [1, 0.5, 0.33, 0.25, 0.2, 0.16, 0.13, 0.1],
  bass: [1, 0.38, 0.12, 0.05],
};
// The send of each style to the reverb and to the echo.
const STYLES = { smooth: { rev: 0.34, echo: 0.1 }, "16bit": { rev: 0.08, echo: 0.36 } };

// A seeded random source for the wave tables, the impulse, and the noise.
const rnd0 = seed => { let s = seed >>> 0; return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }; };

// A clock of ticks: a timer in a worker when the browser has workers,
// and a timer of the page. env (for the tests) can give its own. The
// result stops the clock.
function startClock(fn, env) {
  if (env.timer) return env.timer(fn);
  const stops = [];
  try {
    if (typeof Worker === "function" && typeof Blob === "function") {
      const url = URL.createObjectURL(new Blob(["setInterval(() => postMessage(0), " + Math.round(AHEAD.tick * 1000) + ")"], { type: "text/javascript" }));
      const w = new Worker(url);
      w.onmessage = fn;
      stops.push(() => { w.terminate(); URL.revokeObjectURL(url); });
    }
  } catch (_) {}
  const id = setInterval(fn, Math.round(AHEAD.tick * 1000));
  stops.push(() => clearInterval(id));
  return () => stops.forEach(f => f());
}

export class Chip {
  // env (for the tests): hidden() (the page is hidden), timer(fn) (a
  // clock that returns a stop function), now() (ms), and random().
  constructor(env = {}) {
    this.env = env;
    this.ctx = null; this.on = false; this.music = false; this.vol = 3; this.style = "smooth";
    this.times = []; this.last = {}; this.live = 0; this.peak = 0; this.dropped = 0;
    this.mood = () => ({ variant: "dusk", quiet: false });
    this.m = null; this.a = null; this.stop = null; this.seen = null; this.horizon = 0;
    this.rand = env.random || Math.random;
  }
  hidden() { return this.env.hidden ? this.env.hidden() : typeof document !== "undefined" && document.hidden; }
  nowMs() { return this.env.now ? this.env.now() : performance.now(); }
  // The context, made only after a click of the person, or a fake one for a test.
  start(ctx) {
    if (this.ctx) return this.ctx;
    const c = this.ctx = ctx || new AudioContext();
    this.limit = c.createDynamicsCompressor();
    this.limit.threshold.value = -14; this.limit.knee.value = 8; this.limit.ratio.value = 12; this.limit.attack.value = 0.005; this.limit.release.value = 0.25;
    const clip = c.createWaveShaper(), curve = new Float32Array(1024);
    for (let i = 0; i < 1024; i++) { const x = i / 511.5 - 1; curve[i] = Math.tanh(1.2 * x) / Math.tanh(1.2); }
    clip.curve = curve;
    this.master = c.createGain(); this.master.gain.value = VOL[this.vol - 1];
    this.master.connect(this.limit); this.limit.connect(clip); clip.connect(c.destination);
    // The reverb: a stereo impulse of soft noise with a falling level.
    this.rev = c.createConvolver();
    const len = Math.floor(c.sampleRate * 2.6), ir = c.createBuffer(2, len, c.sampleRate), r = rnd0(11);
    for (let ch = 0; ch < 2; ch++) { const d = ir.getChannelData(ch); let lp = 0; for (let i = 0; i < len; i++) { lp += 0.35 * ((r() * 2 - 1) - lp); d[i] = lp * Math.pow(1 - i / len, 2.4); } }
    this.rev.buffer = ir;
    this.revIn = c.createGain(); this.revIn.gain.value = 0.6;
    this.revIn.connect(this.rev); this.rev.connect(this.master);
    // The echo: a delay with feedback through a low-pass filter.
    this.echoIn = c.createGain();
    this.echo = c.createDelay(1.0); this.echo.delayTime.value = 0.32;
    const fb = c.createGain(); fb.gain.value = 0.4;
    const elp = c.createBiquadFilter(); elp.type = "lowpass"; elp.frequency.value = 2200; elp.Q.value = 0.4;
    this.echoIn.connect(this.echo); this.echo.connect(elp); elp.connect(fb); fb.connect(this.echo); elp.connect(this.master);
    // The music bus: its level, a soft low-pass filter, and the sends of the style.
    this.mbus = c.createGain(); this.mbus.gain.value = 0.0001;
    this.lp = c.createBiquadFilter(); this.lp.type = "lowpass"; this.lp.frequency.value = 2300; this.lp.Q.value = 0.5;
    this.mbus.connect(this.lp); this.lp.connect(this.master);
    this.revSend = c.createGain(); this.echoSend = c.createGain();
    this.lp.connect(this.revSend); this.revSend.connect(this.revIn);
    this.lp.connect(this.echoSend); this.echoSend.connect(this.echoIn);
    this.setStyle(this.style);
    // The ambience bus and the event bus, each with a little reverb.
    this.abus = c.createGain(); this.abus.gain.value = 0.0001;
    this.abus.connect(this.master);
    const arev = c.createGain(); arev.gain.value = 0.25; this.abus.connect(arev); arev.connect(this.revIn);
    this.fx = c.createGain(); this.fx.gain.value = LEVELS.fx;
    const soft = c.createBiquadFilter(); soft.type = "lowpass"; soft.frequency.value = 4200; soft.Q.value = 0.5;
    this.fx.connect(soft); soft.connect(this.master);
    const frev = c.createGain(); frev.gain.value = 0.2; soft.connect(frev); frev.connect(this.revIn);
    // Noise: random steps held for two samples (a long loop and a short
    // one), and a brown noise for the room, the wind, and the steps.
    const mk = (n, seed, brown) => {
      const b = c.createBuffer(1, n, c.sampleRate), d = b.getChannelData(0), q = rnd0(seed);
      let v = 0, w = 0, mx = 0;
      for (let i = 0; i < n; i++) { if (brown) { w = (w + 0.02 * (q() * 2 - 1)) * 0.998; d[i] = w; } else { if (i % 2 === 0) v = q() * 2 - 1; d[i] = v; } mx = Math.max(mx, Math.abs(d[i])); }
      for (let i = 0; i < n; i++) d[i] /= mx || 1;
      return b;
    };
    this.noiseL = mk(16384, 7); this.noiseS = mk(254, 3); this.noiseB = mk(c.sampleRate * 4, 5, true);
    // The wave tables: one cycle of 32 samples each.
    this.tables = {};
    for (const [k, h] of Object.entries(TABLES)) {
      const b = c.createBuffer(1, 32, c.sampleRate), d = b.getChannelData(0);
      let mx = 0;
      for (let i = 0; i < 32; i++) { let v = 0; h.forEach((amp, j) => { v += amp * Math.sin(2 * Math.PI * (j + 1) * i / 32); }); d[i] = v; mx = Math.max(mx, Math.abs(v)); }
      for (let i = 0; i < 32; i++) d[i] /= mx || 1;
      this.tables[k] = b;
    }
    return c;
  }
  // A change of a level with no click: a smooth curve from the value of now.
  ramp(param, v, tc = 0.08, at) {
    const t = at ?? this.ctx.currentTime;
    if (param.cancelAndHoldAtTime) param.cancelAndHoldAtTime(t); else { param.cancelScheduledValues(t); param.setValueAtTime(param.value, t); }
    param.setTargetAtTime(v, t, tc);
  }
  // One note. wave: sine, triangle, saw, noise, snoise, brown, or
  // table:NAME. f and f1 (a slide), t, len, peak, a, d, s (the sustain
  // level as a part of peak), r, vib (depth in semitones), pan and pan1,
  // rate and rate1 (noise), lp and lp1 (a low-pass filter and its sweep),
  // bp (a band-pass filter), fm (an FM bell: the ratio of the second
  // sine), det (cents), bus, pts (a pitch path), chop (Hz: a soft gate).
  voice(v) {
    const c = this.ctx, t = Math.max(v.t, c.currentTime), len = v.len;
    const a = Math.max(0.006, v.a ?? 0.01), dcy = v.d ?? 0.08, rel = Math.max(0.05, v.r ?? 0.08);
    let n = 0;
    const g = c.createGain(); n++;
    let src;
    const wave = v.wave || "sine";
    if (wave === "noise" || wave === "snoise" || wave === "brown") {
      src = c.createBufferSource(); src.buffer = wave === "noise" ? this.noiseL : wave === "brown" ? this.noiseB : this.noiseS; src.loop = true; n++;
      src.playbackRate.setValueAtTime(v.rate || 1, t);
      if (v.rate1) src.playbackRate.linearRampToValueAtTime(v.rate1, t + len);
    } else if (wave.startsWith("table:")) {
      src = c.createBufferSource(); src.buffer = this.tables[wave.slice(6)] || this.tables.lead; src.loop = true; n++;
      src.playbackRate.setValueAtTime(v.f * 32 / c.sampleRate, t);
      if (v.det) src.detune.setValueAtTime(v.det, t);
      if (v.vib) { const l = c.createOscillator(), lg = c.createGain(); n += 2; l.frequency.value = 5; lg.gain.setValueAtTime(0, t); lg.gain.linearRampToValueAtTime(v.vib * 100, t + Math.min(0.6, len)); l.connect(lg); lg.connect(src.detune); l.start(t); l.stop(t + len + rel + 0.1); }
    } else {
      src = c.createOscillator(); n++;
      src.type = wave === "saw" ? "sawtooth" : wave === "triangle" ? "triangle" : "sine";
      const f = v.f, f1 = v.f1 ?? v.f;
      src.frequency.setValueAtTime(f, t);
      if (v.det) src.detune.setValueAtTime(v.det, t);
      if (f1 !== f) src.frequency.exponentialRampToValueAtTime(Math.max(20, f1), t + len * (v.slide ?? 1));
      if (v.pts) for (const [dt, fx] of v.pts) src.frequency.exponentialRampToValueAtTime(Math.max(20, fx), t + dt);
      if (v.vib) { const l = c.createOscillator(), lg = c.createGain(); n += 2; l.frequency.value = 5; lg.gain.setValueAtTime(0, t); lg.gain.linearRampToValueAtTime(f * (2 ** (v.vib / 12) - 1), t + Math.min(0.6, len)); l.connect(lg); lg.connect(src.frequency); l.start(t); l.stop(t + len + rel + 0.1); }
      if (v.fm) {
        // The bell: a second sine moves the pitch of the first, and its depth falls.
        const mo = c.createOscillator(), mg = c.createGain(); n += 2;
        mo.frequency.value = f * v.fm; mg.gain.setValueAtTime(f * 1.4, t); mg.gain.exponentialRampToValueAtTime(Math.max(1, f * 0.05), t + Math.min(1.6, len + rel));
        mo.connect(mg); mg.connect(src.frequency); mo.start(t); mo.stop(t + len + rel + 0.1);
      }
    }
    let head = src;
    if (v.lp || v.bp) {
      const fl = c.createBiquadFilter(); n++;
      fl.type = v.bp ? "bandpass" : "lowpass"; fl.Q.value = v.q ?? (v.bp ? 2 : 0.6);
      fl.frequency.setValueAtTime(v.bp || v.lp, t);
      if (v.lp1) fl.frequency.exponentialRampToValueAtTime(Math.max(30, v.lp1), t + len);
      src.connect(fl); head = fl;
    }
    head.connect(g);
    // The envelope: attack, decay to the sustain, hold, release. It starts
    // and ends near zero, so a note never clicks.
    const p = v.peak, sus = Math.max(0.0001, p * (v.s ?? 0.6)), end = Math.max(a + dcy, len);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(p, t + a);
    g.gain.exponentialRampToValueAtTime(sus, t + a + dcy);
    if (v.chop) { const step = 1 / v.chop; for (let x = t + a + dcy; x < t + len; x += step) { g.gain.setTargetAtTime(sus * 0.2, x, step * 0.15); g.gain.setTargetAtTime(sus, x + step * 0.5, step * 0.15); } }
    g.gain.setValueAtTime(sus, t + end);
    g.gain.exponentialRampToValueAtTime(0.0001, t + end + rel);
    let tail = g;
    if (v.pan != null) {
      const pn = c.createStereoPanner(); n++;
      pn.pan.setValueAtTime(Math.max(-1, Math.min(1, v.pan)), t);
      if (v.pan1 != null) pn.pan.linearRampToValueAtTime(Math.max(-1, Math.min(1, v.pan1)), t + len);
      g.connect(pn); tail = pn;
    }
    const bus = v.bus || this.fx;
    tail.connect(bus);
    src.start(t); src.stop(t + end + rel + 0.05);
    this.live += n; this.peak = Math.max(this.peak, this.live);
    src.onended = () => { this.live -= n; try { tail.disconnect(); } catch (_) {} };
    if (this.onvoice) this.onvoice({ t, len, layer: bus === this.mbus ? "music" : bus === this.abus ? "amb" : "fx" });
    return g;
  }
  // The effects. p: pan (-1 to 1), reg (semitones of the seat), n, and
  // more. Each one is soft (no hard edge) and lower than the music.
  fxlist(name, t, p) {
    const V = o => this.voice(Object.assign({ t, pan: p.pan }, o));
    const A4 = st(440, p.reg), r = this.rand;
    switch (name) {
      case "stamp": V({ wave: "sine", f: 110, f1: 55, len: 0.16, peak: 0.09, a: 0.008, s: 0.3, r: 0.12 }); V({ wave: "noise", rate: 0.3, len: 0.06, peak: 0.03, s: 0.2, lp: 900 }); return 0.09;
      case "belt": V({ wave: "brown", len: 0.25, peak: 0.05, a: 0.05, s: 0.7, r: 0.15, lp: 500 }); V({ wave: "sine", f: 660, len: 0.04, peak: 0.012, t: t + 0.05 }); return 0.05;
      case "thunk": V({ wave: "sine", f: 140, f1: 70, len: 0.1, peak: 0.08, a: 0.008, s: 0.3, r: 0.1 }); V({ wave: "noise", rate: 0.22, len: 0.05, peak: 0.02, s: 0.2, lp: 700 }); return 0.08;
      case "reject": V({ wave: "triangle", f: st(A4, -5), len: 0.18, peak: 0.035, a: 0.02, lp: 1600 }); V({ wave: "triangle", f: st(A4, -6), f1: st(A4, -12), len: 0.4, peak: 0.035, a: 0.03, r: 0.3, t: t + 0.18, vib: 0.2, lp: 1400 }); return 0.035;
      case "ship": [0, 4, 7, 12].forEach((k, i) => V({ wave: "sine", fm: 3.5, f: st(A4, k + 3), len: i === 3 ? 0.4 : 0.1, peak: 0.03, a: 0.008, d: 0.2, s: 0.3, r: 0.5, t: t + i * 0.09 })); return 0.03;
      case "start": V({ wave: "triangle", f: A4, len: 0.1, peak: 0.04, a: 0.02, r: 0.2, lp: 2000 }); V({ wave: "triangle", f: st(A4, 7), len: 0.18, peak: 0.04, a: 0.02, r: 0.35, t: t + 0.11, lp: 2000 }); return 0.04;
      case "msg": case "chime": V({ wave: "sine", fm: 3.5, f: 988, len: 0.1, peak: 0.03, a: 0.008, d: 0.15, s: 0.3, r: 0.6 }); V({ wave: "sine", fm: 3.5, f: 1319, len: 0.2, peak: 0.03, a: 0.008, d: 0.2, s: 0.3, r: 0.9, t: t + 0.1 }); return 0.03;
      case "file": V({ wave: "noise", rate: 0.4, rate1: 1.2, len: 0.25, peak: 0.02, a: 0.06, s: 0.8, lp: 2500 }); V({ wave: "sine", f: 523, f1: 784, len: 0.2, peak: 0.018, a: 0.02, t: t + 0.04, r: 0.2 }); return 0.02;
      case "letter": [0, 3, 7].forEach((k, i) => V({ wave: "sine", fm: 2, f: st(1047, k), len: i === 2 ? 0.4 : 0.1, peak: 0.035, a: 0.01, r: 0.5, t: t + i * 0.09, vib: i === 2 ? 0.15 : 0 })); return 0.035;
      case "keys": {
        // A burst of soft key taps with an uneven rhythm, one pitch range for each seat.
        const n = Math.max(2, Math.min(7, p.n | 0 || 4)), base = 1 + p.reg / 24;
        let x = t;
        for (let i = 0; i < n; i++) {
          V({ wave: "snoise", rate: base * (0.85 + r() * 0.3), len: 0.016, peak: 0.008 + r() * 0.005, a: 0.003, d: 0.01, s: 0.2, r: 0.03, t: x, lp: 3500 });
          x += 0.06 + r() * (r() < 0.2 ? 0.22 : 0.1);
        }
        return 0.013;
      }
      case "pen": V({ wave: "snoise", rate: 2.2, len: 0.014, peak: 0.01, s: 0.2, r: 0.03, lp: 3000 }); V({ wave: "snoise", rate: 2.6, len: 0.012, peak: 0.008, s: 0.2, r: 0.03, t: t + 0.07, lp: 3000 }); return 0.01;
      case "ratchet": for (let i = 0; i < 5; i++) V({ wave: "snoise", rate: 0.7, len: 0.012, peak: 0.02, s: 0.2, r: 0.03, t: t + i * 0.035, lp: 2000 }); V({ wave: "sine", f: 180, f1: 120, len: 0.08, peak: 0.035, t: t + 0.19, r: 0.1 }); return 0.035;
      case "flap": {
        // A cascade of small clacks, one for each group of flaps.
        const n = Math.max(1, Math.min(16, p.n | 0 || 4));
        let x = t;
        for (let i = 0; i < n; i++) { V({ wave: "snoise", rate: 1.6 + r() * 0.4, len: 0.008, peak: 0.01, a: 0.002, d: 0.006, s: 0.2, r: 0.02, t: x, lp: 3000 }); x += 0.028 + r() * 0.024; }
        return 0.01;
      }
      case "truck": {
        // The release plane: the engine spins up, rolls, and leaves to the right.
        const p0 = p.pan, len = 3.6;
        V({ wave: "saw", f: 38, len, peak: 0.05, a: 0.8, d: 0.2, s: 0.9, r: 0.8, lp: 300, pan: p0, pan1: 1, pts: [[1.2, 64], [1.9, 92], [2.3, 96], [len, 58]] });
        V({ wave: "brown", rate: 0.8, rate1: 1.4, len, peak: 0.08, a: 1.0, d: 0.3, s: 0.8, r: 0.8, lp: 600, pan: p0, pan1: 1 });
        this.duck(t, len + 0.5);
        return 0.05;
      }
      case "air": {
        // Far traffic, quieter than the workers: a jet is a soft whoosh,
        // a prop plane a low hum, the helicopter a slow beat of noise.
        const dur = Math.max(3, Math.min(30, Number(p.dur) || 12)), size = Math.max(10, Math.min(50, Number(p.size) || 30));
        const lvl = Math.min(0.009, 0.13 / size), dir = Number(p.dir) < 0 ? -1 : 1;
        const env = { a: dur * 0.35, d: 0.1, s: 0.95, r: dur * 0.3, pan: -0.7 * dir, pan1: 0.75 * dir };
        const body = dur * 0.6;
        if (p.type === "jet") V({ ...env, wave: "brown", rate: 1.2, rate1: 1.8, len: body, peak: lvl * 3, lp: 1400 });
        else if (p.type === "heli") V({ ...env, wave: "brown", rate: 0.8, len: body, peak: lvl * 3, chop: 7, lp: 500 });
        else V({ ...env, wave: "saw", f: 62, f1: 55, len: body, peak: lvl, lp: 260 });
        return lvl;
      }
    }
    return 0;
  }
  // Plays an effect now (or at t, for a test). Returns false when dropped.
  play(name, p = {}, at) {
    if (!this.on || !this.ctx || !FXNAMES.has(name)) return false;
    const now = this.nowMs();
    this.times = this.times.filter(x => now - x < 1000);
    // The small, frequent sounds keep a gap of their own.
    const gap = { keys: 900, pen: 250, flap: 220, air: 5000 }[name] || 0;
    const key = name + (p.who || "");
    if (at == null && (this.times.length >= 8 || (gap && now - (this.last[key] || -1e9) < gap))) { this.dropped++; return false; }
    if (this.live > 400 && name !== "truck") { this.dropped++; return false; }
    if (at == null && this.ctx.state !== "running") return false;
    this.times.push(now); this.last[key] = now;
    const pan = p.x == null || !Number.isFinite(Number(p.x)) ? 0 : (Math.max(0, Math.min(1, Number(p.x))) * 2 - 1) * 0.85;
    const q = Object.assign({}, p, { pan, reg: REG[p.who] ?? 0 });
    return this.fxlist(name, at ?? this.ctx.currentTime + 0.02, q) > 0;
  }
  // The music dips under the release plane, then comes back.
  duck(t, len) {
    const g = this.mbus.gain, base = this.mlevel();
    this.ramp(g, Math.max(0.0001, base * 0.35), 0.25, t);
    g.setTargetAtTime(Math.max(0.0001, base), t + len, 0.6);
  }
  // The levels of the music and of the ambience for the mood of now.
  mlevel() {
    if (!this.music) return 0.0001;
    const mood = this.mood(), mm = MOOD[mood.variant] || MOOD.dusk;
    return LEVELS.music * mm.gain * (mood.quiet ? 0.5 : 1);
  }
  alevel() { return this.on || this.music ? LEVELS.amb * (this.mood().quiet ? 0.5 : 1) : 0.0001; }
  setVolume(v) { this.vol = Math.max(1, Math.min(4, v | 0 || 3)); if (this.master) this.ramp(this.master.gain, VOL[this.vol - 1], 0.08); }
  // The style: smooth or 16bit. The sends cross-fade, and the next notes
  // use the instruments of the style.
  setStyle(s) {
    this.style = Object.hasOwn(STYLES, s) ? s : "smooth";
    if (!this.ctx) return;
    this.ramp(this.revSend.gain, STYLES[this.style].rev, 0.4);
    this.ramp(this.echoSend.gain, STYLES[this.style].echo, 0.4);
  }
  // The clock of the plan runs while the music or the sound is on.
  run() {
    const want = !!this.ctx && (this.music || this.on);
    if (want && !this.stop) { this.stop = startClock(() => this.tick(), this.env); this.tick(); }
    if (!want && this.stop) { this.stop(); this.stop = null; }
  }
  setMusic(on) {
    this.music = !!on;
    if (!this.ctx) return;
    // A start or a stop is a fade of the bus. The notes that are planned
    // play out under the fade, so nothing stops at once.
    this.ramp(this.mbus.gain, this.mlevel(), this.music ? 1.2 : 0.8);
    this.ramp(this.abus.gain, this.alevel(), 1.5);
    if (this.music && !this.m) this.m = { tune: null, notes: [], i: 0, t0: 0, end: 0, prev: "", seed: Math.floor(this.rand() * 1e6) };
    // A new start begins with a new tune.
    if (this.music && this.m) { this.m.tune = null; this.m.end = this.ctx.currentTime + 0.3; }
    this.run();
  }
  // One tick: the plan of the music and of the ambience up to the horizon.
  tick() {
    if (!this.ctx) return;
    const until = this.ctx.currentTime + (this.hidden() ? AHEAD.hidden : AHEAD.shown);
    try { this.planMusic(until); } catch (e) { console.warn("music", e); }
    try { this.planAmbience(until); } catch (e) { console.warn("ambience", e); }
    this.horizon = until;
  }
  planMusic(until) {
    const m = this.m, c = this.ctx;
    if (!this.music || !m) return;
    const mood = this.mood(), mm = MOOD[mood.variant] || MOOD.dusk;
    this.ramp(this.mbus.gain, this.mlevel(), 1.0);
    this.ramp(this.lp.frequency, mm.cut, 2.0);
    for (;;) {
      if (!m.tune || m.i >= m.notes.length) {
        // The next tune starts after a rest of two bars.
        const start = Math.max(m.end, c.currentTime + 0.05);
        if (start >= until) return;
        const tune = pickTune(m.prev, mood, this.rand);
        const bpm = tune.bpm * mm.tempo;
        const res = tuneNotes(tune, bpm, ++m.seed);
        Object.assign(m, { tune, notes: res.notes, i: 0, t0: start, end: start + res.length + tune.steps * 60 / bpm, prev: tune.name });
        if (this.ontune) this.ontune(tune.name, start);
      }
      const n = m.notes[m.i], t = m.t0 + n.t;
      if (t >= until) return;
      m.i++;
      if (t >= c.currentTime - 0.05) this.note(n, t);
    }
  }
  // A note of the music in the style of now.
  note(n, t) {
    const f = mtof(n.midi), bus = this.mbus, sm = this.style === "smooth", vel = n.vel;
    if (n.part === "lead") {
      if (sm) { this.voice({ wave: "sine", f, t, len: n.len, peak: 0.05 * vel, a: 0.08, d: 0.4, s: 0.55, r: 1.1, vib: 0.1, bus }); this.voice({ wave: "triangle", f: f * 2, t, len: n.len, peak: 0.006 * vel, a: 0.1, d: 0.3, s: 0.4, r: 0.8, bus }); }
      else this.voice({ wave: "table:lead", f, t, len: n.len, peak: 0.058 * vel, a: 0.02, d: 0.25, s: 0.55, r: 0.45, vib: 0.12, lp: 3000, bus });
    } else if (n.part === "bell") {
      if (sm) this.voice({ wave: "sine", fm: 3.5, f, t, len: 0.1, peak: 0.02 * vel, a: 0.006, d: 0.8, s: 0.2, r: 1.6, bus });
      else this.voice({ wave: "table:mallet", f, t, len: 0.1, peak: 0.03 * vel, a: 0.004, d: 0.5, s: 0.15, r: 0.6, lp: 3500, bus });
    } else if (n.part === "pad") {
      if (sm) for (const det of [-7, 7]) this.voice({ wave: "triangle", f, det, t, len: n.len, peak: 0.011 * vel, a: 1.2, d: 0.6, s: 0.8, r: 2.0, lp: 900, bus });
      else this.voice({ wave: "table:strings", f, t, len: n.len, peak: 0.018 * vel, a: 0.5, d: 0.5, s: 0.8, r: 1.0, lp: 1800, bus });
    } else if (n.part === "bass") {
      if (sm) this.voice({ wave: "sine", f, t, len: n.len, peak: 0.07 * vel, a: 0.03, d: 0.4, s: 0.6, r: 0.5, bus });
      else this.voice({ wave: "table:bass", f, t, len: n.len, peak: 0.075 * vel, a: 0.01, d: 0.3, s: 0.5, r: 0.25, lp: 1200, bus });
    }
  }
  // The ambience: the room tone and the weather as long loops with a slow
  // random drift, and the work sounds of the floor at random times.
  planAmbience(until) {
    const c = this.ctx;
    if (!(this.on || this.music)) return;
    if (!this.a) {
      this.a = { next: {}, drift: 0 };
      const loop = (buf, rate, type, f0) => {
        const s = c.createBufferSource(), f = c.createBiquadFilter(), g = c.createGain();
        s.buffer = buf; s.loop = true; s.playbackRate.value = rate;
        f.type = type; f.frequency.value = f0; f.Q.value = 0.5;
        g.gain.value = 0.0001; s.connect(f); f.connect(g); g.connect(this.abus);
        s.start(c.currentTime + 0.01);
        return { s, f, g };
      };
      this.a.room = loop(this.noiseB, 0.5, "lowpass", 180);
      this.a.wind = loop(this.noiseB, 1.3, "lowpass", 700);
      this.a.rain = loop(this.noiseL, 0.9, "highpass", 2500);
    }
    const a = this.a, mood = this.mood(), now = c.currentTime;
    this.ramp(this.abus.gain, this.alevel(), 1.5);
    // The drift: each few seconds a new random target for each loop.
    if (now >= a.drift) {
      a.drift = now + 3 + this.rand() * 4;
      const wind = Math.min(1, (Number(mood.wind) || 0) / 30), wet = { rain: 1, storm: 1.5, snow: 0.2 }[mood.weather] || 0;
      this.ramp(a.room.g.gain, 0.12 * (0.8 + 0.4 * this.rand()), 2.5);
      this.ramp(a.room.f.frequency, 140 + 80 * this.rand(), 3);
      this.ramp(a.wind.g.gain, Math.max(0.0001, 0.1 * (0.05 + wind) * (0.5 + this.rand())), 2.5);
      this.ramp(a.wind.f.frequency, 400 + 700 * this.rand(), 3);
      this.ramp(a.rain.g.gain, Math.max(0.0001, 0.012 * wet * (0.8 + 0.4 * this.rand())), 3);
    }
    // The work sounds: each kind at random times around its mean gap (s).
    const work = mood.work ?? 2, wx = mood.weather;
    const kinds = {
      tool: work > 0 ? 9 / work : 0,
      crate: mood.crates > 0 ? 40 : 0,
      steps: work > 0 ? 55 : 0,
      press: mood.gate === "amber" ? 25 : 0,
      drop: wx === "rain" || wx === "storm" ? 2.5 : 0,
      rumble: wx === "storm" ? 45 : 0,
    };
    for (const [k, mean] of Object.entries(kinds)) {
      if (!mean) { delete a.next[k]; continue; }
      if (a.next[k] == null) a.next[k] = now + this.rand() * mean;
      while (a.next[k] < until) {
        if (a.next[k] >= now - 0.05) this.work(k, Math.max(now, a.next[k]));
        a.next[k] += mean * (0.4 + 1.2 * this.rand());
      }
    }
  }
  // One quiet work sound of the ambience.
  work(k, t) {
    const bus = this.abus, r = this.rand, pan = r() * 1.6 - 0.8;
    switch (k) {
      case "tool": this.voice({ wave: "snoise", rate: 1.2 + r() * 0.8, len: 0.02, peak: 0.05, a: 0.003, d: 0.02, s: 0.2, r: 0.05, bp: 2500 + r() * 1500, t, pan, bus }); this.voice({ wave: "sine", f: 900 + r() * 700, len: 0.02, peak: 0.012, a: 0.004, d: 0.2, s: 0.1, r: 0.3, t, pan, bus }); break;
      case "crate": { const len = 0.6 + r() * 0.5; this.voice({ wave: "brown", rate: 1.5, len, peak: 0.06, a: 0.1, s: 0.8, r: 0.2, bp: 320, lp1: 180, t, pan, pan1: pan + 0.2, bus }); this.voice({ wave: "sine", f: 85, f1: 60, len: 0.12, peak: 0.06, a: 0.008, s: 0.3, r: 0.15, t: t + len, pan: pan + 0.2, bus }); break; }
      case "steps": { const n = 3 + Math.floor(r() * 4), gap = 0.45 + r() * 0.15; for (let i = 0; i < n; i++) this.voice({ wave: "brown", rate: 2, len: 0.05, peak: 0.035, a: 0.006, d: 0.04, s: 0.2, r: 0.08, lp: 260, t: t + i * gap, pan: pan + i * 0.08, bus }); break; }
      case "press": this.voice({ wave: "noise", rate: 0.25, len: 0.5, peak: 0.02, a: 0.15, s: 0.6, r: 0.3, lp: 900, t, pan: 0.1, bus }); this.voice({ wave: "sine", f: 70, f1: 50, len: 0.15, peak: 0.05, a: 0.01, s: 0.3, r: 0.2, t: t + 0.5, pan: 0.1, bus }); break;
      case "drop": this.voice({ wave: "sine", f: 1800 + r() * 1800, f1: 900, len: 0.015, peak: 0.004 + r() * 0.004, a: 0.002, d: 0.02, s: 0.1, r: 0.04, t, pan, bus }); break;
      case "rumble": this.voice({ wave: "brown", rate: 0.4, len: 2.5, peak: 0.08, a: 0.8, s: 0.7, r: 2.5, lp: 90, t, pan, bus }); break;
    }
  }
  // The sounds of the changes of the floor while the page is hidden (the
  // app plays them while it shows). floor: the document state/floor. The
  // result: the names of the sounds.
  watch(floor) {
    const f = floor && typeof floor === "object" ? floor : {};
    const prs = new Map((Array.isArray(f.prs) ? f.prs : []).filter(p => p && typeof p === "object").map(p => [String(p.repo) + " " + String(p.n), { stage: String(p.stage), who: String(p.who || "") }]));
    const t0 = Array.isArray(f.talk) && f.talk[0] && typeof f.talk[0] === "object" ? f.talk[0] : null;
    const cur = { prs, talk: t0 ? String(t0.at) + String(t0.text) : "", release: String(f.release_state || "") };
    const old = this.seen;
    this.seen = cur;
    if (!old || !this.hidden() || !this.on || !this.ctx) return [];
    const out = [];
    const x = { bench: 0.3, gate: 0.5, ci: 0.62, shipped: 0.8, back: 0.35 };
    for (const [k, p] of prs) {
      const was = old.prs.get(k);
      if (!was || was.stage === p.stage) continue;
      const name = p.stage === "back" ? "reject" : p.stage === "shipped" ? "ship" : p.stage === "gate" || p.stage === "ci" ? "belt" : "thunk";
      out.push([name, { who: p.who, x: x[p.stage] ?? 0.5 }]);
    }
    if (cur.talk && cur.talk !== old.talk) out.push(["msg", { x: 0.4 }]);
    if (cur.release === "publishing" && old.release !== "publishing") out.push(["truck", { x: 0.85 }]);
    // The sounds start a little apart, not together.
    const list = out.slice(0, 8);
    list.forEach(([n, p], i) => this.play(n, p, this.ctx.currentTime + 0.05 + i * 0.35));
    return list.map(e => e[0]);
  }
  set(on) {
    this.on = !!on;
    try { localStorage.setItem("floor-sound", this.on ? "1" : "0"); } catch (_) {}
    if (this.on) {
      // A chime when the sound comes on, after the context runs, so the person hears that it works.
      try { this.start(); Promise.resolve(this.ctx.resume()).then(() => { this.times = []; this.play("chime", { x: 0.95 }); this.ramp(this.abus.gain, this.alevel(), 1.5); this.run(); }).catch(e => console.warn("sound", e)); } catch (e) { console.warn("sound", e); }
    } else if (this.ctx) { this.ramp(this.abus.gain, this.alevel(), 0.8); this.run(); }
  }
  setMusicOn(on) {
    try { localStorage.setItem("floor-music", on ? "1" : "0"); } catch (_) {}
    try { this.start(); Promise.resolve(this.ctx.resume()).then(() => this.setMusic(on)).catch(e => console.warn("music", e)); } catch (e) { console.warn("music", e); }
  }
  setVolumeSaved(v) { this.setVolume(v); try { localStorage.setItem("floor-volume", String(this.vol)); } catch (_) {} }
  // A new style, kept in the browser. A short phrase in the new style
  // plays, so the person hears the change at once.
  setStyleSaved(s) {
    this.setStyle(s);
    try { localStorage.setItem("floor-style", this.style); } catch (_) {}
    if (!this.ctx || !(this.on || this.music)) return;
    const t = this.ctx.currentTime + 0.05, bus = this.fx;
    [72, 76, 79, 84].forEach((m, i) => {
      const f = mtof(m), len = i === 3 ? 0.6 : 0.18;
      if (this.style === "smooth") this.voice({ wave: "sine", fm: i === 3 ? 3.5 : 0, f, t: t + i * 0.16, len, peak: 0.03, a: 0.03, r: 0.8, bus });
      else this.voice({ wave: "table:keys", f, t: t + i * 0.16, len, peak: 0.03, a: 0.01, d: 0.2, s: 0.5, r: 0.4, lp: 3500, bus });
    });
  }
}
