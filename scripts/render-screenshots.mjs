#!/usr/bin/env node
/**
 * Renders a clean reference screenshot of Plush Shell (`plush-overview-dark.png`)
 * using headless Chrome/Edge with Consolas typography and the "Plush Calm" scheme.
 */

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");
const outDir = path.join(repoRoot, "docs", "images");

function findBrowser() {
  const candidates =
    process.platform === "win32"
      ? [
          "C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe",
          "C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe",
          "C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe",
        ]
      : [
          "/usr/bin/google-chrome",
          "/usr/bin/chromium",
          "/usr/bin/chromium-browser",
          "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
        ];
  for (const c of candidates) {
    if (fs.existsSync(c)) return c;
  }
  throw new Error("No headless Chromium/Chrome/Edge executable found.");
}

const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body {
    background: #07090d;
    color: #cfd6de;
    font-family: "Segoe UI", system-ui, sans-serif;
    -webkit-font-smoothing: antialiased;
  }
  .canvas { padding: 28px 32px; }
  .head {
    display: flex;
    justify-content: space-between;
    align-items: baseline;
    margin-bottom: 16px;
  }
  .head h1 { font-size: 18px; font-weight: 600; color: #e6ecf2; }
  .head .meta { font-size: 12px; color: #8c97a7; }
  .term {
    background: #0b0e12;
    border: 1px solid #222a34;
    border-radius: 10px;
    overflow: hidden;
    box-shadow: 0 10px 28px rgba(0,0,0,0.45);
  }
  .bar {
    background: #12171e;
    border-bottom: 1px solid #222a34;
    padding: 8px 14px;
    display: flex;
    justify-content: space-between;
    align-items: center;
    font-size: 12px;
    color: #9aa8bc;
  }
  .dots { display: inline-flex; gap: 6px; margin-right: 10px; }
  .dot { width: 9px; height: 9px; border-radius: 50%; display: inline-block; }
  .bar .left { display: flex; align-items: center; font-weight: 600; }
  .bar .scheme { font-family: Consolas, monospace; font-size: 11px; color: #7d8b9e; }
  pre.tty {
    font-family: Consolas, "Cascadia Mono", ui-monospace, monospace;
    font-size: 13px;
    line-height: 1.48;
    padding: 16px 20px;
    white-space: pre;
    color: #cfd6de;
  }
  .b { font-weight: 700; }
  .d { color: #6d798a; }
  .l4 { color: #8c97a7; }
  .u { text-decoration: underline; text-underline-offset: 2px; }
  .sage { color: #82bf9e; }
  .teal { color: #70aeb2; }
  .slate { color: #76a6bd; }
  .ok { color: #7eb88e; }
  .rule { color: #2b3440; display: block; overflow: hidden; white-space: nowrap; }
  .swatches {
    margin-top: 16px;
    display: grid;
    grid-template-columns: repeat(8, 1fr);
    gap: 8px;
  }
  .sw {
    background: #0f1319;
    border: 1px solid #222a34;
    border-radius: 6px;
    padding: 7px 9px;
    font-family: Consolas, monospace;
    font-size: 11px;
    display: flex;
    align-items: center;
    gap: 7px;
    color: #9aa8bc;
  }
  .chip { width: 12px; height: 12px; border-radius: 3px; flex-shrink: 0; }
</style>
</head>
<body>
  <div class="canvas">
    <div class="head">
      <h1>Plush Shell — Reference Overview</h1>
      <div class="meta">Hairline prompt divider · Hover-only Explorer folder link · Scoped live menu checkmarks · Plush Calm 16-color theme</div>
    </div>
    <section class="term">
      <div class="bar">
        <div class="left">
          <span class="dots">
            <span class="dot" style="background:#b87270"></span>
            <span class="dot" style="background:#bca875"></span>
            <span class="dot" style="background:#76b08e"></span>
          </span>
          <span>Plush Shell</span>
        </div>
        <span class="scheme">Consolas · scheme: Plush Calm (#0B0E12)</span>
      </div>
      <pre class="tty"><span class="b teal">Plush Shell</span> <span class="d">(plush 0.4.0)</span> <span class="d">—</span> FreeCLI interactive shell
<span class="d">Type help for usage, lang to switch language, or exit to quit.</span>
<span class="rule">────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────</span>
<span class="d">🌐 en-US   📁 Z:\\code\\freecli\\plush</span>
<span class="d">&gt; lang</span>
<span class="d">Active language: 🌐 en-US</span>
<span class="d">  1  🌍 Africa</span>
<span class="d">✓ 2  🌎 Americas</span>
<span class="d">  3  🌏 Asia</span>
<span class="d">  4  🌍 Europe</span>
<span class="d">  5  🌏 Oceania</span>
<span class="rule">────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────</span>
<span class="d">🌐 en-US   📁 Z:\\code\\freecli\\plush</span>
<span class="d">&gt; lang Americas</span>
Americas:
    1  <span class="sage">en-US</span>   English (United States)
  <span class="b ok">✓</span> 2  <span class="sage">en-CA</span>   <span class="b">English (Canada)</span>                     <span class="d">← live green checkmark on hover</span>
    3  <span class="sage">es-MX</span>   español (México)          <span class="l4">Spanish (Mexico)</span>
    4  <span class="sage">es-AR</span>   español (Argentina)       <span class="l4">Spanish (Argentina)</span>
    5  <span class="sage">pt-BR</span>   português (Brasil)        <span class="l4">Portuguese (Brazil)</span>
    6  <span class="sage">fr-CA</span>   français (Canada)         <span class="l4">French (Canada)</span>
<span class="rule">────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────</span>
<span>🌐 en-US</span>   <span class="u slate">📁 Z:\\code\\freecli\\plush</span>               <span class="d">← underlined file:/// link only while hovered</span>
&gt; ls
<span class="slate">assets/</span>  <span class="slate">config/</span>  <span class="slate">docs/</span>  <span class="slate">packaging/</span>  <span class="slate">source/</span>  <span class="slate">tests/</span>  README.md  dub.sdl  <span class="sage">plush.exe*</span>
<span class="d">Type a command, or click the globe / folder above.</span></pre>
    </section>
    <div class="swatches">
      <div class="sw"><span class="chip" style="background:#1A2028"></span>black</div>
      <div class="sw"><span class="chip" style="background:#B87270"></span>red</div>
      <div class="sw"><span class="chip" style="background:#76B08E"></span>green</div>
      <div class="sw"><span class="chip" style="background:#BCA875"></span>yellow</div>
      <div class="sw"><span class="chip" style="background:#6E9AB5"></span>blue</div>
      <div class="sw"><span class="chip" style="background:#9F8BB5"></span>purple</div>
      <div class="sw"><span class="chip" style="background:#69A5AA"></span>cyan</div>
      <div class="sw"><span class="chip" style="background:#C3CCD6"></span>white</div>
    </div>
  </div>
</body>
</html>`;

function main() {
  fs.mkdirSync(outDir, { recursive: true });
  const browser = findBrowser();
  const outPng = path.join(outDir, "plush-overview-dark.png");
  const tmpHtml = path.join(os.tmpdir(), `plush-shot-${Date.now()}.html`);
  fs.writeFileSync(tmpHtml, html, "utf8");
  try {
    const fileUrl = "file:///" + tmpHtml.replace(/\\/g, "/");
    const r = spawnSync(
      browser,
      [
        "--headless=new",
        "--disable-gpu",
        "--hide-scrollbars",
        "--no-sandbox",
        "--window-size=1180,805",
        `--screenshot=${outPng}`,
        fileUrl,
      ],
      { windowsHide: true, timeout: 30000 }
    );
    if (r.status !== 0 || !fs.existsSync(outPng)) {
      throw new Error(`Screenshot failed: ${r.stderr?.toString() || r.status}`);
    }
    console.log(`Rendered ${path.basename(outPng)} (${fs.statSync(outPng).size} bytes)`);
  } finally {
    try { fs.unlinkSync(tmpHtml); } catch {}
  }
}

main();
