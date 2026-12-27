# Motorcycle conversion plan

## Current technical baseline

The imported project is a Unity 2021.3.5f1 / URP 12.1.7 bicycle-trial game. Its main vehicle component is `SBPScripts.BicycleController`. It owns the chassis Rigidbody, two physics-wheel Rigidbodies, ConfigurableJoints, wheel friction materials, steering, acceleration, braking, lean, airborne state, landing events, replay input, and bicycle-specific visual animation.

The gameplay layer consumes the vehicle through `Gameplay.IBicycle`. Input is supplied through `Inputs.IBikeInputProvider` and `InputValues`. Audio and other effects query `IBicycle`, so they do not need to depend directly on the concrete controller.

This is a useful separation point: retain the gameplay-facing contract while replacing the bicycle-specific implementation in stages.

## Target runtime architecture

- **MotorcycleController**: owns the motorcycle chassis Rigidbody and coordinates physics subsystems.
- **MotorcycleWheelUnit**: owns each wheel Rigidbody, suspension joint, contact/friction settings, and wheel visual synchronization.
- **MotorcycleDrive**: rear-wheel drive torque, engine response, gearing simulation, clutch behavior if required, and speed limiting.
- **MotorcycleBrakes**: front/rear brake distribution, braking torque, and optional rear-wheel lock behavior.
- **MotorcycleSteering**: speed-sensitive steering angle and steering response.
- **MotorcycleBalance**: lean torque, counter-steering response, low-speed balance assistance, and airborne attitude control.
- **MotorcycleSuspension**: spring/damper tuning and travel limits, independent for front and rear.
- **MotorcycleRider**: rider pose, lean, impact, dismount, and recovery. This must not drive the vehicle's wheel physics.
- **MotorcycleAudio**: engine RPM/load, tire contact, wind, brake, landing, and crash effects.
- **IVehicle**: vehicle-neutral gameplay contract for HUD, checkpoints, and effects.
- **IBicycle compatibility interface**: now extends `IVehicle`, preserving the current bicycle controller and existing callers while allowing a future motorcycle controller to implement `IVehicle` directly.

## Input contract

Keep `IBikeInputProvider` as the source of player intent for now. Normalize its output into a vehicle-neutral command structure:

- steer: -1..1
- drive input: -1..1 in the legacy bicycle adapter; motorcycle implementation should map this to throttle and optional reverse
- brake: 0..1 (not a boolean; current touch button maps to 0 or 1)
- clutch: 0..1 (optional)
- lean: -1..1
- boost: boolean

The existing joystick can continue to provide steering/throttle. The BRAKE and BOOST touch controls remain separate hold actions. A later UI pass can add a progressive brake control without changing the physics architecture.

## Migration order

1. Preserve current scenes and the working bicycle controller as a fallback.
2. Introduce a vehicle-neutral input command and keep an adapter to the current input provider.
3. Separate brake and drive forces from the bicycle controller; move all Rigidbody forces into FixedUpdate.
4. Implement motorcycle drive and braking without pedal/crank/gear-star dependencies.
5. Implement balance and suspension tuning, then validate on a simple flat test track.
6. Replace bicycle geometry with a motorcycle chassis, front fork, swingarm, wheels, and rider rig.
7. Rebuild rider animation and dismount behavior for a motorcycle.
8. Tune camera, sound, particles, level collisions, and mobile performance.
9. Only then remove obsolete bicycle-only systems and rename remaining classes/assets.

## Physics tuning checklist

- Chassis and wheel masses, center of mass, inertia tensor, and wheelbase.
- Front/rear suspension spring, damper, travel, and preload.
- Tire longitudinal and lateral grip, slip response, and surface-dependent friction.
- Rear-wheel drive torque curve, engine braking, top speed, and boost limits.
- Front/rear brake balance and low-speed stopping behavior.
- Steering angle versus speed, counter-steering, and lean torque.
- Airborne pitch/roll control and stable landing recovery.
- Fixed timestep, solver iterations, collision layers, and mobile CPU budget.

## Current safety constraints

- Do not mass-rename or delete bicycle scripts yet: Unity scenes and prefabs serialize component references by script GUID.
- Do not change the existing `IBicycle` contract until all consumers and scene references are accounted for.
- Do not claim a motorcycle conversion is playable until a Unity build runs and the APK is tested on an Android device.
- The current project has missing imported FBX files from the third-party Skybox Extended Demo folder. Audit those references before reusing that content.

## Vehicle-neutral foundation added in the current branch

- Added `Gameplay.IVehicle` with the existing gameplay-facing speed, acceleration, torque, airborne, airtime, velocity, interaction and landing-event contract.
- Kept `Gameplay.IBicycle` as an empty compatibility interface extending `IVehicle`, so `BicycleController` and existing scene references retain their type identity.
- Added `VehicleInputCommand`, a normalized vehicle-neutral input value with steering, throttle, brake intensity and boost. The current bicycle controller converts the legacy `InputValues` at its input boundary.
- Updated `BicycleAudio` to consume `IVehicle` instead of `IBicycle`, so the audio behavior can be reused by a motorcycle implementation without changing its gameplay-facing contract.

