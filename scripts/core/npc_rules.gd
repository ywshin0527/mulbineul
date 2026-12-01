extends RefCounted
## 단골 NPC 규칙 순수 함수: 방문할 단골 고르기, 호감도 변화, 보상 시점, 대사 고르기.
## 사용: const NpcRules = preload("res://scripts/core/npc_rules.gd")


## 오늘 아직 안 온 단골 중 하나 (roll 0~1). 없으면 "".
static func pick_regular(npcs: Array, visited_today: Array, roll: float) -> String:
	var pool: Array = []
	for n in npcs:
		if not visited_today.has(n["id"]):
			pool.append(n["id"])
	if pool.is_empty():
		return ""
	return String(pool[clampi(int(roll * pool.size()), 0, pool.size() - 1)])


## 만족도에 따른 호감도 변화. 좋아하는 메뉴면 보너스.
static func affinity_delta(satisfaction: float, favorite_hit: bool, gain: Dictionary) -> float:
	var d := float(gain.get("bad", -0.5))
	if satisfaction >= float(gain.get("great_min", 4.0)):
		d = float(gain.get("great", 1.0))
	elif satisfaction >= float(gain.get("ok_min", 2.5)):
		d = float(gain.get("ok", 0.5))
	if favorite_hit and d > 0.0:
		d += float(gain.get("favorite_bonus", 0.5))
	return d


## 만족도 → 대사 종류 ("great" / "ok" / "bad")
static func mood(satisfaction: float, gain: Dictionary) -> String:
	if satisfaction >= float(gain.get("great_min", 4.0)):
		return "great"
	return "ok" if satisfaction >= float(gain.get("ok_min", 2.5)) else "bad"


static func reward_due(npc: Dictionary, state: Dictionary) -> bool:
	return not state.get("rewarded", false) and float(state.get("affinity", 0.0)) >= float(npc.get("reward", {}).get("at", 99))


static func pick_line(npc: Dictionary, kind: String, roll: float) -> String:
	var lines: Array = npc.get("lines", {}).get(kind, [])
	if lines.is_empty():
		return ""
	return String(lines[clampi(int(roll * lines.size()), 0, lines.size() - 1)])
