# Original Gravity Defied mechanics and level import

## Imported level data

The game contains 30 original track profiles decoded from the `levels.mrg` data distributed with `rgimad/gravity_defied_cpp`. The binary MRG file is an upstream reference asset and is not included in this repository; the extracted point arrays are embedded in `index.html`.

The decoder follows the upstream C++ `LevelLoader::loadLevels` and `GameLevel::load` behavior:

- Big-endian league counts, offsets and names.
- Track header start/finish coordinates and point count.
- First absolute point followed by signed 8-bit delta pairs.
- A delta X value of -1 resets the coordinate accumulator and is followed by absolute 32-bit X/Y values.
- Coordinates remain in their original order; no resampling, averaging, random variation or smoothing is applied.

The profiles are rendered as Three.js side-view terrain. The original points remain the collision/query source; interpolation is only between adjacent original points for wheel contact.

## Coordinate mapping and race start

The original horizontal coordinates are mapped with `LEVEL_X_SCALE = 0.26`; vertical coordinates use `LEVEL_Y_SCALE = 0.04`. World X=0 corresponds to the level header's `startX`, and the finish is mapped from `finishX`.

The player and camera must be initialized at world X=0. Spawning at the difference between `startX` and the first stored terrain point incorrectly placed the bike dozens of world units into the course, often near the finish.

Each group of five tracks is assigned to one of the six available environments.

## Reference implementation studied

- `rgimad/gravity_defied_cpp`: `GamePhysics.cpp`, `GamePhysics.h`, `GameLevel.cpp`, `LevelLoader.cpp`, `MathF16.cpp`.
- `evgenyzinoviev/gravitydefied`: Android/J2ME port and original MRG assets.
- MRG format handbook: https://gdtr.net/handbook/mrg/

## Licensing and attribution

The C++ port is GPL-2.0. Its source implementation has not been copied wholesale into this Three.js project; the level file format and behavior were used as a technical reference. Original Gravity Defied game data, name and branding remain attributed to Codebrew Software. Check the original asset rights before redistributing a standalone build containing extracted original level data.
