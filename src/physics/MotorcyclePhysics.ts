import RAPIER from "@dimforge/rapier3d-compat";
import type { ControlState } from "../input/InputRouter";

export interface MotorcycleState {
  position: { x: number; y: number; z: number };
  rotation: { x: number; y: number; z: number; w: number };
  speed: number;
  airborne: boolean;
  crashed: boolean;
}

// Suspension probes originate at the actual wheel hubs (GLB wheel center Y=.49,
// visual root offset=-.91). One probe per wheel avoids four-point false grounding.
const WHEEL_CONTACTS = [
  { x: -0.76, y: -0.42, z: 0 },
  { x: 0.76, y: -0.42, z: 0 },
] as const;
const WHEEL_RADIUS = 0.505;
const SUSPENSION_MAX = 0.76;
const MAX_SUSPENSION_TRAVEL = 0.18;
const SPRING_RATE = 9000;
const DAMPING_RATE = 1050;
const MAX_SUSPENSION_FORCE = 5200;
const MAX_SPEED = 13.5;
const FIXED_STEP = 1 / 120;

function rotateLocal(
  v: { x: number; y: number; z: number },
  q: { x: number; y: number; z: number; w: number },
): { x: number; y: number; z: number } {
  const tx = 2 * (q.y * v.z - q.z * v.y);
  const ty = 2 * (q.z * v.x - q.x * v.z);
  const tz = 2 * (q.x * v.y - q.y * v.x);
  return {
    x: v.x + q.w * tx + (q.y * tz - q.z * ty),
    y: v.y + q.w * ty + (q.z * tx - q.x * tz),
    z: v.z + q.w * tz + (q.x * ty - q.y * tx),
  };
}

export class MotorcyclePhysics {
  readonly world: RAPIER.World;
  readonly chassis: RAPIER.RigidBody;
  private airborne = true;
  private crashTimer = 0;
  private longitudinalSpeed = 0;

  constructor() {
    this.world = new RAPIER.World({ x: 0, y: -9.81, z: 0 });
    this.world.timestep = FIXED_STEP;
    this.chassis = this.world.createRigidBody(
      RAPIER.RigidBodyDesc.dynamic()
        .setTranslation(-72, 5, 0)
        .setLinearDamping(0.12)
        .setAngularDamping(8.0)
        // Trials gameplay is a side-view balance model: prevent lateral roll and yaw.
        // Pitch around Z remains free for front/back balance and jumps.
        .enabledRotations(false, false, true)
        .setCanSleep(false),
    );
    this.world.createCollider(
      RAPIER.ColliderDesc.cuboid(0.70, 0.22, 0.27)
        .setDensity(250)
        .setFriction(1.15),
      this.chassis,
    );
  }

