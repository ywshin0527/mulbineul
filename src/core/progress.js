// 저장 데이터 순수 함수 (저장소는 외부에서 주입)
import { SKINS, WEAPONS, DEFAULT_LOADOUT } from './weapons.js';
import { DAILY_MISSIONS, RULES } from './rules.js';
import { latestPatch } from './patchnotes.js';
import { SNOW, rollBoxSkin } from './snow.js';

// 게임 이름을 바꿔도 기존 저장 데이터가 유지되도록 키는 그대로 둔다
export const SAVE_KEY = 'rival-zero-save-v1';

const emptyDaily = date => ({ date, play: 0, kills: 0, headshots: 0, wins: 0, paid: [] });
export const todayKey = (d = new Date()) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;

// 날짜가 바뀌었으면 일일 임무 진행도를 초기화
export function rollDaily(save, today = todayKey()) {
	return save.daily?.date === today ? save : { ...save, daily: emptyDaily(today) };
}

// 화면 표시용: 임무별 진행도/완료 여부
export function dailyStatus(save) {
	const d = save.daily ?? emptyDaily('');
	return DAILY_MISSIONS.map(m => ({ ...m, value: Math.min(m.goal, d[m.stat] ?? 0), done: (d[m.stat] ?? 0) >= m.goal }));
}

const freeWeapons = () => Object.values(WEAPONS).filter(w => w.price === 0).map(w => w.id);

export function defaultSave() {
	return { rp: 0, rankedPlayed: 0, tickets: 0, coins: 0, chapter: 0, winterChapter: 0, secretCase: false, skin: 'stock', ownedSkins: ['stock'], ownedWeapons: freeWeapons(), claimedEvents: [],
		stats: { matches: 0, wins: 0, kills: 0, deaths: 0, headshots: 0 },
		settings: { sens: 1.0, volume: 0.7, fov: 85, autoFire: false, keys: {} }, seenPatch: latestPatch(), seenIntro: false, loadout: { ...DEFAULT_LOADOUT }, daily: emptyDaily('') };
}

export function loadSave(storage) {
	try {
		const raw = storage?.getItem(SAVE_KEY);
		if (!raw) return defaultSave();
		const d = defaultSave();
		const s = JSON.parse(raw);
		return { ...d, ...s, rankedPlayed: s.rankedPlayed ?? (s.rp > 0 ? RULES.placementMatches : 0), ownedWeapons: [...new Set([...d.ownedWeapons, ...(s.ownedWeapons ?? [])])], claimedEvents: s.claimedEvents ?? [], stats: { ...d.stats, ...s.stats }, settings: { ...d.settings, ...s.settings }, loadout: { ...d.loadout, ...s.loadout }, daily: { ...d.daily, ...s.daily } };
	} catch { return defaultSave(); }
}

export function writeSave(storage, save) {
	try { storage?.setItem(SAVE_KEY, JSON.stringify(save)); } catch { /* 저장 실패는 무시 */ }
}

export function applyResult(save, r, today = todayKey()) {
	const s = JSON.parse(JSON.stringify(rollDaily(save, today)));
	s.rp = Math.max(0, s.rp + r.rp);
	if (r.ranked) s.rankedPlayed = (s.rankedPlayed ?? 0) + 1;
	s.coins += r.coins; s.tickets = (s.tickets ?? 0) + (r.tickets ?? 0);
	s.stats.matches++;
	if (r.won) s.stats.wins++;
	s.stats.kills += r.kills; s.stats.deaths += r.deaths; s.stats.headshots += r.headshots;
	if (r.won && r.chapterIndex !== undefined && r.chapterIndex === s.chapter) s.chapter++;
	if (r.winterAdvance) s.winterChapter = (s.winterChapter ?? 0) + 1; // 겨울 스토리 첫 클리어
	// 일일 임무 진행 + 새로 달성한 임무의 보상 지급
	s.daily.play++; s.daily.kills += r.kills; s.daily.headshots = (s.daily.headshots ?? 0) + r.headshots; if (r.won) s.daily.wins++;
	for (const m of dailyStatus(s)) if (m.done && !s.daily.paid.includes(m.id)) { s.daily.paid.push(m.id); s.coins += m.reward; }
	return s;
}

export function buySkin(save, id) {
	const skin = SKINS[id];
	if (!skin || skin.box || save.ownedSkins.includes(id) || save.coins < skin.price) return null;
	const s = JSON.parse(JSON.stringify(save));
	s.coins -= skin.price; s.ownedSkins.push(id); s.skin = id;
	return s;
}

export function equipSkin(save, id) {
	if (!save.ownedSkins.includes(id)) return null;
	return { ...save, skin: id };
}

// 무기는 코인으로 구매해 소유한다 (가격 0 = 기본 지급)
export const isUnlocked = (save, id) => !!WEAPONS[id] && (WEAPONS[id].price === 0 || !!save.ownedWeapons?.includes(id));

export function buyWeapon(save, id) {
	const w = WEAPONS[id];
	if (!w || isUnlocked(save, id) || save.coins < w.price) return null;
	const s = JSON.parse(JSON.stringify(save));
	s.coins -= w.price; s.ownedWeapons = [...(s.ownedWeapons ?? []), id];
	return s;
}

// 무기고에서 장착: 보유한 무기만, 같은 분류 슬롯을 교체한다
export function equipWeapon(save, id) {
	const w = WEAPONS[id];
	if (!w || !isUnlocked(save, id)) return null;
	return { ...save, loadout: { ...save.loadout, [w.category]: id } };
}

// 저장된 로드아웃 → 매치에서 쓸 무기 id 4개 (미보유 무기는 기본값으로 대체)
export function loadoutList(save) {
	return Object.keys(DEFAULT_LOADOUT).map(cat => {
		const id = save.loadout?.[cat];
		return id && WEAPONS[id]?.category === cat && isUnlocked(save, id) ? id : DEFAULT_LOADOUT[cat];
	});
}

// 히든 케이스(트리 꼭대기, 쏴서 찾기): 계정당 1회 무료로 겨울 스킨 하나. 이미 다 모았으면 티켓으로 대신 준다.
export function openSecretCase(save, rand = Math.random()) {
	if (save.secretCase) return null;
	const s = JSON.parse(JSON.stringify(save)), r = rollBoxSkin(s.ownedSkins, rand);
	s.secretCase = true;
	if (r.dup) s.tickets = (s.tickets ?? 0) + SNOW.secretCaseTickets; else s.ownedSkins.push(r.id);
	return { save: s, skinId: r.id, dup: r.dup };
}

// 스킨 상자 열기: 빨간 티켓 ticketsPerBox장 → 겨울 스킨 하나(랜덤, 가진 것 제외). → { save, skinId, dup } | null
export function openSkinBox(save, rand = Math.random()) {
	if ((save.tickets ?? 0) < SNOW.ticketsPerBox) return null;
	const s = JSON.parse(JSON.stringify(save)), r = rollBoxSkin(s.ownedSkins, rand);
	s.tickets -= SNOW.ticketsPerBox;
	if (r.dup) s.tickets += SNOW.dupRefund; else { s.ownedSkins.push(r.id); }
	return { save: s, skinId: r.id, dup: r.dup };
}
