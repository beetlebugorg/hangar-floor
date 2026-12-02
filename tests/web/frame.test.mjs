// SPDX-License-Identifier: MIT
//
// The frame budget of the floor (tests/web/frame-bench.mjs): on the largest
// day, the p95 of a frame is at most 33 ms (the floor moves at 30 frames
// a second), and the p50 of a full paint (once for each update) is at
// most 250 ms. It needs chromium; with none it says so and passes.
// It times the Tcl work of the page, not the GPU of the browser.
// Run: node tests/web/frame.test.mjs
import { spawnSync } from "node:child_process";
import { bench } from "./frame-bench.mjs";

const chromium = process.env.CHROMIUM || "chromium";
if (spawnSync(chromium, ["--version"], { encoding: "utf8" }).status !== 0) {
  console.log("tests/web/frame.test.mjs: no chromium; skipped");
  process.exit(0);
}
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };
// A busy machine (a gate, a build) can slow one run: a run over the
// budget runs one more time, and the better run counts.
const over = o => o.frame.p95 > 33 || o.paint.p50 > 250;
let out = await bench({ chromium, frames: 150 });
console.log(JSON.stringify(out));
if (over(out)) {
  const again = await bench({ chromium, frames: 150 });
  console.log("again: " + JSON.stringify(again));
  if (!over(again)) out = again;
}
check("the p95 of a frame is at most 33 ms", out.frame.p95 <= 33, out.frame);
check("the p50 of a full paint is at most 250 ms", out.paint.p50 <= 250, out.paint);
console.log(`tests/web/frame.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
