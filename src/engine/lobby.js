import * as THREE from 'three';
import { countdownParts, countdownText } from '../core/events.js';
import { snowOpen } from '../core/snow.js';

// 네온 간판: 캔버스에 글자를 그려 평면에 붙인다.
function makeSign({ text, color, w, h }) {
	const c = document.createElement('canvas'); c.width = 1024; c.height = Math.round(1024 * h / w);
	const g = c.getContext('2d');
	g.fillStyle = 'rgba(8,6,16,.9)'; g.fillRect(0, 0, c.width, c.height);
	g.strokeStyle = color; g.lineWidth = 10; g.strokeRect(12, 12, c.width - 24, c.height - 24);
	g.font = `900 ${Math.round(c.height * 0.52)}px Rajdhani, 'Noto Sans KR', sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle';
	g.shadowColor = color; g.shadowBlur = 28; g.fillStyle = color; g.fillText(text, c.width / 2, c.height / 2 + 4); g.fillText(text, c.width / 2, c.height / 2 + 4);
	const tex = new THREE.CanvasTexture(c); tex.colorSpace = THREE.SRGBColorSpace;
	return new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ map: tex, toneMapped: false }));
}

// 로비 장식: 간판, 사격장 거리 표시(바닥 라인 + 숫자). 반환값의 dispose로 정리.
// 떠 있는 이벤트 카운트다운 (배경 없는 네온 글자). tick()마다 초가 바뀌면 다시 그린다.
function makeCountdown(ev) {
	const w = 13, h = 5.2, c = document.createElement('canvas'); c.width = 1024; c.height = Math.round(1024 * h / w);
	const g = c.getContext('2d'), tex = new THREE.CanvasTexture(c); tex.colorSpace = THREE.SRGBColorSpace;
	const mesh = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ map: tex, transparent: true, depthWrite: false, toneMapped: false }));
	let last = '';
	const line = (text, y, size, color) => { g.font = `900 ${size}px Rajdhani, 'Noto Sans KR', sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.shadowColor = color; g.shadowBlur = 30; g.fillStyle = color; g.fillText(text, c.width / 2, y); g.fillText(text, c.width / 2, y); };
	mesh.userData.draw = (sub, big) => {
		const key = sub + big; if (key === last) return; last = key;
		g.clearRect(0, 0, c.width, c.height);
		line('❄ ' + ev.title + ' ❄', c.height * 0.24, 118, ev.color); line(sub, c.height * 0.5, 74, '#ffffff'); line(big, c.height * 0.76, 138, ev.color);
		tex.needsUpdate = true;
	};
	return mesh;
}

