// SPDX-License-Identifier: MIT
//
// A fake AudioContext for the tests of web/sound.mjs in node. Each node
// has the methods that the page calls and does nothing. Each AudioParam
// records its calls, and each source records its start and stop times,
// so a test reads what the page planned. The clock moves only when the
// test calls advance, which also ends the sources that stop by then.
class Param {
  constructor(v = 0) { this.value = v; this.calls = []; }
  rec(name, args) { this.calls.push([name, ...args]); return this; }
  setValueAtTime(...a) { return this.rec("set", a); }
  linearRampToValueAtTime(...a) { return this.rec("linear", a); }
  exponentialRampToValueAtTime(...a) { return this.rec("exp", a); }
  setTargetAtTime(...a) { return this.rec("target", a); }
  cancelScheduledValues(...a) { return this.rec("cancel", a); }
  cancelAndHoldAtTime(...a) { return this.rec("hold", a); }
}
class Node {
  constructor(ctx, kind) { this.ctx = ctx; this.kind = kind; this.out = []; }
  connect(n) { this.out.push(n); return n; }
  disconnect() { this.out = []; }
}
class Source extends Node {
  constructor(ctx, kind) { super(ctx, kind); this.frequency = new Param(440); this.detune = new Param(0); this.playbackRate = new Param(1); this.type = "sine"; }
  start(t = 0) { this.t0 = t; this.ctx.starts.push({ t, node: this }); }
  stop(t = 0) { this.t1 = t; }
}
export class FakeAudio {
  constructor() { this.currentTime = 0; this.sampleRate = 8000; this.state = "running"; this.starts = []; this.destination = new Node(this, "dest"); }
  createGain() { const n = new Node(this, "gain"); n.gain = new Param(1); return n; }
  createOscillator() { return new Source(this, "osc"); }
  createBufferSource() { return new Source(this, "buffer"); }
  createBuffer(ch, n) { const d = Array.from({ length: ch }, () => new Float32Array(n)); return { length: n, getChannelData: i => d[i] }; }
  createBiquadFilter() { const n = new Node(this, "filter"); n.frequency = new Param(1000); n.Q = new Param(1); return n; }
  createStereoPanner() { const n = new Node(this, "pan"); n.pan = new Param(0); return n; }
  createDelay() { const n = new Node(this, "delay"); n.delayTime = new Param(0); return n; }
  createConvolver() { return new Node(this, "convolver"); }
  createWaveShaper() { return new Node(this, "shaper"); }
  createDynamicsCompressor() { const n = new Node(this, "comp"); for (const k of ["threshold", "knee", "ratio", "attack", "release"]) n[k] = new Param(0); return n; }
  resume() { return Promise.resolve(); }
  // Moves the clock to t, and ends each source that stops by then.
  advance(t) {
    this.currentTime = t;
    for (const s of this.starts) if (!s.ended && s.node.t1 != null && s.node.t1 <= t) { s.ended = true; if (s.node.onended) s.node.onended(); }
  }
}
