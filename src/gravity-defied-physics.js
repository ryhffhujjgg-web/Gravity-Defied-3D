/*
 * Gravity Defied six-node physics port.
 * Derived from the GPL-2.0 implementation in:
 * https://github.com/rgimad/gravity_defied_cpp
 * Original game data and Gravity Defied branding are not included here.
 *
 * This is the first JavaScript porting layer. The six-node layout, spring
 * topology, force accumulation and contact-node selection follow the
 * reference implementation. Collision response and motor controls remain
 * deliberately isolated so they can be calibrated against the reference.
 */
(function (root) {
  'use strict';

  const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
  const hypot = (x, y) => Math.hypot(x, y);

  class GravityDefiedPhysics {
    constructor(options = {}) {
      this.gravity = options.gravity ?? 9.8;
      this.substeps = options.substeps ?? 4;
      this.terrainHeight = options.terrainHeight ?? (() => -Infinity);
      this.onContact = options.onContact ?? null;
      this.nodes = [];
      this.links = [];
      this.input = { gas: false, brake: false, back: false, forward: false };
      this.speed = 0;
      this.crashed = false;
      this.reset(options.x ?? 0, options.y ?? 3);
    }

    reset(x = 0, y = 3) {
      // Six reference nodes: main frame, rear/front wheel groups,
      // rear/front suspension points and upper body/rider node.
      const layout = [
        [0, 0], [3.5, 0], [-3.5, 0],
        [2, 3], [-2, 3], [0, 5]
      ];
      const masses = [1.82, 1.5, 1.82, 1.4, 1.4, 1.45];
      this.nodes = layout.map(([ox, oy], i) => ({
        x: x + ox, y: y + oy,
        vx: 0, vy: 0, fx: 0, fy: 0,
        mass: masses[i], invMass: 1 / masses[i],
        angle: 0, angularVelocity: 0,
        previousX: x + ox, previousY: y + oy,
        grounded: false
      }));

      // Link topology mirrors the ten constraints assembled by method_40.
      // rest lengths are the reference geometry in world units; stiffness
      // and damping are exposed for calibration, not hidden in render code.
      const link = (a, b, rest, stiffness, damping) =>
        ({ a, b, rest, stiffness, damping });
      this.links = [
        link(0, 2, 3.5, 13.0, 1.6),
        link(0, 1, 3.5, 13.0, 1.6),
        link(2, 4, 3.6, 10.0, 1.3),
        link(1, 3, 3.6, 10.0, 1.3),
        link(0, 3, 3.6, 12.0, 1.5),
        link(0, 4, 3.6, 12.0, 1.5),
        link(3, 4, 4.0, 12.0, 1.5),
        link(5, 3, 2.8, 9.0, 1.2),
        link(5, 4, 2.8, 9.0, 1.2),
        link(5, 0, 5.0, 8.0, 1.1)
      ];
      this.crashed = false;
      this.speed = 0;
      return this;
    }

    setInput(input = {}) {
      this.input = {
        gas: !!input.gas, brake: !!input.brake,
        back: !!input.back, forward: !!input.forward
      };
    }

    _applyLinkForces() {
      for (const p of this.nodes) {
        p.fx = 0;
        p.fy = -this.gravity * p.mass;
      }
      for (const s of this.links) {
        const a = this.nodes[s.a], b = this.nodes[s.b];
        const dx = b.x - a.x, dy = b.y - a.y;
        const length = Math.max(1e-5, hypot(dx, dy));
        const nx = dx / length, ny = dy / length;
        const relativeSpeed = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
        const force = (length - s.rest) * s.stiffness + relativeSpeed * s.damping;
        const fx = nx * force, fy = ny * force;
        a.fx += fx; a.fy += fy;
        b.fx -= fx; b.fy -= fy;
      }
    }

    _applyControls(dt) {
      const rear = this.nodes[1], front = this.nodes[2];
      if (this.input.gas && !this.crashed) {
        rear.fx += 17.0;
        front.fx += 5.0;
      }
      if (this.input.brake) {
        rear.vx *= Math.pow(0.08, dt);
        front.vx *= Math.pow(0.08, dt);
      }
      // Original controls act on the frame/suspension nodes, changing
      // angular momentum rather than directly rotating the rendered mesh.
      const pitch = (this.input.back ? 1 : 0) - (this.input.forward ? 1 : 0);
      if (pitch) {
        this.nodes[3].fy += pitch * 5.0;
        this.nodes[4].fy -= pitch * 5.0;
        this.nodes[5].fx -= pitch * 2.0;
      }
    }

    _integrate(dt) {
      for (const p of this.nodes) {
        p.vx += p.fx * p.invMass * dt;
        p.vy += p.fy * p.invMass * dt;
        p.vx *= Math.pow(0.999, dt * 60);
        p.vy *= Math.pow(0.999, dt * 60);
        p.x += p.vx * dt;
        p.y += p.vy * dt;
      }
    }

    _resolveTerrain() {
      // The reference checks the frame, both wheel groups and rider node;
      // suspension connector nodes are constrained by the frame links.
      const contactIndices = [0, 1, 2, 5];
      for (const index of contactIndices) {
        const p = this.nodes[index];
        const ground = this.terrainHeight(p.x, index);
        if (!Number.isFinite(ground)) continue;
        if (p.y < ground) {
          const impact = p.vy;
          p.y = ground;
          if (p.vy < 0) p.vy = -p.vy * (index === 1 || index === 2 ? 0.12 : 0.04);
          const friction = index === 1 || index === 2 ? 0.985 : 0.94;
          p.vx *= friction;
          p.grounded = true;
          if (this.onContact) this.onContact({ index, impact, x: p.x, y: ground });
        } else {
          p.grounded = false;
        }
      }
    }

    step(deltaSeconds) {
      if (this.crashed) return this.snapshot();
      const dt = clamp(deltaSeconds || 0, 0, 1 / 20) / this.substeps;
      for (let i = 0; i < this.substeps; i++) {
        this._applyLinkForces();
        this._applyControls(dt);
        this._integrate(dt);
        this._resolveTerrain();
      }
      const rear = this.nodes[1], front = this.nodes[2];
      this.speed = (rear.vx + front.vx) * 0.5;
      const frame = this.nodes[0], upper = this.nodes[5];
      const dx = upper.x - frame.x, dy = upper.y - frame.y;
      this.angle = Math.atan2(-dx, dy);
      if (Math.abs(this.angle) > 2.9 || this.nodes[5].y < Math.min(rear.y, front.y) - 1.1) {
        this.crashed = true;
      }
      return this.snapshot();
    }

    snapshot() {
      return {
        nodes: this.nodes.map(p => ({ x: p.x, y: p.y, vx: p.vx, vy: p.vy, grounded: p.grounded })),
        angle: this.angle || 0,
        speed: this.speed,
        crashed: this.crashed,
        rearWheel: { x: this.nodes[1].x, y: this.nodes[1].y },
        frontWheel: { x: this.nodes[2].x, y: this.nodes[2].y },
        frame: { x: this.nodes[0].x, y: this.nodes[0].y }
      };
    }
  }

  root.GravityDefiedPhysics = GravityDefiedPhysics;
})(typeof window !== 'undefined' ? window : globalThis);