// ---------- 겨울 장식 (WINTER 이벤트 오픈 후 / ?winter): 트리·선물·눈사람·전구 줄·눈 내림 ----------
export const winterOn = (nowMs = Date.now()) => snowOpen(nowMs, typeof window !== 'undefined' && (!!window.__WINTER || /[?&]winter\b/.test(window.location?.search ?? '')));
const std = (c, o = {}) => new THREE.MeshStandardMaterial({ color: c, roughness: 0.6, metalness: 0.05, ...o });
const glowM = (c, k = 1) => new THREE.MeshStandardMaterial({ color: c, emissive: c, emissiveIntensity: k, roughness: 0.4 });
const put = (g, geo, m, x, y, z) => { const o = new THREE.Mesh(geo, m); o.position.set(x, y, z); o.castShadow = false; g.add(o); return o; };
function makeTree(h, blink) {
	const g = new THREE.Group(), green = [std(0x155e2c, { roughness: 0.8 }), std(0x1e7a3a, { roughness: 0.8 })], gold = std(0xffd24a, { metalness: 0.8, roughness: 0.25 });
	put(g, new THREE.CylinderGeometry(h * 0.04, h * 0.05, h * 0.14, 10), std(0x5a3a1c), 0, h * 0.07, 0);
	const tiers = 5; const cols = [0xff4040, 0xffd24a, 0x4aa8ff, 0xff7ad0, 0xffffff];
	for (let i = 0; i < tiers; i++) {
		const r = h * (0.3 - i * 0.047), ch = h * 0.28, y = h * (0.15 + i * 0.16) + ch / 2;
		put(g, new THREE.ConeGeometry(r, ch, 18), green[i % 2], 0, y, 0);
		// 장식 구슬 + 깜빡이는 전구
		for (let k = 0; k < 7 + (tiers - i); k++) { const a = k * 2.399 + i, rr = r * (0.55 + 0.35 * ((k * 37) % 10) / 10), yy = y - ch / 2 + ch * (1 - rr / r) + 0.1;
			const c = cols[(k + i) % cols.length], isLight = k % 2 === 0;
			const m = put(g, new THREE.SphereGeometry(h * (isLight ? 0.012 : 0.02), 10, 8), isLight ? glowM(c, 1.2) : std(c, { metalness: 0.7, roughness: 0.2 }), Math.cos(a) * rr, yy, Math.sin(a) * rr);
			if (isLight) blink.push({ m: m.material, phase: (k + i * 3) % 3 });
		}
		// 금빛 띠
		put(g, new THREE.TorusGeometry(r * 0.78, h * 0.006, 6, 36).rotateX(Math.PI / 2), gold, 0, y - ch * 0.12, 0);
	}
	const star = put(g, new THREE.OctahedronGeometry(h * 0.055, 0).scale(1, 1, 0.45), glowM(0xffd24a, 1.8), 0, h * 1.0 + h * 0.02, 0); star.userData.star = true;
	return { g, star };
}
function makeSnowman(sc = 1) {
	const g = new THREE.Group(), snow = std(0xf4f8ff, { roughness: 0.95, emissive: 0x9aa4c0, emissiveIntensity: 0.45 }), coal = std(0x1a1a1f);
	put(g, new THREE.SphereGeometry(0.85 * sc, 20, 16), snow, 0, 0.8 * sc, 0); put(g, new THREE.SphereGeometry(0.62 * sc, 20, 16), snow, 0, 1.95 * sc, 0); const hd = put(g, new THREE.SphereGeometry(0.44 * sc, 20, 16), snow, 0, 2.8 * sc, 0);
	put(g, new THREE.ConeGeometry(0.07 * sc, 0.5 * sc, 10).rotateX(Math.PI / 2), std(0xff8a2a), 0, 2.8 * sc, 0.55 * sc);
	for (const sx of [-1, 1]) put(g, new THREE.SphereGeometry(0.05 * sc, 8, 8), coal, sx * 0.15 * sc, 2.9 * sc, 0.4 * sc);
	for (let i = 0; i < 3; i++) put(g, new THREE.SphereGeometry(0.06 * sc, 8, 8), coal, 0, (2.1 - i * 0.28) * sc, 0.6 * sc);
	put(g, new THREE.CylinderGeometry(0.3 * sc, 0.3 * sc, 0.45 * sc, 16), coal, 0, 3.3 * sc, 0); put(g, new THREE.CylinderGeometry(0.5 * sc, 0.5 * sc, 0.05 * sc, 20), coal, 0, 3.08 * sc, 0);
	put(g, new THREE.CylinderGeometry(0.31 * sc, 0.31 * sc, 0.1 * sc, 16), std(0xd8202e), 0, 3.17 * sc, 0);
	put(g, new THREE.TorusGeometry(0.46 * sc, 0.1 * sc, 8, 20).rotateX(Math.PI / 2), std(0xd8202e), 0, 2.45 * sc, 0); put(g, new THREE.BoxGeometry(0.16 * sc, 0.6 * sc, 0.1 * sc), std(0xd8202e), 0.3 * sc, 2.15 * sc, 0.4 * sc);
	for (const sx of [-1, 1]) { const a = put(g, new THREE.CylinderGeometry(0.03 * sc, 0.03 * sc, 1.3 * sc, 6), std(0x6b4423), sx * 1.1 * sc, 2.2 * sc, 0); a.rotation.z = -sx * 1.0; }
	return g;
}
function makeGift(w, h, c, rc) {
	const g = new THREE.Group(), m = std(c, { roughness: 0.5 }), r = std(rc, { roughness: 0.3, metalness: 0.2 });
	put(g, new THREE.BoxGeometry(w, h, w), m, 0, h / 2, 0); put(g, new THREE.BoxGeometry(w * 1.02, h * 1.02, w * 0.16), r, 0, h / 2, 0); put(g, new THREE.BoxGeometry(w * 0.16, h * 1.02, w * 1.02), r, 0, h / 2, 0);
	put(g, new THREE.TorusGeometry(w * 0.12, w * 0.04, 6, 12), r, w * 0.12, h + w * 0.08, 0).rotation.y = 0.4; put(g, new THREE.TorusGeometry(w * 0.12, w * 0.04, 6, 12), r, -w * 0.12, h + w * 0.08, 0).rotation.y = -0.4;
	return g;
}
function flake() { const c = document.createElement('canvas'); c.width = c.height = 32; const g = c.getContext('2d'); const gr = g.createRadialGradient(16, 16, 0, 16, 16, 15); gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = gr; g.fillRect(0, 0, 32, 32); return new THREE.CanvasTexture(c); }
function makePortal() {
	const g = new THREE.Group(), glow = (c, k) => new THREE.MeshBasicMaterial({ color: c, transparent: true, opacity: k, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide, toneMapped: false });
	const ring = new THREE.Mesh(new THREE.TorusGeometry(1.15, 0.09, 12, 48), new THREE.MeshBasicMaterial({ color: 0x9be8ff, toneMapped: false })); ring.position.y = 1.35; g.add(ring);
	const disc = new THREE.Mesh(new THREE.CircleGeometry(1.1, 40), glow(0x5a9bff, 0.45)); disc.position.y = 1.35; g.add(disc);
	const core = new THREE.Mesh(new THREE.CircleGeometry(0.6, 32), glow(0xffd9ff, 0.5)); core.position.set(0, 1.35, 0.02); g.add(core);
	const lab = makeSign({ text: '▲ TREE TOP', color: '#9be8ff', w: 3.2, h: 0.7 }); lab.position.set(0, 2.95, 0); g.add(lab);
	const floor = new THREE.Mesh(new THREE.CircleGeometry(1.1, 36).rotateX(-Math.PI / 2), glow(0x5a9bff, 0.35)); floor.position.y = 0.02; g.add(floor);
	g.userData = { disc, core, ring }; return g;
}
let portalSpin = null;
function buildWinter(group, map) {
	portalSpin = null;
	const blink = [], bulbs = [], decor = new THREE.Group(); group.add(decor);
	// 중앙 단상 위 대형 트리 + 선물 더미
	const big = makeTree(9, blink); big.g.position.set(0, 0.35, 6); decor.add(big.g);
	// 히든 스킨 케이스: 트리 꼭대기 가까운 가지 사이에 작게 숨겨 둔다(쏘면 열림)
	const pc = map.perch, secret = new THREE.Group(); secret.position.set(pc ? pc.x - pc.ux * 0.85 : 0.55, pc ? pc.top + 0.9 : 7.55, pc ? pc.z - pc.uz * 0.85 : 6.35); secret.rotation.y = 0.6;
	put(secret, new THREE.BoxGeometry(0.34, 0.26, 0.26), std(0x1a4a2a, { roughness: 0.7 }), 0, 0, 0); put(secret, new THREE.BoxGeometry(0.36, 0.05, 0.05), glowM(0xffd24a, 0.5), 0, 0, 0.13); put(secret, new THREE.BoxGeometry(0.05, 0.28, 0.05), glowM(0xffd24a, 0.5), 0, 0, 0.13);
	decor.add(secret); decor.userData.secret = secret;
	// 꼭대기 가지 발판(둥근 눈 방석)과 광장의 포탈
	if (pc) { put(decor, new THREE.CylinderGeometry(1.0, 1.1, 0.14, 28), std(0x1e7a3a, { roughness: 0.85 }), pc.x, pc.top - 0.04, pc.z); put(decor, new THREE.CylinderGeometry(0.92, 0.96, 0.1, 28), std(0xf2f7ff, { roughness: 1, emissive: 0x9aa4c0, emissiveIntensity: 0.4 }), pc.x, pc.top + 0.02, pc.z); }
	if (map.portal) { const pt = makePortal(); pt.position.set(map.portal.x, 0.05, map.portal.z); decor.add(pt); portalSpin = pt; }
	const light = new THREE.PointLight(0xffd9a0, 6, 22); light.position.set(0, 5, 7.5); decor.add(light);
	[[-2.6, 8.4, 1.1, 0xd8202e, 0xffd24a], [2.8, 8.2, 0.9, 0x2a7ad8, 0xffffff], [-1.2, 9.2, 0.8, 0x2fb85a, 0xd8202e], [1.6, 9.0, 1.3, 0xb04ad8, 0xffd24a], [3.8, 9.6, 0.7, 0xffd24a, 0xd8202e], [-3.9, 9.4, 0.75, 0xff7ad0, 0xffffff]].forEach(([x, z, w, c, r]) => { const gi = makeGift(w, w * 0.8, c, r); gi.position.set(x, 0.35, z); gi.rotation.y = x; decor.add(gi); });
	// 광장 작은 트리 4그루 + 눈사람 2
	for (const [x, z, h] of [[-17, 6, 5], [17, 6, 5], [-17, 25, 5.5], [17, 25, 5.5]]) { const t = makeTree(h, blink); t.g.position.set(x, 0, z); decor.add(t.g); }
	for (const [x, z, ry] of [[-8, 22, 0.5], [8, 22, -0.5]]) { const sm = makeSnowman(1); sm.position.set(x, 0, z); sm.rotation.y = ry; decor.add(sm); }
	// 눈 쌓임(벽 아래 둔덕)
	const drift = std(0xf2f7ff, { roughness: 1, emissive: 0x9aa4c0, emissiveIntensity: 0.4 });
	for (let i = 0; i < 14; i++) { const z = -2 + i * 2.2, side = i % 2 ? 1 : -1; put(decor, new THREE.SphereGeometry(1, 14, 10).scale(1.6, 0.35, 1.2 + (i % 3) * 0.4), drift, side * 19, 0.1, z); }
	put(decor, new THREE.SphereGeometry(1, 16, 12).scale(5.4, 0.18, 5.4), drift, 0, 0.36, 6); // 단상 눈
	// 전구 줄: 양쪽 벽·남쪽 벽에 처진 곡선 + 깜빡이는 전구
	const cols = [0xff4040, 0xffd24a, 0x4aa8ff, 0x55ff88], wire = std(0x103018);
	const string = (ax, az, bx, bz, y, sag) => { const n = 12, pts = []; for (let i = 0; i <= n; i++) { const t = i / n; pts.push(new THREE.Vector3(ax + (bx - ax) * t, y - Math.sin(t * Math.PI) * sag, az + (bz - az) * t)); }
		decor.add(new THREE.Mesh(new THREE.TubeGeometry(new THREE.CatmullRomCurve3(pts), 24, 0.025, 4), wire)); pts.forEach((p, i) => { if (i % 1 === 0 && i > 0 && i < n) { const c = cols[i % 4]; const m = put(decor, new THREE.SphereGeometry(0.1, 8, 6), glowM(c, 1.4), p.x, p.y - 0.08, p.z); blink.push({ m: m.material, phase: i % 3 }); } }); };
	for (const x of [-19.6, 19.6]) for (let k = 0; k < 4; k++) string(x, -2 + k * 7.5, x, 5.5 + k * 7.5, 5.2, 0.9);
	// 남쪽 벽 리스(화환)와 문구
	const wr = put(decor, new THREE.TorusGeometry(1.3, 0.32, 10, 28), std(0x1e7a3a, { roughness: 0.85 }), 0, 3.0, 27.3); put(decor, new THREE.SphereGeometry(0.22, 10, 8), std(0xd8202e), 0.6, 2.2, 27.0); put(decor, new THREE.SphereGeometry(0.22, 10, 8), std(0xd8202e), -0.5, 3.9, 27.0);
	for (let i = 0; i < 14; i++) { const a = i * 0.45; put(decor, new THREE.SphereGeometry(0.1, 8, 6), glowM(cols[i % 4], 1.2), Math.cos(a) * 1.3, 3.0 + Math.sin(a) * 1.3, 27.0); }
	const msg = makeSign({ text: '❄ MERRY WINTER ❄', color: '#ff8a9a', w: 12, h: 1.4 }); msg.position.set(0, 8.2, 27.3); msg.rotation.y = Math.PI; decor.add(msg);
	// 눈 내림: 로비 전체
	const N = 1400, pos = new Float32Array(N * 3), seed = new Float32Array(N);
	for (let i = 0; i < N; i++) { pos[i * 3] = (Math.random() - 0.5) * map.hx * 2; pos[i * 3 + 1] = Math.random() * 16; pos[i * 3 + 2] = -map.hz + Math.random() * (map.hz * 2); seed[i] = Math.random() * 6.28; }
	const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
	const snow = new THREE.Points(geo, new THREE.PointsMaterial({ color: 0xffffff, size: 0.2, map: flake(), alphaTest: 0.05, transparent: true, opacity: 0.95, depthWrite: false })); snow.frustumCulled = false; decor.add(snow);
	let t = 0;
	return dt => {
		t += dt; if (portalSpin) { const u = portalSpin.userData; u.disc.material.opacity = 0.38 + Math.sin(t * 3) * 0.1; u.core.scale.setScalar(0.85 + Math.sin(t * 4.2) * 0.15); u.core.rotation.z += dt * 2; u.ring.rotation.z += dt * 0.8; }
		light.intensity = 5.5 + Math.sin(t * 2.3) * 0.8; big.star.rotation.y += dt * 1.4; big.star.material.emissiveIntensity = 1.5 + Math.sin(t * 4) * 0.5;
		for (const b of blink) b.m.emissiveIntensity = 0.25 + (Math.sin(t * 3 + b.phase * 2.1) * 0.5 + 0.5) * 1.6;
		const p = geo.attributes.position;
		for (let i = 0; i < N; i++) { let y = p.getY(i) - dt * (1.1 + (i % 5) * 0.12); if (y < 0) y += 16; p.setY(i, y); p.setX(i, p.getX(i) + Math.sin(t * 0.8 + seed[i]) * dt * 0.35); }
		p.needsUpdate = true;
	};
}

