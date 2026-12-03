// 맵 데이터: 좌우(z) 대칭 아레나. 박스 리스트 + 스폰 + 웨이포인트.
import { makeBox, overlapsAny } from './collision.js';

const HX = 20, HZ = 28, WALL_H = 9;

function mirror(list) {
	const out = [];
	for (const e of list) {
		out.push(e);
		out.push({ ...e, cz: -e.cz });
	}
	return out;
}
const B = (cx, cz, w, h, d, y = 0, kind = 'crate', trim = false) => ({ cx, cz, w, h, d, y, kind, trim });

function stairs(cx, towerEdgeZ, steps, width, stepH = 0.6, stepD = 1.2) {
	const out = [];
	for (let k = 1; k <= steps; k++) {
		const z = towerEdgeZ - stepD / 2 - (steps - k) * stepD;
		out.push(B(cx, z, width, stepH * k, stepD, 0, 'step'));
	}
	return out;
}

const DEFS = {
	foundry: {
		name: 'FOUNDRY', theme: { sky: [0x1b1f2e, 0xe0833d, 0xffc890], fog: 0x6b4a3a, fogDensity: 0.012, sun: 0xffc08a, sunPos: [-18, 22, -12],
			sunPower: 2.6, hemi: [0xffd9b0, 0x2a2018, 0.55], accent: 0xff8a3d, floor: 'tile', wall: 'metal', crate: 'metal', env: 0.9 },
		half: [B(-10, -18, 4, 1.2, 4, 0, 'crate', true), B(10, -18, 4, 1.2, 4, 0, 'crate', true), B(0, -12, 2, 4, 2, 0, 'pillar', true),
			B(-6, -7, 8, 1.2, 1, 0, 'barrier', true), B(8, -5, 6, 2.4, 1, 0, 'barrier', true), B(-14, -6, 5, 1.0, 8, 0, 'crate'),
			B(14, -12, 3, 2.4, 3, 0, 'crate', true), B(-16, -22, 3, 2.4, 3, 0, 'crate')],
		center: [B(0, 0, 6, 1.2, 6, 0, 'crate', true)],
	},
	skyline: {
		name: 'SKYLINE', theme: { sky: [0x6aa9ff, 0xbfe0ff, 0xffffff], fog: 0xa8cdf0, fogDensity: 0.008, sun: 0xfff4e0, sunPos: [14, 30, 10],
			sunPower: 3.4, hemi: [0xcfe6ff, 0x405060, 0.8], accent: 0x40d0ff, floor: 'concrete', wall: 'concrete', crate: 'metal', env: 1.1 },
		half: [...stairs(0, -4, 4, 6), B(-13, -14, 6, 1.8, 6, 0, 'crate', true), B(13, -14, 6, 1.8, 6, 0, 'crate', true),
			B(-6, -20, 2, 4, 2, 0, 'pillar', true), B(6, -20, 2, 4, 2, 0, 'pillar', true), B(-14, -4, 4, 1.2, 2, 0, 'barrier'), B(14, -4, 4, 1.2, 2, 0, 'barrier')],
		center: [B(0, 0, 8, 2.4, 8, 0, 'platform', true)],
	},
	vault: {
		name: 'NEON VAULT', theme: { sky: [0x05030c, 0x1a0b33, 0x3a1466], fog: 0x1a0c33, fogDensity: 0.012, sun: 0xb8a0ff, sunPos: [0, 26, 8],
			sunPower: 1.9, hemi: [0x8a6cff, 0x1a1030, 1.3], accent: 0xc050ff, floor: 'tile', wall: 'metal', crate: 'metal', env: 1.0 },
		half: [B(-7, -14, 1, 3, 14, 0, 'wall', true), B(7, -14, 1, 3, 14, 0, 'wall', true), B(0, -18, 3, 1.2, 3, 0, 'crate', true),
			B(-14, -8, 4, 1.2, 4, 0, 'crate', true), B(14, -8, 4, 1.2, 4, 0, 'crate', true), B(0, -6, 2, 2.4, 2, 0, 'pillar', true),
			B(-12, -22, 2, 3, 2, 0, 'pillar', true), B(12, -22, 2, 3, 2, 0, 'pillar', true)],
		center: [B(0, 0, 3, 2.4, 3, 0, 'pillar', true)],
	},
};

export const MAP_IDS = Object.keys(DEFS);

