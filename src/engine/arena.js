import * as THREE from 'three';
import { surface, boxGeometry, emissive } from './materials.js';

function skyDome(colors) {
	const [top, mid, bottom] = colors.map(c => new THREE.Color(c));
	const mat = new THREE.ShaderMaterial({
		side: THREE.BackSide, depthWrite: false, fog: false,
		uniforms: { top: { value: top }, mid: { value: mid }, bot: { value: bottom } },
		vertexShader: 'varying vec3 vP; void main(){ vP = normalize(position); gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
		fragmentShader: `uniform vec3 top, mid, bot; varying vec3 vP;
			void main(){ float h = clamp(vP.y*1.4+0.1, 0.0, 1.0);
				vec3 c = h < 0.35 ? mix(bot, mid, h/0.35) : mix(mid, top, (h-0.35)/0.65);
				gl_FragColor = vec4(c, 1.0); }`,
	});
	return new THREE.Mesh(new THREE.SphereGeometry(250, 32, 16), mat);
}

export function buildArena(scene, map) {
	const t = map.theme;
	const group = new THREE.Group();
	scene.add(group);
	scene.background = null;
	scene.fog = new THREE.FogExp2(t.fog, t.fogDensity);
	group.add(skyDome(t.sky));
	scene.environmentIntensity = t.env;

	const hemi = new THREE.HemisphereLight(t.hemi[0], t.hemi[1], t.hemi[2]); group.add(hemi);
	const sun = new THREE.DirectionalLight(t.sun, t.sunPower);
	sun.position.set(...t.sunPos);
	sun.castShadow = true;
	sun.shadow.mapSize.set(2048, 2048);
	const sc = sun.shadow.camera; sc.left = -34; sc.right = 34; sc.top = 34; sc.bottom = -34; sc.near = 1; sc.far = 90;
	sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.04;
	group.add(sun);

	// 바닥 (큰 평면, 타일 UV)
	const fw = map.hx * 2 + 4, fd = map.hz * 2 + 4;
	const floor = new THREE.Mesh(boxGeometry(fw, 1, fd, 4), surface(t.floor, t.floorTint ?? 0xffffff, t.floorTint ? 0.9 : 0.55, t.floorTint ? 0.0 : 0.15));
	floor.position.set(0, -0.5, 0); floor.receiveShadow = true; group.add(floor);

	const accent = emissive(t.accent, 1.5);
	const trimGeo = (w, d) => new THREE.BoxGeometry(w, 0.05, d);
	const meshes = [];

	for (const b of map.solids) {
		const w = b.maxX - b.minX, h = b.maxY - b.minY, d = b.maxZ - b.minZ;
		const isWall = b.kind === 'wall';
		const tint = t.tints?.[b.kind], mat = surface(isWall ? t.wall : t.crate, tint ?? (isWall ? 0xd8dce2 : 0xffffff), t.tints ? 0.85 : isWall ? 0.8 : 0.5, t.tints ? 0.0 : isWall ? 0.05 : 0.45);
		const m = new THREE.Mesh(boxGeometry(w, h, d, 3), mat);
		m.position.set((b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2, (b.minZ + b.maxZ) / 2);
		m.castShadow = !isWall; m.receiveShadow = true;
		group.add(m); meshes.push(m);
		if (b.trim) { // 윗면 가장자리 네온 라인
			const x = m.position.x, z = m.position.z;
			for (const [sx, sz, tw, td] of [[0, 1, w, 0.05], [0, -1, w, 0.05], [1, 0, 0.05, d], [-1, 0, 0.05, d]]) {
				const s = new THREE.Mesh(trimGeo(tw, td), accent);
				s.position.set(x + sx * (w / 2 - 0.025), b.maxY + 0.01, z + sz * (d / 2 - 0.025));
				group.add(s);
			}
		}
	}

	// 외벽 상단 네온 띠와 바닥 안전선
	const ring = [[0, -map.hz + 0.05, map.hx * 2, 0.15], [0, map.hz - 0.05, map.hx * 2, 0.15], [-map.hx + 0.05, 0, 0.15, map.hz * 2], [map.hx - 0.05, 0, 0.15, map.hz * 2]];
	for (const [x, z, w, d] of ring) {
		const s = new THREE.Mesh(new THREE.BoxGeometry(w, 0.15, d), accent); s.position.set(x, 1.4, z); group.add(s);
		const f = new THREE.Mesh(new THREE.BoxGeometry(w, 0.02, d), accent); f.position.set(x, 0.011, z); group.add(f);
	}
	// 중앙선과 데칼
	const line = new THREE.Mesh(new THREE.BoxGeometry(map.hx * 2, 0.02, 0.12), emissive(0xffffff, 0.6));
	line.position.y = 0.012; group.add(line);

	// 네온 점광원 몇 개
	for (const [x, z] of [[-14, -10], [14, 10], [14, -10], [-14, 10]]) {
		const l = new THREE.PointLight(t.accent, 18, 14, 2); l.position.set(x, 2.6, z); group.add(l);
	}

	// 떠다니는 먼지 입자
	const n = 260, pos = new Float32Array(n * 3);
	for (let i = 0; i < n; i++) { pos[i * 3] = (Math.random() - 0.5) * map.hx * 2; pos[i * 3 + 1] = Math.random() * 6; pos[i * 3 + 2] = (Math.random() - 0.5) * map.hz * 2; }
	const dg = new THREE.BufferGeometry(); dg.setAttribute('position', new THREE.BufferAttribute(pos, 3));
	const dust = new THREE.Points(dg, new THREE.PointsMaterial({ color: 0xffffff, size: 0.06, transparent: true, opacity: 0.35, depthWrite: false, sizeAttenuation: true }));
	group.add(dust);

	return {
		group, meshes,
		update(dt) { const p = dg.attributes.position; for (let i = 0; i < n; i++) { p.array[i * 3 + 1] += dt * 0.12; if (p.array[i * 3 + 1] > 6) p.array[i * 3 + 1] = 0; } p.needsUpdate = true; },
		dispose() { scene.remove(group); group.traverse(o => { o.geometry?.dispose(); }); },
	};
}
