import RAPIER from "@dimforge/rapier3d-compat";
import type { ControlState } from "../input/InputRouter";

export interface MotorcycleState {
  position: RAPIER.Vector;
  rotation: RAPIER.Quaternion;
  speed: number;
}

export class MotorcyclePhysics {
  readonly world: RAPIER.World;
  readonly chassis: RAPIER.RigidBody;
  private readonly fixedBody: RAPIER.RigidBody;

  constructor() {
    this.world = new RAPIER.World({ x: 0, y: -9.81, z: 0 });
    this.world.timestep = 1 / 120;

    this.fixedBody = this.world.createRigidBody(RAPIER.RigidBodyDesc.fixed());
    const chassisDesc = RAPIER.RigidBodyDesc.dynamic()
      .setTranslation(0, 4.2, 0)
      .setLinearDamping(0.08)
      .setAngularDamping(1.4)
      .setCanSleep(false);
    this.chassis = this.world.createRigidBody(chassisDesc);
    this.world.createCollider(
      RAPIER.ColliderDesc.cuboid(0.72, 0.22, 0.24)
        .setDensity(2.4)
        .setFriction(0.9),
      this.chassis,
    );
  }

  step(deltaSeconds: number, controls: ControlState): void {
    const throttle = controls.throttle ? 1 : 0;
    const brake = controls.brake ? 1 : 0;
    const lean = (controls.leanBack ? 1 : 0) - (controls.leanForward ? 1 : 0);
    const speed = this.chassis.linvel().x;
    const traction = throttle * 24 - Math.sign(speed) * brake * 34;
    this.chassis.addForce({ x: traction, y: 0, z: 0 }, true);
    this.chassis.addTorque({ x: 0, y: 0, z: lean * 7.5 }, true);
    this.chassis.addTorque({ x: 0, y: -this.chassis.angvel().y * 2, z: 0 }, true);
    this.world.timestep = deltaSeconds;
    this.world.step();
  }

  getState(): MotorcycleState {
    const position = this.chassis.translation();
    const velocity = this.chassis.linvel();
    return {
      position,
      rotation: this.chassis.rotation(),
      speed: Math.abs(velocity.x) * 3.6,
    };
  }

  dispose(): void {
    this.world.removeRigidBody(this.chassis);
    this.world.removeRigidBody(this.fixedBody);
    this.world.free();
  }
}
