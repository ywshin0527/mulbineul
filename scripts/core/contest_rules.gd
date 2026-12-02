extends RefCounted
## 30일 차 바다 축제 요리 대회 점수와 순위 (순수 함수).
## 점수 0~100 = 도감 완성도 + 평판 + 대표 요리 품질 (가중치는 data/economy.json contest.weights)
## 사용: const ContestRules = preload("res://scripts/core/contest_rules.gd")


## 항목별 점수 { dex, reputation, dish, total } (각 항목은 가중치가 반영된 0~100 기여분)
static func score(dex_count: int, dex_total: int, reputation: float, dish_quality: float, weights: Dictionary) -> Dictionary:
	var dex_ratio := clampf(float(dex_count) / maxf(1.0, dex_total), 0.0, 1.0)
	var rep_ratio := clampf((reputation - 1.0) / 4.0, 0.0, 1.0)
	var dish_ratio := clampf(dish_quality / 5.0, 0.0, 1.0)
	var d := 100.0 * float(weights.get("dex", 0.3)) * dex_ratio
	var r := 100.0 * float(weights.get("reputation", 0.3)) * rep_ratio
	var q := 100.0 * float(weights.get("dish", 0.4)) * dish_ratio
	return { "dex": d, "reputation": r, "dish": q, "total": d + r + q }


## 내 점수의 순위 (1 = 우승). 동점이면 플레이어가 이긴다.
static func rank(my_score: float, rivals: Array) -> int:
	var place := 1
	for rv in rivals:
		if float(rv.get("score", 0)) > my_score:
			place += 1
	return place


## 상환을 못 한 날이 연속 max일이면 파산
static func is_bankrupt(missed_streak: int, max_missed: int) -> bool:
	return max_missed > 0 and missed_streak >= max_missed


static func days_until(day: int, contest_day: int) -> int:
	return contest_day - day
