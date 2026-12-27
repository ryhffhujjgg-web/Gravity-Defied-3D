import assert from "node:assert/strict";
import { createServer } from "node:http";
import { readFile, stat } from "node:fs/promises";
import { extname, resolve, sep } from "node:path";
import { chromium } from "playwright";

const root = resolve("_site");
const mime = { ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".css": "text/css; charset=utf-8", ".wasm": "application/wasm" };
const server = createServer(async (req, res) => {
  try {
    const pathname = decodeURIComponent(new URL(req.url, "http://127.0.0.1").pathname);
    const filePath = resolve(root, "." + pathname);
    if (filePath !== root && !filePath.startsWith(root + sep)) return res.writeHead(403).end();
    const file = (await stat(filePath)).isDirectory() ? resolve(filePath, "index.html") : filePath;
    res.writeHead(200, { "content-type": mime[extname(file)] || "application/octet-stream" });
    res.end(await readFile(file));
  } catch { res.writeHead(404).end("Not found"); }
});

let browser;
const errors = [];
try {
  await new Promise((resolveListen, reject) => {
    server.once("error", reject);
    server.listen(4174, "127.0.0.1", resolveListen);
  });
  browser = await chromium.launch({ headless: true, args: ["--enable-webgl", "--enable-unsafe-swiftshader", "--use-gl=angle", "--use-angle=swiftshader", "--ignore-gpu-blocklist"] });
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 } });
  page.on("pageerror", (e) => errors.push(e.message));
  page.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
  const response = await page.goto("http://127.0.0.1:4174/prototype.html", { waitUntil: "networkidle" });
  assert.equal(response.status(), 200);
  await page.waitForFunction(() => document.querySelector("#loading")?.hidden === true, null, { timeout: 15000 });
  const startupError = await page.locator("#error").textContent();
  assert.equal(await page.locator("#error").isVisible(), false, `prototype startup failed: ${startupError}`);
  await page.waitForFunction(() => document.querySelector("#speed")?.textContent?.includes("КМ/Ч"), null, { timeout: 5000 });
  await page.waitForFunction(() => document.querySelector("#game-root")?.getAttribute("data-model-loaded") === "true", null, { timeout: 10000 });
  assert.equal(await page.locator("#game-root").getAttribute("data-wheel-count"), "2", "both motorcycle wheels must be present");
  await page.waitForFunction(() => {
    const root = document.querySelector("#game-root");
    return root?.dataset.frontWheelClearance !== undefined && root?.dataset.lockedRoll !== undefined;
  }, null, { timeout: 5000 });
  const wheelClearance = Number(await page.locator("#game-root").getAttribute("data-front-wheel-clearance"));
  assert.ok(wheelClearance > 0.30 && wheelClearance < 0.70, `front wheel hub must remain about one wheel-radius above the trail, got ${wheelClearance.toFixed(3)} m`);
  const lockedRoll = Number(await page.locator("#game-root").getAttribute("data-locked-roll"));
  assert.ok(lockedRoll < 0.001, `side roll must remain locked, got quaternion drift ${lockedRoll}`);
  const initialWheelRotation = Number(await page.locator("#game-root").getAttribute("data-front-wheel-rotation"));
  const initialWorldX = Number(await page.locator("#game-root").getAttribute("data-world-x"));
  const throttle = page.locator('[data-control="throttle"]');
  await throttle.hover();
  await page.mouse.down();
  await page.waitForTimeout(3200);
  const renderedSamples = await page.evaluate(async () => {
    const values = [];
    const start = performance.now();
    while (performance.now() - start < 1200) {
      await new Promise(requestAnimationFrame);
      const x = Number(document.querySelector("#game-root")?.getAttribute("data-render-world-x"));
      if (Number.isFinite(x)) values.push({ time: performance.now(), x });
    }
    return values;
  });
  await page.mouse.up();
  await page.waitForFunction(
    () => document.querySelector("#game-root")?.getAttribute("data-throttle-pressed") === "false",
    null,
    { timeout: 2000 },
  );
  assert.ok(renderedSamples.length > 3, "render interpolation must publish frame positions");
  const frameSpeeds = renderedSamples.slice(1).map((sample, index) => {
    const previous = renderedSamples[index];
    const elapsed = (sample.time - previous.time) / 1000;
    return elapsed > 0 ? (sample.x - previous.x) / elapsed : 0;
  });
  assert.ok(
    Math.max(...frameSpeeds) < 18,
    `rendered motion must stay below 18 m/s without position spikes, got ${Math.max(...frameSpeeds).toFixed(2)} m/s`,
  );
  assert.ok(Math.min(...frameSpeeds) > -0.5, "forward throttle must not produce sudden backwards render motion");
  const speed = Number((await page.locator("#speed").textContent()).match(/\d+/)?.[0] || 0);
  assert.ok(speed > 0, "throttle must accelerate the motorcycle");
  assert.ok(speed <= 50, `motorcycle speed must be physically capped near 49 km/h, got ${speed}`);
  const movedWorldX = Number(await page.locator("#game-root").getAttribute("data-world-x"));
  const movedWheelRotation = Number(await page.locator("#game-root").getAttribute("data-front-wheel-rotation"));
  assert.ok(movedWorldX > initialWorldX + 1, "motorcycle must advance along the mountain trail");
  assert.ok(Math.abs(movedWheelRotation - initialWheelRotation) > 0.1, "front wheel must visibly rotate while moving");
  const chassisY = Number(await page.locator("#game-root").getAttribute("data-world-y"));
  assert.ok(chassisY > -2, `motorcycle chassis must remain above the terrain, got Y=${chassisY}`);
  const brake = page.locator('[data-control="brake"]');
  await brake.hover();
  await page.mouse.down();
  await page.waitForFunction(
    () => document.querySelector("#game-root")?.getAttribute("data-brake-pressed") === "true",
    null,
    { timeout: 2000 },
  );
  const speedBeforeBrake = Number(await page.locator("#game-root").getAttribute("data-physics-speed-longitudinal"));
  await page.waitForTimeout(700);
  const speedAfterBrake = Number(await page.locator("#game-root").getAttribute("data-physics-speed-longitudinal"));
  await page.mouse.up();
  assert.ok(Number.isFinite(speedBeforeBrake) && Number.isFinite(speedAfterBrake), "signed longitudinal speed diagnostics must be numeric");
  const throttleStillPressed = await page.locator("#game-root").getAttribute("data-throttle-pressed");
  const brakeStillPressed = await page.locator("#game-root").getAttribute("data-brake-pressed");
  const brakedSpeed = Number((await page.locator("#speed").textContent()).match(/\d+/)?.[0] || 0);
  assert.ok(
    Math.abs(speedAfterBrake) < Math.abs(speedBeforeBrake) - 0.25,
    `brake input must reduce physical speed (signed ${speedBeforeBrake.toFixed(2)} -> ${speedAfterBrake.toFixed(2)} m/s; throttle=${throttleStillPressed}, brake=${brakeStillPressed})`,
  );
  assert.ok(
    Math.sign(speedAfterBrake) === Math.sign(speedBeforeBrake) || Math.abs(speedAfterBrake) < 0.15,
    `braking must not reverse the motorcycle (signed ${speedBeforeBrake.toFixed(2)} -> ${speedAfterBrake.toFixed(2)} m/s)`,
  );
  assert.ok(brakedSpeed < speed, `brake must reduce HUD speed (${speed} -> ${brakedSpeed} km/h)`);
  const rootElement = page.locator("#game-root");
  const resetCountBefore = Number(await rootElement.getAttribute("data-reset-count") || 0);
  assert.ok(await page.locator("#restart").count(), "restart control must be available");
  await page.locator("#restart").click();
  await page.waitForFunction((previousCount) => {
    const root = document.querySelector("#game-root");
    return Number(root?.getAttribute("data-reset-count") || 0) > previousCount;
  }, resetCountBefore, { timeout: 2000 });
  const resetX = Number(await rootElement.getAttribute("data-reset-world-x"));
  const resetSpeed = Number(await rootElement.getAttribute("data-reset-speed"));
  assert.ok(Math.abs(resetX - (-72)) < 0.001, `restart must restore spawn X=-72, got ${resetX}`);
  assert.ok(resetSpeed < 0.001, `restart must clear velocity, got ${resetSpeed} km/h`);
  await page.setViewportSize({ width: 390, height: 844 });
  assert.ok(await page.locator("#controls").isVisible(), "mobile controls must remain visible in portrait");
  assert.ok(await page.locator("#restart").isVisible(), "mobile restart control must remain visible in portrait");
  assert.deepEqual(errors, [], `prototype must have no browser runtime errors: ${errors.join(" | ")}`);
  console.log("PROTOTYPE SMOKE TEST PASSED");
} finally {
  if (browser) await browser.close();
  await new Promise((done) => server.close(done));
}
