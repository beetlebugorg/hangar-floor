// SPDX-License-Identifier: MIT
//
// The frame benchmark of the floor: the status page in a headless
// Chromium with the largest day (40 crates, 3 gates, 3 helpers, the large
// burn-down chart open). It times the Tcl work of the page in the page,
// with no wait for the GPU:
//
//   frame  one frame of 30 a second: the motion (fmotion), and the step
//          of the world (floorstep, ten a second) on each third frame;
//   paint  a full drawing of the floor (floorpaint), as on new data.
//
// It prints p50 and p95 of each, in ms, as one JSON line. With --budget
// FRAME,PAINT it exits 1 when the p95 of a frame or the p50 of a paint
// is over its budget. The floor moves at 30 frames a second, so a frame
// has 33 ms; a paint comes once for each new update.
//
//   node tests/web/frame-bench.mjs ?--chromium PATH? ?--frames N? ?--budget 33,250? ?--probe 'SCRIPT;;SCRIPT'?
//
// --probe times each Tcl script of the list in the page (the median of
// 11 runs), to find the part of a frame or a paint that costs the most.
//
// It serves the built page (skills/hangar-floor/assets/site) from a copy
// in a new folder on 127.0.0.1, and stops its own server and browser.
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { mkdtempSync, cpSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname, extname } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const opt = { chromium: "chromium", frames: 300, budget: "", probe: "" };
for (let i = 2; i < process.argv.length; i += 2) opt[process.argv[i].replace(/^--/, "")] = process.argv[i + 1];
const sleep = ms => new Promise(r => setTimeout(r, ms));

// The largest day, from the sample data of the page.
export function bigDay(d) {
  const f = d.floor;
  const stages = ["bench", "bench", "gate", "gate", "ci", "shipped", "shipped", "back"];
  const repos = Object.keys(d.main.repos);
  const gates = ["lumen", "lumen-web", "docs"];
  f.prs = Array.from({ length: 40 }, (_, k) => {
    const stage = stages[k % stages.length];
    const p = { repo: repos[k % repos.length], n: 100 + k, who: ["W", "M", "L"][k % 3], stage, t: "A crate of the largest day, number " + (100 + k), since: f.updated, note: "" };
    if (stage === "gate") p.gate = gates[k % 3];
    return p;
  });
  f.gates = gates.map((id, k) => ({ id, label: id, lamp: ["amber", "red", "green"][k], note: "the gate " + id, since: f.updated, checks: { done: 10 * k, total: 41 }, failed: k === 1 ? "lint" : "" }));
  f.work.L = { t: "Gate of three PRs, then merge", helpers: [1, 2, 3].map(k => ({ t: "A helper " + k, repo: repos[0], n: 200 + k })) };
  return d;
}

const pct = (a, p) => { const s = [...a].sort((x, y) => x - y); return s[Math.min(s.length - 1, Math.floor(p * s.length))]; };

