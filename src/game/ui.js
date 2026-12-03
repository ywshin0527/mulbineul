import { WEAPONS, WEAPON_ORDER, SKINS, SKIN_ORDER } from '../core/weapons.js';
import { MAP_IDS, buildMap } from '../core/maps.js';
import { CHAPTERS, PROLOGUE, ENDING } from '../core/story.js';
import { rankFor } from '../core/rules.js';
import { buySkin, equipSkin } from '../core/progress.js';
import * as sfx from '../engine/audio.js';

const $ = id => document.getElementById(id);
const hex = c => '#' + c.toString(16).padStart(6, '0');
const MAP_NAMES = { foundry: 'FOUNDRY', skyline: 'SKYLINE', vault: 'NEON VAULT' };

// 화면 전환, 메뉴, 컷신. 게임 시작/저장은 콜백으로 main에 위임.
export function createUi(api) {
	const screens = [...document.querySelectorAll('#screens .screen')];
	const quick = { map: 'foundry', weapon: 'vx7', diff: 2 };
	let cine = null;

	const show = name => { screens.forEach(s => s.classList.toggle('hidden', s.id !== 's-' + name)); if (name === 'menu') refreshMenu(); if (name === 'story') renderStory(); if (name === 'armory') renderArmory(); if (name === 'quick') renderQuick(); if (name === 'settings') renderSettings(); };
	const hideAll = () => screens.forEach(s => s.classList.add('hidden'));

	function refreshMenu() {
		const s = api.save(), r = rankFor(s.rp);
		$('rankName').textContent = r.name; $('rankFill').style.width = r.progress * 100 + '%';
		$('rankNext').textContent = r.next ? `${r.next}까지 ${r.toNext} RP` : '최고 등급';
		$('coins').textContent = s.coins;
	}

	function renderStory() {
		const s = api.save(), box = $('chapters'); box.innerHTML = '';
		CHAPTERS.forEach((c, i) => {
			const locked = i > s.chapter, done = i < s.chapter;
			const b = document.createElement('button'); b.className = 'card' + (locked ? ' locked' : '') + (done ? ' done' : '');
			b.innerHTML = `<small>CHAPTER ${i + 1}</small><b>${c.title}</b><small>vs ${c.rival} · ${MAP_NAMES[c.map]}</small><div class="sw" style="background:${hex(c.color)}"></div><span class="tag">${locked ? 'LOCKED' : done ? 'CLEARED' : 'PLAY'}</span>`;
			if (!locked) b.onclick = () => startChapter(i);
			box.appendChild(b);
		});
	}

	function startChapter(i) {
		const c = CHAPTERS[i];
		const go = () => api.startMatch({ mapId: c.map, bot: { name: c.rival, weapon: c.weapon, difficulty: c.difficulty, color: c.color }, chapterIndex: i });
		const lines = [...(i === 0 && !api.save().seenIntro ? PROLOGUE : []), ...c.intro];
		api.markIntro();
		playCine(lines, go);
	}

	function playCine(lines, done) {
		if (!lines.length) return done();
		show('cine'); let idx = 0, ci = 0, timer = 0, full = '';
		const type = () => { $('cine-text').textContent = full.slice(0, ++ci); if (ci < full.length) timer = setTimeout(type, 22); };
		const line = () => { const l = lines[idx]; $('cine-who').textContent = l.who; full = l.text; ci = 0; clearTimeout(timer); type(); };
		const next = () => {
			if (ci < full.length) { clearTimeout(timer); ci = full.length; $('cine-text').textContent = full; return; }
			sfx.play('click');
			if (++idx >= lines.length) { cine = null; hideAll(); done(); } else line();
		};
		cine = next; line();
	}
	$('s-cine').addEventListener('click', () => cine?.());
	window.addEventListener('keydown', e => { if (cine && (e.code === 'Space' || e.code === 'Enter')) { e.preventDefault(); cine(); } });

	function seg(id, items, current, onPick) {
		const box = $(id); box.innerHTML = '';
		for (const it of items) {
			const b = document.createElement('button'); b.textContent = it.label; b.disabled = !!it.disabled; if (it.value === current) b.classList.add('on');
			b.onclick = () => { onPick(it.value); [...box.children].forEach(c => c.classList.remove('on')); b.classList.add('on'); sfx.play('click'); };
			box.appendChild(b);
		}
	}
	function renderQuick() {
		const s = api.save(), unl = WEAPON_ORDER.filter(id => WEAPONS[id].unlockChapter <= s.chapter);
		if (!unl.includes(quick.weapon)) quick.weapon = 'vx7';
		seg('q-map', MAP_IDS.map(m => ({ label: MAP_NAMES[m], value: m })), quick.map, v => quick.map = v);
		seg('q-weapon', WEAPON_ORDER.map(w => ({ label: WEAPONS[w].name + (unl.includes(w) ? '' : ' 🔒'), value: w, disabled: !unl.includes(w) })), quick.weapon, v => quick.weapon = v);
		seg('q-diff', [1, 2, 3, 4, 5].map(d => ({ label: ['쉬움', '보통', '어려움', '프로', '악몽'][d - 1], value: d })), quick.diff, v => quick.diff = v);
	}
	$('q-start').onclick = () => api.startMatch({ mapId: quick.map, bot: { name: 'RIVAL', weapon: quick.weapon, difficulty: quick.diff, color: 0x7a8aa0 } });

	function renderArmory() {
		const s = api.save(); $('coins2').textContent = s.coins; const box = $('skins'); box.innerHTML = '';
		for (const id of SKIN_ORDER) {
			const k = SKINS[id], owned = s.ownedSkins.includes(id), on = s.skin === id;
			const b = document.createElement('button'); b.className = 'card' + (on ? ' done' : '');
			b.innerHTML = `<b>${k.name}</b><div class="sw" style="background:linear-gradient(90deg,${hex(k.body)},${hex(k.accent)})"></div><span class="tag">${on ? '장착 중' : owned ? '장착' : k.price + ' COINS'}</span>`;
			b.onclick = () => { const n = owned ? equipSkin(api.save(), id) : buySkin(api.save(), id); if (n) { api.setSave(n); sfx.play('click'); renderArmory(); } else sfx.play('empty'); };
			box.appendChild(b);
		}
	}

	function renderSettings() {
		const s = api.save().settings;
		const bind = (id, oid, key, fmt) => { const i = $(id); i.value = s[key]; $(oid).textContent = fmt(s[key]); i.oninput = () => { const n = api.save(); n.settings[key] = +i.value; $(oid).textContent = fmt(+i.value); api.setSave(n, true); }; };
		bind('i-sens', 'o-sens', 'sens', v => (+v).toFixed(2)); bind('i-vol', 'o-vol', 'volume', v => Math.round(v * 100) + '%'); bind('i-fov', 'o-fov', 'fov', v => v + '°');
	}
	$('reset-save').onclick = () => { if (confirm('저장 데이터를 모두 지울까요?')) api.resetSave(); show('menu'); };

	document.querySelectorAll('[data-go]').forEach(b => b.addEventListener('click', () => { sfx.play('click'); show(b.dataset.go); }));

	function result(r, hasNext) {
		show('result');
		const t = $('r-title'); t.textContent = r.won ? 'VICTORY' : 'DEFEAT'; t.className = r.won ? 'win' : 'lose';
		$('r-score').textContent = `${r.wins.player} : ${r.wins.bot}`;
		$('r-stats').innerHTML = `<div><b>${r.kills}</b>킬</div><div><b>${r.deaths}</b>데스</div><div><b>${r.headshots}</b>헤드샷</div><div><b>${r.rp >= 0 ? '+' : ''}${r.rp}</b>RP</div><div><b>+${r.coins}</b>COINS</div>`;
		const rk = rankFor(api.save().rp); $('r-rank').textContent = `등급: ${rk.name}` + (rk.next ? ` (다음까지 ${rk.toNext} RP)` : '');
		$('r-next').classList.toggle('hidden', !hasNext);
	}

	return { show, hideAll, playCine, result, startChapter, ENDING, quick };
}
