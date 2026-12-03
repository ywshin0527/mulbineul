import test from 'node:test';
import assert from 'node:assert/strict';
import { WEAPONS, SKINS } from '../src/core/weapons.js';
import { RULES, damageFor, currentSpread, roundOutcome, matchWinner, rankFor, matchReward, botProfile } from '../src/core/rules.js';
import { moveBody, rayBox, rayBoxes, hitboxes, hasLineOfSight, makeBox } from '../src/core/collision.js';
import { buildMap, MAP_IDS } from '../src/core/maps.js';
import { CHAPTERS } from '../src/core/story.js';
import { defaultSave, applyResult, buySkin, equipSkin, loadSave } from '../src/core/progress.js';

test('피해: 헤드샷 배율과 거리 감쇠', () => {
	const w = WEAPONS.vx7;
	assert.equal(damageFor(w, 'body', 5), 38);
	assert.equal(damageFor(w, 'head', 5), Math.round(38 * 1.9));
	assert.ok(damageFor(w, 'body', 200) < 38);
	// 스나이퍼: 헤드 200(원킬), 몸통 70, 거리와 무관
	assert.equal(damageFor(WEAPONS.longshot, 'head', 10), 200);
	assert.equal(damageFor(WEAPONS.longshot, 'head', 300), 200);
	assert.equal(damageFor(WEAPONS.longshot, 'body', 10), 70);
	assert.equal(WEAPONS.vx7.mag, 20);
	assert.equal(RULES.maxHealth, 200);
});

test('탄퍼짐: 이동·공중은 커지고 조준은 작아진다', () => {
	const w = WEAPONS.vx7;
	const still = currentSpread(w, 0, 0, false, true);
	assert.ok(currentSpread(w, 0, 6, false, true) > still);
	assert.ok(currentSpread(w, 0, 0, false, false) > still);
	assert.ok(currentSpread(w, 0, 0, true, true) < still);
});

test('라운드·매치 판정', () => {
	assert.equal(roundOutcome(50, 0, false), 'player');
	assert.equal(roundOutcome(0, 10, false), 'bot');
	assert.equal(roundOutcome(0, 0, false), 'draw');
	assert.equal(roundOutcome(50, 40, false), null);
	assert.equal(roundOutcome(50, 40, true), 'player');
	assert.equal(roundOutcome(40, 40, true), 'draw');
	assert.equal(matchWinner(3, 1), 'player');
	assert.equal(matchWinner(2, 3), 'bot');
	assert.equal(matchWinner(2, 2), null);
});

test('랭크와 보상', () => {
	assert.equal(rankFor(0).name, 'ROOKIE');
	assert.equal(rankFor(260).name, 'DUELIST');
	assert.equal(rankFor(99999).next, null);
	const win = matchReward({ won: true, kills: 3, deaths: 1, headshots: 1, difficulty: 2 });
	const lose = matchReward({ won: false, kills: 0, deaths: 3, headshots: 0, difficulty: 2 });
	assert.ok(win.rp > 0 && lose.rp < 0 && win.coins > lose.coins);
	assert.ok(botProfile(5).reaction < botProfile(1).reaction);
	assert.equal(botProfile(99).reaction, botProfile(5).reaction);
});

test('충돌: 바닥 착지, 벽 막힘, 계단 오르기', () => {
	const floor = { minX: -50, maxX: 50, minY: -1, maxY: 0, minZ: -50, maxZ: 50 };
	const wall = makeBox(3, 0, 1, 4, 10);
	const step = makeBox(0, 5, 4, 0.5, 2);
	const boxes = [floor, wall, step];
	const b = { pos: { x: 0, y: 2, z: 0 }, vel: { x: 0, y: 0, z: 0 }, onGround: false };
	for (let i = 0; i < 60; i++) { b.vel.y -= 20 / 60; moveBody(b, 1 / 60, boxes); }
	assert.ok(b.onGround && Math.abs(b.pos.y) < 1e-3);
	b.vel.x = 20;
	for (let i = 0; i < 30; i++) { b.vel.x = 20; moveBody(b, 1 / 60, boxes); }
	assert.ok(b.pos.x < 3 - 0.35 + 1e-3);
	const c = { pos: { x: 0, y: 0, z: 0 }, vel: { x: 0, y: 0, z: 0 }, onGround: true };
	let maxY = 0;
	for (let i = 0; i < 120; i++) { c.vel.z = 6; c.vel.y -= 20 / 60; moveBody(c, 1 / 60, boxes); maxY = Math.max(maxY, c.pos.y); }
	assert.ok(c.pos.z > 5 && maxY >= 0.5 - 1e-3, `step climb z=${c.pos.z} maxY=${maxY}`);
});

