// SPDX-License-Identifier: MIT
//
// The tunes of the floor and the plan of their notes. No Web Audio here:
// the functions give lists of notes with times in seconds, so the tests of
// tests/web/ run them in node. web/sound.mjs plays the notes.
//
// Each tune is our own composition, written for this page. A tune is small
// text: a key (the tonic as a MIDI number and a mode), a tempo, the steps
// of a bar (eighth notes: 8 for 4/4, 6 for 3/4 and 6/8), and three
// sections. A section has one chord for each bar (a scale degree; the
// chord is the triad of the mode on it) and a melody of steps:
//   5    the degree 5 of the scale; 5' is an octave up, 5, an octave down;
//        b5 and #5 lower or raise it by a semitone
//   -    the note before goes on
//   .    a rest
// The form lists the sections in order. "C+2/0.94" plays section C two
// semitones up, at 0.94 of the tempo, so a tune changes key and tempo
// between sections. A repeat of a section is a variation: the k-th
// repeat gets its own seed, and the seed picks a lift of the melody by
// an octave, small turns before long notes, a bell that doubles the
// melody, and another voicing of the pad. Each tune has its own melody,
// chords, rhythm, and bass figure, and a test checks that no two tunes
// share a long run of the same notes.

export const MODES = {
  major: [0, 2, 4, 5, 7, 9, 11],
  minor: [0, 2, 3, 5, 7, 8, 10],
  dorian: [0, 2, 3, 5, 7, 9, 10],
  mixolydian: [0, 2, 4, 5, 7, 9, 10],
};

// The bass figure of a tune: one token for each step of a bar. r: the
// root, f: the fifth, o: the root an octave up, .: nothing.
export const TUNES = [
  {
    name: "bench-light", title: "Bench light", tonic: 67, mode: "major", bpm: 68, steps: 8, bass: "r . . . f . . .",
    sections: {
      A: { chords: "1 6 2 5 1 3 4 1", mel: "3 - - 2 1 - 5, - | 6, - 1 - 3 - - - | 4 - 3 - 2 - 6, - | 7, - - - . . 5, 6, | 1 - - 7, 1 - 3 - | 5 - - 4 3 - 2 - | 4 - - 3 2 - 7, - | 1 - - - . . . ." },
      B: { chords: "4 5 3 6 2 3 1 1", mel: "6 - 5 - 4 - - - | 5 - 6 - 7 - 1' - | 7 - 5 - 3 - - 5 | 6 - - - . . 4 5 | 6 - - 5 4 - 2 - | 5 - - 4 3 - 7, - | 1 - 3 - 5 - 3 - | 1 - - - . . . ." },
      C: { chords: "4 1 6 5", mel: "1' - - 6 4 - - - | 5 - - 3 1 - - - | 6 - 7 - 1' - 6 - | 5 - - - . . . ." },
    },
    form: "A A B A C+2/0.96 B+2/0.96 A",
  },
  {
    name: "rain-on-the-roof", title: "Rain on the roof", tonic: 69, mode: "dorian", bpm: 60, steps: 8, bass: "r . . . . . f .",
    sections: {
      A: { chords: "1 4 1 7 3 5 3 1", mel: "5 - - 4 - - 3 - | 1 - - - - - . . | 3 - - 4 - - 5 - | 7 - - - 6 - - - | 5 - - 3 - - 4 - | 2 - - - - - 1 2 | 3 - - 2 - - 7, - | 1 - - - - - . ." },
      B: { chords: "4 1 2 5 3 5 7 1", mel: "1' - - - 7 - 6 - | 5 - - - 3 - - - | 4 - - 5 - - 6 - | 5 - - - - - . . | 3' - - 2' - - 1' - | 7 - - 5 - - 6 - | 4 - - - 3 - 2 - | 1 - - - - - . ." },
      C: { chords: "1 4 7 1", mel: "1 - - 3 - - 5 - | 6 - - - - - 5 - | 4 - - 2 - - 7, - | 1 - - - - - - -" },
    },
    form: "A B A C+5/0.95 C+5/0.95 B A",
  },
  {
    name: "night-shift", title: "Night shift", tonic: 64, mode: "minor", bpm: 54, steps: 8, bass: "r . . r . . f .",
    sections: {
      A: { chords: "1 3 7 6 3 5 4 5", mel: "1 - 2 - - 3 - - | 5 - - - 4 - 3 - | 2 - 1 - - 7, - - | 1 - - - - - . . | 3 - 4 - - 5 - - | 1' - - - 7 - 5 - | 6 - 5 - - 4 - - | 5 - - - - - . ." },
      B: { chords: "6 7 3 1 4 2 5 1", mel: "6 - - 5 - - 6 - | 7 - - 1' - - 2' - | 3' - - - 2' - 7 - | 1' - - - - - . . | 6 - - 4 - - 1 - | 2 - - 4 - - 6 - | 5 - - - 3 - 2 - | 1 - - - - - . ." },
      C: { chords: "1 7 5 1", mel: "5 - 3 - - 1 - - | 2 - 3 - - 4 - - | 3 - 2 - - 7, - - | 1 - - - - - - -" },
    },
    form: "A A B C+3/0.92 B A",
  },
  {
    name: "release-day", title: "Release day", tonic: 62, mode: "mixolydian", bpm: 72, steps: 6, bass: "r . . f . .",
    sections: {
      A: { chords: "1 6 7 1 1 2 7 1", mel: "5 - 6 5 - - | 3 - 4 5 - - | 7 - 6 5 - 4 | 3 - - - . . | 1 - 2 3 - - | 4 - 3 2 - - | 7, - 1 2 - 3 | 1 - - - . ." },
      B: { chords: "4 1 5 1 4 2 5 1", mel: "1' - 7 6 - - | 5 - 4 3 - - | 4 - 5 6 - 7 | 1' - - - . . | 6 - 5 4 - - | 2 - 3 4 - - | 5 - 4 2 - 7, | 1 - - - . ." },
      C: { chords: "1 7 2 1", mel: "3 - 5 1' - - | 7 - 5 4 - - | 6 - 4 2 - - | 1 - - - . ." },
    },
    form: "A B A A C+2/1.04 C+2/1.04 B A",
  },
];

