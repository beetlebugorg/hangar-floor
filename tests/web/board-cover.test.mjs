// SPDX-License-Identifier: MIT
//
// No glow of a lamp or of the office covers the flip board. At some
// widths (about 740 px, the frame of the home page of the doc site) the
// glow of the office and of the lamps reaches up into the board. The
// test opens the page with the sample data at 600, 740, 1000, and 1400
// px, and asks the canvas of the floor for each glow item that overlaps
// the board. Each one must be below the lowest item of the board in the
// stacking order. It needs chromium; with none it says so and passes.
// Run: node tests/web/board-cover.test.mjs
import { spawnSync } from "node:child_process";
import { openPage } from "./frame-bench.mjs";

const chromium = process.env.CHROMIUM || "chromium";
if (spawnSync(chromium, ["--version"], { encoding: "utf8" }).status !== 0) {
  console.log("tests/web/board-cover.test.mjs: no chromium; skipped");
  process.exit(0);
}
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + JSON.stringify(got)); } };

// Gives the width of the canvas, the count of glow items over the board,
// and the tags of each one that is above the board.
const PROBE = `
  set c $::FC
  floorpaint $c
  set all [$c find all]
  set board [$c find withtag board]
  set low [llength $all]
  foreach i $board { set low [expr {min($low, [lsearch -exact $all $i])}] }
  lassign [$c bbox board] x0 y0 x1 y1
  set over 0
  set bad {}
  foreach i [$c find overlapping $x0 $y0 $x1 $y1] {
      if {"glow" ni [$c gettags $i]} continue
      incr over
      if {[lsearch -exact $all $i] > $low} { lappend bad [lindex [$c gettags $i] 1] }
  }
  list [winfo width $c] $over [lsort -unique $bad]
`;

for (const width of [600, 740, 1000, 1400]) {
  const { js, close } = await openPage({ chromium, width, height: 800 });
  try {
    const r = await js(`hfEval(${JSON.stringify(PROBE)})`);
    // The result is a Tcl list: the width, the count, and {} or the tags.
    const m = r.ok ? r.result.match(/^(\d+) (\d+) (.*)$/) : null;
    if (m) console.log(`${width} px: canvas ${m[1]}, ${m[2]} glow items over the board`);
    check(`at ${width} px no glow covers the board`, m && (m[3] === "{}" || m[3] === ""), r.result);
  } finally {
    await close();
  }
}
console.log(`tests/web/board-cover.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
