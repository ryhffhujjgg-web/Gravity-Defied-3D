import RAPIER from "@dimforge/rapier3d-compat";
import type { ControlState } from "../input/InputRouter";

export interface MotorcycleState {
  position: { x: number; y: number; z: number };
  rotation: { x: number; y: number; z: number; w: number };
  speed: number;
}

export class MotorcyclePhysics {
  readonly world: RAPIER.World;
  readonly chassis: RAPIER.RigidBody;

  constructor() {
    this.world = new RAPIER.World({ x: 0, y: -9.81, z: 0 });
    this.world.timestep = 1 / 120;

    this.chassis = this.world.createRigidBody(
      RAPIER.RigidBodyDesc.dynamic()
        .setTranslation(-72, 5, 0)
        .setLinearDamping(0.08)
        .setAngularDamping(1.4)
        .setCanSleep(false),
    );
    this.world.createCollider(
      RAPIER.ColliderDesc.cuboid(0.72, 0.22, 0.24)
        .setDensity(220)
        .setFriction(0.9),
      this.chassis,
    );
  }

  step(deltaSeconds: number, controls: ControlState): void {
    const throttle = controls.throttle ? 1 : 0;
    const brake = controls.brake ? 1 : 0;
    const lean = (controls.leanBack ? 1 : 0) - (controls.leanForward ? 1 : 0);
    const speed = this.chassis.linvel().x;
    const driveForce = throttle * 280;
    const brakingForce = brake * 420;
    const longitudinalForce = driveForce - Math.sign(speed) * brakingForce;
    this.chassis.addForce({ x: longitudinalForce, y: 0, z: 0 }, true);
    this.chassis.addTorque({ x: 0, y: 0, z: lean * 34 }, true);
    this.chassis.addTorque({ x: 0, y: -this.chassis.angvel().y * 18, z: 0 }, true);
    this.world.timestep = deltaSeconds;
    this.world.step();
  }

  getState(): MotorcycleState {
    const position = this.chassis.translation();
    const rotation = this.chassis.rotation();
    const velocity = this.chassis.linvel();
    return {
      position: { x: position.x, y: position.y, z: position.z },
      rotation: { x: rotation.x, y: rotation.y, z: rotation.z, w: rotation.w },
      speed: Math.abs(velocity.x) * 3.6,
    };
  }

  dispose(): void {
    this.world.free();
  }
}