export function buildLobbyDecor(scene, map, upcoming = [], nowFn = Date.now) {
	const group = new THREE.Group(); scene.add(group);
	const winterTick = winterOn(nowFn()) ? buildWinter(group, map) : null;
	const timers = (winterTick ? [] : upcoming).map((ev, i) => { const m = makeCountdown(ev); m.position.set(0, 5.6, -0.8 - i * 0.1); group.add(m); return { ev, m, at: Date.parse(ev.at) }; });
	const tick = (dt = 0.016) => { winterTick?.(dt); for (const t of timers) { const p = countdownParts(t.at, nowFn()); t.m.userData.draw(p.done ? '지금 시작!' : '출시 예정', p.done ? 'OPEN' : countdownText(p)); } };
	tick();
	for (const s of map.signs) { const m = makeSign(s); m.position.set(s.x, s.y, s.z); m.rotation.y = s.ry; group.add(m); }
	const line = new THREE.MeshBasicMaterial({ color: 0x40d0ff, toneMapped: false });
	for (const d of [12, 20, 30, 40]) {
		const z = map.range.counterZ - d;
		const bar = new THREE.Mesh(new THREE.PlaneGeometry(map.hx * 2 - 6, 0.06), line); bar.rotation.x = -Math.PI / 2; bar.position.set(0, 0.02, z); group.add(bar);
		const lab = makeSign({ text: d + 'm', color: '#40d0ff', w: 1.8, h: 0.8 }); lab.rotation.x = -Math.PI / 2; lab.position.set(-map.hx + 5, 0.03, z + 0.7); group.add(lab);
	}
	const secret = group.children.flatMap(c => c.userData?.secret ? [c.userData.secret] : [])[0] ?? null;
	return { group, tick, secret, takeSecret() { if (secret) secret.visible = false; }, dispose() { scene.remove(group); group.traverse(o => { o.geometry?.dispose(); o.material?.map?.dispose(); o.material?.dispose(); }); } };
}

