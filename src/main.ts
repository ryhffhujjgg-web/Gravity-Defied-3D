import * as THREE from "three";
import RAPIER from "@dimforge/rapier3d-compat";
import "./style.css";
import { GameLoop } from "./core/GameLoop";
import { InputRouter } from "./input/InputRouter";
import { MotorcyclePhysics } from "./physics/MotorcyclePhysics";
import { addLighting } from "./rendering/Lighting";
import { createMountainLevel, mountainHeightAt } from "./world/MountainLevel";

async function start(): Promise<void> {
  const root = document.querySelector<HTMLElement>("#game-root");
  const canvas = document.querySelector<HTMLCanvasElement>("#game-canvas");
  const loading = document.querySelector<HTMLElement>("#loading");
  const error = document.querySelector<HTMLElement>("#error");
  const speedHud = document.querySelector<HTMLElement>("#speed");
  if (!root || !canvas || !loading || !error || !speedHud) throw new Error("Не найдены обязательные элементы интерфейса.");

  try {
    await RAPIER.init();
    const physics = new MotorcyclePhysics();
    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0x9bb7c3);
    const camera = new THREE.PerspectiveCamera(58, 1, 0.1, 260);
    camera.position.set(-7, 7, 11);
    const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: "high-performance" });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.75));
    renderer.setSize(root.clientWidth, root.clientHeight, false);
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    addLighting(scene, renderer);

    const level = createMountainLevel(physics.world);
    scene.add(level.group);

    const bike = new THREE.Group();
    const frameMaterial = new THREE.MeshStandardMaterial({ color: 0xd8872d, metalness: 0.55, roughness: 0.34 });
    const darkMaterial = new THREE.MeshStandardMaterial({ color: 0x202a30, metalness: 0.28, roughness: 0.6 });
    const chassisMesh = new THREE.Mesh(new THREE.BoxGeometry(1.35, 0.28, 0.36), frameMaterial);
    chassisMesh.castShadow = true;
    bike.add(chassisMesh);

    const seat = new THREE.Mesh(new THREE.BoxGeometry(0.72, 0.13, 0.4), darkMaterial);
    seat.position.set(-0.12, 0.25, 0);
    seat.castShadow = true;
    bike.add(seat);

    const tank = new THREE.Mesh(new THREE.SphereGeometry(0.28, 20, 14), frameMaterial);
    tank.scale.set(1.15, 0.7, 0.8);
    tank.position.set(0.28, 0.23, 0);
    tank.castShadow = true;
    bike.add(tank);

    const wheelGeometry = new THREE.TorusGeometry(0.43, 0.095, 12, 32);
    const wheels: THREE.Mesh[] = [];
    for (const x of [-0.76, 0.76]) {
      const wheel = new THREE.Mesh(wheelGeometry, darkMaterial);
      wheel.rotation.y = Math.PI / 2;
      wheel.position.set(x, -0.42, 0);
      wheel.castShadow = true;
      bike.add(wheel);
      wheels.push(wheel);
    }

    const forkMaterial = new THREE.MeshStandardMaterial({ color: 0xb9c4c7, metalness: 0.8, roughness: 0.25 });
    const fork = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.055, 0.82, 12), forkMaterial);
    fork.position.set(0.62, -0.05, 0);
    fork.rotation.z = -0.28;
    bike.add(fork);
    scene.add(bike);

    const rider = new THREE.Group();
    const suit = new THREE.MeshStandardMaterial({ color: 0x253d4a, roughness: 0.72 });
    const body = new THREE.Mesh(new THREE.CapsuleGeometry(0.19, 0.48, 5, 10), suit);
    body.position.set(-0.12, 0.57, 0);
    body.rotation.z = -0.55;
    body.castShadow = true;
    rider.add(body);
    const helmet = new THREE.Mesh(new THREE.SphereGeometry(0.19, 18, 14), new THREE.MeshStandardMaterial({ color: 0xe6a84b, roughness: 0.32 }));
    helmet.position.set(0.18, 0.91, 0);
    helmet.castShadow = true;
    rider.add(helmet);
    bike.add(rider);

    const input = new InputRouter(root);
    const resize = (): void => {
      const width = Math.max(1, root.clientWidth);
      const height = Math.max(1, root.clientHeight);
      camera.aspect = width / height;
      camera.updateProjectionMatrix();
      renderer.setSize(width, height, false);
    };
    const observer = new ResizeObserver(resize);
    observer.observe(root);

    const loop = new GameLoop(
      (dt) => physics.step(dt, input.state),
      (_alpha, frameSeconds) => {
        const state = physics.getState();
        const position = state.position;
        const rotation = state.rotation;
        bike.position.set(position.x, position.y, position.z);
        bike.quaternion.set(rotation.x, rotation.y, rotation.z, rotation.w);
        wheels.forEach((wheel) => { wheel.rotation.x -= state.speed * frameSeconds / 3.6 / 0.43; });
        const target = new THREE.Vector3(position.x - 0.5, position.y + 0.4, position.z);
        const cameraGoal = new THREE.Vector3(position.x - 6.5, position.y + 3.2, position.z + 8.5);
        camera.position.lerp(cameraGoal, 1 - Math.exp(-3.2 * frameSeconds));
        camera.lookAt(target);
        speedHud.innerHTML = `${Math.round(state.speed)} <small>КМ/Ч</small>`;
        renderer.render(scene, camera);
      },
    );

    // Spawn on the first ridge rather than above the world origin.
    const spawnX = -72;
    const spawnY = mountainHeightAt(spawnX) + 1.25;
    physics.chassis.setTranslation({ x: spawnX, y: spawnY, z: 0 }, true);
    loading.hidden = true;
    loop.start();

    window.addEventListener("pagehide", () => {
      loop.stop();
      observer.disconnect();
      input.dispose();
      level.dispose();
      renderer.dispose();
      physics.dispose();
    }, { once: true });
  } catch (cause) {
    console.error(cause);
    loading.hidden = true;
    error.hidden = false;
    error.textContent = `Не удалось запустить 3D-прототип: ${cause instanceof Error ? cause.message : String(cause)}`;
  }
}

void start();
