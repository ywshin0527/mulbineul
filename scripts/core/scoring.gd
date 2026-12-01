extends RefCounted
## 판정·점수·신선도 계산 순수 함수 모음. 화면 없이 tests/ 에서 검증한다.
## 사용: const Scoring = preload("res://scripts/core/scoring.gd")

const JUDGE_SCORE := { "perfect": 5.0, "good": 3.0, "bad": 1.0 }
const SPOILED_BELOW := 40.0          # 신선도 40% 미만은 상한 재료
const DAILY_DECAY := 30.0            # 영업 후 하루마다 -30%
const FRIDGE_DECAY_REDUCE := 5.0     # 냉장고 레벨당 하락 폭 감소
const SPECIAL_PRICE_MULT := 1.3      # 오늘의 특선 +30%
const RESCUE_MAX_STARS := 2          # 탄 요리 살리기: 최대 2성
const RESCUE_PRICE_MULT := 0.7       # 탄 요리 살리기: 가격 -30%


## Perfect/Good/Bad 판정 목록 -> 요리 품질 1~5성 (평균, 반올림)
static func judgments_to_stars(judgments: Array) -> int:
	if judgments.is_empty():
		return 1
	var total := 0.0
	for j in judgments:
		total += JUDGE_SCORE.get(String(j).to_lower(), 1.0)
	return clampi(roundi(total / judgments.size()), 1, 5)


static func is_spoiled(freshness: float) -> bool:
	return freshness < SPOILED_BELOW


## 신선도 배율: 100% -> 1.0, 40% 미만 -> 0.0 (사용 불가)
static func freshness_multiplier(freshness: float) -> float:
	if is_spoiled(freshness):
		return 0.0
	return clampf(freshness / 100.0, 0.0, 1.0)


## 최종 품질 = 조리 판정 별점 × 재료 신선도
static func final_quality(stars: int, freshness: float) -> float:
	return stars * freshness_multiplier(freshness)


## 영업 종료 후 하루 경과 시 신선도
static func decay_freshness(freshness: float, fridge_level: int = 0) -> float:
	var decay := maxf(0.0, DAILY_DECAY - FRIDGE_DECAY_REDUCE * fridge_level)
	return maxf(0.0, freshness - decay)


## 산소 0 강제 귀환: 잡은 것의 50%를 잃는다(남는 수는 내림).
static func forced_return_keep_count(caught: int) -> int:
	return caught / 2


static func menu_price(base_price: int, is_special: bool) -> int:
	return roundi(base_price * SPECIAL_PRICE_MULT) if is_special else base_price


## 탄 요리 살리기 성공 시 [별점, 가격]
static func rescue_burnt(stars: int, price: int) -> Array:
	return [mini(stars, RESCUE_MAX_STARS), roundi(price * RESCUE_PRICE_MULT)]


## 가방 칸 사용량 합이 용량 이하인지
static func bag_fits(sizes: Array, capacity: int) -> bool:
	var used := 0
	for s in sizes:
		used += int(s)
	return used <= capacity
