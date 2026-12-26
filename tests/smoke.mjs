import assert from "node:assert/strict";
import { createServer } from "node:http";
import { readFile, stat } from "node:fs/promises";
import { extname, resolve, sep } from "node:path";
import { chromium } from "playwright";

const root = resolve("_site");
const mime = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8"
};

const server = createServer(async (req, res) => {
  try {
    const pathname = decodeURIComponent(new URL(req.url, "http://127.0.0.1").pathname);
    let file = resolve(root, "." + pathname);
    if (file !== root && !file.startsWith(root + sep)) {
      res.writeHead(403).end("Forbidden");
      return;
    }
    if ((await stat(file)).isDirectory()) file = resolve(file, "index.html");
    const body = await readFile(file);
    res.writeHead(200, {
      "content-type": mime[extname(file)] || "application/octet-stream",
      "cache-control": "no-store"
    });
    res.end(body);
  } catch {
    res.writeHead(404).end("Not found");
  }
});

const errors = [];
let browser;
try {
  await new Promise((ok, fail) => {
    server.once("error", fail);
    server.listen(4173, "127.0.0.1", ok);
  });

  browser = await chromium.launch({
    headless: true,
    args: [
      "--enable-webgl",
      "--enable-unsafe-swiftshader",
      "--use-gl=angle",
      "--use-angle=swiftshader",
      "--ignore-gpu-blocklist"
    ]
  });

  const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
  page.on("pageerror", error => errors.push("pageerror: " + error.message));
  page.on("console", message => {
    if (message.type() === "error") errors.push("console: " + message.text());
  });
  page.on("requestfailed", request => errors.push("request failed: " + request.url()));

  const response = await page.goto("http://127.0.0.1:4173/", { waitUntil: "networkidle" });
  assert.equal(response.status(), 200, "game page must load");
  await page.waitForFunction(() => window.THREE && typeof window.THREE.WebGLRenderer === "function", null, { timeout: 8000 });

  // Every menu section must switch, including the settings tab.
  for (const tab of ["career", "modes", "garage", "tuning", "gear", "settings"]) {
    await page.locator('[data-tab="' + tab + '"]').click();
    await page.waitForFunction(name => !document.getElementById("tab-" + name).classList.contains("hidden"), tab);
  }

  await page.locator('[data-quality="low"]').click();
  assert.equal(await page.locator('[data-quality="low"]').evaluate(el => el.classList.contains("active")), true,
    "quality selector must respond");
  await page.locator('[data-difficulty="easy"]').click();
  assert.equal(await page.locator('[data-difficulty="easy"]').evaluate(el => el.classList.contains("active")), true,
    "difficulty selector must respond");

  await page.locator('[data-tab="career"]').click();
  await page.locator("#start").click();
  await page.waitForFunction(() => {
    const screen = document.getElementById("screen");
    return screen?.classList.contains("hidden") ||
      document.getElementById("startError") ||
      document.getElementById("bootError");
  }, null, { timeout: 8000 });

  const startState = await page.evaluate(() => ({
    started: document.getElementById("screen").classList.contains("hidden"),
    startError: document.getElementById("startError")?.textContent || "",
    bootError: document.getElementById("bootError")?.textContent || "",
    bikeX: document.querySelector("#game")?.width || 0
  }));
  assert.equal(startState.started, true,
    "race must start; diagnostics: " + (startState.startError || startState.bootError || "no message"));

  const terrainState = await page.evaluate(() => ({
    scaleY: window.__gdDiagnostics?.scaleY,
    playerY: window.__gdDiagnostics?.playerY(),
    groundY: window.__gdDiagnostics?.terrainHeight(0)
  }));
  assert.equal(terrainState.scaleY, 0.04, "vertical terrain scale must match rendered track geometry");
  assert.ok(Math.abs(terrainState.playerY - terrainState.groundY - 1.05) < 0.001,
    "bike must spawn directly above the visible terrain, not in mid-air");

  // A held gas control must affect speed, not merely change button styling.
  const gas = page.locator('[data-key="gas"]');
  await gas.dispatchEvent("pointerdown", { pointerId: 1, pointerType: "touch", isPrimary: true, button: 0 });
  await page.waitForTimeout(700);
  await gas.dispatchEvent("pointerup", { pointerId: 1, pointerType: "touch", isPrimary: true, button: 0 });
  const speed = await page.locator("#speed").textContent();
  assert.match(speed, /[1-9]\d* км\/ч/, "gas must increase bike speed");

  assert.deepEqual(errors, [], "browser must have no runtime, console or network errors");
  console.log("SMOKE TEST PASSED: Three.js loaded, menus/settings work, race starts on the terrain, gas changes speed.");
} finally {
  if (browser) await browser.close();
  await new Promise(resolveClose => server.close(resolveClose));
}
