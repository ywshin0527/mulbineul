import { rayBoxesHit, rayBox, hitboxes } from '../core/collision.js';

// 구형 원뿔 안에서 방향을 흔든다 (spreadDeg: 반각)
export function jitter(dir, spreadDeg, rand = Math.random) {
	if (spreadDeg <= 0) return { ...dir };
	const a = rand() * Math.PI * 2, r = Math.sqrt(rand()) * spreadDeg * Math.PI / 180;
	// dir에 수직인 두 축
	const up = Math.abs(dir.y) > 0.99 ? { x: 1, y: 0, z: 0 } : { x: 0, y: 1, z: 0 };
	let rx = dir.y * up.z - dir.z * up.y, ry = dir.z * up.x - dir.x * up.z, rz = dir.x * up.y - dir.y * up.x;
	let l = Math.hypot(rx, ry, rz); rx /= l; ry /= l; rz /= l;
	const ux = ry * dir.z - rz * dir.y, uy = rz * dir.x - rx * dir.z, uz = rx * dir.y - ry * dir.x;
	const s = Math.tan(r), cx = Math.cos(a) * s, cy = Math.sin(a) * s;
	const out = { x: dir.x + rx * cx + ux * cy, y: dir.y + ry * cx + uy * cy, z: dir.z + rz * cx + uz * cy };
	l = Math.hypot(out.x, out.y, out.z); out.x /= l; out.y /= l; out.z /= l;
	return out;
}

// 히트스캔: 세계 박스와 대상(머리/몸통) 중 가장 가까운 것
// pad: 히트박스를 넓혀 아슬아슬한 빗나감을 맞게 해 준다(머리는 절반만 넓혀 몸통 샷이 헤드샷으로 둔갑하지 않게)
export function hitscan(origin, dir, range, solids, target, pad = 0) {
	const world = rayBoxesHit(origin, dir, solids, range);
	let best = world ? { kind: 'world', t: world.t, normal: world.normal } : { kind: 'none', t: range, normal: null };
	if (target) {
		const hb = hitboxes(target.pos, target.height, Math.max(pad, target.hitPad ?? 0)); // 과녁은 판정을 키워 둔다(target.hitPad)
		const th = rayBox(origin, dir, hb.head, best.t), tb = rayBox(origin, dir, hb.body, best.t);
		if (th !== null && (tb === null || th <= tb)) best = { kind: 'head', t: th, normal: null };
		else if (tb !== null) best = { kind: 'body', t: tb, normal: null };
	}
	best.point = { x: origin.x + dir.x * best.t, y: origin.y + dir.y * best.t, z: origin.z + dir.z * best.t };
	return best;
}

// 여러 목표 중 가장 먼저 맞는 것(머리/몸통)과 세계 충돌을 비교. 맞으면 hit.target에 목표 객체가 들어간다.
export function hitscanAny(origin, dir, range, solids, targets, pad = 0) {
	let best = hitscan(origin, dir, range, solids, null);
	for (const t of targets) {
		const h = hitscan(origin, dir, best.t, solids, t, pad);
		if (h.kind === 'head' || h.kind === 'body') best = { ...h, target: t };
	}
	return best;
}
