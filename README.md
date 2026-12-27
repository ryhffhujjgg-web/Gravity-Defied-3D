# Gravity Defied 3D

A mobile motorcycle trials game project. The repository currently keeps the existing playable browser game at the root while a new full-3D mountain prototype is built as a separate entry point. The new prototype is the target for the rebuild; the old game is retained temporarily as a regression reference until the new game reaches feature parity.

## Current entries

- / — existing browser game retained during the rebuild.
- /prototype.html — new Three.js + Rapier 3D mountain prototype.

## New prototype technology

- Three.js 0.180 for 3D rendering.
- Rapier 3D for rigid-body simulation.
- TypeScript and Vite for modular development and production builds.
- Fixed-step simulation loop at 120 Hz.
- Touch and keyboard controls.
- GitHub Actions builds and tests both entries before GitHub Pages deployment.

## Run locally

Requires Node.js 22.

    npm install
    npm run dev

Open the Vite URL and navigate to /prototype.html for the new 3D prototype. The root route remains the existing game while the new implementation is developed.

## Validation

    npm run typecheck
    npm run build
    npx playwright install chromium
    cp -R vendor _site/vendor
    npm run test:smoke

`tests/prototype-smoke.mjs` checks the new 3D prototype: GLB asset loading, startup, acceleration, braking and restart. `tests/smoke.mjs` is a legacy regression suite for the retained root game and runs separately with `npm run test:smoke:legacy`. The prototype currently has a Rapier chassis with two raycast suspension contacts. It is not a full multi-body motorcycle simulation; tire slip, independent wheel bodies, rider mass-shift animation, checkpoints and career progression remain future work.

## Development principles

- Keep physics authoritative; rendering must not teleport or steer the vehicle.
- Use level data as the source for both visual terrain and collision.
- Keep gameplay modules small and testable.
- Avoid runtime CDN dependencies.
- Use only assets with clear redistribution rights.
- Do not replace the root game until the new 3D game passes its gameplay and Android acceptance tests.
