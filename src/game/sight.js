// 붉은 점 조준경 디자인을 화면 요소(실제 조준경 + 설정 미리보기)에 적용한다.
import { sanitizeSight } from '../core/sights.js';
export function applySight(raw) {
	const s = sanitizeSight(raw);
	for (const el of document.querySelectorAll('.rd')) { el.dataset.shape = s.shape; el.style.setProperty('--sc', s.color); el.style.setProperty('--ss', s.size); el.style.setProperty('--st', s.thick); el.style.setProperty('--sa', s.alpha); el.style.setProperty('--sg', s.glow ? 1 : 0); el.style.setProperty('--sf', s.frame); el.dataset.dot = s.dot ? '1' : '0'; }
	return s;
}

// ───── 일반 조준선 ─────
import { sanitizeCross, DEFAULT_CROSS } from '../core/sights.js';
export let crossCfg = { ...DEFAULT_CROSS };
// 십자 팔 배치: extra = 탄퍼짐으로 벌어지는 픽셀(동적 조준선이 꺼져 있으면 무시)
export function layoutCross(root, cfg, extra = 0) {
	const c = cfg, px = c.gap + (c.dynamic ? extra : 0), arms = ['l', 'r', 't', 'b'].map(k => root.querySelector('.' + k)), dot = root.querySelector('.dot');
	root.style.setProperty('--cc', c.color); root.style.setProperty('--ca', c.alpha); root.style.setProperty('--cl', c.length + 'px'); root.style.setProperty('--ct', c.thick + 'px'); root.style.setProperty('--cd', c.dotSize + 'px');
	root.dataset.outline = c.outline ? '1' : '0'; arms[2].style.display = c.hideTop ? 'none' : ''; dot.style.display = c.dot ? '' : 'none';
	arms[0].style.left = -px - c.length + 'px'; arms[1].style.left = px + 'px'; arms[2].style.top = -px - c.length + 'px'; arms[3].style.top = px + 'px';
}
export function applyCrosshair(raw) {
	crossCfg = sanitizeCross(raw);
	const pv = document.querySelector('#cross-prev .xh'); if (pv) layoutCross(pv, crossCfg, 0);
	return crossCfg;
}
