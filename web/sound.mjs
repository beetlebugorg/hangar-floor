// SPDX-License-Identifier: MIT
//
// One small instrument in the manner of an 8-bit home computer sound
// chip, made at run time with Web Audio. No sound file and no dependency.
//   - Pulse waves of variable width: a sawtooth minus the same sawtooth
//     after a short delay. The delay is the width of the pulse in time, so
//     a ramp of the delay sweeps the width (the classic moving tone).
//   - Triangle and sawtooth from the oscillators.
//   - Noise from a looped buffer of random steps. Its playback rate sets
//     the pitch of the noise; a short buffer gives the metallic noise.
//   - A fast ADSR envelope for each note, pitch slides, vibrato from a
//     slow oscillator, and arpeggios that step the pitch at 50 Hz.
//   - Each sound has a stereo place (StereoPanner) from the x of its source.
//   - The music goes through a resonant low-pass filter with slow sweeps.
//   - The effects and the music meet at the master gain (the volume), a
//     compressor as a limiter, and a soft clipper, so nothing clips.
// The app names an effect from the fixed table below with a few numbers
// (who, x, n, ...); no sound data comes from the store. A rate limit
// drops effects above eight in a second, and a cap on the count of live
// audio nodes drops new effects while the count is high.
const SEMI = { C: -9, D: -7, E: -5, F: -4, G: -2, A: 0, B: 2 };
const hz = n => { const m = /^([A-G])([#b]?)(-?\d)$/.exec(n); if (!m) return 0; return 440 * 2 ** ((SEMI[m[1]] + (m[2] === "#" ? 1 : m[2] === "b" ? -1 : 0) + (Number(m[3]) - 4) * 12) / 12); };
const st = (f, k) => f * 2 ** (k / 12);
// The register of each seat, in semitones: W low, M middle, L high.
const REG = { W: -12, M: 0, L: 12 };
const FXNAMES = new Set(["stamp", "belt", "thunk", "reject", "ship", "start", "msg", "chime", "file", "letter", "keys", "pen", "ratchet", "flap", "truck", "air"]);
const VOL = [0.32, 0.5, 0.72, 0.95];
// The music: "a dusk walk in A minor, with a bell melody" (the title tune
// of our own small game), as a pad line and a bell line of 16 steps for each bar.
const bar = s => s.trim().split(/\s+/);
const TUNE = {
  pad: [bar("A3 - - - - - - - E4 - - - - - - -"), bar("F3 - - - - - - - C4 - - - - - - -"), bar("C4 - - - - - - - G3 - - - - - - -"), bar("D4 - - - - - - - E4 - - - - - - -")],
  bell: [bar("E5 . . . C5 . . . A4 . . . B4 . C5 ."), bar("A4 . . . . . F4 . A4 . C5 . . . . ."), bar("G4 . . . E5 . . . D5 . C5 . . . . ."), bar("B4 . . . . . . . . . . . . . . .")],
};
// The chord of a pad root: minor on A, E, and D; major on F, C, and G.
const CHORD = n => /^[AED]/.test(n) ? [0, 3, 7] : [0, 4, 7];
// The three arrangements: day (brighter and a little faster), dusk (the
// original walk), and night (sparse and slow).
const VARIANT = {
  day: { bpm: 92, gain: 1.0, cut: [1800, 4200] },
  dusk: { bpm: 84, gain: 0.9, cut: [1100, 2600] },
  night: { bpm: 64, gain: 0.7, cut: [700, 1500] },
};

export class Chip {
  constructor() { this.ctx = null; this.on = false; this.music = false; this.vol = 3; this.times = []; this.last = {}; this.live = 0; this.peak = 0; this.dropped = 0; this.mood = () => ({ variant: "dusk", quiet: false }); this.m = null; this.timer = 0; }
  // The context, made only after a click of the person, or an offline one for a test.
  start(ctx) {
    if (this.ctx) return this.ctx;
    const c = this.ctx = ctx || new AudioContext();
    this.limit = c.createDynamicsCompressor();
    this.limit.threshold.value = -12; this.limit.knee.value = 6; this.limit.ratio.value = 20; this.limit.attack.value = 0.002; this.limit.release.value = 0.2;
    const clip = c.createWaveShaper(), curve = new Float32Array(1024);
    for (let i = 0; i < 1024; i++) { const x = i / 511.5 - 1; curve[i] = Math.tanh(1.4 * x) / Math.tanh(1.4); }
    clip.curve = curve;
    this.master = c.createGain(); this.master.gain.value = VOL[this.vol - 1];
    this.fx = c.createGain(); this.fx.gain.value = 1;
    const soft = c.createBiquadFilter(); soft.type = "lowpass"; soft.frequency.value = 7500; soft.Q.value = 0.5;
    this.fx.connect(soft); soft.connect(this.master);
    this.mbus = c.createGain(); this.mbus.gain.value = 0.55;
    this.lp = c.createBiquadFilter(); this.lp.type = "lowpass"; this.lp.frequency.value = 2400; this.lp.Q.value = 5;
    this.mbus.connect(this.lp); this.lp.connect(this.master);
    this.master.connect(this.limit); this.limit.connect(clip); clip.connect(c.destination);
    // Noise: random steps held for two samples, a long loop and a short (metallic) one.
    const mk = (n, seed) => { const b = c.createBuffer(1, n, c.sampleRate), d = b.getChannelData(0); let s = seed, v = 0; for (let i = 0; i < n; i++) { if (i % 2 === 0) { s = (s * 1103515245 + 12345) >>> 0; v = (s / 2 ** 31) - 1; } d[i] = v; } return b; };
    this.noiseL = mk(16384, 7); this.noiseS = mk(254, 3);
    return c;
  }
  // One note. v: wave (pulse, tri, saw, noise, snoise), f and f1 (a slide),
  // t, len, peak, a, d, s (the sustain level as a part of peak), r, w and
  // w1 (the width of a pulse), arp (semitones), vib (depth in semitones),
  // pan and pan1, rate and rate1 (noise), bus, slide (the part of len for
  // the slide), chop (Hz: a gate on the gain).
  voice(v) {
    const c = this.ctx, t = Math.max(v.t, c.currentTime), len = v.len, rel = v.r ?? 0.04;
    let n = 0;
    const g = c.createGain(); n++;
    let src;
    if (v.wave === "noise" || v.wave === "snoise") {
      src = c.createBufferSource(); src.buffer = v.wave === "noise" ? this.noiseL : this.noiseS; src.loop = true; n++;
      src.playbackRate.setValueAtTime(v.rate || 1, t);
      if (v.rate1) src.playbackRate.linearRampToValueAtTime(v.rate1, t + len);
      src.connect(g);
    } else {
      src = c.createOscillator(); n++;
      src.type = v.wave === "tri" ? "triangle" : "sawtooth";
      const f = v.f, f1 = v.f1 ?? v.f;
      src.frequency.setValueAtTime(f, t);
      if (v.arp) { const step = 0.02; let k = 0; for (let x = t; x < t + len; x += step, k++) src.frequency.setValueAtTime(st(f, v.arp[k % v.arp.length]), x); }
      else if (f1 !== f) src.frequency.exponentialRampToValueAtTime(Math.max(20, f1), t + len * (v.slide ?? 1));
      if (v.pts) for (const [dt, fx] of v.pts) src.frequency.exponentialRampToValueAtTime(Math.max(20, fx), t + dt);
      if (v.vib) { const l = c.createOscillator(), lg = c.createGain(); n += 2; l.frequency.value = 5.5; lg.gain.setValueAtTime(0, t); lg.gain.linearRampToValueAtTime(f * (2 ** (v.vib / 12) - 1), t + Math.min(0.4, len)); l.connect(lg); lg.connect(src.frequency); l.start(t); l.stop(t + len + rel + 0.05); }
      if (v.wave === "pulse") {
        const d = c.createDelay(0.1), inv = c.createGain(); n += 2; inv.gain.value = -1;
        const w = v.w ?? 0.5, w1 = v.w1 ?? w;
        d.delayTime.setValueAtTime(w / f, t);
        if (w1 !== w || f1 !== f) d.delayTime.linearRampToValueAtTime(w1 / f1, t + len);
        src.connect(g); src.connect(d); d.connect(inv); inv.connect(g);
      } else src.connect(g);
    }
    // The envelope: attack, decay to the sustain, hold, release.
    const p = v.peak, a = v.a ?? 0.003, dcy = v.d ?? 0.05, sus = Math.max(0.0001, p * (v.s ?? 0.6));
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(p, t + a);
    g.gain.exponentialRampToValueAtTime(sus, t + a + dcy);
    if (v.chop) { const step = 1 / v.chop; for (let x = t + a + dcy; x < t + len; x += step) { g.gain.setValueAtTime(sus, x); g.gain.setValueAtTime(sus * 0.15, x + step * 0.5); } }
    g.gain.setValueAtTime(sus, t + Math.max(a + dcy, len));
    g.gain.exponentialRampToValueAtTime(0.0001, t + Math.max(a + dcy, len) + rel);
    let tail = g;
    if (v.pan != null) {
      const pn = c.createStereoPanner(); n++;
      pn.pan.setValueAtTime(Math.max(-1, Math.min(1, v.pan)), t);
      if (v.pan1 != null) pn.pan.linearRampToValueAtTime(Math.max(-1, Math.min(1, v.pan1)), t + len);
      g.connect(pn); tail = pn;
    }
    tail.connect(v.bus || this.fx);
    src.start(t); src.stop(t + Math.max(a + dcy, len) + rel + 0.05);
    this.live += n; this.peak = Math.max(this.peak, this.live);
    src.onended = () => { this.live -= n; try { tail.disconnect(); } catch (_) {} };
    return g;
  }
  // The effects. p: pan (-1 to 1), reg (semitones of the seat), n, and more.
  fxlist(name, t, p) {
    const V = o => this.voice(Object.assign({ t, pan: p.pan }, o));
    const A4 = st(440, p.reg);
    switch (name) {
      case "stamp": V({ wave: "pulse", f: 110, f1: 52, len: 0.14, peak: 0.11, w: 0.5, w1: 0.2, s: 0.3 }); V({ wave: "noise", rate: 0.3, len: 0.06, peak: 0.05, s: 0.2 }); return 0.11;
      case "belt": V({ wave: "snoise", rate: 1.4, len: 0.03, peak: 0.022, s: 0.2 }); V({ wave: "tri", f: 660, len: 0.03, peak: 0.018, t: t + 0.01 }); return 0.022;
      case "thunk": V({ wave: "tri", f: 150, f1: 68, len: 0.09, peak: 0.085, s: 0.3 }); V({ wave: "noise", rate: 0.22, len: 0.05, peak: 0.035, s: 0.2 }); return 0.085;
      case "reject": V({ wave: "pulse", f: st(A4, -5), len: 0.13, peak: 0.04, w: 0.25, w1: 0.4 }); V({ wave: "pulse", f: st(A4, -6), f1: st(A4, -12), len: 0.34, peak: 0.04, w: 0.25, w1: 0.12, t: t + 0.15, vib: 0.3 }); return 0.04;
      case "ship": [0, 4, 7, 12].forEach((k, i) => V({ wave: "pulse", f: st(A4, k + 3), len: i === 3 ? 0.3 : 0.07, peak: 0.04, w: 0.25, w1: 0.45, t: t + i * 0.07, vib: i === 3 ? 0.2 : 0 })); return 0.04;
      case "start": V({ wave: "tri", f: st(A4, 0), len: 0.08, peak: 0.05 }); V({ wave: "tri", f: st(A4, 7), len: 0.14, peak: 0.05, t: t + 0.09 }); return 0.05;
      case "msg": case "chime": V({ wave: "pulse", f: 988, len: 0.09, peak: 0.035, w: 0.25, w1: 0.1 }); V({ wave: "pulse", f: 1319, len: 0.22, peak: 0.035, w: 0.12, w1: 0.4, t: t + 0.08, vib: 0.15 }); return 0.035;
      case "file": V({ wave: "noise", rate: 0.4, rate1: 1.6, len: 0.22, peak: 0.03, a: 0.05, s: 0.8 }); V({ wave: "tri", f: 523, f1: 784, len: 0.18, peak: 0.02, t: t + 0.04 }); return 0.03;
      case "letter": [0, 3, 7].forEach((k, i) => V({ wave: "tri", f: st(1319, k), len: i === 2 ? 0.4 : 0.08, peak: 0.045, t: t + i * 0.07, vib: i === 2 ? 0.25 : 0 })); return 0.045;
      case "keys": {
        // A burst of key clicks with an uneven rhythm, one pitch range for each seat.
        const n = Math.max(2, Math.min(7, p.n | 0 || 4)), base = 1 + p.reg / 24;
        let x = t;
        for (let i = 0; i < n; i++) {
          const last = i === n - 1 && Math.random() < 0.4;
          V({ wave: "snoise", rate: base * (last ? 0.6 : 0.85 + Math.random() * 0.3), len: 0.016, peak: 0.012 + Math.random() * 0.007, a: 0.001, d: 0.01, s: 0.2, r: 0.015, t: x });
          x += 0.06 + Math.random() * (Math.random() < 0.2 ? 0.22 : 0.1);
        }
        return 0.019;
      }
      case "pen": V({ wave: "snoise", rate: 2.2, len: 0.012, peak: 0.016, s: 0.2, r: 0.01 }); V({ wave: "snoise", rate: 2.6, len: 0.01, peak: 0.012, s: 0.2, r: 0.01, t: t + 0.07 }); return 0.016;
      case "ratchet": for (let i = 0; i < 5; i++) V({ wave: "snoise", rate: 0.7, len: 0.012, peak: 0.028, s: 0.2, r: 0.01, t: t + i * 0.035 }); V({ wave: "tri", f: 180, f1: 120, len: 0.06, peak: 0.04, t: t + 0.19 }); return 0.04;
      case "flap": {
        // A cascade of small clacks, one for each group of flaps.
        const n = Math.max(1, Math.min(16, p.n | 0 || 4));
        let x = t;
        for (let i = 0; i < n; i++) { V({ wave: "snoise", rate: 1.6 + Math.random() * 0.4, len: 0.008, peak: 0.014, a: 0.001, d: 0.006, s: 0.2, r: 0.01, t: x }); x += 0.028 + Math.random() * 0.024; }
        return 0.014;
      }
      case "truck": {
        // The release plane: the prop spins up, rolls, rotates (the pitch
        // rises), and leaves with a slide down, from the door to the right.
        const p0 = p.pan, len = 3.6;
        V({ wave: "pulse", f: 38, len, peak: 0.07, a: 0.7, d: 0.2, s: 0.9, r: 0.5, w: 0.08, w1: 0.45, pan: p0, pan1: 1, pts: [[1.2, 64], [1.9, 92], [2.3, 96], [len, 58]] });
        V({ wave: "pulse", f: 76, len, peak: 0.025, a: 0.9, d: 0.2, s: 0.9, r: 0.5, w: 0.3, w1: 0.1, pan: p0, pan1: 1, pts: [[1.2, 128], [1.9, 184], [2.3, 192], [len, 116]] });
        V({ wave: "noise", rate: 0.12, rate1: 0.3, len, peak: 0.035, a: 1.0, d: 0.3, s: 0.8, r: 0.6, pan: p0, pan1: 1 });
        this.duck(t, len + 0.5);
        return 0.07;
      }
      case "air": {
        // Far traffic, quieter than the workers: a jet is a noise whoosh with
        // a falling tone, a prop plane a buzzing pulse, the helicopter a
        // slow chopped noise. Big planes are farther, so quieter.
        const dur = Math.max(3, Math.min(30, Number(p.dur) || 12)), size = Math.max(10, Math.min(50, Number(p.size) || 30));
        const lvl = Math.min(0.011, 0.16 / size), dir = Number(p.dir) < 0 ? -1 : 1;
        const env = { a: dur * 0.35, d: 0.1, s: 0.95, r: dur * 0.3, pan: -0.7 * dir, pan1: 0.75 * dir };
        const body = dur * 0.6;
        if (p.type === "jet") { V({ ...env, wave: "noise", rate: 0.18, rate1: 0.32, len: body, peak: lvl }); V({ ...env, wave: "tri", f: 760, f1: 420, len: body, peak: lvl * 0.35 }); }
        else if (p.type === "heli") V({ ...env, wave: "noise", rate: 0.1, len: body, peak: lvl * 1.2, chop: 9 });
        else { V({ ...env, wave: "pulse", f: 62, f1: 55, len: body, peak: lvl, w: 0.2, w1: 0.4 }); V({ ...env, wave: "noise", rate: 0.15, len: body, peak: lvl * 0.4 }); }
        return lvl;
      }
    }
    return 0;
  }
  // Plays an effect now (or at t, for a test). Returns false when dropped.
  play(name, p = {}, at) {
    if (!this.on || !this.ctx || !FXNAMES.has(name)) return false;
    const now = performance.now();
    this.times = this.times.filter(x => now - x < 1000);
    // The small, frequent sounds keep a gap of their own.
    const gap = { keys: 900, pen: 250, flap: 220, air: 5000 }[name] || 0;
    const key = name + (p.who || "");
    if (at == null && (this.times.length >= 8 || (gap && now - (this.last[key] || -1e9) < gap))) { this.dropped++; return false; }
    if (this.live > 160 && name !== "truck") { this.dropped++; return false; }
    if (at == null && this.ctx.state !== "running") return false;
    this.times.push(now); this.last[key] = now;
    const pan = p.x == null || !Number.isFinite(Number(p.x)) ? 0 : (Math.max(0, Math.min(1, Number(p.x))) * 2 - 1) * 0.85;
    const q = Object.assign({}, p, { pan, reg: REG[p.who] ?? 0 });
    const peak = this.fxlist(name, at ?? this.ctx.currentTime + 0.01, q);
    const rec = { name, who: p.who || "", pan: Math.round(pan * 100) / 100, peak, live: this.live };
    // TEST-HOOK
    return peak > 0;
  }
  // The music dips under the release plane, then comes back.
  duck(t, len) {
    const g = this.mbus.gain, base = this.mlevel();
    g.cancelScheduledValues(t); g.setValueAtTime(g.value, t); g.linearRampToValueAtTime(base * 0.3, t + 0.3); g.setValueAtTime(base * 0.3, t + len); g.linearRampToValueAtTime(base, t + len + 1.0);
  }
  mlevel() { return this.music ? 0.55 * (this.mood().quiet ? 0.5 : 1) : 0; }
  setVolume(v) { this.vol = Math.max(1, Math.min(4, v | 0 || 3)); if (this.master) this.master.gain.setTargetAtTime(VOL[this.vol - 1], this.ctx.currentTime, 0.05); }
  // The music: a look-ahead scheduler. A timer of 100 ms puts the notes of
  // the next 250 ms on the audio clock. At each bar it reads the mood (the
  // part of the day from the real sky, and a quiet floor), and a change of
  // the arrangement fades the old one out and the new one in over 2 s.
  // After each eight bars the music rests for two bars.
  setMusic(on) {
    this.music = !!on;
    if (!this.ctx) return;
    clearInterval(this.timer); this.timer = 0;
    this.mbus.gain.setTargetAtTime(this.mlevel(), this.ctx.currentTime, 0.3);
    if (!this.music) return;
    if (!this.m) this.m = { next: this.ctx.currentTime + 0.15, step: 0, voices: [] };
    this.m.next = Math.max(this.m.next, this.ctx.currentTime + 0.1);
    this.timer = setInterval(() => this.schedule(this.ctx.currentTime + 0.25), 100);
    this.schedule(this.ctx.currentTime + 0.25);
  }
  schedule(until) {
    const c = this.ctx, m = this.m;
    if (!this.music || !m) return;
    while (m.next < until) {
      const cell = m.step % 16, barN = Math.floor(m.step / 16);
      if (cell === 0) {
        const mood = this.mood(), want = mood.quiet ? "night" : mood.variant;
        if (!m.cur || m.cur.name !== want) {
          if (m.cur) { m.cur.g.gain.setTargetAtTime(0.0001, m.next, 0.6); m.old = { ...m.cur, until: m.next + 2 }; }
          const g = c.createGain(); g.gain.setValueAtTime(0.0001, m.next); g.gain.setTargetAtTime(VARIANT[want].gain, m.next, 0.6); g.connect(this.mbus);
          m.cur = { name: want, g };
        }
        this.mbus.gain.setTargetAtTime(this.mlevel(), m.next, 0.5);
        // A slow sweep of the filter over each bar.
        const [lo, hi] = VARIANT[m.cur.name].cut;
        this.lp.frequency.setTargetAtTime(barN % 2 ? lo : hi, m.next, 1.2);
      }
      const rest = barN % 10 >= 8;
      if (!rest) {
        this.notes(m.cur, barN, cell, m.next);
        if (m.old && m.next < m.old.until) this.notes(m.old, barN, cell, m.next);
      }
      const bpm = VARIANT[m.cur.name].bpm;
      m.next += 60 / bpm / 4;
      m.step++;
    }
  }
  notes(v, barN, cell, t) {
    const b = barN % 4, step = 60 / VARIANT[v.name].bpm / 4, bus = v.g;
    const held = (row, i) => { let n = 1; while (row[i + n] === "-") n++; return n; };
    const pr = TUNE.pad[b], br = TUNE.bell[b];
    const pn = pr[cell], bn = br[cell];
    if (v.name === "day") {
      if (pn && pn !== "-" && pn !== ".") {
        const len = held(pr, cell) * step;
        this.voice({ wave: "pulse", f: hz(pn), arp: CHORD(pn), len: len * 0.95, peak: 0.016, a: 0.01, d: 0.2, s: 0.6, r: 0.1, w: 0.2, w1: 0.45, t, bus });
        this.voice({ wave: "tri", f: hz(pn) / 2, len: step * 3, peak: 0.05, t, bus, r: 0.05 });
      }
      if (cell === 8 && pn === "-") this.voice({ wave: "tri", f: hz(pr[0]) / 2, len: step * 3, peak: 0.045, t, bus, r: 0.05 });
      if (cell % 4 === 2) this.voice({ wave: "snoise", rate: 2.4, len: 0.02, peak: 0.007, s: 0.2, r: 0.02, t, bus });
      if (bn && bn !== "." && bn !== "-") this.voice({ wave: "pulse", f: hz(bn), len: step * 1.6, peak: 0.028, a: 0.004, d: 0.08, s: 0.5, r: 0.15, w: 0.25, w1: 0.1, vib: 0.12, t, bus });
    } else if (v.name === "dusk") {
      if (pn && pn !== "-" && pn !== ".") this.voice({ wave: "tri", f: hz(pn), len: held(pr, cell) * step, peak: 0.045, a: 0.12, d: 0.3, s: 0.7, r: 0.4, vib: 0.08, t, bus });
      if (bn && bn !== "." && bn !== "-") this.voice({ wave: "pulse", f: hz(bn), len: step * 2.5, peak: 0.022, a: 0.003, d: 0.15, s: 0.35, r: 0.5, w: 0.125, w1: 0.3, vib: 0.18, t, bus });
    } else {
      // Night: the bell on the strong beats only, and the pad very low.
      if (pn && pn !== "-" && pn !== ".") this.voice({ wave: "tri", f: hz(pn) / 2, len: held(pr, cell) * step, peak: 0.03, a: 0.4, d: 0.4, s: 0.6, r: 0.8, t, bus });
      if (bn && bn !== "." && bn !== "-" && cell % 8 === 0) this.voice({ wave: "tri", f: hz(bn), len: step * 4, peak: 0.03, a: 0.005, d: 0.3, s: 0.3, r: 1.0, vib: 0.2, t, bus });
    }
  }
  set(on) {
    this.on = !!on;
    try { localStorage.setItem("floor-sound", this.on ? "1" : "0"); } catch (_) {}
    if (this.on) {
      // A chime when the sound comes on, after the context runs, so the person hears that it works.
      try { this.start(); Promise.resolve(this.ctx.resume()).then(() => { this.times = []; this.play("chime", { x: 0.95 }); }).catch(e => console.warn("sound", e)); } catch (e) { console.warn("sound", e); }
    }
  }
  setMusicOn(on) {
    try { localStorage.setItem("floor-music", on ? "1" : "0"); } catch (_) {}
    try { this.start(); Promise.resolve(this.ctx.resume()).then(() => this.setMusic(on)).catch(e => console.warn("music", e)); } catch (e) { console.warn("music", e); }
  }
  setVolumeSaved(v) { this.setVolume(v); try { localStorage.setItem("floor-volume", String(this.vol)); } catch (_) {} }
}
