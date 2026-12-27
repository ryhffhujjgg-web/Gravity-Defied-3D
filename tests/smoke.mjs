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
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.sunShadowEnabled()), false, "low quality must disable sun shadows");
  await page.locator('[data-quality="medium"]').click();
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.sunShadowEnabled()), true, "medium quality must restore sun shadows");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.pixelRatio()), await page.evaluate(() => Math.min(window.devicePixelRatio || 1, 1)), "medium quality must use its consistent render scale");
  await page.locator('[data-quality="low"]').click();
  await page.locator('[data-difficulty="easy"]').click();
  assert.equal(await page.locator('[data-difficulty="easy"]').evaluate(el => el.classList.contains("active")), true,
    "difficulty selector must respond");

  await page.locator('[data-tab="career"]').click();
  const initialGpuMemory = await page.evaluate(() => window.__gdDiagnostics?.gpuMemory());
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
    rideY: window.__gdDiagnostics?.bikeRideHeight(0),
    groundY: window.__gdDiagnostics?.terrainHeight(0),
    wheelRadius: window.__gdDiagnostics?.wheelRadius,
    terrainRange: Math.max(...Array.from({length: 100}, (_, i) =>
      window.__gdDiagnostics.terrainHeight(i * window.__gdDiagnostics.trackLength() / 99))) -
      Math.min(...Array.from({length: 100}, (_, i) =>
      window.__gdDiagnostics.terrainHeight(i * window.__gdDiagnostics.trackLength() / 99)))
  }));
  assert.equal(terrainState.scaleY, 0.04, "original Gravity Defied vertical scale must be preserved");
  assert.ok(terrainState.terrainRange > 7.5 && terrainState.terrainRange < 8.0, "the complete original Intro profile must remain unflattened from its first to last point");
  assert.ok(Math.abs(await page.evaluate(() => window.__gdDiagnostics.trackLength()) - 47.12) < 0.001, "Intro must span the complete original point range");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.trackCount()), 1, "only the reference level must be selectable during prototype work");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.cameraType()), "orthographic", "reference level must use a stable side-view camera");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.cameraViewHeight), 17, "reference camera framing must use a fixed world-space height");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.physicsStep), 1 / 120, "bike physics must run at a fixed 120 Hz step");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.bikeTreadInstanceCount()), 48, "both wheels must batch 24 tread blocks each");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.wheelSpokeBatchCount()), 2, "each wheel must use one batched spoke line");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.instancedTreeCount()), 190, "forest trees must render in two instanced batches");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.mountainLayerCount()), 2, "reference scene must have exactly two distant mountain layers");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.terrainHasTexture()), true, "reference terrain must use its procedural dirt texture");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.skyHasTexture()), true, "reference scene must render a textured sky background");
  assert.equal(await page.evaluate(() => window.__gdDiagnostics?.terrainTextureRepeat()), 0.5, "terrain texture must tile over the course instead of stretching across the full level");
  await page.waitForTimeout(120);
  const gpuMemory = await page.evaluate(() => window.__gdDiagnostics?.gpuMemory());
  assert.ok(gpuMemory && initialGpuMemory && gpuMemory.textures === initialGpuMemory.textures, "scene rebuild must dispose the previous terrain texture");
  assert.equal(gpuMemory.geometries, initialGpuMemory.geometries, "scene rebuild must release previous terrain and scenery geometries");
  assert.ok(Math.abs(terrainState.playerY - terrainState.rideY) < 0.001,
    "bike must spawn at wheel-radius clearance above the terrain");
  assert.ok(terrainState.wheelRadius > 0.6, "wheel contact must use the actual tire radius");

  // A held gas control must affect speed, not merely change button styling.
  const gas = page.locator('[data-key="gas"]');
  await gas.dispatchEvent("pointerdown", { pointerId: 1, pointerType: "touch", isPrimary: true, button: 0 });
  await page.waitForTimeout(700);
  await gas.dispatchEvent("pointerup", { pointerId: 1, pointerType: "touch", isPrimary: true, button: 0 });
  const speed = await page.locator("#speed").textContent();
  const physicsState = await page.evaluate(() => ({
    speed: window.__gdDiagnostics?.speed(),
    angle: window.__gdDiagnostics?.angle(),
    grounded: window.__gdDiagnostics?.grounded(),
    crashed: window.__gdDiagnostics?.crashed(),
    x: window.__gdDiagnostics?.playerX(),
    y: window.__gdDiagnostics?.playerY()
  }));
  assert.match(speed, /[1-9]\d* км\/ч/, "gas must increase bike speed; HUD=" + speed + "; physics=" + JSON.stringify(physicsState));

  assert.deepEqual(errors, [], "browser must have no runtime, console or network errors");
  console.log("SMOKE TEST PASSED: Three.js loaded, menus/settings work, race starts on the terrain, gas changes speed.");
} finally {
  if (browser) await browser.close();
  await new Promise(resolveClose => server.close(resolveClose));
}
