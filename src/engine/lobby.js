import * as THREE from 'three';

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
export function buildLobbyDecor(scene, map) {
	const group = new THREE.Group(); scene.add(group);
	for (const s of map.signs) { const m = makeSign(s); m.position.set(s.x, s.y, s.z); m.rotation.y = s.ry; group.add(m); }
	const line = new THREE.MeshBasicMaterial({ color: 0x40d0ff, toneMapped: false });
	for (const d of [12, 20, 30, 40]) {
		const z = map.range.counterZ - d;
		const bar = new THREE.Mesh(new THREE.PlaneGeometry(map.hx * 2 - 6, 0.06), line); bar.rotation.x = -Math.PI / 2; bar.position.set(0, 0.02, z); group.add(bar);
		const lab = makeSign({ text: d + 'm', color: '#40d0ff', w: 1.8, h: 0.8 }); lab.rotation.x = -Math.PI / 2; lab.position.set(-map.hx + 5, 0.03, z + 0.7); group.add(lab);
	}
	return { group, dispose() { scene.remove(group); group.traverse(o => { o.geometry?.dispose(); o.material?.map?.dispose(); o.material?.dispose(); }); } };
}

// 과녁: 둥근 표적판(붉은·흰 동심원, 가운데 노랑)과 받침대. 앞면 = +z. 판정은 사람 모양 상자(머리 = 위쪽)를 그대로 쓴다.
export function makeBoard() {
	const g = new THREE.Group();
	const mat = c => new THREE.MeshStandardMaterial({ color: c, roughness: 0.6, emissive: c, emissiveIntensity: 0.25, side: THREE.DoubleSide });
	const rings = [[0.46, 0xf4f4f4], [0.37, 0xe03a4a], [0.28, 0xf4f4f4], [0.19, 0xe03a4a], [0.09, 0xffd23c]];
	rings.forEach(([r, c], i) => { const m = new THREE.Mesh(new THREE.CircleGeometry(r, 32), mat(c)); m.position.set(0, 1.42, 0.03 + i * 0.004); g.add(m); });
	const back = new THREE.Mesh(new THREE.CylinderGeometry(0.48, 0.48, 0.05, 32), new THREE.MeshStandardMaterial({ color: 0x2a2a34, metalness: 0.5, roughness: 0.5 }));
	back.rotation.x = Math.PI / 2; back.position.set(0, 1.42, 0.0); g.add(back);
	const post = new THREE.Mesh(new THREE.BoxGeometry(0.07, 0.95, 0.07), new THREE.MeshStandardMaterial({ color: 0x3a3a46, metalness: 0.5, roughness: 0.5 }));
	post.position.set(0, 0.48, -0.02); g.add(post);
	const foot = new THREE.Mesh(new THREE.BoxGeometry(0.5, 0.05, 0.4), post.material); foot.position.set(0, 0.025, 0); g.add(foot);
	return g;
}
