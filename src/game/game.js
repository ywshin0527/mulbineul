import * as THREE from 'three';
import { buildMap } from '../core/maps.js';
import { RULES, damageFor, roundOutcome, matchWinner, matchReward, clamp, currentSpread } from '../core/rules.js';
import { WEAPONS, WEAPON_ORDER } from '../core/weapons.js';
import { buildArena } from '../engine/arena.js';
import { createHumanoid, animateHumanoid } from '../engine/humanoid.js';
import { createViewmodel } from '../engine/viewmodel.js';
import { createFx } from '../engine/fx.js';
import * as sfx from '../engine/audio.js';
import { Player, anglesToDir } from './player.js';
import { Bot } from './bot.js';
import { hitscan, jitter } from './shoot.js';

const rand = a => a[Math.floor(Math.random() * a.length)];

export class Game {
	constructor(rd, input, hud) {
		this.rd = rd; this.input = input; this.hud = hud;
		this.state = 'idle'; this.player = new Player(); this.bot = null; this.arena = null; this.map = null;
		this.viewmodel = createViewmodel(rd.gunScene); this.fx = createFx(rd.scene);
		this.botMesh = null; this.shake = 0; this.fov = 85; this.settings = { sens: 1, volume: 0.7, fov: 85 };
		this.onMatchEnd = null; this.paused = false; this.headless = false; this.menuT = 0;
	}

	startMatch(cfg) {
		this.stopMatch();
		this.cfg = cfg; this.map = buildMap(cfg.mapId);
		this.arena = buildArena(this.rd.scene, this.map);
		this.bot = new Bot(cfg.bot);
		this.botMesh = createHumanoid(cfg.bot.color, cfg.bot.color); this.rd.scene.add(this.botMesh);
		this.player.unlocked = cfg.unlocked; this.player.weaponId = cfg.unlocked.includes('vx7') ? 'vx7' : 'pivot';
		this.wins = { player: 0, bot: 0 }; this.round = 0; this.stats = { kills: 0, deaths: 0, headshots: 0 };
		this.viewmodel.set(this.player.weapon, cfg.skin);
		sfx.startAmbient(cfg.mapId === 'vault' ? 'vault' : 'foundry');
		this.hud.showHud(true); this.hud.setBot(cfg.bot.name);
		this.nextRound();
	}

	// 메뉴 배경: 아레나를 천천히 도는 카메라
	menuScene(mapId = 'skyline') {
		this.stopMatch();
		this.map = buildMap(mapId); this.arena = buildArena(this.rd.scene, this.map); this.state = 'menu'; this.viewmodel.hide();
	}

	stopMatch() {
		if (this.arena) { this.arena.dispose(); this.arena = null; }
		if (this.botMesh) { this.rd.scene.remove(this.botMesh); this.botMesh = null; }
		this.fx.clear(); sfx.stopAmbient(); this.state = 'idle'; this.hud.showHud(false);
	}

	nextRound() {
		this.round++;
		const side = Math.random() < 0.5 ? 0 : 3, pi = Math.floor(Math.random() * 3);
		const ps = this.map.spawns[side + pi], bs = this.map.spawns[(side + 3) % 6 + (2 - pi)];
		this.player.resetRound(ps, ps.z < 0 ? 1 : -1);
		this.bot.reset(bs, bs.z < 0 ? 1 : -1);
		this.viewmodel.cancelReload(); this.fx.clear();
		this.state = 'countdown'; this.timer = RULES.countdown; this.roundTime = RULES.roundTime; this.lastBeep = 99;
		this.lastHitZone = null; this.botDeadT = 0;
		this.hud.round(this.round, this.wins);
		this.hud.banner(`ROUND ${this.round}`, this.cfg.bot.name + ' 와(과) 결투', 1.4);
	}

	endRound(outcome) {
		this.state = 'roundEnd'; this.timer = RULES.roundEndPause;
		if (outcome === 'player') { this.wins.player++; this.stats.kills++; if (this.lastHitZone === 'head') this.stats.headshots++; sfx.play('kill'); }
		else if (outcome === 'bot') { this.wins.bot++; this.stats.deaths++; }
		this.hud.round(this.round, this.wins);
		this.hud.banner(outcome === 'player' ? 'ROUND 승리' : outcome === 'bot' ? 'ROUND 패배' : '무승부', outcome === 'draw' ? '다시 시작합니다' : `${this.wins.player} : ${this.wins.bot}`, 2.6, outcome);
	}

	finishMatch() {
		const winner = matchWinner(this.wins.player, this.wins.bot);
		const won = winner === 'player';
		const reward = matchReward({ won, kills: this.stats.kills, deaths: this.stats.deaths, headshots: this.stats.headshots, difficulty: this.cfg.bot.difficulty });
		this.state = 'matchEnd'; sfx.play(won ? 'win' : 'lose');
		this.input.unlock();
		this.onMatchEnd?.({ won, ...reward, kills: this.stats.kills, deaths: this.stats.deaths, headshots: this.stats.headshots, wins: { ...this.wins }, chapterIndex: this.cfg.chapterIndex });
	}

