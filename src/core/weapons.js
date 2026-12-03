// 무기 밸런스 데이터. 수치는 전부 여기서만 바꾼다.
export const WEAPONS = {
	vx7: {
		id: 'vx7', name: 'VX-7', label: '돌격소총', type: 'rifle', slot: 1, auto: true, model: 'stg', viewLen: 0.54,
		damage: 38, headMult: 1.9, interval: 0.095, mag: 20, reload: 1.9, pellets: 1,
		spread: 0.3, bloomPerShot: 0.35, bloomMax: 4.0, bloomRecover: 5, moveSpread: 0.9, airSpread: 1.8,
		recoilPitch: 0.55, recoilYaw: 0.4, range: 150, falloffStart: 30, falloffEnd: 90, minMult: 0.55,
		moveMult: 0.95, adsFov: 0.75, adsSpread: 0.45, scope: false, unlockChapter: 0, tracer: 0x7ad8ff,
	},
	longshot: {
		id: 'longshot', name: 'LONGSHOT', label: '스나이퍼', type: 'sniper', slot: 2, auto: false, model: 'sniper', viewLen: 0.70,
		damage: 70, headMult: 200 / 70, interval: 1.25, mag: 5, reload: 2.7, pellets: 1,
		spread: 2.5, bloomPerShot: 0, bloomMax: 0, bloomRecover: 1, moveSpread: 3.0, airSpread: 6,
		recoilPitch: 4.0, recoilYaw: 0.6, range: 300, falloffStart: 200, falloffEnd: 300, minMult: 1.0,
		moveMult: 0.85, adsFov: 0.25, adsSpread: 0.02, scope: true, unlockChapter: 3, tracer: 0xff6a8a,
	},
	matchlock: {
		id: 'matchlock', name: '조총', label: '화승총', type: 'marksman', slot: 3, auto: false, model: 'musket', viewLen: 0.80,
		damage: 100, headMult: 2.0, interval: 1.6, mag: 1, reload: 3.4, pellets: 1,
		spread: 0.6, bloomPerShot: 0, bloomMax: 0, bloomRecover: 1, moveSpread: 2.5, airSpread: 4,
		recoilPitch: 6.0, recoilYaw: 1.0, range: 130, falloffStart: 40, falloffEnd: 110, minMult: 0.7,
		moveMult: 0.95, adsFov: 0.8, adsSpread: 0.3, scope: false, unlockChapter: 3, tracer: 0xffe2b0,
	},
	airsoft: {
		id: 'airsoft', name: 'AIRSOFT', label: '에어소프트', type: 'marksman', slot: 4, auto: false, model: 'airsoft', viewLen: 0.50,
		damage: 48, headMult: 1.8, interval: 0.14, mag: 24, reload: 1.7, pellets: 1,
		spread: 0.15, bloomPerShot: 0.25, bloomMax: 2.0, bloomRecover: 8, moveSpread: 0.6, airSpread: 1.4,
		recoilPitch: 0.3, recoilYaw: 0.2, range: 140, falloffStart: 35, falloffEnd: 100, minMult: 0.5,
		moveMult: 1.0, adsFov: 0.7, adsSpread: 0.35, scope: false, unlockChapter: 1, tracer: 0xffffff,
	},
	ecannon: {
		id: 'ecannon', name: 'EC-1', label: '에너지 캐논', type: 'cannon', slot: 5, auto: false, model: 'ecannon', viewLen: 0.44,
		damage: 116, headMult: 1.7, interval: 0.6, mag: 8, reload: 2.3, pellets: 1,
		spread: 0.35, bloomPerShot: 1.2, bloomMax: 3.0, bloomRecover: 4, moveSpread: 0.9, airSpread: 2,
		recoilPitch: 2.5, recoilYaw: 0.6, range: 160, falloffStart: 50, falloffEnd: 120, minMult: 0.7,
		moveMult: 0.93, adsFov: 0.8, adsSpread: 0.5, scope: false, unlockChapter: 4, tracer: 0x55d8ff,
	},
	beam: {
		id: 'beam', name: 'BEAM', label: '빔 캐논', type: 'beam', slot: 6, auto: true, model: 'beam', viewLen: 0.66,
		damage: 12, headMult: 1.5, interval: 0.045, mag: 80, reload: 2.6, pellets: 1,
		spread: 0.2, bloomPerShot: 0.12, bloomMax: 2.5, bloomRecover: 6, moveSpread: 0.7, airSpread: 1.5,
		recoilPitch: 0.18, recoilYaw: 0.15, range: 70, falloffStart: 20, falloffEnd: 60, minMult: 0.5,
		moveMult: 0.95, adsFov: 0.8, adsSpread: 0.5, scope: false, unlockChapter: 5, tracer: 0x6dffb0,
	},
	breaker: {
		id: 'breaker', name: 'BREAKER', label: '산탄총', type: 'shotgun', slot: 7, auto: false, model: 'shotgun', viewLen: 0.60,
		damage: 24, headMult: 1.5, interval: 0.85, mag: 6, reload: 2.4, pellets: 9,
		spread: 4.2, bloomPerShot: 0, bloomMax: 0, bloomRecover: 1, moveSpread: 0.9, airSpread: 1.8,
		recoilPitch: 5.5, recoilYaw: 1.0, range: 40, falloffStart: 6, falloffEnd: 22, minMult: 0.15,
		moveMult: 0.92, adsFov: 0.85, adsSpread: 0.7, scope: false, unlockChapter: 2, tracer: 0xffb066,
	},
	// 보조무기
	pivot: {
		id: 'pivot', name: 'PIVOT', label: '소음 권총', type: 'pistol', slot: 8, auto: false, model: 'pistol', viewLen: 0.36,
		damage: 44, headMult: 2.0, interval: 0.17, mag: 12, reload: 1.35, pellets: 1,
		spread: 0.2, bloomPerShot: 0.7, bloomMax: 3.0, bloomRecover: 7, moveSpread: 0.9, airSpread: 1.8,
		recoilPitch: 1.0, recoilYaw: 0.35, range: 120, falloffStart: 25, falloffEnd: 70, minMult: 0.6,
		moveMult: 1.0, adsFov: 0.85, adsSpread: 0.5, scope: false, unlockChapter: 0, tracer: 0xffd27a,
	},
};

export const WEAPON_ORDER = ['vx7', 'longshot', 'matchlock', 'airsoft', 'ecannon', 'beam', 'breaker', 'pivot'];

// 무기 스킨: 코인으로 구매
export const SKINS = {
	stock: { id: 'stock', name: '기본', tint: 0xffffff, price: 0, body: 0x2b2f38, accent: 0x7ad8ff, metal: 0.8, rough: 0.35, glow: 0.4 },
	crimson: { id: 'crimson', name: '크림슨', tint: 0xff8a90, price: 150, body: 0x5a1118, accent: 0xff4a5a, metal: 0.7, rough: 0.3, glow: 0.8 },
	aurora: { id: 'aurora', name: '오로라', tint: 0x9affea, price: 300, body: 0x0e2a33, accent: 0x5dffd0, metal: 0.9, rough: 0.2, glow: 1.4 },
	gilded: { id: 'gilded', name: '길디드', tint: 0xffd98a, price: 600, body: 0xb08a2e, accent: 0xfff0b0, metal: 1.0, rough: 0.22, glow: 0.6 },
};
export const SKIN_ORDER = ['stock', 'crimson', 'aurora', 'gilded'];
