import * as THREE from 'three';

function rng(seed) { let s = seed >>> 0; return () => ((s = (s * 1664525 + 1013904223) >>> 0) / 4294967296); }

function canvasTex(size, draw, srgb = true) {
	const c = document.createElement('canvas');
	c.width = c.height = size;
	const g = c.getContext('2d');
	draw(g, size);
	const t = new THREE.CanvasTexture(c);
	t.wrapS = t.wrapT = THREE.RepeatWrapping;
	t.anisotropy = 8;
	if (srgb) t.colorSpace = THREE.SRGBColorSpace;
	return t;
}

function speckle(g, size, r, count, lo, hi, alpha) {
	for (let i = 0; i < count; i++) {
		const v = lo + Math.floor(r() * (hi - lo));
		g.fillStyle = `rgba(${v},${v},${v},${alpha})`;
		g.fillRect(r() * size, r() * size, 1 + r() * 2, 1 + r() * 2);
	}
}

const BUILDERS = {
	snow(g, s) { // 눈: 거의 흰색 + 옅은 푸른 그늘 + 반짝임
		const r = rng(23);
		g.fillStyle = '#f2f6fb'; g.fillRect(0, 0, s, s);
		for (let i = 0; i < 14; i++) { const grd = g.createRadialGradient(r() * s, r() * s, 2, r() * s, r() * s, 40 + r() * 50); grd.addColorStop(0, 'rgba(170,200,235,.22)'); grd.addColorStop(1, 'rgba(170,200,235,0)'); g.fillStyle = grd; g.fillRect(0, 0, s, s); }
		speckle(g, s, r, 5000, 210, 255, 0.35);
	},
	concrete(g, s) {
		const r = rng(11);
		g.fillStyle = '#8a8d90'; g.fillRect(0, 0, s, s);
		speckle(g, s, r, 9000, 40, 200, 0.18);
		for (let i = 0; i < 6; i++) { // 얼룩
			const grd = g.createRadialGradient(r() * s, r() * s, 4, r() * s, r() * s, 60 + r() * 60);
			grd.addColorStop(0, 'rgba(60,60,60,0.12)'); grd.addColorStop(1, 'rgba(60,60,60,0)');
			g.fillStyle = grd; g.fillRect(0, 0, s, s);
		}
		g.strokeStyle = 'rgba(30,30,30,0.35)'; g.lineWidth = 1;
		for (let i = 0; i < 4; i++) { // 균열
			g.beginPath(); let x = r() * s, y = r() * s; g.moveTo(x, y);
			for (let k = 0; k < 8; k++) { x += (r() - 0.5) * 40; y += (r() - 0.2) * 30; g.lineTo(x, y); }
			g.stroke();
		}
		g.strokeStyle = 'rgba(20,20,20,0.5)'; g.lineWidth = 2; // 거푸집 이음
		g.strokeRect(0, 0, s, s);
	},
	metal(g, s) {
		const r = rng(23);
		g.fillStyle = '#5b6068'; g.fillRect(0, 0, s, s);
		speckle(g, s, r, 6000, 60, 180, 0.12);
		for (let i = 0; i < 80; i++) { // 헤어라인 스크래치
			g.strokeStyle = `rgba(200,205,215,${0.04 + r() * 0.08})`;
			const y = r() * s; g.beginPath(); g.moveTo(0, y); g.lineTo(s, y + (r() - 0.5) * 6); g.stroke();
		}
		g.strokeStyle = 'rgba(15,16,20,0.75)'; g.lineWidth = 3;
		g.strokeRect(2, 2, s - 4, s - 4);
		g.beginPath(); g.moveTo(s / 2, 0); g.lineTo(s / 2, s); g.stroke();
		g.fillStyle = 'rgba(25,26,30,0.9)'; // 리벳
		for (const [x, y] of [[14, 14], [s - 14, 14], [14, s - 14], [s - 14, s - 14], [s / 2 - 12, 14], [s / 2 + 12, s - 14]]) {
			g.beginPath(); g.arc(x, y, 4, 0, 7); g.fill();
			g.fillStyle = 'rgba(255,255,255,0.25)'; g.beginPath(); g.arc(x - 1, y - 1, 1.6, 0, 7); g.fill(); g.fillStyle = 'rgba(25,26,30,0.9)';
		}
		g.fillStyle = 'rgba(255,200,40,0.55)'; // 경고 스트라이프 자국
		for (let i = 0; i < 6; i++) { g.save(); g.translate(20 + i * 16, s - 24); g.rotate(-0.6); g.fillRect(0, 0, 7, 22); g.restore(); }
	},
	tile(g, s) {
		const r = rng(37);
		g.fillStyle = '#42464d'; g.fillRect(0, 0, s, s);
		for (let y = 0; y < 2; y++) for (let x = 0; x < 2; x++) {
			const v = 56 + Math.floor(r() * 18);
			g.fillStyle = `rgb(${v},${v + 3},${v + 8})`; g.fillRect(x * s / 2 + 2, y * s / 2 + 2, s / 2 - 4, s / 2 - 4);
		}
		speckle(g, s, r, 8000, 20, 160, 0.14);
		g.strokeStyle = 'rgba(0,0,0,0.7)'; g.lineWidth = 4; g.strokeRect(0, 0, s, s);
		g.beginPath(); g.moveTo(s / 2, 0); g.lineTo(s / 2, s); g.moveTo(0, s / 2); g.lineTo(s, s / 2); g.stroke();
		for (let i = 0; i < 5; i++) { // 타이어 자국
			g.strokeStyle = 'rgba(10,10,12,0.18)'; g.lineWidth = 5; g.beginPath();
			g.moveTo(r() * s, 0); g.lineTo(r() * s, s); g.stroke();
		}
	},
};

const cache = new Map();
export function surface(kind, tint = 0xffffff, rough = 0.7, metal = 0.2, scale = 1) {
	const key = `${kind}|${tint}|${rough}|${metal}`;
	if (!cache.has(key)) {
		const map = canvasTex(256, BUILDERS[kind]);
		const bump = canvasTex(256, BUILDERS[kind], false);
		cache.set(key, new THREE.MeshStandardMaterial({ map, bumpMap: bump, bumpScale: 1.2, roughnessMap: bump,
			color: tint, roughness: rough, metalness: metal }));
	}
	return cache.get(key);
}

// 월드 크기에 맞춘 UV 박스 (텍스처가 늘어나지 않는다)
export function boxGeometry(w, h, d, texel = 2) {
	const g = new THREE.BoxGeometry(w, h, d);
	const uv = g.attributes.uv;
	const dims = [[d, h], [d, h], [w, d], [w, d], [w, h], [w, h]];
	for (let f = 0; f < 6; f++) for (let i = 0; i < 4; i++) {
		const k = f * 4 + i;
		uv.setXY(k, uv.getX(k) * dims[f][0] / texel, uv.getY(k) * dims[f][1] / texel);
	}
	return g;
}

export function emissive(color, intensity = 2) {
	return new THREE.MeshStandardMaterial({ color: 0x000000, emissive: color, emissiveIntensity: intensity, roughness: 0.4 });
}
