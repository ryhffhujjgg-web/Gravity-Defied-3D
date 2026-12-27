# Gravity Defied 3D — Architecture

## Product direction

Rebuild the existing repository as a true 3D motorcycle trials game for Android. The target is high-end visual quality and simulation-led riding, with mountain routes as the first environment. The first deliverable is one complete, polished and playable mountain level; later levels and career content must reuse the same systems.

This is a rebuild inside the existing `ryhffhujjgg-web/Gravity-Defied-3D` repository. Do not create a replacement repository or a checkpoint branch.

## Technology decision

### Runtime
- Three.js with WebGL 2 as the rendering runtime.
- TypeScript for game and simulation code.
- Vite for development, bundling and asset processing.
- Pin all runtime dependencies; do not load Three.js or game-critical libraries from a CDN at runtime.
- Keep the game web-first so it can be tested and deployed through GitHub Pages from the user's phone workflow.
- Package the same web build for Android with Capacitor. Produce an installable debug APK through GitHub Actions; no paid build service is a dependency.

### Why not switch to Unity now
The connected repository is already a working Three.js browser game with GitHub Pages deployment and browser smoke tests. A Unity migration would discard that deployment path and require a separate native build pipeline. A modular Three.js/WebGL2 rebuild supports a real 3D world and Android delivery while preserving the repository and zero-budget workflow. Reconsider the engine only if a measured prototype proves WebGL2 cannot meet the target.

## Runtime architecture

Use explicit modules and dependency direction. UI and input send commands to gameplay; gameplay owns race state; physics owns authoritative vehicle state; rendering reads interpolated snapshots and never changes physics state.

```text
Application
├── Core
│   ├── AppBootstrap
│   ├── GameLoop (fixed 120 Hz simulation + render interpolation)
│   ├── StateMachine (boot / menu / loading / racing / paused / results)
│   ├── EventBus
│   └── Config
├── Gameplay
│   ├── RaceController
│   ├── CheckpointSystem
│   ├── FinishSystem
│   ├── CareerProgression
│   └── Results
├── Vehicle
│   ├── MotorcycleController
│   ├── BikeDefinition
│   ├── RiderController
│   └── VehicleSnapshot
├── Physics
│   ├── PhysicsWorld (Rapier 3D)
│   ├── MotorcycleDynamics
│   ├── WheelContactSolver
│   ├── SuspensionModel
│   ├── TireForceModel
│   ├── WeightTransfer
│   └── TerrainQueries
├── World
│   ├── LevelLoader
│   ├── TrackSpline
│   ├── TerrainBuilder
│   ├── CollisionBuilder
│   ├── CheckpointPlacement
│   └── EnvironmentStreamer
├── Rendering
│   ├── Renderer
│   ├── SceneComposer
│   ├── FollowCamera
│   ├── Lighting
│   ├── Materials
│   ├── Effects
│   └── QualityManager
├── Animation
│   ├── MotorcycleRig
│   ├── RiderRig
│   ├── RiderIK
│   └── AnimationController
├── Input
│   ├── InputRouter
│   ├── TouchControls
│   ├── KeyboardControls
│   └── ControlBindings
├── Audio
│   ├── EngineAudio
│   ├── SurfaceAudio
│   └── EnvironmentAudio
├── UI
│   ├── MainMenu
│   ├── RaceHUD
│   ├── PauseMenu
│   ├── ResultsScreen
│   └── Settings
└── Persistence
    ├── SaveRepository
    └── SaveMigration
```

## Main technical decisions

### Full 3D gameplay
- Use a 3D mountain route with width, banking, elevation, side slopes and real collision geometry.
- Use a third-person follow camera with configurable chase distance, damping, look-ahead and collision avoidance.
- Do not retain the old orthographic side-view camera or the old 2D track-only gameplay loop.

### Motorcycle simulation
- Rapier 3D owns rigid-body integration and world collision queries.
- Implement motorcycle-specific dynamics as custom forces, not as a generic arcade movement script.
- Front and rear wheel contacts are solved independently using suspension rays/sweeps.
- Each wheel computes spring/damper force, normal load, longitudinal traction/braking and lateral grip.
- Apply forces at the wheel contact points so pitch, roll, yaw and weight transfer emerge from the chassis dynamics.
- Model rider mass shift and body pose as a controllable part of the vehicle system.
- Run simulation at a fixed 120 Hz. Rendering interpolates between physics snapshots.
- Keep all simulation units in metres, kilograms and seconds; document every conversion at import boundaries.

### Rendering and performance
- WebGL 2 baseline, physically based materials, image-based lighting where supported, shadow maps, fog and restrained post-processing.
- glTF 2.0 for models; compressed textures (KTX2/Basis) and geometry compression where supported.
- Use LODs, instancing, frustum culling, chunked terrain and baked lighting for static scenery.
- Quality profiles control render scale, shadow resolution/distance, foliage density, effects and post-processing.
- Target stable frame pacing on Android, not a high benchmark number that causes thermal throttling.
- Provide a graceful fallback when WebGL2 or a required GPU feature is unavailable.

### Level format
Levels are data-driven JSON assets describing:
- route spline and width profile;
- terrain regions and material layers;
- obstacles, ramps and collision objects;
- checkpoints, start and finish;
- environment props, lighting and weather;
- recommended quality/performance metadata.

The level loader validates data before creating scene objects. Visual meshes and physics colliders are generated from the same authoritative level data.

### Android delivery
- Build a responsive full-screen web runtime and installable PWA.
- Wrap the production web build with Capacitor for Android.
- Build debug APKs in GitHub Actions and publish them as workflow artifacts.
- Keep GitHub Pages as a fast browser preview and regression target.
- No paid cloud build service is required.

## Repository target layout

```text
Gravity-Defied-3D/
├── public/
│   ├── models/
│   ├── textures/
│   ├── audio/
│   └── icons/
├── src/
│   ├── app/
│   ├── core/
│   ├── gameplay/
│   ├── vehicle/
│   ├── physics/
│   ├── world/
│   ├── rendering/
│   ├── animation/
│   ├── input/
│   ├── audio/
│   ├── ui/
│   └── persistence/
├── levels/
│   └── mountain-pass-01/
├── tests/
│   ├── unit/
│   ├── integration/
│   ├── browser/
│   └── performance/
├── docs/
├── android/
├── .github/workflows/
├── index.html
├── package.json
├── tsconfig.json
└── vite.config.ts
```

## Engineering rules

1. Physics is the source of truth for vehicle position and orientation.
2. Rendering, animation and UI may observe physics state but may not mutate it.
3. Level data is authoritative for both visible geometry and collision.
4. No giant single-file game implementation; modules must have explicit responsibilities.
5. Every gameplay system gets automated tests before it becomes a dependency of another system.
6. No external runtime CDN dependencies.
7. No assets with unclear redistribution rights.
8. Keep the existing repository and default branch; do not create a checkpoint or throwaway branch.
