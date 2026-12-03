// 무기 밸런스 데이터. 수치는 전부 여기서만 바꾼다.
export const WEAPONS = {
	pivot: {
		id: 'pivot', name: 'PIVOT', type: 'pistol', slot: 1, auto: false,
		damage: 22, headMult: 2.0, interval: 0.17, mag: 12, reload: 1.35, pellets: 1,
		spread: 0.2, bloomPerShot: 0.7, bloomMax: 3.0, bloomRecover: 7,
		recoilPitch: 1.0, recoilYaw: 0.35, range: 120, falloffStart: 25, falloffEnd: 70, minMult: 0.6,
		moveMult: 1.0, adsFov: 0.85, adsSpread: 0.5, scope: false, unlockChapter: 0,
		tracer: 0xffd27a, length: 0.34,
	},
	vx7: {
		id: 'vx7', name: 'VX-7', type: 'rifle', slot: 2, auto: true,
		damage: 19, headMult: 1.9, interval: 0.095, mag: 30, reload: 1.9, pellets: 1,
		spread: 0.3, bloomPerShot: 0.35, bloomMax: 4.0, bloomRecover: 5,
		recoilPitch: 0.55, recoilYaw: 0.4, range: 150, falloffStart: 30, falloffEnd: 90, minMult: 0.55,
		moveMult: 0.95, adsFov: 0.75, adsSpread: 0.45, scope: false, unlockChapter: 0,
		tracer: 0x7ad8ff, length: 0.62,
	},
	breaker: {
		id: 'breaker', name: 'BREAKER', type: 'shotgun', slot: 3, auto: false,
		damage: 12, headMult: 1.5, interval: 0.85, mag: 6, reload: 2.4, pellets: 9,
		spread: 4.2, bloomPerShot: 0, bloomMax: 0, bloomRecover: 1,
		recoilPitch: 5.5, recoilYaw: 1.0, range: 40, falloffStart: 6, falloffEnd: 22, minMult: 0.15,
		moveMult: 0.92, adsFov: 0.85, adsSpread: 0.7, scope: false, unlockChapter: 2,
		tracer: 0xffb066, length: 0.55,
	},
	longshot: {
		id: 'longshot', name: 'LONGSHOT', type: 'sniper', slot: 4, auto: false,
		damage: 80, headMult: 2.0, interval: 1.25, mag: 5, reload: 2.7, pellets: 1,
		spread: 2.5, bloomPerShot: 0, bloomMax: 0, bloomRecover: 1,
		recoilPitch: 4.0, recoilYaw: 0.6, range: 300, falloffStart: 200, falloffEnd: 300, minMult: 0.9,
		moveMult: 0.85, adsFov: 0.25, adsSpread: 0.02, scope: true, unlockChapter: 3,
		tracer: 0xff6a8a, length: 0.9,
	},
};

export const WEAPON_ORDER = ['pivot', 'vx7', 'breaker', 'longshot'];

// 무기 스킨: 코인으로 구매
export const SKINS = {
	stock: { id: 'stock', name: '기본', price: 0, body: 0x2b2f38, accent: 0x7ad8ff, metal: 0.8, rough: 0.35, glow: 0.4 },
	crimson: { id: 'crimson', name: '크림슨', price: 150, body: 0x5a1118, accent: 0xff4a5a, metal: 0.7, rough: 0.3, glow: 0.8 },
	aurora: { id: 'aurora', name: '오로라', price: 300, body: 0x0e2a33, accent: 0x5dffd0, metal: 0.9, rough: 0.2, glow: 1.4 },
	gilded: { id: 'gilded', name: '길디드', price: 600, body: 0xb08a2e, accent: 0xfff0b0, metal: 1.0, rough: 0.22, glow: 0.6 },
};
export const SKIN_ORDER = ['stock', 'crimson', 'aurora', 'gilded'];
