// 온라인 서버 연결. 서버 주소: 입력값(localStorage) > ?server= > 빌드 환경변수(VITE_WS_URL)
const KEY = 'shotter-server';
const DEFAULT_SERVER = 'shotter-server.onrender.com'; // 기본 서버(Render). 입력칸/?server=/VITE_WS_URL로 덮어쓸 수 있다
export const getServerUrl = () => {
	try { const q = new URLSearchParams(location.search).get('server'); if (q) return q; } catch { /* 무시 */ }
	try { const v = localStorage.getItem(KEY); if (v) return v; } catch { /* 무시 */ }
	return import.meta.env?.VITE_WS_URL || DEFAULT_SERVER;
};
export const setServerUrl = v => { try { localStorage.setItem(KEY, v.trim()); } catch { /* 무시 */ } };
export const normalizeUrl = u => { u = u.trim(); if (!u) return ''; if (!/^wss?:\/\//.test(u)) u = (location.protocol === 'https:' || !/^(localhost|127\.)/.test(u) ? 'wss://' : 'ws://') + u.replace(/^https?:\/\//, ''); return u; };

// 연결 → { send, close }. onMessage(obj), onClose()
export function connect(url, { onMessage, onClose }) {
	return new Promise((resolve, reject) => {
		let ws; try { ws = new WebSocket(normalizeUrl(url)); } catch (e) { reject(e); return; }
		const timer = setTimeout(() => { try { ws.close(); } catch { /* 무시 */ } reject(new Error('시간 초과 (서버가 깨어나는 중일 수 있어요. 잠시 후 다시 시도)')); }, 30000);
		ws.onopen = () => { clearTimeout(timer); resolve({ send: m => ws.readyState === 1 && ws.send(JSON.stringify(m)), close: () => { ws.onclose = null; try { ws.close(); } catch { /* 무시 */ } } }); };
		ws.onerror = () => { clearTimeout(timer); reject(new Error('서버에 연결할 수 없어요')); };
		ws.onmessage = e => { let m; try { m = JSON.parse(e.data); } catch { return; } onMessage(m); };
		ws.onclose = () => onClose?.();
	});
}
