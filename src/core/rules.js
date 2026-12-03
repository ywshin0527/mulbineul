// 순수 규칙 함수: 피해, 탄퍼짐, 라운드, 랭크, 봇 난이도
export const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));

export const RULES = {
	maxHealth: 100,
	roundsToWin: 3,
	roundTime: 90,
	countdown: 3,
	roundEndPause: 3,
	walkSpeed: 6.2,
	slideSpeed: 10.5,
	slideTime: 0.75,
	slideCooldown: 0.9,
	jumpSpeed: 7.0,
	gravity: 20,
	airControl: 0.35,
	groundAccel: 60,
	friction: 10,
};

export function damageFor(weapon, zone, dist) {
	const zoneMult = zone === 'head' ? weapon.headMult : 1;
	let falloff = 1;
	if (dist > weapon.falloffStart) {
		const t = clamp((dist - weapon.falloffStart) / Math.max(1e-6, weapon.falloffEnd - weapon.falloffStart), 0, 1);
		falloff = 1 - t * (1 - weapon.minMult);
	}
	return Math.round(weapon.damage * zoneMult * falloff);
}

// 현재 탄퍼짐(도). 이동하면 커지고 조준하면 작아진다.
export function currentSpread(weapon, bloom, speed, ads, onGround) {
	let s = weapon.spread + bloom;
	s += clamp(speed / 6.2, 0, 1.5) * (weapon.type === 'sniper' ? 3.0 : 0.9);
	if (!onGround) s += weapon.type === 'sniper' ? 6 : 1.8;
	if (ads) s *= weapon.adsSpread;
	return s;
}

export function bloomAfterShot(weapon, bloom) {
	return Math.min(weapon.bloomMax, bloom + weapon.bloomPerShot);
}
export function bloomRecover(weapon, bloom, dt) {
	return Math.max(0, bloom - weapon.bloomRecover * dt);
}

// 라운드 결과: 'player' | 'bot' | 'draw'
export function roundOutcome(playerHp, botHp, timeUp) {
	if (playerHp <= 0 && botHp <= 0) return 'draw';
	if (botHp <= 0) return 'player';
	if (playerHp <= 0) return 'bot';
	if (!timeUp) return null;
	if (playerHp === botHp) return 'draw';
	return playerHp > botHp ? 'player' : 'bot';
}

export function matchWinner(playerWins, botWins, toWin = RULES.roundsToWin) {
	if (playerWins >= toWin) return 'player';
	if (botWins >= toWin) return 'bot';
	return null;
}

export const RANKS = [
	{ name: 'ROOKIE', rp: 0 }, { name: 'CHALLENGER', rp: 100 }, { name: 'DUELIST', rp: 250 },
	{ name: 'VETERAN', rp: 450 }, { name: 'ELITE', rp: 700 }, { name: 'MASTER', rp: 1000 },
	{ name: 'CHAMPION', rp: 1400 }, { name: 'ZERO', rp: 2000 },
];
export function rankFor(rp) {
	let idx = 0;
	for (let i = 0; i < RANKS.length; i++) if (rp >= RANKS[i].rp) idx = i;
	const next = RANKS[idx + 1] ?? null;
	return { index: idx, name: RANKS[idx].name, next: next?.name ?? null, toNext: next ? next.rp - rp : 0,
		progress: next ? (rp - RANKS[idx].rp) / (next.rp - RANKS[idx].rp) : 1 };
}

export function matchReward({ won, kills, deaths, headshots, difficulty }) {
	let rp = won ? 30 + difficulty * 6 : -12;
	rp += kills * 2 + headshots;
	const coins = 20 + kills * 5 + headshots * 3 + (won ? 40 + difficulty * 10 : 0);
	return { rp, coins, deaths };
}

// 난이도 1~5 → 봇 성능
export function botProfile(d) {
	const i = clamp(Math.round(d), 1, 5) - 1;
	return {
		reaction: [0.65, 0.48, 0.34, 0.24, 0.16][i],
		aimError: [6.0, 4.2, 2.8, 1.8, 1.0][i],
		trackSpeed: [110, 160, 230, 320, 440][i],
		speedMult: [0.7, 0.8, 0.9, 1.0, 1.05][i],
		dmgMult: [0.6, 0.7, 0.8, 0.9, 1.0][i],
		burstMin: [2, 2, 3, 3, 4][i],
		burstMax: [4, 5, 6, 8, 10][i],
		strafe: [0.4, 0.55, 0.7, 0.85, 1.0][i],
	};
}
