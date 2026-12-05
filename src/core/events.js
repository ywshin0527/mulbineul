// 기간 한정 이벤트: 기간 중 접속(계정 입장)하면 한 번 보상을 받는다. 날짜는 'YYYY-MM-DD'(기기 현지 날짜), 양 끝 포함.
export const EVENTS = [
	{ id: 'sniper-weekend-2026-12', title: '주말 접속 이벤트', from: '2026-12-04', to: '2026-12-06', weapon: 'longshot', desc: '12/4(금)~12/6(일)에 접속하면 스나이퍼(LONGSHOT)를 드립니다!' },
];

// 곧 열리는 이벤트: 로비에 카운트다운을 띄운다. at = 시작 시각(한국 표준시 기준 ISO).
export const UPCOMING = [
	{ id: 'winter-2026', title: 'WINTER EVENT', at: '2026-12-06T13:00:00+09:00', color: '#7ad8ff' },
];
// 남은 시간 → { d, h, m, s, done }
export function countdownParts(atMs, nowMs) {
	const left = Math.max(0, Math.floor((atMs - nowMs) / 1000));
	return { d: Math.floor(left / 86400), h: Math.floor(left % 86400 / 3600), m: Math.floor(left % 3600 / 60), s: left % 60, done: left === 0 };
}
export const countdownText = p => `${p.d}d ${p.h}h ${p.m}m ${p.s}s`;

export const eventActive = (ev, today) => today >= ev.from && today <= ev.to;

// 진행 중이고 아직 안 받은 이벤트 보상을 지급. → { save, granted: [event] }
export function claimEvents(save, today, events = EVENTS) {
	const claimed = [...(save.claimedEvents ?? [])], granted = [];
	let ownedWeapons = save.ownedWeapons ?? [];
	for (const ev of events) {
		if (!eventActive(ev, today) || claimed.includes(ev.id)) continue;
		granted.push(ev); claimed.push(ev.id);
		if (ev.weapon && !ownedWeapons.includes(ev.weapon)) ownedWeapons = [...ownedWeapons, ev.weapon];
	}
	return granted.length ? { save: { ...save, claimedEvents: [...claimed], ownedWeapons }, granted } : { save, granted };
}
