import RAPIER from "@dimforge/rapier3d-compat";
import type { ControlState } from "../input/InputRouter";

export interface MotorcycleState {
  position: { x: number; y: number; z: number };
  rotation: { x: number; y: number; z: number; w: number };
  speed: number;
  airborne: boolean;
  crashed: boolean;
}

const WHEEL_OFFSETS = [-0.76, 0.76] as const;
const WHEEL_RADIUS = 0.43;
const SUSPENSION_REST = 0.72;
const SUSPENSION_MAX = 1.18;

export class MotorcyclePhysics {
  readonly world: RAPIER.World;
  readonly chassis: RAPIER.RigidBody;
  private airborne = true;
  private crashTimer = 0;

  constructor() {
    this.world = new RAPIER.World({ x: 0, y: -9.81, z: 0 });
    this.world.timestep = 1 / 120;
    this.chassis = this.world.createRigidBody(
      RAPIER.RigidBodyDesc.dynamic()
        .setTranslation(-72, 5, 0)
        .setLinearDamping(0.035)
        .setAngularDamping(1.8)
        .setCanSleep(false),
    );
    this.world.createCollider(
      RAPIER.ColliderDesc.cuboid(0.66, 0.17, 0.21)
        .setDensity(85)
        .setFriction(0.8),
      this.chassis,
    );
  }

  step(deltaSeconds: number, controls: ControlState): void {
    const dt = Math.min(deltaSeconds, 1 / 60);
    const throttle = controls.throttle ? 1 : 0;
    const brake = controls.brake ? 1 : 0;
    const lean = (controls.leanBack ? 1 : 0) - (controls.leanForward ? 1 : 0);
    const velocity = this.chassis.linvel();
    const speed = velocity.x;

    // Two independent wheel raycasts provide front/rear suspension support.
    let groundedWheels = 0;
    const position = this.chassis.translation();
    for (const offset of WHEEL_OFFSETS) {
      const origin = { x: position.x + offset, y: position.y - 0.08, z: position.z };
      const ray = new RAPIER.Ray(origin, { x: 0, y: -1, z: 0 });
      const hit = this.world.castRay(ray, SUSPENSION_MAX, true, undefined, undefined, undefined, this.chassis);
      if (!hit) continue;
      groundedWheels += 1;
      const compression = SUSPENSION_REST - hit.timeOfImpact;
      const point = { x: origin.x, y: origin.y - hit.timeOfImpact, z: origin.z };
      const verticalSpeed = velocity.y;
      const spring = Math.max(0, compression) * 1450;
      const damper = verticalSpeed * 105;
      const impulse = Math.max(0, (spring - damper) * dt);
      if (impulse > 0) this.chassis.applyImpulseAtPoint({ x: 0, y: impulse, z: 0 }, point, true);
    }
    this.airborne = groundedWheels === 0;

    const driveForce = throttle * (this.airborne ? 115 : 245);
    const brakingForce = brake ? Math.min(Math.abs(speed) * 95, 520) : 0;
    const rollingDrag = speed * (this.airborne ? 1.4 : 3.2);
    this.chassis.addForce({ x: driveForce - Math.sign(speed) * brakingForce - rollingDrag, y: 0, z: 0 }, true);

    // Rider input controls pitch. Air control is deliberately stronger than ground control.
    const pitchTorque = lean * (this.airborne ? 30 : 17);
    this.chassis.addTorque({ x: 0, y: 0, z: pitchTorque - this.chassis.angvel().z * 5.5 }, true);
    this.chassis.addTorque({ x: -this.chassis.angvel().x * 8, y: -this.chassis.angvel().y * 14, z: 0 }, true);

    this.world.timestep = dt;
    this.world.step();

    const rotation = this.chassis.rotation();
    const pitch = Math.atan2(2 * (rotation.w * rotation.z + rotation.x * rotation.y), 1 - 2 * (rotation.y * rotation.y + rotation.z * rotation.z));
    if (Math.abs(pitch) > 1.25 || position.y < -8 || Math.abs(position.z) > 12) this.crashTimer += dt;
    else this.crashTimer = Math.max(0, this.crashTimer - dt * 2);
  }

  reset(position: { x: number; y: number; z: number }): void {
    this.chassis.setTranslation(position, true);
    this.chassis.setRotation({ x: 0, y: 0, z: 0, w: 1 }, true);
    this.chassis.setLinvel({ x: 0, y: 0, z: 0 }, true);
    this.chassis.setAngvel({ x: 0, y: 0, z: 0 }, true);
    this.airborne = true;
    this.crashTimer = 0;
  }

  getState(): MotorcycleState {
    const position = this.chassis.translation();
    const rotation = this.chassis.rotation();
    const velocity = this.chassis.linvel();
    return {
      position: { x: position.x, y: position.y, z: position.z },
      rotation: { x: rotation.x, y: rotation.y, z: rotation.z, w: rotation.w },
      speed: Math.abs(velocity.x) * 3.6,
      airborne: this.airborne,
      crashed: this.crashTimer > 0.8,
    };
  }

  dispose(): void {
    this.world.free();
  }
}
