// 키보드·마우스 입력. 포인터 락 상태를 함께 관리한다.
export class Input {
	constructor(canvas) {
		this.keys = new Set(); this.pressed = new Set();
		this.mouse = { left: false, right: false, dx: 0, dy: 0 };
		this.look = { x: 0, y: 0 }; // 총기 흔들림용 누적
		this.wheel = 0; this.locked = false; this.enabled = false; this.touch = false; this.axis = null;
		this.onLockChange = null;
		this.canvas = canvas;
		window.addEventListener('keydown', e => {
			if (!this.enabled) return;
			if (!this.keys.has(e.code)) this.pressed.add(e.code);
			this.keys.add(e.code);
			if (['Space', 'Tab', 'ArrowUp', 'ArrowDown'].includes(e.code)) e.preventDefault();
		});
		window.addEventListener('keyup', e => this.keys.delete(e.code));
		window.addEventListener('mousedown', e => { if (!this.locked) return; if (e.button === 0) this.mouse.left = true; if (e.button === 2) this.mouse.right = true; });
		window.addEventListener('mouseup', e => { if (e.button === 0) this.mouse.left = false; if (e.button === 2) this.mouse.right = false; });
		window.addEventListener('mousemove', e => { if (!this.locked) return; this.mouse.dx += e.movementX; this.mouse.dy += e.movementY; this.look.x += e.movementX; this.look.y += e.movementY; });
		window.addEventListener('wheel', e => { if (this.locked) this.wheel += Math.sign(e.deltaY); }, { passive: true });
		window.addEventListener('contextmenu', e => e.preventDefault());
		document.addEventListener('pointerlockchange', () => {
			this.locked = document.pointerLockElement === canvas;
			if (!this.locked) { this.mouse.left = this.mouse.right = false; this.keys.clear(); }
			this.onLockChange?.(this.locked);
		});
	}
	lock() {
		if (this.touch) { this.locked = true; this.onLockChange?.(true); return; }
		try { const p = this.canvas.requestPointerLock?.(); p?.catch?.(() => {}); } catch { /* 잠금 실패 */ } }
	unlock() {
		if (this.touch) { if (this.locked) { this.locked = false; this.mouse.left = this.mouse.right = false; this.axis = null; this.onLockChange?.(false); } return; }
		document.exitPointerLock?.();
	}
	down(code) { return this.keys.has(code); }
	was(code) { return this.pressed.has(code); }
	endFrame() { this.pressed.clear(); this.mouse.dx = this.mouse.dy = 0; this.wheel = 0; }
}
