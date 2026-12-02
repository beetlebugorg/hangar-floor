// SPDX-License-Identifier: MIT
//
// The sun and the moon of web/sun.mjs against known times for Washington,
// DC (NOAA), and the north and south of a sky. Run: node tests/web/sun.test.mjs
import { sunAt, moonPhase } from "../../web/sun.mjs";

const DC = [38.9072, -77.0369];
const et = ms => new Date(ms).toLocaleTimeString("en-US", { hour: "numeric", minute: "2-digit", timeZone: "America/New_York" });
const mins = (ms, h, m, off) => { const d = new Date(ms); const t = (d.getUTCHours() + off) * 60 + d.getUTCMinutes() + d.getUTCSeconds() / 60; return ((t % 1440) + 1440) % 1440 - (h * 60 + m); };
let fail = 0, n = 0;
const check = (label, ok, got) => { n++; if (!ok) { fail++; console.log("FAIL " + label + " -> " + got); } };
for (const [day, off, exp] of [["2026-12-02T17:00:00Z", -5, { rise: [7, 9], noon: [11, 57], set: [16, 46], el: 29 }], ["2026-06-21T16:00:00Z", -4, { rise: [5, 43], set: [20, 37], el: 74.5 }]]) {
  const s = sunAt(Date.parse(day), ...DC);
  for (const k of ["rise", "noon", "set"]) {
    if (!exp[k]) continue;
    const d = mins(s[k], exp[k][0], exp[k][1], off);
    check(`${day.slice(0, 10)} ${k}`, Math.abs(d) <= 3, et(s[k]) + ` (${d.toFixed(1)} min)`);
  }
  const at = sunAt(s.noon, ...DC);
  check(`${day.slice(0, 10)} noon elevation ${exp.el}`, Math.abs(at.elev - exp.el) <= 0.5, at.elev.toFixed(2));
}
const a = sunAt(Date.parse("2026-12-02T14:00:00Z"), ...DC), b = sunAt(Date.parse("2026-12-02T20:00:00Z"), ...DC);
check("the morning sun in the east, the afternoon sun in the west", a.az > 90 && a.az < 180 && b.az > 180 && b.az < 270, `${a.az.toFixed(1)} / ${b.az.toFixed(1)}`);
check("at 2 am the sun is far below", sunAt(Date.parse("2026-12-02T07:00:00Z"), ...DC).elev < -40, "");
// Berlin at its noon in December: a low sun in the south.
const berlin = sunAt(Date.parse("2026-12-02T11:10:00Z"), 52.52, 13.405);
check("Berlin noon in December", berlin.elev > 12 && berlin.elev < 17 && Math.abs(berlin.az - 180) < 10, berlin.elev.toFixed(1) + " / " + berlin.az.toFixed(1));
const fm = moonPhase(Date.parse("2026-12-24T01:28:00Z")), nm = moonPhase(Date.parse("2026-12-09T00:52:00Z"));
check("a full moon on 2026-12-24", Math.abs(fm - 0.5) < 0.03, fm.toFixed(3));
check("a new moon on 2026-12-09", Math.min(nm, 1 - nm) < 0.03, nm.toFixed(3));
console.log(`tests/web/sun.test.mjs: ${n} checks, ${fail} failed`);
process.exit(fail ? 1 : 0);
