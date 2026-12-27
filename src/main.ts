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

    const bike = new THREE.Group();
    const frameMaterial = new THREE.MeshStandardMaterial({ color: 0xc51f2b, metalness: 0.48, roughness: 0.3 });
    const darkMaterial = new THREE.MeshStandardMaterial({ color: 0x171d22, metalness: 0.25, roughness: 0.62 });
    const whiteMaterial = new THREE.MeshStandardMaterial({ color: 0xe7e9e4, metalness: 0.12, roughness: 0.38 });
    const metalMaterial = new THREE.MeshStandardMaterial({ color: 0xb9c4c7, metalness: 0.8, roughness: 0.25 });
    const addBox = (size: [number, number, number], pos: [number, number, number], material: THREE.Material, bevel = 0.04) => {
      const mesh = new THREE.Mesh(new THREE.BoxGeometry(...size), material);
      mesh.position.set(...pos);
      mesh.castShadow = true;
      bike.add(mesh);
      return mesh;
    };
    addBox([1.25,0.18,0.27],[0,0.03,0],darkMaterial);
    addBox([0.72,0.12,0.34],[-0.18,0.25,0],darkMaterial);
    const tank = new THREE.Mesh(new THREE.SphereGeometry(0.29,24,16),frameMaterial);
    tank.scale.set(1.25,0.75,0.82); tank.position.set(0.25,0.22,0); tank.castShadow=true; bike.add(tank);
    const sidePanel = addBox([0.4,0.24,0.055],[0.12,0.06,0.19],whiteMaterial);
    sidePanel.rotation.z=-0.28;
    const engine = new THREE.Mesh(new THREE.CylinderGeometry(0.22,0.25,0.32,20),metalMaterial);
    engine.rotation.x=Math.PI/2; engine.position.set(-0.02,-0.08,0); engine.castShadow=true; bike.add(engine);

    const wheels: THREE.Group[] = [];
    for (const x of [-0.76,0.76]) {
      const pivot = new THREE.Group();
      pivot.position.set(x,-0.42,0);
      bike.add(pivot);
      const tire = new THREE.Mesh(new THREE.TorusGeometry(0.43,0.095,14,40),darkMaterial);
      tire.rotation.y=Math.PI/2; tire.castShadow=true; pivot.add(tire);
      const rim = new THREE.Mesh(new THREE.TorusGeometry(0.3,0.025,10,32),metalMaterial);
      rim.rotation.y=Math.PI/2; pivot.add(rim);
      const hub = new THREE.Mesh(new THREE.CylinderGeometry(0.075,0.075,0.25,16),metalMaterial);
      hub.rotation.x=Math.PI/2; pivot.add(hub);
      for(let i=0;i<12;i++){
        const a=i*Math.PI/6;
        const spoke=new THREE.Mesh(new THREE.BoxGeometry(0.29,0.012,0.012),metalMaterial);
        spoke.position.set(Math.cos(a)*0.15,Math.sin(a)*0.15,0);
        spoke.rotation.z=a; pivot.add(spoke);
      }
      wheels.push(pivot);
    }
    const forkL = new THREE.Mesh(new THREE.CylinderGeometry(0.035,0.05,0.82,12),metalMaterial);
    forkL.position.set(0.62,-0.04,0.13); forkL.rotation.z=-0.28; bike.add(forkL);
    const forkR = forkL.clone(); forkR.position.z=-0.13; bike.add(forkR);
    const handle = new THREE.Mesh(new THREE.CylinderGeometry(0.025,0.025,0.72,12),darkMaterial);
    handle.rotation.x=Math.PI/2; handle.position.set(0.42,0.37,0); bike.add(handle);

    const rider = new THREE.Group();
    const suit = new THREE.MeshStandardMaterial({ color: 0x202c35, roughness: 0.68 });
    const redArmor = new THREE.MeshStandardMaterial({ color: 0xb71926, roughness: 0.42 });
    const body = new THREE.Mesh(new THREE.CapsuleGeometry(0.19,0.48,5,12),suit);
    body.position.set(-0.12,0.58,0); body.rotation.z=-0.55; body.castShadow=true; rider.add(body);
    const chest = new THREE.Mesh(new THREE.BoxGeometry(0.32,0.25,0.34),redArmor);
    chest.position.set(0.02,0.62,0); chest.rotation.z=-0.45; rider.add(chest);
    const helmet = new THREE.Mesh(new THREE.SphereGeometry(0.2,20,16),whiteMaterial);
    helmet.position.set(0.18,0.94,0); helmet.castShadow=true; rider.add(helmet);
    const visor = new THREE.Mesh(new THREE.SphereGeometry(0.14,16,12),darkMaterial);
    visor.scale.set(0.5,0.7,1); visor.position.set(0.29,0.95,0.12); rider.add(visor);
    for(const z of [-0.2,0.2]){
      const arm=new THREE.Mesh(new THREE.CylinderGeometry(0.065,0.085,0.52,12),suit);
      arm.position.set(0.18,0.43,z); arm.rotation.z=-0.7; rider.add(arm);
      const leg=new THREE.Mesh(new THREE.CylinderGeometry(0.075,0.11,0.58,12),suit);
      leg.position.set(-0.22,0.16,z); leg.rotation.z=0.65; rider.add(leg);
    }
    bike.add(rider);
    scene.add(bike);

    const input = new InputRouter(root);
    const spawnX = -72;
    const spawn = () => ({ x: spawnX, y: mountainHeightAt(spawnX)+1.2, z: 0 });
    const restart = () => physics.reset(spawn());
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

    const loop = new GameLoop(
      (dt) => physics.step(dt,input.state),
      (_alpha,frameSeconds) => {
        const state=physics.getState();
        bike.position.set(state.position.x,state.position.y,state.position.z);
        bike.quaternion.set(state.rotation.x,state.rotation.y,state.rotation.z,state.rotation.w);
        wheels.forEach((wheel)=>{ wheel.rotation.z -= state.speed*frameSeconds/3.6/0.43; });
        const target=new THREE.Vector3(state.position.x-0.25,state.position.y+0.2,state.position.z);
        const cameraGoal=new THREE.Vector3(state.position.x-6.5,state.position.y+3.1,state.position.z+8.5);
        camera.position.lerp(cameraGoal,1-Math.exp(-3.2*frameSeconds));
        camera.lookAt(target);
        speedHud.innerHTML=`${Math.round(state.speed)} <small>КМ/Ч</small>`;
        statusHud.textContent=state.crashed?"ПАДЕНИЕ · НАЖМИ R ИЛИ ПЕРЕЗАПУСК":state.airborne?"В ПОЛЁТЕ · КОНТРОЛИРУЙ НАКЛОН":"MOUNTAIN PASS · ГАЗ / ТОРМОЗ / НАКЛОН";
        renderer.render(scene,camera);
      },
    );

    physics.reset(spawn());
    loading.hidden=true;
    loop.start();

    window.addEventListener("pagehide",()=>{
      loop.stop(); observer.disconnect(); input.dispose();
      root.removeEventListener("game-restart",restart);
      level.dispose(); renderer.dispose(); physics.dispose();
      frameMaterial.dispose(); darkMaterial.dispose(); whiteMaterial.dispose(); metalMaterial.dispose(); suit.dispose(); redArmor.dispose();
    },{once:true});
  } catch(cause) {
    console.error(cause);
    loading.hidden=true;
    error.hidden=false;
    error.textContent=`Не удалось запустить 3D-прототип: ${cause instanceof Error?cause.message:String(cause)}`;
  }
}
void start();
