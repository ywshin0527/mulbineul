import * as THREE from 'three';

// 겨울 스킨 입히기: 원래 무기 모델(24종 전부)에 ① 테마 무늬 재질(셰이더) ② 테마 소품(장식)을 얹는다.
// 모델 단위(스케일 전) 기준으로 동작하고, 길이 u = 모델의 가장 긴 변.
const T = { value: 0 }; // 오로라 애니메이션 시간
const MV = { value: 0 }; // 이동·시점 활동량(0~1): 오로라 빛이 따라 움직일 때 밝아진다
export const tickSkins = (dt, move = 0) => { T.value += dt; MV.value = move; };

// 프래그먼트 패턴: p = 모델 좌표를 길이로 나눈 값(무기 크기와 무관한 무늬). 결과를 diffuseColor.rgb / skinEm 에 쓴다.
const GLSL = {
	candycane: `
		float s = fract((p.z * 5.0 + p.y * 3.4 + p.x * 3.4)); float st = smoothstep(.46, .5, s) - smoothstep(.96, 1., s);
		diffuseColor.rgb = mix(vec3(.96,.95,.95), vec3(.85,.06,.12), st); rough = .22; skinEm = diffuseColor.rgb * .02;`,
	evergreen: `
		float band = smoothstep(.07,.09, fract(p.z * 4.2)) ; vec3 g = mix(vec3(.62,.46,.1), vec3(.02,.22,.08), band);
		float dots = step(.985, fract(sin(dot(floor(p * 38.), vec3(12.9,78.2,37.7))) * 43758.5)); g = mix(g, vec3(.9,.08,.1), dots);
		diffuseColor.rgb = g; rough = .45; skinEm = vec3(.9,.7,.15) * (1. - band) * .12 + vec3(.9,.1,.1) * dots * .2;`,
	gingerbread: `
			float n1 = fract(sin(dot(floor(p * 90.), vec3(12.9,78.2,37.7))) * 43758.5), n2 = sin(p.z * 37. + p.y * 21.) * sin(p.x * 29. + p.z * 13.);
			vec3 b = mix(vec3(.26,.11,.035), vec3(.40,.19,.07), .5 + .5 * n2); b *= .9 + .2 * n1;
			float w = abs(fract(p.z * 7. + sin((p.x + p.y) * 34.) * .05) - .5); float ic = 1. - smoothstep(.018, .032, w);
			vec2 q = vec2(p.z * 13., (p.x + p.y) * 13.); vec2 cell = floor(q), f = fract(q) - .5; float h = fract(sin(dot(cell, vec2(41.3, 17.9))) * 9731.1);
			float gd = step(.82, h) * (1. - smoothstep(.2, .26, length(f)));
			vec3 gc = h > .94 ? vec3(.7,.03,.06) : (h > .88 ? vec3(.04,.4,.12) : vec3(.8,.55,.05));
			diffuseColor.rgb = mix(b, vec3(.99,.96,.9), ic); diffuseColor.rgb = mix(diffuseColor.rgb, gc, gd * (1. - ic)); rough = mix(.88, .35, max(ic, gd)); skinEm = gc * gd * .06;`,
	frost: `
		float k = .5 + .5 * sin(p.y * 6. + p.z * 3.); diffuseColor.rgb = mix(vec3(.05,.30,.75), vec3(.25,.65,.95), k); rough = .08; skinEm = vec3(.05,.22,.5) * (.3 + .7 * k);`,
	snowman: `
		float sc = smoothstep(.05,.07, fract(p.z * 3.1)) ; diffuseColor.rgb = mix(vec3(.85,.08,.12), vec3(.96,.97,1.), sc); float cl = step(.99, fract(sin(dot(floor(p * 34.), vec3(3.3,41.1,9.9))) * 9731.1)); diffuseColor.rgb = mix(diffuseColor.rgb, vec3(.05), cl); rough = .9; skinEm = vec3(0.);`,
	aurora: `
		float w = sin(p.z * 9. + uT * 1.6 + p.y * 7.) * .5 + .5, w2 = sin(p.z * 5. - uT * 1.1 + p.x * 20.) * .5 + .5;
		vec3 c = mix(vec3(.15,1.,.6), vec3(.7,.35,1.), w); c = mix(c, vec3(.3,.7,1.), w2 * .5); diffuseColor.rgb = c * .2 + .03; rough = .25; skinEm = c * (.4 + .3 * w2) * (1. + uM * 1.6);`,
};
const ROUGH = { candycane: 0.3, evergreen: 0.5, gingerbread: 0.85, frost: 0.1, snowman: 0.9, aurora: 0.3 };

