# Intro — reference level design

## Player promise
Ride a recognizable original Gravity Defied profile on a responsive pitbike, with the terrain itself providing the challenge.

## Scope
- The first playable level is `Intro`.
- Only `ORIGINAL_LEVELS[0]` is selectable during this calibration milestone.
- The source point array is authoritative. Do not smooth, resample, regenerate or replace it.
- World X is anchored to the first original point. The rider's start marker remains at the source level's `startX`; the finish approaches the final source point.
- The complete original profile is rendered, including the early pre-start section and the full finish approach.

## Core loop
Player accelerates, brakes and shifts rider weight to stay balanced over the natural terrain; steep transitions and jumps create airtime and landing risk; a clean finish records the time and medal.

## Controls
- Gas: right arrow / D / green on-screen control.
- Brake: left arrow / A / red on-screen control.
- Lean back: up arrow / W.
- Lean forward: down arrow / S.
- Touch controls are available on the game screen.

## Geometry and physics contract
- Original vertical scale: `0.04`.
- Wheel radius: `0.615` world units.
- Fixed physics step: `1/120` second.
- Terrain is sampled from the unmodified piecewise-linear source points.
- The bike's wheel-center height uses the tyre radius above the mean front/rear support height.
- The camera is orthographic with a fixed 17-unit vertical view and responsive horizontal framing.

## Visual direction
Retain the December 25 prototype's side-view motorcycle-trials presentation. The level uses a procedural dirt texture, a painted sky texture, layered mountain silhouettes and instanced forest scenery. Decoration must remain behind the riding line and must not alter collision geometry.

## Non-goals for this milestone
- Do not enable the other 29 profiles yet.
- Do not replace the game architecture or migrate to Vite/TypeScript.
- Do not change the original profile to make the level easier.
- Do not use paid asset or cloud-generation services.