## Work completed in the current branch

- Runtime mobile BRAKE and BOOST hold controls.
- Multi-pointer handling and reliable release on pointer-up, pointer-exit, and component disable.
- Hidden gameplay controls stop blocking UI raycasts.
- Landing event invocation is null-safe.
- Brake force application was moved from Update to FixedUpdate to avoid frame-rate-dependent physics force application. It still uses the original bicycle braking curve and requires in-game tuning.


## First modular motorcycle physics prototype

A separate prototype implementation now exists under `Assets/Scripts/Motorcycle/`:

- `MotorcycleController`: implements `IVehicle`, reads the existing input provider, tracks speed/acceleration/airtime and landing events, and coordinates the modules.
- `MotorcycleDrive`: applies signed drive torque to the rear `WheelCollider`, with speed limiting and boost.
- `MotorcycleBrakes`: distributes brake torque between front and rear wheels.
- `MotorcycleSteering`: applies speed-sensitive steering to the front `WheelCollider`.
- `MotorcycleBalance`: applies roll control torque around the chassis forward axis while grounded.
- `MotorcycleSuspension`: configures front/rear `WheelCollider` spring and damper values.

### Prototype assembly requirements

This is a reusable physics prototype, not yet attached to a production level or a motorcycle prefab. To assemble it in a test scene:

1. Create a motorcycle chassis GameObject with a Rigidbody and suitable collision geometry.
2. Add front and rear WheelColliders at the actual wheel contact locations, with their local forward/up axes aligned to the chassis.
3. Add `MotorcycleController`, `MotorcycleDrive`, `MotorcycleBrakes`, `MotorcycleSteering`, `MotorcycleBalance`, `MotorcycleAirControl`, and `MotorcycleSuspension` to the chassis.
4. Assign the front/rear WheelCollider references in each module and the Rigidbody on the balance and air-control modules.
5. Set the chassis mass, wheel radius, suspension travel, center of mass, motor torque, brake torque, and steering values to match the chosen motorcycle model.
6. Add wheel-mesh synchronization and rider visuals only after the physics chassis behaves predictably.

The current input provider is still shared with the bicycle project and derives drive input from its joystick logic. The prototype therefore preserves the existing control source but does not yet provide a dedicated motorcycle control layout.

### Validation limits

The scripts have been added to the feature branch and reviewed as source. Unity compilation, WheelCollider behavior, balance tuning, a test-scene assembly, and Android runtime have not been verified. Treat all serialized tuning values as starting points, not final handling values.


## Generated physics test scene

An editor utility is available at `Assets/Editor/CreateMotorcyclePhysicsTestScene.cs`.

When the project is opened in Unity Editor, run:

`Gravity Defied 3D > Create Motorcycle Physics Test Scene`

It creates `Assets/Scenes/MotorcyclePhysicsTest.unity` with a flat test floor, a low ramp, a primitive chassis, front/rear WheelColliders, placeholder wheel visuals, camera, light, and all motorcycle physics modules wired through serialized references. The scene uses a standalone keyboard input provider, so it does not require the main game's ServiceLocator.

Test controls:
- W / Up: throttle
- S / Down: reverse
- A / Left and D / Right: steering
- Space: brake
- Left Shift: boost

The generator creates a local editor test scene when executed; the scene has not been generated or opened by this repository automation, and no Unity Editor execution is claimed.


## Wheel presentation and test camera

- `MotorcycleWheelVisuals` updates front and rear visual transforms from `WheelCollider.GetWorldPose()` in `LateUpdate`, so mesh position follows suspension travel and rotation follows the simulated wheel.
- The generated physics scene assigns both WheelCollider and visual references to this component. A 90-degree visual rotation offset aligns Unity cylinder primitives with the wheel axle.
- `MotorcycleTestCamera` smoothly follows the chassis and keeps it in view while testing acceleration, steering and ramp traversal.
- These are test-scene presentation helpers; replace the primitive cylinders and chassis with authored motorcycle meshes after the physics layout is validated.


## Airborne rider control

- `MotorcycleAirControl` applies pitch torque from throttle/brake and roll torque from steering while both wheels are airborne.
- Local angular damping reduces unwanted pitch/roll spin without suppressing yaw rotation.
- The module is wired into `MotorcycleController` and is active only when neither wheel reports ground contact.
- Torque direction and strength are provisional. They must be tuned in the generated physics test scene; no Unity runtime validation has been performed.

## Imported vehicle asset availability

The repository contains bicycle/trial-bike model references and prefabs, not a confirmed motorcycle model. Several FBX entries are Git LFS pointer files in the repository tree rather than ordinary embedded model data. A Unity checkout must successfully fetch the corresponding LFS objects before those meshes can be considered available. The current prototype therefore uses placeholder geometry in its generated physics scene.
