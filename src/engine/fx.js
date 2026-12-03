import * as THREE from 'three';

// 예광탄, 탄흔, 불꽃/피격 파티클 (풀링)
export function createFx(scene) {
	const tracers = [], sparks = [], decals = [];
	const tracerGeo = new THREE.CylinderGeometry(0.012, 0.012, 1, 5, 1, true); tracerGeo.rotateX(Math.PI / 2); tracerGeo.translate(0, 0, -0.5);
	const sparkGeo = new THREE.BoxGeometry(0.035, 0.035, 0.12);
	const decalGeo = new THREE.CircleGeometry(0.07, 10);
	const decalMat = new THREE.MeshBasicMaterial({ color: 0x050505, transparent: true, opacity: 0.8, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -4 });
	const up = new THREE.Vector3(0, 1, 0), tmp = new THREE.Vector3();

	return {
		tracer(from, to, color, life = 0.07) {
			const m = new THREE.Mesh(tracerGeo, new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending, depthWrite: false }));
			m.position.copy(from); m.lookAt(to); m.scale.set(1, 1, from.distanceTo(to));
			scene.add(m); tracers.push({ m, life, max: life });
		},
		impact(point, normal, color = 0xffc070, count = 7, decal = true) {
			for (let i = 0; i < count; i++) {
				const m = new THREE.Mesh(sparkGeo, new THREE.MeshBasicMaterial({ color, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false }));
				m.position.copy(point);
				const v = tmp.set((Math.random() - 0.5), Math.random() * 0.8 + 0.2, (Math.random() - 0.5)).add(normal.clone().multiplyScalar(1.2)).normalize().multiplyScalar(2 + Math.random() * 4);
				scene.add(m); sparks.push({ m, v: v.clone(), life: 0.35 + Math.random() * 0.25, max: 0.6 });
			}
			if (decal) {
				const d = new THREE.Mesh(decalGeo, decalMat);
				d.position.copy(point).addScaledVector(normal, 0.012);
				d.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), normal);
				scene.add(d); decals.push({ m: d, life: 14 });
				if (decals.length > 80) { const o = decals.shift(); scene.remove(o.m); }
			}
		},
		update(dt) {
			for (let i = tracers.length - 1; i >= 0; i--) {
				const t = tracers[i]; t.life -= dt; t.m.material.opacity = Math.max(0, t.life / t.max) * 0.9;
				if (t.life <= 0) { scene.remove(t.m); t.m.material.dispose(); tracers.splice(i, 1); }
			}
			for (let i = sparks.length - 1; i >= 0; i--) {
				const s = sparks[i]; s.life -= dt; s.v.y -= 12 * dt; s.m.position.addScaledVector(s.v, dt);
				s.m.material.opacity = Math.max(0, s.life / s.max);
				if (s.life <= 0) { scene.remove(s.m); s.m.material.dispose(); sparks.splice(i, 1); }
			}
			for (let i = decals.length - 1; i >= 0; i--) { decals[i].life -= dt; if (decals[i].life <= 0) { scene.remove(decals[i].m); decals.splice(i, 1); } }
		},
		clear() {
			for (const l of [tracers, sparks, decals]) { for (const o of l) scene.remove(o.m); l.length = 0; }
		},
	};
}
