// 붉은 점 조준경 디자인(설정에서 바꿈): 모양·색·크기. 순수 데이터/검증 — DOM 없음.
export const SIGHT_SHAPES = [
	{ id: 'ring', label: '둥근 틀' },
	{ id: 'dot', label: '점' },
	{ id: 'cross', label: '십자' },
	{ id: 'chevron', label: '쐐기' },
];
export const SIGHT_COLORS = ['#ff2b2b', '#ff9a1f', '#ffe14a', '#42f27a', '#33d6ff', '#ff5cf0', '#ffffff'];
export const SIGHT_SIZE = { min: 0.6, max: 1.8, step: 0.05 };
export const DEFAULT_SIGHT = { shape: 'ring', color: '#ff2b2b', size: 1.0 };

export function sanitizeSight(s = {}) {
	const shape = SIGHT_SHAPES.some(x => x.id === s?.shape) ? s.shape : DEFAULT_SIGHT.shape;
	const color = /^#[0-9a-f]{6}$/i.test(s?.color ?? '') ? s.color.toLowerCase() : DEFAULT_SIGHT.color;
	const size = Math.min(SIGHT_SIZE.max, Math.max(SIGHT_SIZE.min, Number.isFinite(+s?.size) ? +s.size : DEFAULT_SIGHT.size));
	return { shape, color, size };
}
