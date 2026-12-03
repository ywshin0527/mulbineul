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
	for (const d of [8, 14, 20, 26]) {
		const z = map.range.counterZ - d;
		const bar = new THREE.Mesh(new THREE.PlaneGeometry(24, 0.06), line); bar.rotation.x = -Math.PI / 2; bar.position.set(0, 0.02, z); group.add(bar);
		const lab = makeSign({ text: d + 'm', color: '#40d0ff', w: 1.8, h: 0.8 }); lab.rotation.x = -Math.PI / 2; lab.position.set(-11.5, 0.03, z + 0.7); group.add(lab);
	}
	return { group, dispose() { scene.remove(group); group.traverse(o => { o.geometry?.dispose(); o.material?.map?.dispose(); o.material?.dispose(); }); } };
}
