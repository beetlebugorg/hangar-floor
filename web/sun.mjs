// SPDX-License-Identifier: MIT
//
// The sun and the moon for the sky of the floor, as pure functions of the
// time and the place. No dependency; tests/web/sun.test.mjs checks them.

// The sun at a place (lat and lon in degrees), from the low-precision NOAA
// equations: the Julian century, the mean longitude and anomaly, the equation of center,
// the declination and the equation of time, then the hour angle, the
// elevation (with refraction near the horizon), and the azimuth from north
// through east. Sunrise and sunset are for an elevation of -0.833 degrees on
// the local solar day of dateMs. A pure function with no dependency.
export function sunAt(dateMs, lat, lon) {
  const R = Math.PI / 180;
  const solar = ms => {
    const jc = (ms / 86400000 + 2440587.5 - 2451545) / 36525;
    const L0 = ((280.46646 + jc * (36000.76983 + jc * 0.0003032)) % 360 + 360) % 360;
    const M = 357.52911 + jc * (35999.05029 - 0.0001537 * jc);
    const e = 0.016708634 - jc * (0.000042037 + 0.0000001267 * jc);
    const C = Math.sin(M * R) * (1.914602 - jc * (0.004817 + 0.000014 * jc)) + Math.sin(2 * M * R) * (0.019993 - 0.000101 * jc) + Math.sin(3 * M * R) * 0.000289;
    const om = 125.04 - 1934.136 * jc;
    const lam = L0 + C - 0.00569 - 0.00478 * Math.sin(om * R);
    const eps = 23 + (26 + (21.448 - jc * (46.815 + jc * (0.00059 - jc * 0.001813))) / 60) / 60 + 0.00256 * Math.cos(om * R);
    const decl = Math.asin(Math.sin(eps * R) * Math.sin(lam * R)) / R;
    const y = Math.tan(eps / 2 * R) ** 2;
    const eqt = 4 / R * (y * Math.sin(2 * L0 * R) - 2 * e * Math.sin(M * R) + 4 * e * y * Math.sin(M * R) * Math.cos(2 * L0 * R) - 0.5 * y * y * Math.sin(4 * L0 * R) - 1.25 * e * e * Math.sin(2 * M * R));
    return { decl, eqt };
  };
  const { decl, eqt } = solar(dateMs);
  const utcMin = ((dateMs / 60000) % 1440 + 1440) % 1440;
  let ha = (utcMin + eqt + 4 * lon) / 4 - 180;
  ha = ((ha + 540) % 360) - 180;
  const cz = Math.min(1, Math.max(-1, Math.sin(lat * R) * Math.sin(decl * R) + Math.cos(lat * R) * Math.cos(decl * R) * Math.cos(ha * R)));
  const zen = Math.acos(cz) / R;
  let elev = 90 - zen;
  // The refraction of the air lifts the sun near the horizon (NOAA).
  const te = Math.tan(elev * R);
  let refr = 0;
  if (elev > 85) refr = 0;
  else if (elev > 5) refr = 58.1 / te - 0.07 / te ** 3 + 0.000086 / te ** 5;
  else if (elev > -0.575) refr = 1735 + elev * (-518.2 + elev * (103.4 + elev * (-12.79 + elev * 0.711)));
  else refr = -20.772 / te;
  elev += refr / 3600;
  let az = Math.acos(Math.min(1, Math.max(-1, (Math.sin(lat * R) * Math.cos(zen * R) - Math.sin(decl * R)) / (Math.cos(lat * R) * Math.sin(zen * R))))) / R;
  az = ha > 0 ? (az + 180) % 360 : (540 - az) % 360;
  // The local solar day: noon, then the hour angle of the rise and the set.
  const day0 = Math.floor((dateMs + lon * 240000) / 86400000) * 86400000;
  const n = solar(day0 + (720 - 4 * lon) * 60000);
  const noon = day0 + (720 - 4 * lon - n.eqt) * 60000;
  const x = Math.cos(90.833 * R) / (Math.cos(lat * R) * Math.cos(n.decl * R)) - Math.tan(lat * R) * Math.tan(n.decl * R);
  const H = x >= 1 ? 0 : x <= -1 ? 180 : Math.acos(x) / R;
  const noonElev = 90 - Math.abs(lat - n.decl);
  return { elev, az, rise: noon - 4 * H * 60000, noon, set: noon + 4 * H * 60000, noonElev };
}
// The phase of the moon from a known new moon (2000-01-06 18:14 UTC): 0 new, 0.5 full.
export function moonPhase(dateMs) {
  const days = dateMs / 86400000 + 2440587.5 - 2451550.1;
  return ((days / 29.530588853) % 1 + 1) % 1;
}
