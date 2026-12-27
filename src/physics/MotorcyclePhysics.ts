import RAPIER from "@dimforge/rapier3d-compat";
import type { ControlState } from "../input/InputRouter";

export interface MotorcycleState {
  position: { x: number; y: number; z: number };
  rotation: { x: number; y: number; z: number; w: number };
  speed: number;
  airborne: boolean;
  crashed: boolean;
}

// Four suspension contacts: front/rear, left/right.
const WHEEL_CONTACTS = [
  { x: -0.76, z: -0.16 },
  { x: -0.76, z: 0.16 },
  { x: 0.76, z: -0.16 },
  { x: 0.76, z: 0.16 },
] as const;
const SUSPENSION_REST = 0.82;
const SUSPENSION_MAX = 1.18;
const SPRING_RATE = 3800;
const DAMPING_RATE = 450;
const MAX_SPEED = 18; // 64.8 km/h, tuned for a technical trials course.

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
        .setLinearDamping(0.08)
        .setAngularDamping(2.4)
        .setCanSleep(false),
    );
    this.world.createCollider(
      RAPIER.ColliderDesc.cuboid(0.70, 0.22, 0.27)
        .setDensity(3500)
        .setFriction(1.0),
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
    const position = this.chassis.translation();

    let groundedContacts = 0;
    for (const contact of WHEEL_CONTACTS) {
      const origin = {
        x: position.x + contact.x,
        y: position.y - 0.08,
        z: position.z + contact.z,
      };
      const ray = new RAPIER.Ray(origin, { x: 0, y: -1, z: 0 });
      const hit = this.world.castRay(
        ray, SUSPENSION_MAX, true, undefined, undefined, undefined, this.chassis,
      );
      if (!hit) continue;
      groundedContacts += 1;
      const compression = Math.max(0, SUSPENSION_REST - hit.timeOfImpact);
      const contactPoint = {
        x: origin.x,
        y: origin.y - hit.timeOfImpact,
        z: origin.z,
      };
      const springForce = compression * SPRING_RATE;
      const damperForce = velocity.y * DAMPING_RATE;
      const supportForce = Math.max(0, springForce - damperForce);
      if (supportForce > 0) {
        this.chassis.applyImpulseAtPoint(
          { x: 0, y: supportForce * dt, z: 0 }, contactPoint, true,
        );
      }
    }
    this.airborne = groundedContacts === 0;

    // Realistic, controllable acceleration instead of the previous 3 kg chassis
    // receiving 245 N (which produced absurd acceleration).
    const driveForce = throttle && Math.abs(speed) < MAX_SPEED
      ? (this.airborne ? 210 : 420)
      : 0;
    const brakingForce = brake ? Math.min(Math.abs(speed) * 180, 1600) : 0;
    const rollingDrag = speed * (this.airborne ? 12 : 28);
    this.chassis.addForce({
      x: driveForce - Math.sign(speed) * brakingForce - rollingDrag,
      y: 0,
      z: 0,
    }, true);

    const pitchTorque = lean * (this.airborne ? 26 : 15);
    this.chassis.addTorque(
      { x: 0, y: 0, z: pitchTorque - this.chassis.angvel().z * 6.5 }, true,
    );
    this.chassis.addTorque(
      { x: -this.chassis.angvel().x * 9, y: -this.chassis.angvel().y * 16, z: 0 }, true,
    );

    this.world.timestep = 1 / 120;
    this.world.step();

    const nextPosition = this.chassis.translation();
    const rotation = this.chassis.rotation();
    const pitch = Math.atan2(
      2 * (rotation.w * rotation.z + rotation.x * rotation.y),
      1 - 2 * (rotation.y * rotation.y + rotation.z * rotation.z),
    );
    if (Math.abs(pitch) > 1.25 || nextPosition.y < -8 || Math.abs(nextPosition.z) > 12) {
      this.crashTimer += dt;
    } else {
      this.crashTimer = Math.max(0, this.crashTimer - dt * 2);
    }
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
