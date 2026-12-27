import * as THREE from "three";

export function addLighting(scene: THREE.Scene, renderer: THREE.WebGLRenderer): void {
  scene.background = new THREE.Color(0x9bb7c3);
  scene.fog = new THREE.Fog(0x9bb7c3, 55, 190);

  const ambient = new THREE.HemisphereLight(0xc9e3f0, 0x554737, 1.55);
  scene.add(ambient);

  const sun = new THREE.DirectionalLight(0xffe1b2, 3.2);
  sun.position.set(-32, 48, 24);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  sun.shadow.camera.left = -48;
  sun.shadow.camera.right = 48;
  sun.shadow.camera.top = 48;
  sun.shadow.camera.bottom = -48;
  sun.shadow.camera.near = 1;
  sun.shadow.camera.far = 130;
  sun.shadow.bias = -0.00025;
  scene.add(sun);
  scene.add(sun.target);

  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.05;
}