	// ---------- 매 프레임 ----------
	update(dt) {
		const { input, player, bot } = this;
		if (this.state === 'menu') {
			this.menuT += dt * 0.12; const r = 15;
			this.rd.camera.position.set(Math.cos(this.menuT) * r, 4.2 + Math.sin(this.menuT * 1.7) * 0.8, Math.sin(this.menuT) * r * 1.4);
			this.rd.camera.lookAt(0, 1.4, 0); this.rd.camera.fov = 70; this.rd.camera.updateProjectionMatrix();
			this.arena?.update(dt); this.rd.render(dt); input.endFrame(); return;
		}
		if (this.state === 'idle' || this.state === 'matchEnd' || this.paused) { this.render(dt, false); input.endFrame(); return; }
		const live = this.state === 'live';
		const frozen = this.state === 'countdown';
		player.update(dt, input, this.map.colliders, this.settings.sens, !frozen && this.state !== 'matchEnd');
		for (const e of player.events) this.playerEvent(e);

		if (live) {
			const shot = player.tryFire(input, true);
			if (shot) this.playerShoot(shot);
			const bs = bot.update(dt, player, this.map, true);
			if (bs) this.botShoot(bs);
			this.roundTime -= dt;
			const out = roundOutcome(player.hp, bot.hp, this.roundTime <= 0);
			if (out) this.endRound(out);
		} else {
			bot.update(dt, player, this.map, false);
			this.timer -= dt;
			if (frozen) {
				const n = Math.ceil(this.timer);
				if (n !== this.lastBeep && n > 0) { this.lastBeep = n; sfx.play('beep'); this.hud.count(n); }
				if (this.timer <= 0) { this.state = 'live'; sfx.play('go'); this.hud.count('FIGHT'); }
			} else if (this.state === 'roundEnd' && this.timer <= 0) {
				if (matchWinner(this.wins.player, this.wins.bot)) this.finishMatch(); else this.nextRound();
			}
		}
		if (this.state === 'live' || this.state === 'roundEnd') bot.update(0, player, this.map, false);
		this.render(dt, true);
		input.endFrame();
	}

	playerEvent(e) {
		switch (e.type) {
			case 'fire': break;
			case 'empty': sfx.play('empty'); break;
			case 'reload': sfx.play('reload'); this.viewmodel.reload(e.time); break;
			case 'swap': this.viewmodel.set(this.player.weapon, this.cfg.skin); sfx.play('click'); this.viewmodel.cancelReload(); break;
			case 'jump': sfx.play('jump'); break;
			case 'land': sfx.play('land'); this.shake = Math.min(0.6, e.v * 0.03); break;
			case 'slide': sfx.play('slide'); break;
			case 'step': sfx.play('step', { gain: 0.8 }); break;
		}
	}

	playerShoot({ spread, weapon }) {
		const p = this.player, aim = p.aimAngles();
		const base = anglesToDir(aim.yaw, aim.pitch), eye = p.eyePos();
		const right = { x: Math.cos(p.yaw), y: 0, z: -Math.sin(p.yaw) };
		const muzzle = new THREE.Vector3(eye.x + base.x * 0.7 + right.x * 0.18, eye.y + base.y * 0.7 - 0.14, eye.z + base.z * 0.7 + right.z * 0.18);
		this.viewmodel.fire(weapon); sfx.play(weapon.id);
		this.bot.hear(p.pos);
		let bestZone = null, total = 0;
		const target = this.bot.alive ? { pos: this.bot.pos, height: this.bot.height } : null;
		for (let i = 0; i < weapon.pellets; i++) {
			const dir = jitter(base, spread);
			const hit = hitscan(eye, dir, weapon.range, this.map.solids, target);
			const end = new THREE.Vector3(hit.point.x, hit.point.y, hit.point.z);
			if (i < 4 || weapon.pellets === 1) this.fx.tracer(muzzle, end, weapon.tracer);
			if (hit.kind === 'head' || hit.kind === 'body') {
				const dmg = damageFor(weapon, hit.kind, hit.t);
				total += dmg; bestZone = hit.kind === 'head' || bestZone === 'head' ? 'head' : 'body';
				this.fx.impact(end, new THREE.Vector3(-dir.x, 0.3, -dir.z).normalize(), 0xff5050, 5, false);
			} else if (hit.kind === 'world' && hit.normal) {
				this.fx.impact(end, new THREE.Vector3(hit.normal.x, hit.normal.y, hit.normal.z), 0xffc070, 5, true);
			}
		}
		if (total > 0) {
			this.bot.hp = Math.max(0, this.bot.hp - total);
			this.lastHitZone = bestZone;
			this.hud.hitMarker(bestZone === 'head', this.bot.hp <= 0);
			sfx.play(bestZone === 'head' ? 'headshot' : 'hit'); this.hud.damageNumber(total, bestZone === 'head');
			if (this.bot.hp <= 0) this.bot.alive = false;
		}
	}