  step(_deltaSeconds: number, controls: ControlState): void {
    const dt = FIXED_STEP;
    const throttle = controls.throttle ? 1 : 0;
    const brake = controls.brake ? 1 : 0;
    const lean = (controls.leanBack ? 1 : 0) - (controls.leanForward ? 1 : 0);
    const position = this.chassis.translation();
    const rotation = this.chassis.rotation();
    const velocity = this.chassis.linvel();
    const angular = this.chassis.angvel();

    let groundedContacts = 0;
    let groundNormal = { x: 0, y: 0 };
    let totalNormalLoad = 0;
    for (const local of WHEEL_CONTACTS) {
      const offset = rotateLocal(local, rotation);
      const origin = {
        x: position.x + offset.x,
        y: position.y + offset.y,
        z: position.z + offset.z,
      };
      const ray = new RAPIER.Ray(origin, { x: 0, y: -1, z: 0 });
      const hit = this.world.castRayAndGetNormal(
        ray, SUSPENSION_MAX, true, undefined, undefined, undefined, this.chassis,
      );
      if (!hit || hit.normal.y < 0.35 || hit.timeOfImpact > SUSPENSION_MAX) continue;

      groundedContacts += 1;
      groundNormal.x += hit.normal.x;
      groundNormal.y += hit.normal.y;
      const compression = Math.min(
        MAX_SUSPENSION_TRAVEL,
        Math.max(0, WHEEL_RADIUS - hit.timeOfImpact),
      );
      const contactPoint = {
        x: origin.x,
        y: origin.y - hit.timeOfImpact,
        z: origin.z,
      };
      const arm = {
        x: contactPoint.x - position.x,
        y: contactPoint.y - position.y,
        z: contactPoint.z - position.z,
      };
      const pointVelocity = {
        x: velocity.x + angular.y * arm.z - angular.z * arm.y,
        y: velocity.y + angular.z * arm.x - angular.x * arm.z,
        z: velocity.z + angular.x * arm.y - angular.y * arm.x,
      };
      // Compression is measured along the vertical suspension ray, so the spring
      // and damper must push along that same axis. Applying force along each
      // triangle's normal injects changing X impulses at mesh seams.
      const supportForce = Math.min(
        MAX_SUSPENSION_FORCE,
        Math.max(0, compression * SPRING_RATE - pointVelocity.y * DAMPING_RATE),
      );
      if (supportForce > 0) {
        totalNormalLoad += supportForce * Math.max(0, hit.normal.y);
        this.chassis.applyImpulseAtPoint({
          x: 0,
          y: supportForce * dt,
          z: 0,
        }, contactPoint, true);
      }
    }
    // Either wheel touching terrain means the bike is not in free flight.
    // Requiring both wheels made the status flicker on crests and uneven slopes.
    this.airborne = groundedContacts === 0;

    // Terrain-aligned side-view dynamics: project speed and forces onto the
    // local uphill tangent instead of assuming the track is horizontal.
    const normalLength = Math.hypot(groundNormal.x, groundNormal.y);
    const surfaceNormal = normalLength > 1e-5
      ? { x: groundNormal.x / normalLength, y: groundNormal.y / normalLength }
      : { x: 0, y: 1 };
    const tangent = { x: surfaceNormal.y, y: -surfaceNormal.x };
    const longitudinalSpeed = velocity.x * tangent.x + velocity.y * tangent.y;
    this.longitudinalSpeed = longitudinalSpeed;
    const mass = this.chassis.mass();
    const gravityAlongTangent = -9.81 * tangent.y;
    const speedHeadroom = Math.max(0, Math.min(1, (MAX_SPEED - Math.max(0, longitudinalSpeed)) / 3));
    const requestedDrive = throttle ? (this.airborne ? 145 : 285) * speedHeadroom : 0;

    // Approximate tire grip from the suspension's measured normal load.
    // This is a stable chassis-level model, not a separate wheel solver.
    const tractionLimit = this.airborne ? 0 : Math.max(0, totalNormalLoad * 1.15);
    const driveForce = this.airborne ? requestedDrive : Math.min(requestedDrive, tractionLimit);
    const rollingDrag = longitudinalSpeed * (this.airborne ? 16 : 38);

    let brakingForce = 0;
    if (brake && !this.airborne) {
      if (Math.abs(longitudinalSpeed) > 0.08) {
        // Cap braking impulse at the amount required to reach zero this step.
        const stopForce = Math.abs(longitudinalSpeed) * mass / dt;
        brakingForce = Math.min(mass * 5.5, stopForce, tractionLimit);
      } else {
        // At standstill, hold only against gravity along the local slope.
        brakingForce = Math.min(Math.abs(gravityAlongTangent * mass), tractionLimit);
      }
    }
    const brakeDirection = Math.abs(longitudinalSpeed) > 0.08
      ? Math.sign(longitudinalSpeed)
      : Math.sign(gravityAlongTangent);
    const longitudinalForce = driveForce - brakeDirection * brakingForce - rollingDrag;
    this.chassis.addForce({
      x: tangent.x * longitudinalForce,
      y: tangent.y * longitudinalForce,
      z: -velocity.z * 95,
    }, true);

    this.chassis.addTorque(
      { x: 0, y: 0, z: lean * (this.airborne ? 18 : 9) - angular.z * 12 },
      true,
    );

    this.world.timestep = FIXED_STEP;
    this.world.step();

    let nextVelocity = this.chassis.linvel();
    let nextLongitudinalSpeed = nextVelocity.x * tangent.x + nextVelocity.y * tangent.y;

    // A brake command must never turn forward travel into reverse travel in
    // one integration step. Remove only the longitudinal component that
    // crossed zero; preserve the velocity normal to the terrain and lateral
    // motion. This also prevents a steep triangle seam from injecting a
    // reverse impulse while the brake is held.
    if (brake && !this.airborne && Math.abs(longitudinalSpeed) > 0.08
      && Math.sign(nextLongitudinalSpeed) !== Math.sign(longitudinalSpeed)) {
      nextVelocity = {
        x: nextVelocity.x - tangent.x * nextLongitudinalSpeed,
        y: nextVelocity.y - tangent.y * nextLongitudinalSpeed,
        z: nextVelocity.z,
      };
      this.chassis.setLinvel(nextVelocity, true);
      nextLongitudinalSpeed = 0;
    }

    if (nextLongitudinalSpeed > MAX_SPEED) {
      const excess = nextLongitudinalSpeed - MAX_SPEED;
      nextVelocity = {
        x: nextVelocity.x - tangent.x * excess,
        y: nextVelocity.y - tangent.y * excess,
        z: nextVelocity.z,
      };
      this.chassis.setLinvel(nextVelocity, true);
      nextLongitudinalSpeed = MAX_SPEED;
    }
    this.longitudinalSpeed = nextLongitudinalSpeed;

    const nextPosition = this.chassis.translation();
    const nextRotation = this.chassis.rotation();
    const pitch = Math.atan2(
      2 * (nextRotation.w * nextRotation.z + nextRotation.x * nextRotation.y),
      1 - 2 * (nextRotation.y * nextRotation.y + nextRotation.z * nextRotation.z),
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
    this.longitudinalSpeed = 0;
    this.crashTimer = 0;
  }

  getLongitudinalSpeed(): number {
    return this.longitudinalSpeed;
  }

  getState(): MotorcycleState {
    const position = this.chassis.translation();
    const rotation = this.chassis.rotation();
    const velocity = this.chassis.linvel();
    return {
      position: { x: position.x, y: position.y, z: position.z },
      rotation: { x: rotation.x, y: rotation.y, z: rotation.z, w: rotation.w },
      speed: Math.abs(this.longitudinalSpeed) * 3.6,
      airborne: this.airborne,
      crashed: this.crashTimer > 0.8,
    };
  }

  dispose(): void {
    this.world.free();
  }
}
