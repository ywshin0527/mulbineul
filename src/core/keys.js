// 키 설정: 동작(action) ↔ 키 코드. 게임 코드는 계속 "기본 키 코드"로 입력을 읽고,
// Input이 사용자가 바꾼 키를 기본 키 코드로 바꿔서(remap) 넘겨 준다.
export const KEY_ACTIONS = [
	{ id: 'forward', label: '앞으로', def: 'KeyW' }, { id: 'back', label: '뒤로', def: 'KeyS' },
	{ id: 'left', label: '왼쪽', def: 'KeyA' }, { id: 'right', label: '오른쪽', def: 'KeyD' },
	{ id: 'jump', label: '점프', def: 'Space' }, { id: 'slide', label: '슬라이드 / 앉기', def: 'ShiftLeft' },
	{ id: 'reload', label: '장전', def: 'KeyR' }, { id: 'last', label: '직전 무기', def: 'KeyQ' },
	{ id: 'slot1', label: '주무기', def: 'Digit1' }, { id: 'slot2', label: '보조무기', def: 'Digit2' },
	{ id: 'slot3', label: '근접무기', def: 'Digit3' }, { id: 'slot4', label: '유틸리티', def: 'Digit4' },
	{ id: 'trial', label: '무기 체험창 (사격장)', def: 'KeyB' },
];
const DEFAULTS = new Set(KEY_ACTIONS.map(a => a.def));

// bindings: { actionId: 키코드 } (바꾼 것만). 반환: 사용자 키 → 기본 키 코드 표
export function buildKeyMap(bindings = {}) {
	const map = new Map();
	for (const a of KEY_ACTIONS) map.set(bindings[a.id] ?? a.def, a.def);
	return map;
}
// 입력된 키 코드를 기본 키 코드로. 어떤 동작에 쓰이던 기본 키가 다른 키로 옮겨졌으면 null(무시)
export function remapCode(map, code) {
	if (map.has(code)) return map.get(code);
	return DEFAULTS.has(code) ? null : code;
}
// 키 하나를 동작에 지정. 이미 다른 동작이 쓰던 키면 서로 맞바꾼다.
export function bindKey(bindings, actionId, code) {
	const next = { ...bindings }, cur = a => next[a.id] ?? a.def;
	const me = KEY_ACTIONS.find(a => a.id === actionId), old = cur(me);
	const other = KEY_ACTIONS.find(a => a.id !== actionId && cur(a) === code);
	next[actionId] = code;
	if (other) next[other.id] = old;
	for (const a of KEY_ACTIONS) if (next[a.id] === a.def) delete next[a.id];
	return next;
}
export function codeLabel(code) {
	const m = { Space: 'Space', ShiftLeft: 'Shift', ShiftRight: 'R-Shift', ControlLeft: 'Ctrl', ControlRight: 'R-Ctrl', AltLeft: 'Alt', Tab: 'Tab', Enter: 'Enter', Backquote: '`', CapsLock: 'Caps',
		ArrowUp: '↑', ArrowDown: '↓', ArrowLeft: '←', ArrowRight: '→' };
	if (m[code]) return m[code];
	return code.replace(/^Key/, '').replace(/^Digit/, '').replace(/^Numpad/, 'Num ');
}
