// 붉은 점 조준경 디자인을 화면 요소(실제 조준경 + 설정 미리보기)에 적용한다.
import { sanitizeSight } from '../core/sights.js';
export function applySight(raw) {
	const s = sanitizeSight(raw);
	for (const el of document.querySelectorAll('.rd')) { el.dataset.shape = s.shape; el.style.setProperty('--sc', s.color); el.style.setProperty('--ss', s.size); }
	return s;
}
