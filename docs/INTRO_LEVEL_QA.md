# Intro — verification record

## Automated checks defined
`tests/smoke.mjs` covers:
- local Three.js load and menu navigation;
- quality and difficulty settings;
- race startup;
- complete Intro source span and vertical range;
- orthographic camera and 120 Hz physics;
- wheel radius and wheel-height diagnostics;
- batched spokes, instanced trees and two mountain layers;
- terrain and sky textures;
- scene resource counts after rebuilding;
- acceleration from a held gas input;
- browser console and network errors.

## Checks performed during this change
- Main inline JavaScript parsed successfully with the JavaScript runtime.
- Static source checks confirmed the complete point array is used, world X is anchored to the first source point, the full track length is derived from first-to-last source coordinates, the finish is placed near the final source point, wheel contact includes tyre radius, and physics uses a fixed 120 Hz step.
- Static checks confirmed local Three.js loading, procedural terrain and sky textures, 95 instanced trunks plus 95 instanced crowns, and one spoke LineSegments batch per wheel.
- GitHub compare confirmed all work remains on `dec25-original-prototype`; `main` is unchanged.

## Not yet verified
The Playwright smoke test and actual interactive browser playtest have not been run in this environment. No claim is made about measured frame rate, mobile thermals, handling feel or visual score until those checks run on the browser build.