function assemble(id, name, theme, props, spawns, extra = {}) {
	const bounds = [
		{ cx: 0, cz: -HZ - 0.5, w: HX * 2 + 2, h: WALL_H, d: 1, y: 0, kind: 'wall' },
		{ cx: 0, cz: HZ + 0.5, w: HX * 2 + 2, h: WALL_H, d: 1, y: 0, kind: 'wall' },
		{ cx: -HX - 0.5, cz: 0, w: 1, h: WALL_H, d: HZ * 2, y: 0, kind: 'wall' },
		{ cx: HX + 0.5, cz: 0, w: 1, h: WALL_H, d: HZ * 2, y: 0, kind: 'wall' },
	];
	const floor = { minX: -HX - 2, maxX: HX + 2, minY: -1, maxY: 0, minZ: -HZ - 2, maxZ: HZ + 2 };
	const solids = [...props, ...bounds].map(e => ({ ...makeBox(e.cx, e.cz, e.w, e.h, e.d, e.y), kind: e.kind, trim: !!e.trim }));
	const colliders = [floor, ...solids];
	const waypoints = [];
	for (let x = -HX + 2; x <= HX - 2; x += 3)
		for (let z = -HZ + 2; z <= HZ - 2; z += 3)
			if (!overlapsAny({ x, y: 0, z }, 0.7, 1.8, solids)) waypoints.push({ x, z });
	return { id, name, theme, hx: HX, hz: HZ, colliders, solids, spawns, waypoints, ...extra };
}

export function buildMap(id) {
	const def = DEFS[id];
	if (!def) throw new Error('unknown map ' + id);
	const props = [...mirror(def.half), ...def.center];
	const spawns = [{ x: 0, z: -24 }, { x: -14, z: -23 }, { x: 14, z: -23 }, { x: 0, z: 24 }, { x: -14, z: 23 }, { x: 14, z: 23 }];
	return assemble(id, def.name, def.theme, props, spawns);
}

// 로비: 남쪽 광장(스폰) + 북쪽 사격장. 퀵매치 맵 목록(MAP_IDS)에는 포함되지 않는다.
const LOBBY_THEME = { sky: [0x05030c, 0x1a0b33, 0x3a1466], fog: 0x1a0c33, fogDensity: 0.009, sun: 0xb8a0ff, sunPos: [0, 26, 8],
	sunPower: 1.7, hemi: [0x8a6cff, 0x1a1030, 1.5], accent: 0x40d0ff, floor: 'tile', wall: 'metal', crate: 'metal', env: 1.0 };
export function buildLobby() {
	const props = [
		B(0, -4, 30, 1.1, 1, 0, 'barrier', true), // 사격장 카운터
		B(-16.5, -4, 3, 1.1, 1, 0, 'barrier', true), B(16.5, -4, 3, 1.1, 1, 0, 'barrier', true),
		B(0, 6, 7, 0.35, 7, 0, 'platform', true), // 중앙 단상
		B(-13, 14, 3, 2.4, 3, 0, 'pillar', true), B(13, 14, 3, 2.4, 3, 0, 'pillar', true),
		B(-14, 22, 4, 1.2, 3, 0, 'crate', true), B(14, 22, 4, 1.2, 3, 0, 'crate', true),
	];
	const range = {
		counterZ: -4,
		// move: 좌우 왕복 폭(m), speed: 속도. 거리 표지판은 distLabels
		targets: [{ x: -10, z: -12, move: 0, speed: 0 }, { x: 0, z: -18, move: 0, speed: 0 }, { x: 10, z: -24, move: 0, speed: 0 },
			{ x: -4, z: -15, move: 5, speed: 0.6 }, { x: 5, z: -21, move: 6, speed: 0.8 }],
		respawn: 2.5, color: 0xff6a8a,
	};
	const signs = [
		{ text: 'SHOOTING RANGE', color: '#5ad8ff', x: 0, y: 5.6, z: -27.3, ry: 0, w: 13, h: 2.2 },
		{ text: 'DUELS', color: '#ff6aa8', x: -19.3, y: 4.6, z: 4, ry: Math.PI / 2, w: 8, h: 2.4 },
		{ text: 'WEAPONS', color: '#b070ff', x: 19.3, y: 4.6, z: 4, ry: -Math.PI / 2, w: 8, h: 2.4 },
		{ text: 'RIVAL ZERO', color: '#ffffff', x: 0, y: 6.4, z: 27.3, ry: Math.PI, w: 12, h: 2.4 },
	];
	const m = assemble('lobby', 'LOBBY', LOBBY_THEME, props, [{ x: 0, z: 16 }], { range, signs });
	m.waypoints = [];
	return m;
}