function themedMaterial(id, u, base) {
	const m = new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: ROUGH[id], metalness: id === 'frost' || id === 'aurora' ? 0.15 : 0.02, flatShading: id === 'frost',
		transparent: id === 'frost' && false, normalMap: base?.normalMap ?? null, normalScale: new THREE.Vector2(0.5, 0.5) });
	m.customProgramCacheKey = () => 'skin-' + id;
	m.onBeforeCompile = sh => {
		sh.uniforms.uT = T; sh.uniforms.uM = MV; sh.uniforms.uU = { value: u };
		sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\nattribute vec3 skinPos;\nvarying vec3 vSP;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvSP = skinPos;');
		sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec3 vSP; uniform float uT; uniform float uU; uniform float uM;')
			.replace('#include <color_fragment>', `#include <color_fragment>\n{ vec3 p = vSP / uU; float rough = .5; vec3 skinEm = vec3(0.);\n${GLSL[id]}\nskinEmG = skinEm; roughG = rough; }`)
			.replace('void main() {', 'vec3 skinEmG = vec3(0.); float roughG = .5;\nvoid main() {')
			.replace('#include <roughnessmap_fragment>', '#include <roughnessmap_fragment>\nroughnessFactor = roughG;')
			.replace('#include <emissivemap_fragment>', '#include <emissivemap_fragment>\ntotalEmissiveRadiance += skinEmG;');
	};
	return m;
}

const mat = (c, o = {}) => new THREE.MeshStandardMaterial({ color: c, roughness: 0.5, metalness: 0.05, ...o });
const glow = (c, k = 0.8, o = {}) => new THREE.MeshStandardMaterial({ color: c, emissive: c, emissiveIntensity: k, roughness: 0.3, ...o });
const add = (g, geo, m, x, y, z) => { const o = new THREE.Mesh(geo, m); o.position.set(x, y, z); g.add(o); return o; };
const ball = (g, r, m, x, y, z) => add(g, new THREE.SphereGeometry(r, 16, 12), m, x, y, z);
const addBlend = c => new THREE.MeshBasicMaterial({ color: c, transparent: true, opacity: 0.9, blending: THREE.AdditiveBlending, depthWrite: false });

