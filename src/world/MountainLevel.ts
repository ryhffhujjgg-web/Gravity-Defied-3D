import * as THREE from "three";
import RAPIER from "@dimforge/rapier3d-compat";

export interface MountainLevel {
  group: THREE.Group;
  dispose(): void;
}

const LENGTH = 180;
const WIDTH = 16;
const SEGMENTS = 360;
const ACROSS = 24;

function routeHeight(x: number): number {
  return 1.4
    + Math.sin(x * 0.045) * 2.4
    + Math.sin(x * 0.105 + 0.8) * 0.75
    + Math.max(0, Math.sin((x - 22) * 0.035)) * 1.8;
}

export function createMountainLevel(world: RAPIER.World): MountainLevel {
  const group = new THREE.Group();
  const positions: number[] = [];
  const indices: number[] = [];
  const uvs: number[] = [];

  for (let ix = 0; ix <= SEGMENTS; ix += 1) {
    const x = (ix / SEGMENTS) * LENGTH;
    const centerY = routeHeight(x);
    for (let iz = 0; iz <= ACROSS; iz += 1) {
      const across = (iz / ACROSS) * 2 - 1;
      const z = across * WIDTH * 0.5;
      const shoulder = Math.abs(across);
      const y = centerY - shoulder * shoulder * (1.3 + Math.sin(x * 0.025) * 0.3);
      positions.push(x - LENGTH * 0.5, y, z);
      uvs.push(ix / SEGMENTS * 14, iz / ACROSS * 3);
      if (ix < SEGMENTS && iz < ACROSS) {
        const a = ix * (ACROSS + 1) + iz;
        const b = a + ACROSS + 1;
        indices.push(a, a + 1, b, b, a + 1, b + 1);
      }
    }
  }

  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute("position", new THREE.Float32BufferAttribute(positions, 3));
  geometry.setAttribute("uv", new THREE.Float32BufferAttribute(uvs, 2));
  geometry.setIndex(indices);
  geometry.computeVertexNormals();

  const terrainMaterial = new THREE.MeshStandardMaterial({
    color: 0x75634d,
    roughness: 0.96,
    metalness: 0.02,
    side: THREE.DoubleSide,
  });
  const terrain = new THREE.Mesh(geometry, terrainMaterial);
  terrain.receiveShadow = true;
  terrain.castShadow = false;
  group.add(terrain);

  const terrainBody = world.createRigidBody(RAPIER.RigidBodyDesc.fixed());
  const terrainCollider = RAPIER.ColliderDesc.trimesh(
    new Float32Array(positions),
    new Uint32Array(indices),
  ).setFriction(1.15);
  world.createCollider(terrainCollider, terrainBody);

  const roadGeometry = new THREE.BufferGeometry();
  const roadPositions: number[] = [];
  const roadUvs: number[] = [];
  const roadIndices: number[] = [];
  for (let i = 0; i <= SEGMENTS; i += 1) {
    const x = (i / SEGMENTS) * LENGTH - LENGTH * 0.5;
    const worldX = x + LENGTH * 0.5;
    const y = routeHeight(worldX) + 0.045;
    for (const edge of [-1, 1]) {
      roadPositions.push(x, y, edge * 2.15);
      roadUvs.push(i / 30, edge > 0 ? 1 : 0);
    }
    if (i < SEGMENTS) {
      const a = i * 2;
      roadIndices.push(a, a + 1, a + 2, a + 2, a + 1, a + 3);
    }
  }
  roadGeometry.setAttribute("position", new THREE.Float32BufferAttribute(roadPositions, 3));
  roadGeometry.setAttribute("uv", new THREE.Float32BufferAttribute(roadUvs, 2));
  roadGeometry.setIndex(roadIndices);
  roadGeometry.computeVertexNormals();
  const trail = new THREE.Mesh(roadGeometry, new THREE.MeshStandardMaterial({
    color: 0x9a8060, roughness: 1, side: THREE.DoubleSide,
  }));
  trail.receiveShadow = true;
  group.add(trail);

  const rockMaterial = new THREE.MeshStandardMaterial({ color: 0x565b5a, roughness: 0.94 });
  for (let i = 0; i < 42; i += 1) {
    const x = -LENGTH * 0.5 + 8 + i * 4.1;
    const side = i % 2 === 0 ? -1 : 1;
    const z = side * (5.5 + (i % 4) * 1.2);
    const y = routeHeight(x + LENGTH * 0.5) + 0.2;
    const sx = 0.8 + (i % 3) * 0.55;
    const sy = 0.7 + (i % 4) * 0.3;
    const sz = 0.8 + (i % 2) * 0.7;
    const rock = new THREE.Mesh(new THREE.DodecahedronGeometry(1, 0), rockMaterial);
    rock.position.set(x, y + sy * 0.45, z);
    rock.scale.set(sx, sy, sz);
    rock.rotation.set(i * 0.3, i * 0.71, i * 0.19);
    rock.castShadow = true;
    rock.receiveShadow = true;
    group.add(rock);
    const body = world.createRigidBody(RAPIER.RigidBodyDesc.fixed().setTranslation(x, y + sy * 0.45, z));
    world.createCollider(RAPIER.ColliderDesc.ball(Math.max(sx, sy, sz) * 0.72), body);
  }

  const ridgeMaterial = new THREE.MeshStandardMaterial({ color: 0x34464b, roughness: 1, flatShading: true });
  for (let i = 0; i < 12; i += 1) {
    const ridge = new THREE.Mesh(new THREE.ConeGeometry(9 + (i % 3) * 3, 18 + (i % 4) * 5, 5), ridgeMaterial);
    ridge.position.set(-LENGTH * 0.5 + i * 18, 8 + (i % 3) * 2, -34 - (i % 4) * 5);
    ridge.rotation.y = i * 0.61;
    group.add(ridge);
  }

  return {
    group,
    dispose() {
      geometry.dispose();
      roadGeometry.dispose();
      terrainMaterial.dispose();
      rockMaterial.dispose();
      ridgeMaterial.dispose();
    },
  };
}

export function mountainHeightAt(x: number): number {
  return routeHeight(THREE.MathUtils.clamp(x + LENGTH * 0.5, 0, LENGTH));
}
