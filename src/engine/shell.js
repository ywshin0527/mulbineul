// 로켓·유탄 포탄 모양(투사체 메시). 앞쪽(-z)이 탄두. 모델 파일 없이 기본 도형으로 만든다.
import * as THREE from 'three';
export function shellMesh(spec) {
	const g = new THREE.Group(), rocket = spec.rocket !== false;
	const body = new THREE.MeshStandardMaterial({ color: rocket ? 0x5b6b3a : 0x3a3f4a, roughness: 0.5, metalness: 0.5 }), tip = new THREE.MeshStandardMaterial({ color: rocket ? 0x8a5a2a : 0xc9a24a, roughness: 0.4, metalness: 0.6 });
	const L = rocket ? 0.7 : 0.18, R = rocket ? 0.045 : 0.04;
	const tube = new THREE.Mesh(new THREE.CylinderGeometry(R, R, L, 12).rotateX(Math.PI / 2), body); g.add(tube);
	const nose = new THREE.Mesh(new THREE.ConeGeometry(R * 1.25, L * 0.35, 12).rotateX(-Math.PI / 2), tip); nose.position.z = -L / 2 - L * 0.17; g.add(nose);
	if (rocket) { for (let i = 0; i < 4; i++) { const f = new THREE.Mesh(new THREE.BoxGeometry(0.01, 0.1, 0.14), body); f.position.z = L / 2 - 0.05; f.rotation.z = i * Math.PI / 2; f.position.x = Math.cos(i * Math.PI / 2) * 0.06; f.position.y = Math.sin(i * Math.PI / 2) * 0.06; f.rotation.z = i * Math.PI / 2 + Math.PI / 2; g.add(f); } const flame = new THREE.Mesh(new THREE.SphereGeometry(0.07, 8, 6), new THREE.MeshBasicMaterial({ color: 0xffa040, toneMapped: false })); flame.position.z = L / 2 + 0.05; flame.scale.z = 2.2; g.add(flame); }
	return g;
}
