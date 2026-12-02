extends RefCounted
## 밤 영업(조리·손님·계산) 순수 함수 모음. 수치는 data/cooking.json, data/restaurant.json.
## 사용: const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")

const Scoring = preload("res://scripts/core/scoring.gd")


# --- 손질 (칼선 드래그) ------------------------------------------------------

## 칼선(a→b) 위에서 점 p의 위치 비율 0~1
static func segment_t(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	if ab.length_squared() == 0.0:
		return 0.0
	return clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)


static func point_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(a.lerp(b, segment_t(p, a, b)))


## 그은 선이 칼선에서 평균 몇 px 벗어났는지
static func prep_deviation(points: PackedVector2Array, a: Vector2, b: Vector2) -> float:
	if points.is_empty():
		return INF
	var total := 0.0
	for p in points:
		total += point_segment_distance(p, a, b)
	return total / points.size()


## 칼선을 얼마나 덮었는지 0~1
static func prep_coverage(points: PackedVector2Array, a: Vector2, b: Vector2) -> float:
	if points.is_empty():
		return 0.0
	var lo := 1.0
	var hi := 0.0
	for p in points:
		var t := segment_t(p, a, b)
		lo = minf(lo, t)
		hi = maxf(hi, t)
	return maxf(0.0, hi - lo)


static func judge_prep(avg_dev: float, coverage: float, perfect_px: float, good_px: float, min_coverage: float) -> String:
	if coverage < min_coverage:
		return "bad"
	if avg_dev <= perfect_px:
		return "perfect"
	if avg_dev <= good_px:
		return "good"
	return "bad"


# --- 굽기 (익힘 게이지) ------------------------------------------------------

## 화구 업그레이드로 넓어진 초록 구간 [시작, 끝]. 노랑 구간을 넘지 않는다.
static func green_bounds(start: float, end: float, yellow_end: float, stove_level: int, pct_per_level: float) -> Vector2:
	var center := (start + end) / 2.0
	var half := (end - start) / 2.0 * (1.0 + stove_level * pct_per_level / 100.0)
	return Vector2(maxf(0.05, center - half), minf(yellow_end - 0.02, center + half))


## 익힘 게이지 구간: "raw"(회색) / "green"(적정) / "yellow"(과함) / "burnt"(탐)
static func grill_zone(d: float, green_start: float, green_end: float, yellow_end: float) -> String:
	if d < green_start:
		return "raw"
	if d <= green_end:
		return "green"
	if d < yellow_end:
		return "yellow"
	return "burnt"


## 한 면을 뒤집거나 꺼낼 때의 판정. 초록 중앙 근처 Perfect, 초록 Good, 덜 익음·과함 Bad.
static func judge_grill_side(d: float, green_start: float, green_end: float, yellow_end: float, perfect_ratio: float) -> String:
	match grill_zone(d, green_start, green_end, yellow_end):
		"green":
			var center := (green_start + green_end) / 2.0
			var half := (green_end - green_start) / 2.0
			return "perfect" if absf(d - center) <= half * perfect_ratio else "good"
		"burnt":
			return "burnt"
		_:
			return "bad"


## 초당 익힘 증가량. 중불(배율 1.0)이면 target_sec 초에 초록 중앙에 닿는다.
static func grill_rate(target_sec: float, green_center: float, heat_mult: float) -> float:
	return green_center / maxf(target_sec, 0.1) * heat_mult


# --- 재고 --------------------------------------------------------------------

## 상하지 않은 재고 수: fish id -> 개수
static func usable_counts(icebox: Array) -> Dictionary:
	var counts := {}
	for it in icebox:
		if not Scoring.is_spoiled(float(it.get("freshness", 100.0))):
			var id := String(it.get("fish", ""))
			counts[id] = int(counts.get(id, 0)) + 1
	return counts


static func _ingredient_matches(ing: Dictionary, fish_id: String, fish_db: Dictionary) -> bool:
	if ing.has("fish"):
		return ing["fish"] == fish_id
	return fish_db.get(fish_id, {}).get("category", "") == ing.get("category", "")


## 지금 재고로 만들 수 있는 인분 수
static func portions_available(recipe: Dictionary, icebox: Array, fish_db: Dictionary) -> int:
	var counts := usable_counts(icebox)
	var best := 999999
	for ing in recipe.get("ingredients", []):
		var have := 0
		for id in counts:
			if _ingredient_matches(ing, id, fish_db):
				have += int(counts[id])
		best = mini(best, have / maxi(1, int(ing.get("count", 1))))
	return 0 if best == 999999 else best


