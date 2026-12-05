// SHOTTER 온라인 서버 (Render 등에 배포). 방·랭크 매칭·라운드 진행을 맡고, 위치/사격은 상대에게 중계한다.
// 피해는 "맞춘 쪽이 보고 → 서버가 상한 검증 후 상대에게 전달 → 맞은 쪽이 체력을 보고" 방식 (클라이언트 신뢰형).
import http from 'node:http';
import { WebSocketServer } from 'ws';
import { Match, findPair, sanitizeDamage, sanitizeStun } from '../src/core/netplay.js';
import { QUICK_MAP_IDS, SNOW_MAP_IDS } from '../src/core/maps.js';

const PORT = process.env.PORT || 8080;
const TICK = 50; // ms
const server = http.createServer((req, res) => {
	if (req.url === '/healthz') { res.writeHead(200); res.end('ok'); return; }
	res.writeHead(200, { 'content-type': 'text/plain' }); res.end('SHOTTER server');
});
const wss = new WebSocketServer({ server, maxPayload: 4096 });

let nextId = 1;
const queue = [];        // 랭크 대기열 { id, rp, since, ws }
const rooms = new Map(); // 코드 → { code, members: [client], match }
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const send = (c, m) => { if (c.ws.readyState === 1) c.ws.send(JSON.stringify(m)); };
const pick = a => a[Math.floor(Math.random() * a.length)];
const newCode = () => { let c; do c = String(Math.floor(1000 + Math.random() * 9000)); while (rooms.has(c)); return c; };

function leaveQueue(c) { const i = queue.findIndex(q => q.id === c.id); if (i >= 0) queue.splice(i, 1); }

function startRoom(code, members, ranked, mode = 'duel', wantMap = null) {
	const snow = mode === 'snow', mapId = snow ? (SNOW_MAP_IDS.includes(wantMap) ? wantMap : pick(SNOW_MAP_IDS)) : pick(QUICK_MAP_IDS);
	const room = { code, members, ranked, mode: snow ? 'snow' : 'duel', match: new Match({ mapId, ranked }) };
	rooms.set(code, room);
	members.forEach((c, i) => {
		c.room = room; c.idx = i;
		const o = members[1 - i];
		send(c, { t: 'match', you: i, ranked, mode: room.mode, mapId: room.match.mapId, opp: { name: o.info.name, skin: o.info.skin, loadout: o.info.loadout, rp: o.info.rp } });
	});
	broadcast(room, room.match.start());
}

function broadcast(room, events) {
	for (const e of events) for (const c of room.members) send(c, e);
	if (events.some(e => e.t === 'end')) closeRoom(room);
}
function closeRoom(room) { rooms.delete(room.code); for (const c of room.members) { if (c.room === room) c.room = null; } }

function cleanInfo(m) {
	const loadout = Array.isArray(m.loadout) ? m.loadout.slice(0, 4).map(String) : [];
	return { name: String(m.name ?? 'PLAYER').slice(0, 16), skin: String(m.skin ?? 'stock').slice(0, 16), loadout, rp: clamp(+m.rp || 0, 0, 100000) };
}

wss.on('connection', ws => {
	const c = { id: nextId++, ws, room: null, idx: 0, info: null, last: 0 };
	ws.on('message', raw => {
		let m; try { m = JSON.parse(raw); } catch { return; }
		const room = c.room;
		switch (m.t) {
			case 'ranked': // 랭크전: RP가 비슷한 상대와 매칭
				if (room) return;
				c.info = cleanInfo(m); leaveQueue(c); queue.push({ id: c.id, rp: c.info.rp, since: Date.now(), c });
				send(c, { t: 'queued' }); tryPair(); break;
			case 'create': // 친선: 방 코드 만들기
				if (room) return;
				c.info = cleanInfo(m); { const code = newCode(), mode = m.mode === 'snow' ? 'snow' : 'duel'; rooms.set(code, { code, members: [c], pending: true, mode, wantMap: String(m.mapId ?? '') }); c.pending = code; send(c, { t: 'code', code }); } break;
			case 'join': {
				if (room) return;
				const r = rooms.get(String(m.code));
				if (!r || !r.pending || r.members.length !== 1) { send(c, { t: 'error', msg: '없는 방이거나 이미 시작했어요' }); return; }
				c.info = cleanInfo(m); r.members.push(c); startRoom(r.code, r.members, false, r.mode, r.wantMap); break;
			}
			case 'cancel': leaveQueue(c); if (c.pending) { rooms.delete(c.pending); c.pending = null; } break;
			case 's': if (room) { const o = room.members[1 - c.idx]; if (!o) break; send(o, { ...m, t: 's' }); const ev = room.match.report(c.idx, m.hp); if (ev.length) broadcast(room, ev); } break;
			case 'mine': if (room && room.match.phase !== 'over') send(room.members[1 - c.idx], { t: 'mine', id: m.id === 'c4' ? 'c4' : 'mine', x: +m.x || 0, y: +m.y || 0, z: +m.z || 0 }); break;
			case 'c4boom': if (room) send(room.members[1 - c.idx], { t: 'c4boom' }); break;
			case 'mineGone': if (room) send(room.members[1 - c.idx], { t: 'mineGone' }); break;
			case 'sb': if (room && room.match.phase === 'live') send(room.members[1 - c.idx], { t: 'sb', ox: +m.ox || 0, oy: +m.oy || 0, oz: +m.oz || 0, vx: +m.vx || 0, vy: +m.vy || 0, vz: +m.vz || 0 }); break;
			case 'f': if (room) send(room.members[1 - c.idx], { ...m, t: 'f' }); break;
			case 'hit': if (room && room.match.phase === 'live') { const d = sanitizeDamage(m.dmg), st = sanitizeStun(m.stun); if (d > 0 || st > 0) send(room.members[1 - c.idx], { t: 'dmg', dmg: d, stun: st, zone: m.zone === 'head' ? 'head' : 'body', x: +m.x || 0, z: +m.z || 0 }); } break;
			case 'dead': if (room) { const ev = room.match.dead(c.idx); if (ev.length) broadcast(room, ev); } break;
		}
	});
	ws.on('close', () => {
		leaveQueue(c); if (c.pending) rooms.delete(c.pending);
		const room = c.room; if (room) broadcast(room, room.match.forfeit(c.idx));
	});
	ws.on('error', () => {});
});

function tryPair() {
	for (let p = findPair(queue, Date.now()); p; p = findPair(queue, Date.now())) {
		for (const q of p) leaveQueue(q);
		startRoom(newCode(), [p[0].c, p[1].c], true);
	}
}

let last = Date.now();
setInterval(() => {
	const now = Date.now(), dt = (now - last) / 1000; last = now;
	tryPair();
	for (const room of [...rooms.values()]) if (room.match && room.match.phase !== 'over') { const ev = room.match.tick(dt); if (ev.length) broadcast(room, ev); }
}, TICK);

server.listen(PORT, () => console.log('SHOTTER server on :' + PORT));