// 과녁: 둥근 표적판(붉은·흰 동심원, 가운데 노랑)과 받침대. 앞면 = +z. 판정은 사람 모양 상자(머리 = 위쪽)를 그대로 쓴다.
export function makeBoard(s = 1) {
	const g = new THREE.Group();
	const mat = c => new THREE.MeshStandardMaterial({ color: c, roughness: 0.6, emissive: c, emissiveIntensity: 0.7, side: THREE.DoubleSide });
	const rings = [[0.46, 0xf4f4f4], [0.37, 0xe03a4a], [0.28, 0xf4f4f4], [0.19, 0xe03a4a], [0.09, 0xffd23c]];
	rings.forEach(([r, c], i) => { const m = new THREE.Mesh(new THREE.CircleGeometry(r * s, 32), mat(c)); m.position.set(0, 1.42, 0.03 + i * 0.004); g.add(m); });
	const back = new THREE.Mesh(new THREE.CylinderGeometry(0.48 * s, 0.48 * s, 0.05, 32), new THREE.MeshStandardMaterial({ color: 0x2a2a34, metalness: 0.5, roughness: 0.5 }));
	back.rotation.x = Math.PI / 2; back.position.set(0, 1.42, 0.0); g.add(back);
	const post = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.95, 0.1), new THREE.MeshStandardMaterial({ color: 0x3a3a46, metalness: 0.5, roughness: 0.5 }));
	post.position.set(0, 0.48, -0.02); g.add(post);
	const foot = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.05, 0.4), post.material); foot.position.set(0, 0.025, 0); g.add(foot);
	return g;
}