## 재료를 꺼낸다(먼저 들어온 것부터). 결과: { ok, icebox(남은 재고), freshness(평균) }
static func take_ingredients(recipe: Dictionary, icebox: Array, fish_db: Dictionary) -> Dictionary:
	var remaining := icebox.duplicate(true)
	var used_fresh: Array = []
	for ing in recipe.get("ingredients", []):
		var need := int(ing.get("count", 1))
		var i := 0
		while need > 0 and i < remaining.size():
			var it: Dictionary = remaining[i]
			var fresh := float(it.get("freshness", 100.0))
			if _ingredient_matches(ing, String(it.get("fish", "")), fish_db) and not Scoring.is_spoiled(fresh):
				used_fresh.append(fresh)
				remaining.remove_at(i)
				need -= 1
			else:
				i += 1
		if need > 0:
			return { "ok": false, "icebox": icebox, "freshness": 0.0 }
	var total := 0.0
	for f in used_fresh:
		total += f
	var avg := total / used_fresh.size() if not used_fresh.is_empty() else 100.0
	return { "ok": true, "icebox": remaining, "freshness": avg }


# --- 손님·계산 ---------------------------------------------------------------

static func payment(base_price: int, pay_mult: float) -> int:
	return roundi(base_price * pay_mult)


## 팁: 품질 min_stars 이상 + 인내심이 충분히 남았을 때(빠른 서빙)
static func tip(price: int, stars: int, patience_ratio: float, min_stars: int, min_patience_ratio: float, ratio: float) -> int:
	if stars >= min_stars and patience_ratio >= min_patience_ratio:
		return roundi(price * ratio)
	return 0


## 손님 만족도 0~5: 최종 품질에 서빙 속도(남은 인내심) 보정
static func satisfaction(final_quality: float, patience_ratio: float) -> float:
	return clampf(final_quality + clampf(patience_ratio, 0.0, 1.0) - 0.5, 0.0, 5.0)


static func weighted_average(values: Array, weights: Array) -> float:
	var total := 0.0
	var w_sum := 0.0
	for i in values.size():
		var w := float(weights[i]) if i < weights.size() else 1.0
		total += float(values[i]) * w
		w_sum += w
	return total / w_sum if w_sum > 0.0 else 0.0


## 가중치 표에서 roll(0~1)에 해당하는 키
static func pick_weighted(weights: Dictionary, roll: float) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var acc := 0.0
	var last := ""
	for k in weights:
		acc += float(weights[k]) / total if total > 0.0 else 0.0
		last = String(k)
		if roll < acc:
			return last
	return last


# --- M4: 미니게임 판정 -------------------------------------------------------

const JUDGE_POINTS := { "perfect": 5.0, "good": 3.0, "bad": 1.0 }


## 여러 번의 판정을 하나로 요약 (썰기 8번 → 한 단계 판정)
static func summarize(judgments: Array, perfect_min: float, good_min: float) -> String:
	if judgments.is_empty():
		return "bad"
	var total := 0.0
	for j in judgments:
		total += float(JUDGE_POINTS.get(String(j), 1.0))
	var avg := total / judgments.size()
	if avg >= perfect_min:
		return "perfect"
	return "good" if avg >= good_min else "bad"


## 오차(초·게이지 거리·px 등)가 작을수록 좋은 판정
static func judge_error(err: float, perfect: float, good: float) -> String:
	var e := absf(err)
	if e <= perfect:
		return "perfect"
	return "good" if e <= good else "bad"


## 튀김 기름 온도 구간: "cold" / "green" / "hot" / "red"
static func fry_zone(temp: float, green_start: float, green_end: float, red_start: float) -> String:
	if temp < green_start:
		return "cold"
	if temp <= green_end:
		return "green"
	return "hot" if temp < red_start else "red"


## 비율(초록 유지 비율, 젓기 성공 비율)이 높을수록 좋은 판정
static func judge_ratio(ratio: float, perfect_ratio: float, good_ratio: float) -> String:
	if ratio >= perfect_ratio:
		return "perfect"
	return "good" if ratio >= good_ratio else "bad"


## 재료 투입 순서 실수 횟수 → 판정
static func judge_mistakes(mistakes: int) -> String:
	if mistakes <= 0:
		return "perfect"
	return "good" if mistakes == 1 else "bad"


## 불을 쓰는 단계가 있는 레시피인지 (화재 후 화구 잠금 대상)
static func needs_fire(steps: Array) -> bool:
	for st in steps:
		if String(st.get("type", "")) in ["grill", "fry", "boil"]:
			return true
	return false


## 칼 업그레이드: 판정 허용 범위 배율
static func knife_mult(level: int, pct_per_level: float) -> float:
	return 1.0 + level * pct_per_level / 100.0


## 조리 창에 넘길 업그레이드 효과 묶음 (식당·대회 공용)
static func cook_context(levels: Dictionary, upgrades: Dictionary, slow: Dictionary) -> Dictionary:
	return {
		"stove_level": int(levels.get("stove", 0)),
		"stove_pct": float(upgrades["stove"]["effect"]["green_zone_pct_per_level"]),
		"knife_mult": knife_mult(int(levels.get("knife", 0)), float(upgrades["knife"]["effect"]["judge_window_pct_per_level"])),
		"timer_warn": int(levels.get("kitchen_timer", 0)) > 0,
		"slow_step_sec": float(slow.get("step_sec", 0.0)),
	}
