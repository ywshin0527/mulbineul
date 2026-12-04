import { BODY } from '../core/collision.js';
import { RULES } from '../core/rules.js';

// 온라인 상대: Bot과 같은 모양(pos/hp/alive/yaw…)을 갖지만 서버에서 받은 위치를 보간해서 움직인다.
export class RemoteFoe {
	constructor() {
		this.pos = { x: 0, y: 0, z: 0 }; this.target = { x: 0, y: 0, z: 0, yaw: 0, pitch: 0 };
		this.vel = { x: 0, y: 0, z: 0 }; this.height = BODY.height; this.yaw = 0; this.pitch = 0;
		this.hp = RULES.maxHealth; this.alive = true; this.speed = 0;
	}
	reset(spawn, faceZ) {
		this.pos.x = this.target.x = spawn.x; this.pos.y = this.target.y = 0; this.pos.z = this.target.z = spawn.z;
		this.yaw = this.target.yaw = faceZ > 0 ? Math.PI : 0; this.pitch = this.target.pitch = 0; this.hp = RULES.maxHealth; this.alive = true; this.speed = 0;
	}
	apply(m) { // 서버 중계 상태
		this.target.x = m.x; this.target.y = m.y; this.target.z = m.z; this.target.yaw = m.yaw; this.target.pitch = m.pitch;
		this.hp = m.hp; this.alive = m.hp > 0; if (m.h) this.height = m.h;
	}
	step(dt) {
		const k = 1 - Math.exp(-dt * 16), ox = this.pos.x, oz = this.pos.z;
		this.pos.x += (this.target.x - this.pos.x) * k; this.pos.y += (this.target.y - this.pos.y) * k; this.pos.z += (this.target.z - this.pos.z) * k;
		let d = this.target.yaw - this.yaw; d = Math.atan2(Math.sin(d), Math.cos(d));
		this.yaw += d * k; this.pitch += (this.target.pitch - this.pitch) * k;
		this.speed = dt > 0 ? Math.hypot(this.pos.x - ox, this.pos.z - oz) / dt : 0;
	}
	update() { return null; }
	hear() {}
}
