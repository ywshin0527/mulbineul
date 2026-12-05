// 붉은 점 조준경 디자인(설정에서 바꿈): 모양·색·크기·두께·투명도·중심점·빛·틀 색. 순수 데이터/검증 — DOM 없음.
export const SIGHT_SHAPES = [
	{ id: 'ring', label: '둥근 틀' },
	{ id: 'dot', label: '점' },
	{ id: 'cross', label: '십자' },
	{ id: 'chevron', label: '쐐기' },
	{ id: 'bracket', label: '모서리' },
	{ id: 'diamond', label: '마름모' },
	{ id: 'tee', label: 'T자' },
];
export const SIGHT_COLORS = ['#ff2b2b', '#ff9a1f', '#ffe14a', '#42f27a', '#33d6ff', '#ff5cf0', '#ffffff'];
export const SIGHT_FRAMES = ['#0c0c10', '#ffffff', '#33d6ff', '#ff2b2b']; // 둥근 틀·모서리·마름모의 테두리 색
export const SIGHT_SIZE = { min: 0.6, max: 1.8, step: 0.05 };
export const SIGHT_THICK = { min: 0.6, max: 2.2, step: 0.1 };
export const SIGHT_ALPHA = { min: 0.3, max: 1, step: 0.05 };
export const DEFAULT_SIGHT = { shape: 'ring', color: '#ff2b2b', size: 1.0, thick: 1.0, alpha: 1.0, dot: true, glow: true, frame: '#0c0c10' };

const num = (v, r, d) => Math.min(r.max, Math.max(r.min, Number.isFinite(+v) && v !== null && v !== '' ? +v : d));
const hex = (v, d) => (/^#[0-9a-f]{6}$/i.test(v ?? '') ? v.toLowerCase() : d);
export function sanitizeSight(s = {}) {
	s = s ?? {};
	return {
		shape: SIGHT_SHAPES.some(x => x.id === s.shape) ? s.shape : DEFAULT_SIGHT.shape,
		color: hex(s.color, DEFAULT_SIGHT.color),
		size: num(s.size, SIGHT_SIZE, DEFAULT_SIGHT.size),
		thick: num(s.thick, SIGHT_THICK, DEFAULT_SIGHT.thick),
		alpha: num(s.alpha, SIGHT_ALPHA, DEFAULT_SIGHT.alpha),
		dot: s.dot === undefined ? DEFAULT_SIGHT.dot : !!s.dot,
		glow: s.glow === undefined ? DEFAULT_SIGHT.glow : !!s.glow,
		frame: hex(s.frame, DEFAULT_SIGHT.frame),
	};
}

// ───── 일반 조준선(십자) 디자인 ─────
export const CROSS_COLORS = ['#ffffff', '#42f27a', '#33d6ff', '#ffe14a', '#ff9a1f', '#ff2b2b', '#ff5cf0'];
export const CROSS_RANGE = { length: { min: 3, max: 22, step: 1 }, thick: { min: 1, max: 6, step: 1 }, gap: { min: 0, max: 18, step: 1 }, dotSize: { min: 1, max: 6, step: 1 }, alpha: { min: 0.3, max: 1, step: 0.05 } };
export const DEFAULT_CROSS = { color: '#ffffff', length: 9, thick: 2, gap: 6, dot: true, dotSize: 2, outline: true, alpha: 1, dynamic: true, hideTop: false };
export function sanitizeCross(c = {}) {
	c = c ?? {}; const R = CROSS_RANGE, D = DEFAULT_CROSS, b = (k) => (c[k] === undefined ? D[k] : !!c[k]);
	return { color: hex(c.color, D.color), length: Math.round(num(c.length, R.length, D.length)), thick: Math.round(num(c.thick, R.thick, D.thick)), gap: Math.round(num(c.gap, R.gap, D.gap)),
		dot: b('dot'), dotSize: Math.round(num(c.dotSize, R.dotSize, D.dotSize)), outline: b('outline'), alpha: num(c.alpha, R.alpha, D.alpha), dynamic: b('dynamic'), hideTop: b('hideTop') };
}
