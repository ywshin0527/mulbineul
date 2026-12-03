import { RULES } from '../core/rules.js';
import { WEAPON_ORDER, WEAPONS } from '../core/weapons.js';

const $ = id => document.getElementById(id);

export function createHud() {
	const el = { hud: $('hud'), scope: $('scope'), cross: $('crosshair'), hit: $('hitmarker'), timer: $('timer'), botHp: $('botHp').firstElementChild,
		hpFill: $('hpFill'), hpNum: $('hpNum'), hpBox: $('hpBox'), ammo: $('ammo'), mag: $('mag'), wName: $('wName'), ammoBox: $('ammoBox'), reload: $('reloadBar'),
		banner: $('banner'), count: $('count'), vig: $('hurtVignette'), ind: $('dmgInd'), fl: $('floaters'), slots: $('slots'), sP: $('scoreP'), sB: $('scoreB'), botName: $('botName') };
	let bannerT = 0, hitT = 0, vigT = 0, slotKey = '';
	const arms = ['l', 'r', 't', 'b'].map(c => el.cross.querySelector('.' + c));

	return {
		showHud(v) { el.hud.classList.toggle('hidden', !v); },
		setBot(name) { el.botName.textContent = name; },
		round(n, wins) {
			const pips = (w) => Array.from({ length: RULES.roundsToWin }, (_, i) => `<i class="${i < w ? 'on' : ''}"></i>`).join('');
			el.sP.innerHTML = pips(wins.player); el.sB.innerHTML = pips(wins.bot);
		},
		banner(title, sub, sec, cls = '') {
			el.banner.className = 'on ' + cls; el.banner.querySelector('h1').textContent = title; el.banner.querySelector('p').textContent = sub;
			clearTimeout(bannerT); bannerT = setTimeout(() => el.banner.classList.remove('on'), sec * 1000);
		},
		count(n) { el.count.textContent = n; el.count.classList.remove('pop'); void el.count.offsetWidth; el.count.classList.add('pop'); },
		hitMarker(head, kill) {
			el.hit.className = 'on ' + (kill ? 'kill' : head ? 'head' : ''); clearTimeout(hitT); hitT = setTimeout(() => el.hit.classList.remove('on'), 120);
		},
		damageNumber(n, head) {
			const f = document.createElement('div'); f.className = 'f' + (head ? ' head' : ''); f.textContent = n;
			f.style.setProperty('--dx', (Math.random() * 80 - 40) + 'px'); f.style.marginLeft = (Math.random() * 60 - 30) + 'px';
			el.fl.appendChild(f); setTimeout(() => f.remove(), 800);
		},
		hurt(angle, dmg) {
			el.vig.style.opacity = Math.min(1, 0.4 + dmg / 40); clearTimeout(vigT); vigT = setTimeout(() => { el.vig.style.opacity = 0; }, 250);
			const i = document.createElement('i'); i.style.transform = `rotate(${-angle}rad)`; el.ind.appendChild(i); setTimeout(() => i.remove(), 900);
		},
		scope(on) { el.scope.classList.toggle('hidden', !on); el.cross.style.display = on ? 'none' : ''; },
		update(s) {
			el.hpFill.style.width = (s.hp / s.maxHp * 100) + '%'; el.hpNum.textContent = Math.ceil(s.hp); el.hpBox.classList.toggle('low', s.hp <= s.maxHp * 0.3);
			el.ammo.textContent = s.reloading ? '--' : s.ammo; el.mag.textContent = '/ ' + s.mag; el.wName.textContent = s.name; el.ammoBox.classList.toggle('low', s.ammo <= Math.ceil(s.mag * 0.25));
			el.reload.classList.toggle('on', s.reloading); el.reload.firstElementChild.style.width = (s.reloadFrac * 100) + '%';
			el.timer.textContent = s.time === null ? '' : Math.max(0, Math.ceil(s.time));
			el.botHp.style.width = (s.botHp / s.maxHp * 100) + '%';
			// 조준선: 탄퍼짐(도)을 픽셀로
			const px = Math.min(80, 6 + Math.tan(s.spread * Math.PI / 180) * (innerHeight / 2) / Math.tan(s.fov * Math.PI / 360));
			arms[0].style.left = -px - 9 + 'px'; arms[1].style.left = px + 'px'; arms[2].style.top = -px - 9 + 'px'; arms[3].style.top = px + 'px';
			const key = s.slot + '|' + s.unlocked.join(',');
			if (key !== slotKey) {
				slotKey = key;
				el.slots.innerHTML = WEAPON_ORDER.map((id, i) => `<div class="slot ${i === s.slot ? 'on' : ''} ${s.unlocked.includes(id) ? '' : 'lock'}">${i + 1}  ${WEAPONS[id].name}</div>`).join('');
			}
		},
	};
}
