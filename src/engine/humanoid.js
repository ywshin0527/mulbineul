import * as THREE from 'three';

// 박스 조립 결투사. 다리·팔 스윙, 쓰러짐 애니메이션 포함.
export function createHumanoid(color, accent = 0xffffff) {
	const root = new THREE.Group();
	const suit = new THREE.MeshStandardMaterial({ color, roughness: 0.55, metalness: 0.35 });
	const dark = new THREE.MeshStandardMaterial({ color: 0x15171c, roughness: 0.6, metalness: 0.5 });
	const glow = new THREE.MeshStandardMaterial({ color: 0x000000, emissive: accent, emissiveIntensity: 2.6 });
	const mk = (g, m, x, y, z, parent = root) => { const o = new THREE.Mesh(g, m); o.position.set(x, y, z); o.castShadow = true; parent.add(o); return o; };

	const legL = new THREE.Group(), legR = new THREE.Group();
	legL.position.set(-0.17, 0.9, 0); legR.position.set(0.17, 0.9, 0);
	for (const l of [legL, legR]) { mk(new THREE.BoxGeometry(0.22, 0.88, 0.24), dark, 0, -0.44, 0, l); mk(new THREE.BoxGeometry(0.24, 0.1, 0.34), suit, 0, -0.85, 0.05, l); root.add(l); }

	const torso = mk(new THREE.BoxGeometry(0.62, 0.62, 0.34), suit, 0, 1.22, 0);
	mk(new THREE.BoxGeometry(0.5, 0.12, 0.36), dark, 0, 0.95, 0);
	mk(new THREE.BoxGeometry(0.16, 0.16, 0.04), glow, 0, 1.28, 0.18);
	const head = mk(new THREE.BoxGeometry(0.3, 0.3, 0.3), dark, 0, 1.64, 0);
	mk(new THREE.BoxGeometry(0.24, 0.07, 0.04), glow, 0, 1.66, 0.16);

	const armL = new THREE.Group(), armR = new THREE.Group();
	armL.position.set(-0.4, 1.46, 0); armR.position.set(0.4, 1.46, 0);
	for (const a of [armL, armR]) { mk(new THREE.BoxGeometry(0.16, 0.6, 0.16), suit, 0, -0.28, 0, a); root.add(a); }
	// 들고 있는 총
	const gun = new THREE.Group(); gun.position.set(0.1, -0.5, 0.25);
	mk(new THREE.BoxGeometry(0.08, 0.1, 0.5), dark, 0, 0, 0.1, gun); mk(new THREE.BoxGeometry(0.03, 0.03, 0.2), glow, 0, 0.06, 0.2, gun);
	armR.add(gun);
	armR.rotation.x = -1.2; armL.rotation.x = -1.0; armL.rotation.y = 0.5;

	root.userData = { legL, legR, armL, armR, torso, head, phase: 0, dead: 0 };
	return root;
}

export function animateHumanoid(h, dt, speed, dead) {
	const u = h.userData;
	if (dead) {
		u.dead = Math.min(1, u.dead + dt * 2.2);
		h.rotation.x = -u.dead * Math.PI / 2; h.position.y = Math.max(0, h.position.y) + 0;
		return;
	}
	u.dead = 0; h.rotation.x = 0;
	u.phase += dt * speed * 2.2;
	const s = Math.sin(u.phase) * Math.min(1, speed / 4) * 0.8;
	u.legL.rotation.x = s; u.legR.rotation.x = -s;
	u.torso.position.y = 1.22 + Math.abs(Math.sin(u.phase)) * 0.02 * Math.min(1, speed / 4);
}
