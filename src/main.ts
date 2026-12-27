import * as THREE from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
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
  const statusHud = document.querySelector<HTMLElement>("#status");
  if (!root || !canvas || !loading || !error || !speedHud || !statusHud) throw new Error("Не найдены обязательные элементы интерфейса.");

  try {
    await RAPIER.init();
    const physics = new MotorcyclePhysics();
    const scene = new THREE.Scene();
    scene.background = new THREE.Color(0x9bb7c3);
    scene.fog = new THREE.Fog(0x9bb7c3, 38, 190);
    const camera = new THREE.PerspectiveCamera(58, 1, 0.1, 260);
    camera.position.set(-7, 7, 11);
    const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: "high-performance" });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.6));
    renderer.setSize(root.clientWidth, root.clientHeight, false);
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    addLighting(scene, renderer);

    const level = createMountainLevel(physics.world);
    scene.add(level.group);

    const loader = new GLTFLoader();
    const assetUrl = new URL("assets/motorcycle-rider.glb", document.baseURI).toString();
    const gltf = await loader.loadAsync(assetUrl);
    const bike = gltf.scene;
    bike.name = "MotorcycleAndRider";
    bike.position.y = -0.91;
    bike.traverse((object) => {
      if (object instanceof THREE.Mesh) {
        object.castShadow = true;
        object.receiveShadow = true;
      }
    });
    scene.add(bike);
    const wheels = ["wheel_rear", "wheel_front"]
      .map((name) => bike.getObjectByName(name))
      .filter((object): object is THREE.Object3D => object !== undefined);
    if (wheels.length !== 2) throw new Error("В GLB-модели не найдены оба колеса.");
    root.dataset.modelLoaded = "true";
    root.dataset.wheelCount = String(wheels.length);

    const input = new InputRouter(root);
    const spawnX = -72;
    const spawn = () => ({ x: spawnX, y: mountainHeightAt(spawnX) + 0.9, z: 0 });

    // Render the two most recent fixed-step states with GameLoop's alpha.
    // This removes frame-rate-dependent smoothing lag and visible stepping.
    const previousPhysicsPosition = new THREE.Vector3();
    const currentPhysicsPosition = new THREE.Vector3();
    const previousPhysicsRotation = new THREE.Quaternion();
    const currentPhysicsRotation = new THREE.Quaternion();
    let previousSpeed = 0;
    let currentSpeed = 0;
    const syncPhysicsSnapshots = (): void => {
      const state = physics.getState();
      currentPhysicsPosition.set(state.position.x, state.position.y, state.position.z);
      currentPhysicsRotation.set(state.rotation.x, state.rotation.y, state.rotation.z, state.rotation.w);
      previousPhysicsPosition.copy(currentPhysicsPosition);
      previousPhysicsRotation.copy(currentPhysicsRotation);
      previousSpeed = state.speed;
      currentSpeed = state.speed;
    };

    let resetCount = 0;
    const restart = () => {
      physics.reset(spawn());
      syncPhysicsSnapshots();
      const resetState = physics.getState();
      resetCount += 1;
      root.dataset.resetCount = String(resetCount);
      root.dataset.resetWorldX = String(resetState.position.x);
      root.dataset.resetSpeed = String(resetState.speed);
    };
    root.addEventListener("game-restart", restart);
    const resize = (): void => {
      const width = Math.max(1, root.clientWidth);
      const height = Math.max(1, root.clientHeight);
      camera.aspect = width / height;
      camera.updateProjectionMatrix();
      renderer.setSize(width, height, false);
    };
    const observer = new ResizeObserver(resize);
    observer.observe(root);

    const visualPosition = new THREE.Vector3();
    const visualRotation = new THREE.Quaternion();
    // The exported GLB origin is 0.91 m above the physics chassis origin.
    // Apply this offset in model-local space so wheel hubs match raycast probes,
    // including while the bike pitches.
    const modelPivotOffset = new THREE.Vector3(0, -0.91, 0);
    const worldModelOffset = new THREE.Vector3();
    const frontWheelWorldPosition = new THREE.Vector3();
    const cameraTarget = new THREE.Vector3();
    const cameraGoal = new THREE.Vector3();
    const loop = new GameLoop(
      (dt) => {
        previousPhysicsPosition.copy(currentPhysicsPosition);
        previousPhysicsRotation.copy(currentPhysicsRotation);
        previousSpeed = currentSpeed;
        physics.step(dt, input.state);
        const next = physics.getState();
        currentPhysicsPosition.set(next.position.x, next.position.y, next.position.z);
        currentPhysicsRotation.set(next.rotation.x, next.rotation.y, next.rotation.z, next.rotation.w);
        currentSpeed = next.speed;
      },
      (alpha, frameSeconds) => {
        const state = physics.getState();
        const blend = THREE.MathUtils.clamp(alpha, 0, 1);
        visualPosition.copy(previousPhysicsPosition).lerp(currentPhysicsPosition, blend);
        visualRotation.copy(previousPhysicsRotation).slerp(currentPhysicsRotation, blend);
        const renderSpeed = THREE.MathUtils.lerp(previousSpeed, currentSpeed, blend);

        bike.quaternion.copy(visualRotation);
        bike.position.copy(visualPosition).add(
          worldModelOffset.copy(modelPivotOffset).applyQuaternion(visualRotation),
        );
        wheels.forEach((wheel) => { wheel.rotation.z -= renderSpeed * frameSeconds / 3.6 / 0.505; });
        bike.updateMatrixWorld(true);
        wheels[1].getWorldPosition(frontWheelWorldPosition);
        root.dataset.frontWheelRotation = String(wheels[1].rotation.z);
        root.dataset.frontWheelClearance = String(
          frontWheelWorldPosition.y - mountainHeightAt(frontWheelWorldPosition.x),
        );
        root.dataset.worldX = String(state.position.x);
        root.dataset.renderWorldX = String(visualPosition.x);
        root.dataset.worldY = String(state.position.y);
        root.dataset.brakePressed = String(input.state.brake);
        root.dataset.throttlePressed = String(input.state.throttle);
        root.dataset.physicsSpeedLongitudinal = String(physics.getState().speed / 3.6);
        root.dataset.airborne = String(state.airborne);
        root.dataset.crashed = String(state.crashed);
        root.dataset.lockedRoll = String(Math.abs(state.rotation.x) + Math.abs(state.rotation.y));
        cameraTarget.set(visualPosition.x + 0.15, visualPosition.y + 0.25, visualPosition.z);
        cameraGoal.set(visualPosition.x - 6.8, visualPosition.y + 3.4, visualPosition.z + 8.2);
        camera.position.lerp(cameraGoal, 1 - Math.exp(-4.5 * Math.min(frameSeconds, 0.05)));
        camera.lookAt(cameraTarget);
        speedHud.innerHTML = `${Math.round(renderSpeed)} <small>КМ/Ч</small>`;
        statusHud.textContent = state.crashed ? "ПАДЕНИЕ · НАЖМИ R ИЛИ ПЕРЕЗАПУСК" : state.airborne ? "В ПОЛЁТЕ · КОНТРОЛИРУЙ НАКЛОН" : "MOUNTAIN PASS · ГАЗ / ТОРМОЗ / НАКЛОН";
        renderer.render(scene, camera);
      },
    );

    physics.reset(spawn());
    syncPhysicsSnapshots();
    loading.hidden = true;
    loop.start();

    window.addEventListener("pagehide", () => {
      loop.stop(); observer.disconnect(); input.dispose();
      root.removeEventListener("game-restart", restart);
      level.dispose(); renderer.dispose(); physics.dispose();
      bike.traverse((object) => {
        if (object instanceof THREE.Mesh) {
          object.geometry.dispose();
          const materials = Array.isArray(object.material) ? object.material : [object.material];
          materials.forEach((material) => {
            for (const value of Object.values(material)) {
              if (value instanceof THREE.Texture) value.dispose();
            }
            material.dispose();
          });
        }
      });
    }, { once: true });
  } catch (cause) {
    console.error(cause);
    loading.hidden = true;
    error.hidden = false;
    error.textContent = `Не удалось запустить 3D-прототип: ${cause instanceof Error ? cause.message : String(cause)}`;
  }
}
void start();
