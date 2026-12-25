# Original Gravity Defied mechanics and level import

## Imported level data
The 30 original track profiles are decoded from `assets/levels.mrg` in `rgimad/gravity_defied_cpp`. The decoder follows the upstream C++ `LevelLoader::loadLevels` and `GameLevel::load` behavior:
- Big-endian league counts, offsets and names.
- Track header start/finish coordinates and point count.
- First absolute point followed by signed 8-bit delta pairs.
- A delta X value of -1 resets the coordinate accumulator and is followed by absolute 32-bit X/Y values.
- Coordinates remain in their original order; no resampling, averaging, random variation or smoothing is applied.

The profiles are rendered as a Three.js side-view terrain surface. The original points remain the collision/query source; interpolation is only between adjacent original points for wheel contact.

## Reference implementation studied
- `rgimad/gravity_defied_cpp`: `GamePhysics.cpp`, `GamePhysics.h`, `GameLevel.cpp`, `LevelLoader.cpp`, `MathF16.cpp`.
- `evgenyzinoviev/gravitydefied`: Android/J2ME port and original MRG assets.
- MRG format handbook: https://gdtr.net/handbook/mrg/

## Licensing and attribution
The C++ port is GPL-2.0. Its source implementation has not been copied wholesale into this Three.js project; the level file format and behavior were used as a technical reference. Original Gravity Defied game data, name and branding remain attributed to Codebrew Software. Check the original asset rights before redistributing a standalone build containing extracted original level data.