const DEG = /^([b#]?)([1-7])([',]*)$/;

// The bars of a melody text: each bar a list of tokens. A bar with the
// wrong count of steps is an error, so a typing slip fails the tests.
export function bars(text, steps) {
  return text.split("|").map((b, i) => {
    const t = b.trim().split(/\s+/);
    if (t.length !== steps) throw new Error("bar " + (i + 1) + " has " + t.length + " steps, not " + steps);
    return t;
  });
}

// The MIDI number of a degree token in a key, or null for a bad token.
export function degPitch(tok, tonic, mode) {
  const m = DEG.exec(tok);
  if (!m) return null;
  const oct = [...m[3]].reduce((o, c) => o + (c === "'" ? 1 : -1), 0);
  return tonic + MODES[mode][Number(m[2]) - 1] + oct * 12 + (m[1] === "b" ? -1 : m[1] === "#" ? 1 : 0);
}

// The notes of a melody: { at (step), len (steps), midi }.
export function melodyNotes(text, steps, tonic, mode) {
  const out = [];
  bars(text, steps).flat().forEach((tok, i) => {
    if (tok === "-") { if (out.length && out[out.length - 1].at + out[out.length - 1].len === i) out[out.length - 1].len++; return; }
    if (tok === ".") return;
    const midi = degPitch(tok, tonic, mode);
    if (midi == null) throw new Error("a bad note \"" + tok + "\"");
    out.push({ at: i, len: 1, midi });
  });
  return out;
}

// The triad of the mode on a degree, as MIDI numbers from the root.
export function triad(deg, tonic, mode) {
  const sc = MODES[mode], d = deg - 1;
  return [0, 2, 4].map(k => tonic + sc[(d + k) % 7] + 12 * Math.floor((d + k) / 7));
}

// A small seeded random source: the same seed gives the same numbers.
export function seeded(seed) {
  let s = (seed >>> 0) || 1;
  return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}

// The form of a tune as a list of { sec, shift, tempo }.
export function formOf(tune) {
  return tune.form.trim().split(/\s+/).map(tok => {
    const m = /^([A-Z])(?:([+-]\d+))?(?:\/([\d.]+))?$/.exec(tok);
    if (!m || !tune.sections[m[1]]) throw new Error(tune.name + ": a bad part of the form \"" + tok + "\"");
    return { sec: m[1], shift: Number(m[2] || 0), tempo: Number(m[3] || 1) };
  });
}

// All notes of one play of a tune. bpm: the tempo of now (the tempo of
// the tune times the factor of the mood). seed: the play, so each play
// has its own variations. The result: { notes, length } with each note
// { t, len (seconds), midi, part (lead, bell, pad, bass), vel (0 to 1) }.
export function tuneNotes(tune, bpm, seed) {
  const notes = [];
  const seen = {};
  let t0 = 0;
  for (const part of formOf(tune)) {
    const sec = tune.sections[part.sec];
    const k = seen[part.sec] = (seen[part.sec] ?? -1) + 1;
    const rnd = seeded(seed * 7919 + k * 104729 + part.sec.charCodeAt(0));
    const step = 60 / (bpm * part.tempo) / 2;
    const tonic = tune.tonic + part.shift;
    const chords = sec.chords.trim().split(/\s+/).map(Number);
    const mel = melodyNotes(sec.mel, tune.steps, tonic, tune.mode);
    // The variation of a repeat: a lift, turns, a bell, a voicing.
    const lift = k > 0 && rnd() < 0.35 ? 12 : 0;
    const turns = k > 0 ? 0.35 : 0;
    const bell = k > 0 && rnd() < 0.6;
    const inv = k % 3;
    for (const n of mel) {
      let len = n.len, midi = n.midi + lift;
      if (len >= 4 && rnd() < turns) {
        // A turn: the last two steps of a long note go to a neighbor of the scale.
        const nb = midi + (rnd() < 0.5 ? 2 : -1);
        notes.push({ t: t0 + (n.at + len - 2) * step, len: 2 * step, midi: nb, part: "lead", vel: 0.6 });
        len -= 2;
      }
      notes.push({ t: t0 + n.at * step, len: len * step, midi, part: "lead", vel: 0.8 + 0.2 * rnd() });
      if (bell && n.at % (tune.steps / 2) === 0) notes.push({ t: t0 + n.at * step, len: 4 * step, midi: midi + 12, part: "bell", vel: 0.6 });
    }
    chords.forEach((deg, b) => {
      const tri = triad(deg, tonic - 12, tune.mode);
      for (let i = 0; i < inv; i++) tri.push(tri.shift() + 12);
      for (const m of tri) notes.push({ t: t0 + b * tune.steps * step, len: tune.steps * step, midi: m, part: "pad", vel: 0.7 });
      const root = triad(deg, tonic - 24, tune.mode)[0];
      tune.bass.trim().split(/\s+/).forEach((tok, i) => {
        if (tok === ".") return;
        const midi = root + (tok === "f" ? 7 : tok === "o" ? 12 : 0);
        notes.push({ t: t0 + (b * tune.steps + i) * step, len: (tune.steps / 2) * step, midi, part: "bass", vel: tok === "r" ? 0.9 : 0.7 });
      });
    });
    t0 += chords.length * tune.steps * step;
  }
  notes.sort((a, b) => a.t - b.t);
  return { notes, length: t0 };
}

// The next tune: never the tune before, and more often one that fits
// the floor. mood: { variant (day, dusk, night), weather, release }.
export function pickTune(prev, mood, rnd) {
  const w = TUNES.map(t => {
    if (t.name === prev) return 0;
    let x = 1;
    if (t.name === "night-shift" && mood.variant === "night") x *= 3;
    if (t.name === "rain-on-the-roof" && (mood.weather === "rain" || mood.weather === "storm" || mood.variant === "night")) x *= 3;
    if (t.name === "bench-light" && mood.variant === "day") x *= 2;
    if (t.name === "release-day" && (mood.release === "publishing" || mood.release === "released")) x *= 4;
    return x;
  });
  let r = rnd() * w.reduce((a, b) => a + b, 0);
  for (let i = 0; i < TUNES.length; i++) { r -= w[i]; if (r < 0 && w[i] > 0) return TUNES[i]; }
  return TUNES.find(t => t.name !== prev);
}

// The melody of a tune as MIDI numbers: each section once, in the key of
// the tune, for the test of unique tunes.
export function melodyLine(tune) {
  return Object.values(tune.sections).flatMap(s => melodyNotes(s.mel, tune.steps, tune.tonic, tune.mode).map(n => n.midi));
}
