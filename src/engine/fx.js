import * as THREE from 'three';

// 예광탄, 탄흔, 불꽃/피격 파티클 (풀링)
export function createFx(scene) {
	const tracers = [], sparks = [], decals = [], blasts = [], fires = [];
	// 폭발/화염용 공유 라이트: 미리 추가해 두어 셰이더 재컴파일을 피한다
	const boomLight = new THREE.PointLight(0xff9040, 0, 18); scene.add(boomLight); let boomT = 0;
	const blastGeo = new THREE.SphereGeometry(1, 14, 10), discGeo = new THREE.CircleGeometry(1, 24); discGeo.rotateX(-Math.PI / 2);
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
		// 폭발: 팽창하는 불덩이 + 불꽃 + 섬광
		explosion(pos, radius) {
			const m = new THREE.Mesh(blastGeo, new THREE.MeshBasicMaterial({ color: 0xffa040, transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending, depthWrite: false }));
			m.position.copy(pos); scene.add(m); blasts.push({ m, life: 0.45, max: 0.45, r: radius });
			for (let i = 0; i < 40; i++) {
				const s = new THREE.Mesh(sparkGeo, new THREE.MeshBasicMaterial({ color: i % 3 ? 0xffb050 : 0xffe9b0, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false }));
				s.position.copy(pos); const v = tmp.set(Math.random() - 0.5, Math.random() * 0.9, Math.random() - 0.5).normalize().multiplyScalar(4 + Math.random() * radius * 1.6);
				scene.add(s); sparks.push({ m: s, v: v.clone(), life: 0.5 + Math.random() * 0.4, max: 0.9 });
			}
			boomLight.position.copy(pos).y += 0.8; boomLight.color.set(0xff9040); boomLight.intensity = 90; boomT = 0.5;
		},
		// 화염병 불바다: 바닥 원판 + 위로 솟는 불씨
		fireZone(pos, radius, dur) {
			const m = new THREE.Mesh(discGeo, new THREE.MeshBasicMaterial({ color: 0xff5a14, transparent: true, opacity: 0.5, blending: THREE.AdditiveBlending, depthWrite: false }));
			m.position.copy(pos).y += 0.03; m.scale.setScalar(radius); scene.add(m); fires.push({ m, pos: pos.clone(), r: radius, life: dur, max: dur });
		},
		shatter(pos) { this.impact(pos, up, 0xbfe6ff, 12, false); },
		update(dt) {
			if (boomT > 0) { boomT -= dt; boomLight.intensity = Math.max(0, boomT / 0.5) * 90; if (boomT <= 0) boomLight.intensity = 0; }
			for (let i = blasts.length - 1; i >= 0; i--) {
				const b = blasts[i]; b.life -= dt; const k = 1 - Math.max(0, b.life) / b.max;
				b.m.scale.setScalar(b.r * (0.25 + 0.75 * Math.sqrt(k))); b.m.material.opacity = (1 - k) * 0.85;
				if (b.life <= 0) { scene.remove(b.m); b.m.material.dispose(); blasts.splice(i, 1); }
			}
			for (let i = fires.length - 1; i >= 0; i--) {
				const f = fires[i]; f.life -= dt;
				f.m.material.opacity = Math.min(0.5, f.life * 0.6) * (0.8 + Math.random() * 0.2);
				for (let n = 0; n < 2; n++) {
					const s = new THREE.Mesh(sparkGeo, new THREE.MeshBasicMaterial({ color: Math.random() < 0.5 ? 0xff7a20 : 0xffc040, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false }));
					const a = Math.random() * 6.283, r = Math.sqrt(Math.random()) * f.r;
					s.position.set(f.pos.x + Math.cos(a) * r, f.pos.y + 0.05, f.pos.z + Math.sin(a) * r);
					scene.add(s); sparks.push({ m: s, v: new THREE.Vector3(0, 1.5 + Math.random() * 2, 0), life: 0.4, max: 0.4, lift: true });
				}
				if (f.life <= 0) { scene.remove(f.m); f.m.material.dispose(); fires.splice(i, 1); }
			}
			for (let i = tracers.length - 1; i >= 0; i--) {
				const t = tracers[i]; t.life -= dt; t.m.material.opacity = Math.max(0, t.life / t.max) * 0.9;
				if (t.life <= 0) { scene.remove(t.m); t.m.material.dispose(); tracers.splice(i, 1); }
			}
			for (let i = sparks.length - 1; i >= 0; i--) {
				const s = sparks[i]; s.life -= dt; s.v.y -= (s.lift ? 0 : 12) * dt; s.m.position.addScaledVector(s.v, dt);
				s.m.material.opacity = Math.max(0, s.life / s.max);
				if (s.life <= 0) { scene.remove(s.m); s.m.material.dispose(); sparks.splice(i, 1); }
			}
			for (let i = decals.length - 1; i >= 0; i--) { decals[i].life -= dt; if (decals[i].life <= 0) { scene.remove(decals[i].m); decals.splice(i, 1); } }
		},
		clear() {
			for (const l of [tracers, sparks, decals, blasts, fires]) { for (const o of l) scene.remove(o.m); l.length = 0; }
			boomLight.intensity = 0; boomT = 0;
		},
	};
}
