import * as THREE from 'three';
import { SKINS } from '../core/weapons.js';

function build(weapon, skin) {
	const g = new THREE.Group();
	const body = new THREE.MeshStandardMaterial({ color: skin.body, metalness: skin.metal, roughness: skin.rough });
	const dark = new THREE.MeshStandardMaterial({ color: 0x15171c, metalness: 0.7, roughness: 0.4 });
	const glow = new THREE.MeshStandardMaterial({ color: 0x000000, emissive: skin.accent, emissiveIntensity: 0.9 * skin.glow });
	const glove = new THREE.MeshStandardMaterial({ color: 0x1b1d22, roughness: 0.8 });
	const add = (geo, mat, x, y, z) => { const m = new THREE.Mesh(geo, mat); m.position.set(x, y, z); g.add(m); return m; };
	const B = (w, h, d) => new THREE.BoxGeometry(w, h, d);
	const muzzle = new THREE.Object3D();
	switch (weapon.type) {
		case 'pistol':
			add(B(0.05, 0.07, 0.26), body, 0, 0.02, -0.1); add(B(0.045, 0.1, 0.06), dark, 0, -0.06, 0.0);
			add(B(0.052, 0.012, 0.2), glow, 0, 0.058, -0.1); muzzle.position.set(0, 0.02, -0.24); break;
		case 'rifle':
			add(B(0.06, 0.09, 0.5), body, 0, 0.02, -0.15); add(B(0.04, 0.04, 0.28), dark, 0, 0.03, -0.5);
			add(B(0.05, 0.14, 0.07), dark, 0, -0.09, -0.08); add(B(0.05, 0.1, 0.18), dark, 0, -0.02, 0.2);
			add(B(0.062, 0.012, 0.36), glow, 0, 0.068, -0.15); add(B(0.03, 0.04, 0.1), dark, 0, 0.09, -0.2); muzzle.position.set(0, 0.03, -0.66); break;
		case 'shotgun':
			add(B(0.07, 0.08, 0.48), body, 0, 0.0, -0.2); add(B(0.05, 0.05, 0.42), dark, 0, -0.045, -0.3);
			add(B(0.07, 0.06, 0.2), glow, 0, -0.045, -0.22); add(B(0.06, 0.1, 0.22), dark, 0, -0.02, 0.18); muzzle.position.set(0, 0.0, -0.45); break;
		case 'sniper':
			add(B(0.06, 0.08, 0.7), body, 0, 0.02, -0.25); add(B(0.03, 0.03, 0.4), dark, 0, 0.03, -0.75);
			add(B(0.045, 0.045, 0.22), dark, 0, 0.1, -0.2); add(B(0.05, 0.05, 0.02), glow, 0, 0.1, -0.31);
			add(B(0.05, 0.1, 0.22), dark, 0, -0.02, 0.22); muzzle.position.set(0, 0.03, -0.95); break;
	}
	add(B(0.07, 0.07, 0.12), glove, 0.0, -0.07, -0.05); // 오른손
	add(B(0.07, 0.07, 0.14), glove, 0.0, -0.04, -0.32); // 왼손
	g.add(muzzle);
	const flash = new THREE.Mesh(new THREE.PlaneGeometry(0.28, 0.28), new THREE.MeshBasicMaterial({ color: 0xffd9a0, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthWrite: false, side: THREE.DoubleSide }));
	flash.position.copy(muzzle.position); g.add(flash);
	const light = new THREE.PointLight(0xffc880, 0, 6); light.position.copy(muzzle.position); g.add(light);
	return { g, flash, light, muzzle: muzzle.position };
}

export function createViewmodel(gunScene) {
	const holder = new THREE.Group();
	gunScene.add(holder);
	let cur = null, curId = '', curSkin = '';
	const st = { kick: 0, reload: 0, swap: 1, bob: 0, swayX: 0, swayY: 0, ads: 0, flash: 0, reloadTime: 1 };

	function set(weapon, skinId) {
		if (curId === weapon.id && curSkin === skinId) return;
		if (cur) { holder.remove(cur.g); }
		cur = build(weapon, SKINS[skinId] ?? SKINS.stock); curId = weapon.id; curSkin = skinId;
		holder.add(cur.g); st.swap = 1;
	}

	return {
		set,
		hide() { holder.visible = false; },
		fire(weapon) { st.kick = Math.min(1, st.kick + (weapon.type === 'shotgun' || weapon.type === 'sniper' ? 1 : 0.5)); st.flash = 1; },
		reload(t) { st.reload = 1; st.reloadTime = t; },
		cancelReload() { st.reload = 0; },
		update(dt, { speed, onGround, ads, look, weapon }) {
			if (!cur) return;
			st.kick = Math.max(0, st.kick - dt * 9);
			st.flash = Math.max(0, st.flash - dt * 22);
			st.swap = Math.max(0, st.swap - dt * 4.5);
			if (st.reload > 0) st.reload = Math.max(0, st.reload - dt / st.reloadTime);
			st.ads += ((ads ? 1 : 0) - st.ads) * Math.min(1, dt * 14);
			st.bob += dt * speed * 1.6;
			st.swayX += (-look.x * 0.0009 - st.swayX) * Math.min(1, dt * 10);
			st.swayY += (look.y * 0.0009 - st.swayY) * Math.min(1, dt * 10);
			look.x = look.y = 0;
			const sp = onGround ? Math.min(1, speed / 6) : 0.2;
			const bobX = Math.sin(st.bob) * 0.008 * sp * (1 - st.ads), bobY = Math.abs(Math.cos(st.bob)) * 0.01 * sp * (1 - st.ads);
			const hip = [0.2, -0.17, -0.38], aim = [0, -0.095, -0.3];
			const rl = Math.sin(Math.min(1, st.reload) * Math.PI);
			const swap = st.swap * st.swap;
			holder.position.set(hip[0] + (aim[0] - hip[0]) * st.ads + bobX + st.swayX,
				hip[1] + (aim[1] - hip[1]) * st.ads + bobY + st.swayY - rl * 0.12 - swap * 0.35,
				hip[2] + (aim[2] - hip[2]) * st.ads + st.kick * 0.07);
			holder.rotation.set(st.kick * 0.09 + rl * 0.55 + swap * 0.8, rl * 0.25 - st.swayX * 2, rl * 0.45 - st.swayX * 3);
			// 스나이퍼 조준 시 모델 숨김 (스코프 화면 사용)
			holder.visible = !(weapon.scope && st.ads > 0.85);
			cur.flash.material.opacity = st.flash; cur.flash.rotation.z = Math.random() * 6; cur.flash.scale.setScalar(0.7 + st.flash * 0.8);
			cur.light.intensity = st.flash * 25;
		},
	};
}
