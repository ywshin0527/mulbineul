extends RefCounted
## 하루 정산 순수 함수: 평판, 빚 상환, 신선도 하락, 레시피 해금, 오늘의 특선.
## 사용: const EconomyRules = preload("res://scripts/core/economy_rules.gd")

const Scoring = preload("res://scripts/core/scoring.gd")
const RARITY_RANK := { "common": 0, "fine": 1, "rare": 2, "legendary": 3 }


## 하루 평균 만족도를 평판에 반영. 손님이 없던 날은 그대로.
static func reputation_after_day(rep: float, avg_satisfaction: float, had_customers: bool, rate: float) -> float:
	if not had_customers:
		return rep
	return clampf(rep + (avg_satisfaction - rep) * rate, 1.0, 5.0)


## 그날 갚아야 할 금액 (밀린 금액 포함)
static func payment_due(day: int, base: int, growth: int, arrears: int, cap: int = 999999) -> int:
	return mini(base + growth * maxi(day - 1, 0), cap) + arrears


## 가진 돈으로 최대한 갚는다. 결과: { paid, shortfall, money }
static func settle_payment(money: int, due: int) -> Dictionary:
	var paid := mini(money, due)
	return { "paid": paid, "shortfall": due - paid, "money": money - paid }


## 영업 후 하루 경과: 신선도 하락, 상한 재료 제거. 결과: { icebox, spoiled }
static func decay_icebox(icebox: Array, fridge_level: int) -> Dictionary:
	var kept: Array = []
	var spoiled := 0
	for it in icebox:
		var f := Scoring.decay_freshness(float(it.get("freshness", 100.0)), fridge_level)
		if Scoring.is_spoiled(f):
			spoiled += 1
		else:
			kept.append({ "fish": it.get("fish", ""), "freshness": f })
	return { "icebox": kept, "spoiled": spoiled }


## 조건을 새로 만족한 레시피 id 목록
static func new_unlocks(recipes: Dictionary, unlocked: Array, reputation: float, dex: Dictionary) -> Array:
	var out: Array = []
	for id in recipes:
		if unlocked.has(id):
			continue
		var u: Dictionary = recipes[id].get("unlock", {})
		match String(u.get("type", "")):
			"default":
				out.append(id)
			"first_catch":
				if dex.has(u.get("fish", "")):
					out.append(id)
			"reputation":
				if reputation >= float(u.get("stars", 99)):
					out.append(id)
	return out


static func rarity_rank(rarity: String) -> int:
	return int(RARITY_RANK.get(rarity, 0))


## 오늘의 특선 가능 여부: 오늘 잡은 물고기가 재료에 들어가고, 그 희귀도가 기준 이상
static func can_be_special(recipe: Dictionary, caught_today: Array, fish_db: Dictionary, min_rarity: String) -> bool:
	for ing in recipe.get("ingredients", []):
		var fid := String(ing.get("fish", ""))
		if fid != "" and caught_today.has(fid):
			if rarity_rank(String(fish_db.get(fid, {}).get("rarity", "common"))) >= rarity_rank(min_rarity):
				return true
	return false


# --- M4: 업그레이드·화재 -----------------------------------------------------

## 다음 단계 가격: 기본가 × (현재 레벨 + 1)
static func upgrade_cost(up: Dictionary, level: int) -> int:
	return int(up.get("cost", 0)) * (level + 1)


## 상점 표시용 상태: { level, max, cost, can, reason }
static func upgrade_status(up: Dictionary, levels: Dictionary, money: int) -> Dictionary:
	var id := String(up.get("id", ""))
	var level := int(levels.get(id, 0))
	var max_level := int(up.get("max_level", 1))
	var cost := upgrade_cost(up, level)
	var reason := ""
	if level >= max_level:
		reason = "최대"
	else:
		for req in up.get("requires", []):
			if int(levels.get(req, 0)) <= 0:
				reason = "선행 필요"
				break
		if reason == "" and money < cost:
			reason = "돈 부족"
	return { "level": level, "max": max_level, "cost": cost, "can": reason == "", "reason": reason }


## 불이 난 날은 평판 감소
static func fire_penalty(rep: float, fires: int, penalty: float) -> float:
	return clampf(rep - penalty, 1.0, 5.0) if fires > 0 else rep