	botShoot(s) {
		const p = this.player, eye = s.origin;
		const dist = Math.hypot(p.pos.x - eye.x, p.pos.z - eye.z);
		const pan = clamp(this.relPan(eye), -1, 1);
		sfx.play(s.weapon.id, { pan, gain: clamp(1.1 - dist / 60, 0.25, 1) * 0.8 });
		let total = 0;
		const target = p.alive ? { pos: p.pos, height: p.height } : null;
		for (const dir of s.dirs) {
			const hit = hitscan(eye, dir, s.weapon.range, this.map.solids, target);
			const end = new THREE.Vector3(hit.point.x, hit.point.y, hit.point.z);
			const from = new THREE.Vector3(eye.x + dir.x * 0.6, eye.y - 0.2 + dir.y * 0.6, eye.z + dir.z * 0.6);
			this.fx.tracer(from, end, s.weapon.tracer, 0.09);
			if (hit.kind === 'head' || hit.kind === 'body') total += Math.round(damageFor(s.weapon, hit.kind, hit.t) * s.dmgMult);
			else if (hit.kind === 'world' && hit.normal) this.fx.impact(end, new THREE.Vector3(hit.normal.x, hit.normal.y, hit.normal.z), 0xffc070, 3, true);
		}
		if (total > 0 && p.alive) {
			p.hp = Math.max(0, p.hp - total); this.shake = Math.min(0.8, 0.2 + total * 0.01);
			sfx.play('hurt'); this.hud.hurt(Math.atan2(-(eye.x - p.pos.x), -(eye.z - p.pos.z)) - p.yaw, total);
			if (p.hp <= 0) p.alive = false;
		}
	}

	relPan(from) {
		const p = this.player, dx = from.x - p.pos.x, dz = from.z - p.pos.z;
		const rx = Math.cos(p.yaw), rz = -Math.sin(p.yaw);
		return (dx * rx + dz * rz) / (Math.hypot(dx, dz) || 1);
	}

	render(dt, running) {
		const { rd, player, bot } = this;
		if (!this.map) { rd.render(dt); return; }
		const w = player.weapon;
		// 카메라
		const aim = player.aimAngles(), eye = player.eyePos();
		const sh = this.shake; this.shake = Math.max(0, this.shake - dt * 3);
		const cam = rd.camera;
		let camY = eye.y, roll = 0;
		if (!player.alive) { camY = Math.max(0.35, eye.y - 0.9); roll = 0.5; }
		cam.position.set(eye.x + (Math.random() - 0.5) * sh * 0.05, camY + (Math.random() - 0.5) * sh * 0.05, eye.z);
		cam.rotation.set(aim.pitch, aim.yaw, roll, 'YXZ');
		const adsAmt = player.ads ? w.adsFov : 1;
		this.fov += (this.settings.fov * adsAmt - this.fov) * Math.min(1, dt * 14);
		cam.fov = this.fov; cam.updateProjectionMatrix();
		rd.gunCamera.fov = 55; rd.gunCamera.updateProjectionMatrix();
		this.viewmodel.set(w, this.cfg.skin);
		this.viewmodel.update(dt, { speed: player.alive ? player.speed : 0, onGround: player.onGround, ads: player.ads, look: this.input.look, weapon: w });
		this.hud.scope(player.ads && w.scope && player.alive);
		// 봇
		if (this.botMesh) {
			this.botMesh.position.set(bot.pos.x, bot.pos.y, bot.pos.z); this.botMesh.rotation.y = bot.yaw;
			animateHumanoid(this.botMesh, dt, bot.speed, !bot.alive);
			this.botMesh.userData.armR.rotation.x = -1.2 + bot.pitch * 0.8; this.botMesh.userData.head.rotation.x = -bot.pitch * 0.5;
		}
		this.arena?.update(dt); this.fx.update(dt);
		rd.grade.uniforms.hurt.value = Math.max(0, rd.grade.uniforms.hurt.value - dt * 2) + (this.shake > 0.45 ? 0.05 : 0);
		if (running) {
			const spread = currentSpread(w, player.bloom, player.speed, player.ads, player.onGround);
			this.hud.update({ maxHp: RULES.maxHealth, hp: player.hp, ammo: player.ammo[w.id], mag: w.mag, name: w.name, reloading: player.reloadT > 0, reloadFrac: player.reloadT > 0 ? 1 - player.reloadT / w.reload : 0,
				spread, fov: this.fov, time: this.state === 'live' ? this.roundTime : null, botHp: bot.hp, ads: player.ads && w.scope, slot: WEAPON_ORDER.indexOf(w.id), unlocked: player.unlocked });
		}
		if (!this.headless) rd.render(dt);
	}
}
