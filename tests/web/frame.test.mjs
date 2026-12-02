// SPDX-License-Identifier: MIT
//
// The frame budget of the floor (tests/web/frame-bench.mjs): on the largest
// day, the p95 of a frame is at most 33 ms (the floor moves at 30 frames
// a second), and the p50 of a full paint (once for each update) is at
// most 250 ms. It needs chromium; with none it says so and passes.
// It times the Tcl work of the page, not the GPU of the browser. A run
// over the budget gets two more runs, and the median of the three counts.
// Run: node tests/web/frame.test.mjs
import { spawnSync } from "node:child_process";
import { loadavg, cpus } from "node:os";
import { bench } from "./frame-bench.mjs";

const chromium = process.env.CHROMIUM || "chromium";
if (spawnSync(chromium, ["--version"], { encoding: "utf8" }).status !== 0) {
  console.log("tests/web/frame.test.mjs: no chromium; skipped");
  process.exit(0);
}
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };
// A busy machine (a gate, a build, a browser of another job) can slow
// one run. A run over the budget runs two more times, and the median of
// the three runs counts, for each number: one slow run cannot fail the
// test, and a slow page fails two runs of three. A failure prints the
// load of the machine, so that a reader can tell the two cases apart.
const over = o => o.frame.p95 > 33 || o.paint.p50 > 250;
const median = xs => [...xs].sort((a, b) => a - b)[1];
let out = await bench({ chromium, frames: 150 });
console.log(JSON.stringify(out));
if (over(out)) {
  const runs = [out];
  for (let i = 0; i < 2; i++) {
    runs.push(await bench({ chromium, frames: 150 }));
    console.log("again: " + JSON.stringify(runs[runs.length - 1]));
  }
  out = {
    frame: { p50: median(runs.map(r => r.frame.p50)), p95: median(runs.map(r => r.frame.p95)) },
    paint: { p50: median(runs.map(r => r.paint.p50)), p95: median(runs.map(r => r.paint.p95)) },
  };
  console.log("median of 3: " + JSON.stringify(out));
  if (over(out)) console.log(`load: ${loadavg().map(x => x.toFixed(1)).join(" ")} (1, 5, 15 min) on ${cpus().length} CPUs`);
}
check("the p95 of a frame is at most 33 ms", out.frame.p95 <= 33, out.frame);
check("the p50 of a full paint is at most 250 ms", out.paint.p50 <= 250, out.paint);
console.log(`tests/web/frame.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
