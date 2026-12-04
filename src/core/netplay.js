// 온라인 대전의 순수 로직: 라운드 진행 상태기계, 랭크 매칭. 서버(server/)와 테스트가 공유한다 (three/DOM/ws 의존 금지).
import { RULES, roundOutcome, matchWinner, clamp } from './rules.js';

// 2인 매치. 서버가 라운드 흐름을 쥐고, 각 클라이언트는 자기 체력을 보고한다.
export class Match {
	constructor({ mapId, ranked = false, rand = Math.random } = {}) {
		this.mapId = mapId; this.ranked = ranked; this.rand = rand;
		this.hp = [RULES.maxHealth, RULES.maxHealth]; this.wins = [0, 0]; this.round = 0;
		this.phase = 'waiting'; this.timer = 0; this.roundTime = 0;
	}

	start() { return this.nextRound(); }

	nextRound() {
		this.round++; this.hp = [RULES.maxHealth, RULES.maxHealth];
		const side = this.rand() < 0.5 ? 0 : 3, pi = Math.floor(this.rand() * 3);
		this.phase = 'countdown'; this.timer = RULES.countdown;
		return [{ t: 'phase', phase: 'countdown', round: this.round, wins: [...this.wins], spawns: [side + pi, (side + 3) % 6 + (2 - pi)], time: RULES.countdown }];
	}

	// 시간 경과: 카운트다운 → 라이브 → 라운드 종료 → 다음 라운드/매치 종료
	tick(dt) {
		if (this.phase === 'countdown') {
			this.timer -= dt;
			if (this.timer <= 0) { this.phase = 'live'; this.roundTime = RULES.roundTime; return [{ t: 'phase', phase: 'live', round: this.round, wins: [...this.wins], time: RULES.roundTime }]; }
		} else if (this.phase === 'live') {
			this.roundTime -= dt;
			return this.check();
		} else if (this.phase === 'roundEnd') {
			this.timer -= dt;
			if (this.timer <= 0) return this.finishOrNext();
		}
		return [];
	}

	// 클라이언트가 보고한 자기 체력 (피해만 반영: 회복 불가)
	report(i, hp) {
		if (this.phase !== 'live' || !Number.isFinite(hp)) return [];
		this.hp[i] = Math.min(this.hp[i], clamp(hp, 0, RULES.maxHealth));
		return this.check();
	}

	dead(i) { return this.report(i, 0); }

	check() {
		const out = roundOutcome(this.hp[0], this.hp[1], this.roundTime <= 0); // 'player'=0번, 'bot'=1번
		if (!out) return [];
		const winner = out === 'player' ? 0 : out === 'bot' ? 1 : -1;
		if (winner >= 0) this.wins[winner]++;
		this.phase = 'roundEnd'; this.timer = RULES.roundEndPause;
		return [{ t: 'phase', phase: 'roundEnd', round: this.round, winner, wins: [...this.wins], time: RULES.roundEndPause }];
	}

	finishOrNext() {
		const w = matchWinner(this.wins[0], this.wins[1]);
		if (!w) return this.nextRound();
		this.phase = 'over';
		return [{ t: 'end', winner: w === 'player' ? 0 : 1, wins: [...this.wins], reason: 'score' }];
	}

	// 한 명이 나가면 남은 사람이 승리
	forfeit(i) {
		if (this.phase === 'over') return [];
		this.phase = 'over';
		return [{ t: 'end', winner: 1 - i, wins: [...this.wins], reason: 'left' }];
	}
}

// 대기열에서 매칭 가능한 두 명을 고른다. 기다린 시간이 길수록 허용 RP 차이가 커진다.
// queue: [{ id, rp, since(ms) }] → [a, b] | null
export function findPair(queue, now) {
	let best = null, bestGap = Infinity;
	for (let i = 0; i < queue.length; i++) for (let j = i + 1; j < queue.length; j++) {
		const a = queue[i], b = queue[j], gap = Math.abs(a.rp - b.rp);
		const wait = Math.max(0, (now - Math.min(a.since, b.since)) / 1000);
		if (gap <= RULES.matchGap + wait * RULES.matchGapPerSec && gap < bestGap) { best = [a, b]; bestGap = gap; }
	}
	return best;
}

// 서버가 클라이언트의 피해 보고를 검증/보정
export const sanitizeDamage = d => (Number.isFinite(d) ? clamp(Math.round(d), 0, RULES.maxHit) : 0);

// 기절 시간도 서버가 상한을 건다
export const sanitizeStun = t => (Number.isFinite(t) ? clamp(t, 0, RULES.maxStun) : 0);
