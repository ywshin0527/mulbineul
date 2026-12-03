// 저장 데이터 순수 함수 (저장소는 외부에서 주입)
import { SKINS, WEAPONS, DEFAULT_LOADOUT } from './weapons.js';

export const SAVE_KEY = 'rival-zero-save-v1';

export function defaultSave() {
	return { rp: 0, coins: 0, chapter: 0, skin: 'stock', ownedSkins: ['stock'],
		stats: { matches: 0, wins: 0, kills: 0, deaths: 0, headshots: 0 },
		settings: { sens: 1.0, volume: 0.7, fov: 85 }, seenIntro: false, loadout: { ...DEFAULT_LOADOUT } };
}

export function loadSave(storage) {
	try {
		const raw = storage?.getItem(SAVE_KEY);
		if (!raw) return defaultSave();
		const d = defaultSave();
		const s = JSON.parse(raw);
		return { ...d, ...s, stats: { ...d.stats, ...s.stats }, settings: { ...d.settings, ...s.settings }, loadout: { ...d.loadout, ...s.loadout } };
	} catch { return defaultSave(); }
}

export function writeSave(storage, save) {
	try { storage?.setItem(SAVE_KEY, JSON.stringify(save)); } catch { /* 저장 실패는 무시 */ }
}

export function applyResult(save, r) {
	const s = JSON.parse(JSON.stringify(save));
	s.rp = Math.max(0, s.rp + r.rp);
	s.coins += r.coins;
	s.stats.matches++;
	if (r.won) s.stats.wins++;
	s.stats.kills += r.kills; s.stats.deaths += r.deaths; s.stats.headshots += r.headshots;
	if (r.won && r.chapterIndex !== undefined && r.chapterIndex === s.chapter) s.chapter++;
	return s;
}

export function buySkin(save, id) {
	const skin = SKINS[id];
	if (!skin || save.ownedSkins.includes(id) || save.coins < skin.price) return null;
	const s = JSON.parse(JSON.stringify(save));
	s.coins -= skin.price; s.ownedSkins.push(id); s.skin = id;
	return s;
}

export function equipSkin(save, id) {
	if (!save.ownedSkins.includes(id)) return null;
	return { ...save, skin: id };
}

export const isUnlocked = (save, id) => !!WEAPONS[id] && WEAPONS[id].unlockChapter <= save.chapter;

// 무기고에서 장착: 해금된 무기만, 같은 분류 슬롯을 교체한다
export function equipWeapon(save, id) {
	const w = WEAPONS[id];
	if (!w || !isUnlocked(save, id)) return null;
	return { ...save, loadout: { ...save.loadout, [w.category]: id } };
}

// 저장된 로드아웃 → 매치에서 쓸 무기 id 4개 (잠긴 무기는 기본값으로 대체)
export function loadoutList(save) {
	return Object.keys(DEFAULT_LOADOUT).map(cat => {
		const id = save.loadout?.[cat];
		return id && WEAPONS[id]?.category === cat && isUnlocked(save, id) ? id : DEFAULT_LOADOUT[cat];
	});
}