// 소품: bb = 모델 경계 상자, u = 가장 긴 변. 위쪽 중앙 / 앞끝 / 뒤끝 기준으로 단다.
const PROPS = {
	candycane(g, bb, u) {
		const c = bb.getCenter(new THREE.Vector3()), top = bb.max.y, red = mat(0xe0202e, { roughness: 0.25 }), white = mat(0xfff6f2, { roughness: 0.25 });
		// 큰 리본 (윗면 중앙)
		const bz = c.z + u * 0.08; ball(g, u * 0.022, red, c.x, top + u * 0.012, bz);
		for (const s of [-1, 1]) { const w = add(g, new THREE.ConeGeometry(u * 0.03, u * 0.07, 4), red, c.x + s * u * 0.06, top + u * 0.014, bz); w.rotation.z = -s * Math.PI / 2; w.scale.set(1, 1, 0.35); }
		// 캔디케인 갈고리 (아래에 매달림)
		const R = u * 0.045, hook = add(g, new THREE.TorusGeometry(R, u * 0.011, 8, 20, Math.PI * 1.1).rotateY(Math.PI / 2), white, c.x, bb.min.y - R * 0.2, c.z - u * 0.05);
		hook.rotation.x = Math.PI; add(g, new THREE.CylinderGeometry(u * 0.011, u * 0.011, u * 0.07, 8), red, c.x, bb.min.y + u * 0.0, c.z - u * 0.05 - R);
		// 사탕 조준점 (앞끝)
		ball(g, u * 0.018, glow(0x2fe070, 0.7), c.x, top + u * 0.01, bb.min.z + u * 0.08);
		add(g, new THREE.TorusGeometry(u * 0.03, u * 0.006, 6, 16), white, c.x, top + u * 0.01, bb.min.z + u * 0.08).rotation.y = Math.PI / 2;
	},
	evergreen(g, bb, u) {
		const c = bb.getCenter(new THREE.Vector3()), top = bb.max.y, green = mat(0x1f8a3a, { roughness: 0.7 }), berry = glow(0xe0202e, 0.5);
		// 솔잎 화환 고리(몸통 둘레) + 열매
		const wr = add(g, new THREE.TorusGeometry(u * 0.06, u * 0.02, 8, 22), green, c.x, c.y, c.z + u * 0.12); wr.scale.set(1, 1, 1);
		for (let i = 0; i < 7; i++) { const a = i * 0.9; ball(g, u * 0.01, berry, c.x + Math.cos(a) * u * 0.065, c.y + Math.sin(a) * u * 0.065, c.z + u * 0.12 + Math.cos(a * 2) * u * 0.012); }
		// 윗면 솔가지 + 금빛 별
		for (let i = 0; i < 3; i++) add(g, new THREE.ConeGeometry(u * (0.05 - i * 0.012), u * 0.07, 10), green, c.x, top + u * (0.03 + i * 0.04), c.z - u * 0.12);
		add(g, new THREE.OctahedronGeometry(u * 0.026, 0).scale(1, 1, 0.4), glow(0xffd24a, 1, { metalness: 0.7 }), c.x, top + u * 0.17, c.z - u * 0.12);
		// 장식 전구 줄
		for (let i = 0; i < 6; i++) ball(g, u * 0.009, glow([0xff4040, 0xffd24a, 0x4aa8ff][i % 3], 1.2), c.x + u * 0.03, bb.min.y + u * 0.015 - Math.sin(i / 5 * Math.PI) * u * 0.012, c.z - u * 0.3 + i * u * 0.1);
	},
	gingerbread(g, bb, u) {
		// 무기 모양은 그대로 두고, 쿠키 질감(셰이더) 위에 작은 장식만 얹는다: 검은콩 대신 구미 단추 · 아이싱 방울 · 매달린 진저브레드 맨
		const c = bb.getCenter(new THREE.Vector3()), sz = bb.getSize(new THREE.Vector3()), top = bb.max.y;
		const icing = mat(0xfff4e0, { roughness: 0.45 }), dark = mat(0x8a4e1e, { roughness: 0.95 });
		const gum = [0xe0202e, 0x2fb050, 0xffc828, 0xe0202e, 0x2fb050];
		// 윗면 구미 단추 줄
		gum.forEach((cl, i) => ball(g, u * 0.012, mat(cl, { roughness: 0.25 }), c.x, top - u * 0.03, bb.min.z + sz.z * (0.2 + i * 0.15)).scale.set(1, 0.6, 1));
		// 윗면 아이싱 방울(작게)
		for (let i = 0; i < 9; i++) ball(g, u * 0.006, icing, c.x, top - u * 0.032, bb.min.z + sz.z * (0.12 + i * 0.095)).scale.set(1, 0.7, 1.2);
		// 밑면 고드름 아이싱
		for (let i = 0; i < 6; i++) add(g, new THREE.ConeGeometry(u * 0.005, u * 0.02, 6), icing, c.x, bb.min.y + u * 0.03, bb.min.z + sz.z * (0.3 + i * 0.1)).rotation.x = Math.PI;
		// 앞끝 설탕 사탕 조준점
		ball(g, u * 0.012, mat(0xe0202e, { roughness: 0.2 }), c.x, top - u * 0.025, bb.min.z + sz.z * 0.04);
		// 매달린 진저브레드 맨 (빨간 리본 끈)
		const man = new THREE.Shape(); man.moveTo(-0.06, 0.72); [[-0.34, 0.7], [-0.34, 0.56], [-0.1, 0.52], [-0.2, 0], [-0.06, 0], [0, 0.28], [0.06, 0], [0.2, 0], [0.1, 0.52], [0.34, 0.56], [0.34, 0.7], [0.06, 0.72]].forEach(q => man.lineTo(q[0], q[1])); man.absarc(0, 0.86, 0.14, -1.17, 4.31, false);
		const ms = u * 0.075, cx = c.x, cz = bb.max.z - sz.z * 0.28, cy = bb.min.y + u * 0.02;
		const m = new THREE.Mesh(new THREE.ExtrudeGeometry(man, { depth: u * 0.01, bevelEnabled: true, bevelThickness: u * 0.003, bevelSize: 0.01, bevelSegments: 1 }), mat(0xb8702f, { roughness: 0.9 }));
		m.scale.set(ms, ms, 1); m.rotation.y = Math.PI / 2; m.position.set(cx - u * 0.005, cy - ms * 1.05, cz); g.add(m);
		for (const e of [-1, 1]) ball(g, u * 0.003, dark, cx + u * 0.006, cy - ms * 0.13, cz + e * ms * 0.05);
		[0.5, 0.36].forEach(yy => ball(g, u * 0.004, mat(0xe0202e, { roughness: 0.3 }), cx + u * 0.008, cy - ms * 1.05 + ms * yy, cz));
		add(g, new THREE.TorusGeometry(u * 0.012, u * 0.002, 6, 14), mat(0xd8202e), cx, cy + u * 0.002, cz).rotation.y = Math.PI / 2;
	},
	frost(g, bb, u) {
		const c = bb.getCenter(new THREE.Vector3()), top = bb.max.y, ice = mat(0xcdf4ff, { roughness: 0.05, emissive: 0x4fc3ff, emissiveIntensity: 0.55, transparent: true, opacity: 0.85, flatShading: true });
		// 윗면·아랫면에서 뻗는 얼음 결정 가시
		for (let i = 0; i < 9; i++) { const up = i % 3 !== 2, len = u * (0.035 + (i % 4) * 0.018), z = bb.min.z + u * (0.12 + i * 0.1), sk = up ? 1 : -1;
			const cr = add(g, new THREE.ConeGeometry(u * 0.012, len, 5), ice, c.x + (i % 2 ? 0.006 : -0.006) * u, (up ? top : bb.min.y) + sk * len / 2, z); cr.rotation.z = sk > 0 ? 0 : Math.PI; cr.rotation.x = (i % 3 - 1) * 0.35; }
		// 앞끝 큰 결정
		add(g, new THREE.OctahedronGeometry(u * 0.03, 0).scale(0.7, 0.7, 2.2), ice, c.x, c.y, bb.min.z - u * 0.02);
		// 서리 고리
		add(g, new THREE.TorusGeometry(u * 0.045, u * 0.006, 6, 18), glow(0x9fe8ff, 1.1), c.x, c.y, bb.min.z + u * 0.14);
	},
	snowman(g, bb, u) {
		const c = bb.getCenter(new THREE.Vector3()), top = bb.max.y, snow = mat(0xf4f8ff, { roughness: 0.95 }), coal = mat(0x1a1a1f), red = mat(0xd8202e);
		// 윗면 눈 쌓임 + 작은 모자
		for (let i = 0; i < 4; i++) ball(g, u * 0.022, snow, c.x, top + u * 0.004, bb.min.z + u * (0.18 + i * 0.16)).scale.set(0.9, 0.55, 1.5);
		const hz = c.z + u * 0.18; add(g, new THREE.CylinderGeometry(u * 0.026, u * 0.026, u * 0.045, 14), coal, c.x, top + u * 0.035, hz); add(g, new THREE.CylinderGeometry(u * 0.04, u * 0.04, u * 0.006, 18), coal, c.x, top + u * 0.012, hz);
		add(g, new THREE.CylinderGeometry(u * 0.027, u * 0.027, u * 0.01, 14), red, c.x, top + u * 0.026, hz);
		// 목도리 (몸통 둘레) + 늘어진 끝자락
		add(g, new THREE.TorusGeometry(u * 0.035, u * 0.011, 8, 20), red, c.x, c.y, c.z - u * 0.08);
		add(g, new THREE.BoxGeometry(u * 0.014, u * 0.06, u * 0.025), red, c.x + u * 0.045, c.y - u * 0.03, c.z - u * 0.08);
		// 당근 코(앞으로 튀어나옴) + 석탄 눈
		add(g, new THREE.ConeGeometry(u * 0.014, u * 0.12, 10).rotateX(-Math.PI / 2), mat(0xff8a2a, { roughness: 0.6 }), c.x, c.y + u * 0.01, bb.min.z - u * 0.05);
		for (const s of [-1, 1]) ball(g, u * 0.007, coal, c.x + s * u * 0.02, c.y + u * 0.03, bb.min.z + u * 0.02);
	},
	aurora(g, bb, u) {
		const c = bb.getCenter(new THREE.Vector3()), cols = [0x70ffc0, 0xc080ff, 0x60b0ff];
		add(g, new THREE.TorusGeometry(u * 0.04, u * 0.004, 6, 24), addBlend(0x70ffc0), c.x, c.y, bb.min.z + u * 0.04);
		// 뒤로 흐르는 빛 리본: 움직이면 길게 늘어나 따라온다(viewmodel.update 가 g.userData.rib 를 조절)
		const rib = new THREE.Group(); rib.position.set(c.x, c.y, bb.max.z); g.add(rib);
		cols.forEach((cl, k) => {
			const pts = []; for (let i = 0; i <= 30; i++) { const t = i / 30; pts.push(new THREE.Vector3(Math.sin(t * 7 + k * 2.1) * u * 0.035 * t, Math.cos(t * 6 + k) * u * 0.03 * t + u * 0.02, t * u * 0.3)); }
			rib.add(new THREE.Mesh(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts), 60, u * 0.004 * (1 - k * 0.15), 5), addBlend(cl)));
		});
		const orbs = new THREE.Group(); orbs.position.copy(c); g.add(orbs);
		for (let i = 0; i < 10; i++) { const a = i * 2.2; ball(orbs, u * 0.006, addBlend(cols[i % 3]), Math.cos(a) * u * 0.07, Math.sin(a) * u * 0.07, bb.min.z - c.z + u * (0.1 + i * 0.09)); }
		const light = new THREE.PointLight(0x70ffc0, 0.2, 5); light.position.set(c.x, c.y + u * 0.05, c.z); g.add(light);
		g.userData = { rib, orbs, light };
	},
};

export const hasShape = id => !!PROPS[id];
// model(원본 클론, 스케일 전)을 스킨으로 꾸민다. 재질은 테마 셰이더로 교체하고 소품 그룹을 붙인다.
export function dressModel(model, id) {
	model.updateMatrixWorld(true);
	const bb = new THREE.Box3().setFromObject(model), s = bb.getSize(new THREE.Vector3()), u = Math.max(s.x, s.y, s.z);
	model.traverse(o => {
		if (!o.isMesh) return;
		const pos = o.geometry.attributes.position, sp = new Float32Array(pos.count * 3), v = new THREE.Vector3();
		for (let i = 0; i < pos.count; i++) { v.fromBufferAttribute(pos, i).applyMatrix4(o.matrixWorld); sp.set([v.x, v.y, v.z], i * 3); }
		o.geometry.setAttribute('skinPos', new THREE.BufferAttribute(sp, 3));
		o.material = themedMaterial(id, u, o.material);
	});
	const props = new THREE.Group(); if (id !== 'gingerbread') { bb.min.y += u * 0.03; bb.max.y -= u * 0.03; }
	PROPS[id](props, bb, u * (id === 'gingerbread' ? 1 : 0.9)); model.add(props); model.userData.skinFx = props.userData;
}
