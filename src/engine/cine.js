import * as THREE from 'three';
import { createHumanoid, animateHumanoid } from './humanoid.js';

// 컷신 연출: 아레나 위에 주인공(나인)과 상대를 세우고, 샷 이름에 따라 카메라를 움직인다.
// 모든 맵에서 중앙 엄폐물을 피해 시야가 트이는 x=18 라인에 무대를 세운다.
const X = 18;
const H = new THREE.Vector3(X, 0, 6), R = new THREE.Vector3(X, 0, -6);
const lerp = (a, b, t) => a + (b - a) * t;
const ease = t => t * t * (3 - 2 * t);
const face = (o, from, to) => { o.rotation.y = Math.atan2(to.x - from.x, to.z - from.z); };

// 샷: (s = 0~1 진행도, rz = 상대 z) → 카메라 위치·시선·FOV
const SHOTS = {
	establish: s => ({ p: [X - lerp(26, 13, s), lerp(10, 5, s), lerp(22, 14, s)], l: [X, 2, -2], fov: 55 }),
	crane: s => { const a = lerp(2.3, 3.4, s); return { p: [X + Math.cos(a) * 11, lerp(4, 10, s), Math.sin(a) * 11], l: [X, 2, 0], fov: 50 }; },
	wide: s => ({ p: [X - lerp(10, 7.5, s), 2.2, 0], l: [X, 1.5, 0], fov: 50 }),
	hero: s => ({ p: [H.x + 0.9, 1.5, H.z - lerp(2.6, 2.0, s)], l: [H.x, 1.55, H.z], fov: 38 }),
	heroSide: s => ({ p: [H.x - 3.2, 1.3, H.z - lerp(0.6, 1.2, s)], l: [H.x, 1.5, H.z - 0.3], fov: 40 }),
	rival: s => ({ p: [H.x + 0.55, 1.75, H.z + lerp(1.3, 0.8, s)], l: [R.x, 1.6, R.z], fov: 34 }),
	rivalLow: s => ({ p: [R.x - 1.0, 0.7, R.z + lerp(2.6, 2.0, s)], l: [R.x, 1.55, R.z], fov: 40 }),
	duel: (s, rz) => ({ p: [X - 6, 1.6, rz + 3], l: [X, 1.4, rz], fov: 48 }),
};

export function createCineScene(scene, color, withRival) {
	const hero = createHumanoid(0x2a6f8f, 0x7ad8ff); hero.position.copy(H); face(hero, H, R); scene.add(hero);
	let rival = null;
	if (withRival) { rival = createHumanoid(color, color); rival.position.copy(R); face(rival, R, H); scene.add(rival); }
	// 어두운 맵에서도 얼굴이 보이도록 키 라이트
	const key = new THREE.PointLight(0xbfd8ff, 40, 16, 1.6); key.position.set(X - 2, 3.2, 3); scene.add(key);
	const rim = new THREE.PointLight(withRival ? color : 0x7ad8ff, 40, 16, 1.6); rim.position.set(X + 2, 3, -3); scene.add(rim);
	let shot = 'establish', t = 0, walking = false;
	return {
		shot(id) { shot = SHOTS[id] ? id : 'wide'; t = 0; },
		update(dt, camera) {
			t += dt;
			const dur = shot === 'duel' ? 5 : 7;
			const s = ease(Math.min(1, t / dur));
			let rz = R.z; walking = false;
			if (rival) {
				if (shot === 'duel') { const w = Math.min(1, t / 5); rz = lerp(-24, R.z, w); walking = w < 1; }
				rival.position.z = rz;
			}
			animateHumanoid(hero, dt, 0, false);
			if (rival) animateHumanoid(rival, dt, walking ? 4 : 0, false);
			const c = SHOTS[shot](s, rz);
			// 숨쉬는 듯한 미세한 핸드헬드 흔들림
			const k = performance.now() / 1000;
			camera.position.set(c.p[0] + Math.sin(k * 0.9) * 0.015, c.p[1] + Math.cos(k * 1.3) * 0.012, c.p[2]);
			camera.lookAt(c.l[0], c.l[1], c.l[2]);
			if (camera.fov !== c.fov) { camera.fov = c.fov; camera.updateProjectionMatrix(); }
		},
		dispose() { scene.remove(hero, key, rim); if (rival) scene.remove(rival); },
	};
}
