// 계정(ID) 관리: 한 브라우저에 여러 ID를 두고 이어하기. 저장소는 외부에서 주입(테스트 가능).
// 예전 단일 저장(rival-zero-save-v1)은 절대 지우지 않고, 첫 계정이 그 데이터를 물려받는다.
import { SAVE_KEY, loadSave } from './progress.js';

export const INDEX_KEY = 'shotter-accounts-v1';
export const accountKey = id => `shotter-save:${id}`;
export const ID_RULE = { min: 2, max: 12 };

export const cleanId = s => String(s ?? '').trim().replace(/\s+/g, ' ').slice(0, ID_RULE.max);
export const validId = s => { const id = cleanId(s); return id.length >= ID_RULE.min && !/[<>"'`\\/:]/.test(id); };

export function readIndex(storage) {
	try { const d = JSON.parse(storage.getItem(INDEX_KEY) ?? 'null'); return { last: d?.last ?? null, ids: Array.isArray(d?.ids) ? d.ids : [] }; } catch { return { last: null, ids: [] }; }
}
const writeIndex = (storage, idx) => { try { storage.setItem(INDEX_KEY, JSON.stringify(idx)); } catch { /* 무시 */ } };

// 계정 목록 (+ 카드에 보여 줄 요약)
export function listAccounts(storage) {
	const idx = readIndex(storage);
	return idx.ids.map(id => { const s = loadSave(accountStorage(storage, id)); return { id, rp: s.rp, coins: s.coins, chapter: s.chapter, last: id === idx.last }; });
}

// loadSave/writeSave가 그대로 쓸 수 있게 특정 계정에 묶인 저장소
export const accountStorage = (storage, id) => ({ getItem: () => storage.getItem(accountKey(id)), setItem: (_k, v) => storage.setItem(accountKey(id), v) });

// 이 브라우저에 계정이 하나도 없고 예전 저장이 있으면 true (첫 계정이 물려받는다)
export const hasLegacy = storage => { try { return !!storage.getItem(SAVE_KEY); } catch { return false; } };

// 계정 선택/생성. 새 계정이고 계정이 하나도 없으면 예전 저장을 복사해 온다(원본은 그대로 둔다).
export function selectAccount(storage, rawId, { seed = null } = {}) {
	const id = cleanId(rawId); if (!validId(id)) return null;
	const idx = readIndex(storage), isNew = !idx.ids.includes(id);
	if (isNew) {
		const first = idx.ids.length === 0;
		const raw = seed ?? (first && hasLegacy(storage) ? storage.getItem(SAVE_KEY) : null);
		if (raw) { try { storage.setItem(accountKey(id), typeof raw === 'string' ? raw : JSON.stringify(raw)); } catch { /* 무시 */ } }
		idx.ids.push(id);
	} else if (seed) { try { storage.setItem(accountKey(id), JSON.stringify(seed)); } catch { /* 무시 */ } }
	idx.last = id; writeIndex(storage, idx);
	return { id, isNew, save: loadSave(accountStorage(storage, id)) };
}

export function forgetAccount(storage, id) {
	const idx = readIndex(storage); idx.ids = idx.ids.filter(x => x !== id); if (idx.last === id) idx.last = idx.ids[0] ?? null;
	try { storage.removeItem?.(accountKey(id)); } catch { /* 무시 */ } writeIndex(storage, idx);
}

// ---- 이어하기 코드: 다른 기기/브라우저로 진행 상황을 옮긴다 ----
const toB64 = s => (typeof btoa === 'function' ? btoa(unescape(encodeURIComponent(s))) : Buffer.from(s, 'utf8').toString('base64'));
const fromB64 = s => (typeof atob === 'function' ? decodeURIComponent(escape(atob(s))) : Buffer.from(s, 'base64').toString('utf8'));
export const exportCode = (id, save) => 'SHOTTER1.' + toB64(JSON.stringify({ id, save }));
export function importCode(code) {
	try {
		const m = /^SHOTTER1\.([A-Za-z0-9+/=]+)$/.exec(String(code).trim()); if (!m) return null;
		const d = JSON.parse(fromB64(m[1]));
		if (!validId(d.id) || typeof d.save !== 'object' || d.save === null) return null;
		return { id: cleanId(d.id), save: d.save };
	} catch { return null; }
}
