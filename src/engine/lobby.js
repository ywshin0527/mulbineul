import * as THREE from 'three';
import { countdownParts, countdownText } from '../core/events.js';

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

export function buildLobbyDecor(scene, map, upcoming = [], nowFn = Date.now) {
	const group = new THREE.Group(); scene.add(group);
	const timers = upcoming.map((ev, i) => { const m = makeCountdown(ev); m.position.set(0, 5.6, -0.8 - i * 0.1); group.add(m); return { ev, m, at: Date.parse(ev.at) }; });
	const tick = () => { for (const t of timers) { const p = countdownParts(t.at, nowFn()); t.m.userData.draw(p.done ? '지금 시작!' : '출시 예정', p.done ? 'OPEN' : countdownText(p)); } };
	tick();
	for (const s of map.signs) { const m = makeSign(s); m.position.set(s.x, s.y, s.z); m.rotation.y = s.ry; group.add(m); }
	const line = new THREE.MeshBasicMaterial({ color: 0x40d0ff, toneMapped: false });
	for (const d of [12, 20, 30, 40]) {
		const z = map.range.counterZ - d;
		const bar = new THREE.Mesh(new THREE.PlaneGeometry(map.hx * 2 - 6, 0.06), line); bar.rotation.x = -Math.PI / 2; bar.position.set(0, 0.02, z); group.add(bar);
		const lab = makeSign({ text: d + 'm', color: '#40d0ff', w: 1.8, h: 0.8 }); lab.rotation.x = -Math.PI / 2; lab.position.set(-map.hx + 5, 0.03, z + 0.7); group.add(lab);
	}
	return { group, tick, dispose() { scene.remove(group); group.traverse(o => { o.geometry?.dispose(); o.material?.map?.dispose(); o.material?.dispose(); }); } };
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