test('광선: 박스 적중, 시야 차단, 헤드/몸통 박스', () => {
	const b = makeBox(0, 10, 2, 2, 2);
	assert.ok(Math.abs(rayBox({ x: 0, y: 1, z: 0 }, { x: 0, y: 0, z: 1 }, b) - 9) < 1e-9);
	assert.equal(rayBox({ x: 5, y: 1, z: 0 }, { x: 0, y: 0, z: 1 }, b), null);
	assert.equal(rayBoxes({ x: 0, y: 1, z: 0 }, { x: 0, y: 0, z: 1 }, [b]), 9);
	assert.equal(hasLineOfSight({ x: 0, y: 1, z: 0 }, { x: 0, y: 1, z: 20 }, [b]), false);
	assert.equal(hasLineOfSight({ x: 5, y: 1, z: 0 }, { x: 5, y: 1, z: 20 }, [b]), true);
	const hb = hitboxes({ x: 0, y: 0, z: 0 });
	assert.ok(hb.head.minY >= hb.body.maxY - 1e-9);
});

test('맵: 스폰이 막히지 않고 웨이포인트가 충분하다', () => {
	for (const id of MAP_IDS) {
		const m = buildMap(id);
		assert.ok(m.waypoints.length > 40, id);
		for (const s of m.spawns) {
			const b = { pos: { x: s.x, y: 0, z: s.z }, vel: { x: 0, y: 0, z: 0 }, onGround: true };
			const x0 = s.x, z0 = s.z;
			moveBody(b, 0.016, m.colliders);
			assert.equal(b.pos.x, x0, `${id} spawn blocked`);
			assert.equal(b.pos.z, z0);
		}
	}
});

test('스토리 데이터 참조 검증', () => {
	for (const c of CHAPTERS) {
		assert.ok(WEAPONS[c.weapon], c.id);
		assert.ok(MAP_IDS.includes(c.map), c.id);
		assert.ok(c.difficulty >= 1 && c.difficulty <= 5);
	}
});

test('저장: 결과 적용·스킨 구매·챕터 진행', () => {
	let s = defaultSave();
	s = applyResult(s, { rp: 40, coins: 200, kills: 3, deaths: 1, headshots: 1, won: true, chapterIndex: 0 });
	assert.equal(s.chapter, 1); assert.equal(s.rp, 40); assert.equal(s.stats.wins, 1);
	s = applyResult(s, { rp: -999, coins: 0, kills: 0, deaths: 3, headshots: 0, won: false });
	assert.equal(s.rp, 0);
	assert.equal(buySkin(s, 'gilded'), null);
	const bought = buySkin(s, 'crimson');
	assert.equal(bought.skin, 'crimson'); assert.equal(bought.coins, 200 - SKINS.crimson.price);
	assert.equal(equipSkin(bought, 'aurora'), null);
	assert.deepEqual(loadSave({ getItem: () => 'not json' }), defaultSave());
});

test('무기 데이터: 슬롯 중복 없음, 모델 파일·해금 챕터 유효', async () => {
	const { WEAPON_ORDER } = await import('../src/core/weapons.js');
	const fs = await import('node:fs');
	const meta = JSON.parse(fs.readFileSync(new URL('../public/models/models.json', import.meta.url), 'utf8'));
	assert.equal(new Set(WEAPON_ORDER).size, WEAPON_ORDER.length);
	assert.deepEqual(Object.keys(WEAPONS).sort(), [...WEAPON_ORDER].sort());
	const slots = Object.values(WEAPONS).map(w => w.slot);
	assert.equal(new Set(slots).size, slots.length);
	for (const w of Object.values(WEAPONS)) {
		assert.ok(w.unlockChapter >= 0 && w.unlockChapter <= CHAPTERS.length - 1, w.id);
		assert.ok(w.interval > 0 && w.mag > 0 && w.damage > 0, w.id);
		assert.ok(typeof w.moveSpread === 'number' && typeof w.airSpread === 'number', w.id);
		if (w.model) {
			assert.ok(meta[w.model], `${w.id} 모델 메타 없음`);
			assert.ok(fs.existsSync(new URL('../public/' + meta[w.model].file, import.meta.url)), `${w.id} glb 없음`);
		}
	}
	assert.ok(WEAPON_ORDER.length <= 9, '숫자키 1~9로 선택 가능해야 한다');
});

test('모든 동작 무기에 발사음이 등록되어 있다', async () => {
	const fs = await import('node:fs');
	const src = fs.readFileSync(new URL('../src/engine/audio.js', import.meta.url), 'utf8');
	const { WEAPON_ORDER } = await import('../src/core/weapons.js');
	for (const id of WEAPON_ORDER) assert.match(src, new RegExp('\\n\\t' + id + ': \\(d, t\\)'), `${id} 발사음 없음`);
});
