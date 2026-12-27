# Gravity Defied 3D

A browser-based motorcycle trials game built with HTML, JavaScript and Three.js. The project is designed to run on desktop browsers and Android phones.

## Project layout

- `index.html` — menu, game loop, physics, bike model, controls and 30 imported track profiles.
- `vendor/three.min.js` — local Three.js r160 build. The game does not depend on a CDN to load its 3D engine.
- `.github/workflows/deploy-pages.yml` — browser smoke tests followed by GitHub Pages deployment.
- `tests/smoke.mjs` — verifies that the engine loads, all menu tabs and settings respond, a race starts, and gas input changes speed.
- `docs/ORIGINAL_GAME_PORT.md` — notes on the imported track data and coordinate mapping.

## Play

Open the published GitHub Pages site:

https://ryhffhujjgg-web.github.io/Gravity-Defied-3D/

The repository retains the imported original track data. During the current reference pass, only the first level, Intro, is enabled for selection so its geometry, handling and presentation can be validated before the remaining tracks are re-enabled. Career progress is saved in browser local storage.

## Controls

- Gas: right arrow / D, or the green on-screen button.
- Brake: left arrow / A, or the red on-screen button.
- Lean back: up arrow / W, or the left on-screen button.
- Lean forward: down arrow / S, or the right on-screen button.

## Run locally

Serve the repository root over HTTP so that the local Three.js file is loaded correctly:

```bash
python -m http.server 8000
```

Then open http://localhost:8000/.

## Browser smoke tests

The deployment workflow runs a real Chromium smoke test before publishing. To run it locally:

```bash
mkdir -p _site
cp index.html _site/index.html
cp -R vendor _site/vendor
npm install --no-save playwright@1.56.1
npx playwright install chromium
npm run test:smoke
```

The test checks menu navigation, quality and difficulty settings, race startup, and acceleration.

## Validated Intro preview

The `dec25-original-prototype` branch is the active development line for the recovered December 25 presentation. Its Intro browser QA runs against the actual game entry point plus the local Three.js runtime. The phone preview artifact is packaged with both `index.html` and `vendor/three.min.js`; do not open the HTML alone from a file manager.