// Opens the built page in a headless Chromium of WIDTH x HEIGHT with the
// data that DATA makes from the sample data, and gives { js, close }:
// js runs an expression in the page and gives its value. The page has
// hfBench and hfEval (web/main.mjs) when it starts.
export async function openPage({ chromium = "chromium", width = 1600, height = 900, data = d => d } = {}) {
  const dir = mkdtempSync(join(tmpdir(), "hf-bench-"));
  const site = join(dir, "site");
  cpSync(join(ROOT, "skills", "hangar-floor", "assets", "site"), site, { recursive: true });
  writeFileSync(join(site, "data.json"), JSON.stringify(data(JSON.parse(readFileSync(join(site, "data.json"), "utf8")))));
  const types = { ".html": "text/html", ".js": "text/javascript", ".mjs": "text/javascript", ".wasm": "application/wasm", ".json": "application/json", ".tcl": "text/plain" };
  const server = createServer((q, r) => {
    const p = join(site, decodeURIComponent(new URL(q.url, "http://x").pathname).replace(/\.\./g, "") || "index.html");
    try { const b = readFileSync(p.endsWith("/") ? p + "index.html" : p); r.writeHead(200, { "content-type": types[extname(p)] || "application/octet-stream" }); r.end(b); } catch { r.writeHead(404); r.end(); }
  });
  await new Promise(r => server.listen(0, "127.0.0.1", r));
  const port = server.address().port;
  const browser = spawn(chromium, ["--headless=new", "--no-sandbox", "--enable-unsafe-swiftshader", "--hide-scrollbars", "--user-data-dir=" + join(dir, "prof"), "--remote-debugging-port=0", `--window-size=${width},${height}`, "about:blank"], { stdio: ["ignore", "ignore", "pipe"] });
  let ws = null;
  const close = async () => {
    try { ws && ws.close(); } catch (_) {}
    browser.kill();
    server.close();
    await sleep(300);
    rmSync(dir, { recursive: true, force: true });
  };
  try {
    const wsURL = await new Promise((res, rej) => {
      let buf = "";
      browser.stderr.on("data", c => { buf += c; const m = buf.match(/ws:\/\/[^\s]+/); if (m) res(m[0]); });
      browser.on("exit", () => rej(new Error("chromium stopped")));
      setTimeout(() => rej(new Error("chromium gave no address")), 20000);
    });
    const base = wsURL.replace(/^ws/, "http").replace(/\/devtools.*$/, "");
    const page = (await (await fetch(base + "/json/list")).json()).find(t => t.type === "page");
    ws = new WebSocket(page.webSocketDebuggerUrl);
    await new Promise(r => ws.onopen = r);
    let id = 0; const wait = new Map();
    ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && wait.has(m.id)) { wait.get(m.id)(m); wait.delete(m.id); } };
    const send = (method, params = {}) => new Promise(r => { const i = ++id; wait.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
    const js = async expr => { const r = await send("Runtime.evaluate", { expression: expr, returnByValue: true, awaitPromise: true }); if (r.result.exceptionDetails) throw new Error(JSON.stringify(r.result.exceptionDetails).slice(0, 400)); return r.result.result.value; };
    await send("Page.navigate", { url: `http://127.0.0.1:${port}/index.html?bench` });
    for (let i = 0; i < 120 && !(await js("typeof window.hfBench === 'function'")); i++) await sleep(250);
    if (!(await js("typeof window.hfBench === 'function'"))) throw new Error("the page did not start");
    await sleep(1500);
    return { js, close };
  } catch (e) {
    await close();
    throw e;
  }
}

export async function bench({ chromium = "chromium", frames = 300, probe = "" } = {}) {
  const { js, close } = await openPage({ chromium, data: bigDay });
  try {
    // The large chart open, then the runs. A paint waits for one frame of
    // the browser after it, as a paint on new data does.
    await js("hfBench('fburnbig toggle')");
    const paint = await js(`(async () => {
      const a = [];
      for (let i = 0; i < 20; i++) { a.push(hfBench('floorpaint $::FC')); await new Promise(r => setTimeout(r, 0)); }
      return a; })()`);
    const frame = await js(`(() => {
      const a = [];
      for (let i = 0; i < ${frames}; i++) a.push(hfBench(i % 3 === 0 ? 'fmotion 0.0333; fworld' : 'fmotion 0.0333'));
      return a; })()`);
    // --probe: the median time of each Tcl script of a list (;; between).
    const probes = {};
    for (const p of probe ? probe.split(";;") : []) probes[p] = +(await js(`(() => { const a = []; for (let i = 0; i < 11; i++) a.push(hfBench(${JSON.stringify(p)})); a.sort((x, y) => x - y); return a[5]; })()`)).toFixed(2);
    const r = { paint, frame };
    return { frame: { p50: +pct(r.frame, 0.5).toFixed(2), p95: +pct(r.frame, 0.95).toFixed(2) }, paint: { p50: +pct(r.paint, 0.5).toFixed(2), p95: +pct(r.paint, 0.95).toFixed(2) }, frames: r.frame.length, ...(probe ? { probes } : {}) };
  } finally {
    await close();
  }
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const out = await bench({ chromium: opt.chromium, frames: Number(opt.frames), probe: opt.probe });
  console.log(JSON.stringify(out));
  if (opt.budget) {
    const [bf, bp] = opt.budget.split(",").map(Number);
    if (out.frame.p95 > bf || out.paint.p50 > bp) { console.log(`over the budget: frame p95 ${out.frame.p95} > ${bf} or paint p50 ${out.paint.p50} > ${bp}`); process.exit(1); }
  }
}
