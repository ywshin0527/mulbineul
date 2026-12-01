extends SceneTree
## 헤드리스 단위 테스트 실행기.
## 실행: godot --headless --path . --script res://tests/run_tests.gd
## 실패가 있으면 종료 코드 1.

const Scoring = preload("res://scripts/core/scoring.gd")
const DataDBScript = preload("res://scripts/autoload/data_db.gd")
const DiveRules = preload("res://scripts/core/dive_rules.gd")
const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_test_data()
	_test_scoring()
	_test_dive_rules()
	_test_kitchen_rules()
	print("\n결과: %d 통과, %d 실패" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func check(cond: bool, name: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + name)


func _test_data() -> void:
	var db = DataDBScript.new()
	var ok: bool = db.load_all()
	for e in db.errors:
		printerr("  data: " + e)
	check(ok, "데이터 로드·참조 검증 통과")
	check(db.zones.size() == 4, "구역 4개")
	check(db.fish.size() == 12, "물고기 12종")
	check(db.recipes.size() == 8, "레시피 8종")
	check(db.customers.size() == 5, "손님 유형 5종")
	check(db.get_fish("fish_009").get("size") == 3, "참치는 3칸")
	check(db.fish_matching({ "category": "shellfish" }).has("fish_004"), "조개류에 전복 포함")
	check(db.dive.has("fish_ai") and db.dive["fish_ai"].size() == 3, "잠수 AI 데이터 3종")
	check(db.cooking.get("recipes", {}).size() == 3, "조리 데이터 3종")
	check(db.restaurant.has("customer_weights"), "영업 데이터 로드")
	db.free()


func _test_scoring() -> void:
	check(Scoring.judgments_to_stars(["perfect", "perfect"]) == 5, "Perfect 2회 -> 5성")
	check(Scoring.judgments_to_stars(["bad", "bad", "bad"]) == 1, "Bad 3회 -> 1성")
	check(Scoring.judgments_to_stars(["perfect", "good"]) == 4, "Perfect+Good -> 4성")
	check(Scoring.judgments_to_stars([]) == 1, "판정 없음 -> 1성")

	check(is_equal_approx(Scoring.freshness_multiplier(100.0), 1.0), "신선도 100% -> x1.0")
	check(Scoring.freshness_multiplier(39.9) == 0.0, "신선도 40% 미만 -> 사용 불가")
	check(is_equal_approx(Scoring.final_quality(4, 50.0), 2.0), "4성 x 50% = 2.0")

	check(is_equal_approx(Scoring.decay_freshness(100.0), 70.0), "하루 -30%")
	check(is_equal_approx(Scoring.decay_freshness(100.0, 2), 80.0), "냉장고 Lv2 -> -20%")
	check(Scoring.decay_freshness(10.0) == 0.0, "신선도는 0 아래로 안 내려감")

	check(Scoring.forced_return_keep_count(5) == 2, "강제 귀환 5마리 -> 2마리 남음")
	check(Scoring.menu_price(100, true) == 130, "오늘의 특선 +30%")
	check(Scoring.menu_price(100, false) == 100, "일반 가격")
	check(Scoring.rescue_burnt(4, 100) == [2, 70], "탄 요리 살리기 -> 최대 2성, -30%")
	check(Scoring.bag_fits([1, 2, 3, 2], 8), "가방 8칸에 8칸 OK")
	check(not Scoring.bag_fits([3, 3, 3], 8), "가방 8칸에 9칸 초과")


func _test_dive_rules() -> void:
	check(is_equal_approx(DiveRules.oxygen_drain(1.2, 0.0, 0.04, false, 2.0), 1.2), "수면 산소 소모 = 기본값")
	check(is_equal_approx(DiveRules.oxygen_drain(1.2, 15.0, 0.04, true, 2.0), 3.84), "15m 대시 = 1.2x1.6x2")
	check(DiveRules.oxygen_drain(1.2, 10.0, 0.04, false, 2.0) > DiveRules.oxygen_drain(1.2, 5.0, 0.04, false, 2.0), "깊을수록 빨리 준다")

	check(is_equal_approx(DiveRules.max_oxygen(100.0, 2, 25.0), 150.0), "산소통 Lv2 -> +50%")
	check(DiveRules.bag_capacity(8, 1, 4) == 12, "가방 Lv1 -> 12칸")
	var bag := [{ "size": 3 }, { "size": 3 }]
	check(DiveRules.bag_used(bag) == 6, "가방 사용 6칸")
	check(DiveRules.can_fit(bag, 2, 8), "6+2 <= 8")
	check(not DiveRules.can_fit(bag, 3, 8), "6+3 > 8")

	check(DiveRules.startle_delta(10.0, 6.0, 1.0, 1.0, 0.15, 1.2, 0.35, 1.0) < 0.0, "감지 반경 밖이면 놀람 감소")
	var slow := DiveRules.startle_delta(2.0, 6.0, 0.0, 1.0, 0.15, 1.2, 0.35, 1.0)
	var fast := DiveRules.startle_delta(2.0, 6.0, 1.0, 1.0, 0.15, 1.2, 0.35, 1.0)
	check(slow > 0.0 and fast > slow, "빠르게 다가갈수록 더 놀란다")
	var near := DiveRules.startle_delta(1.0, 6.0, 0.5, 1.0, 0.15, 1.2, 0.35, 1.0)
	var far := DiveRules.startle_delta(5.0, 6.0, 0.5, 1.0, 0.15, 1.2, 0.35, 1.0)
	check(near > far, "가까울수록 더 놀란다")

	check(is_equal_approx(DiveRules.net_zone_width(0.0, 0.35, 0.12), 0.35), "침착한 물고기 -> 넓은 판정")
	check(is_equal_approx(DiveRules.net_zone_width(1.0, 0.35, 0.12), 0.12), "놀란 물고기 -> 좁은 판정")
	check(DiveRules.judge_timing(0.5, 0.5, 0.3, 0.4) == "perfect", "중앙 -> Perfect")
	check(DiveRules.judge_timing(0.6, 0.5, 0.3, 0.4) == "good", "구간 안 -> Good")
	check(DiveRules.judge_timing(0.7, 0.5, 0.3, 0.4) == "bad", "구간 밖 -> Bad")
	check(DiveRules.is_caught("good") and not DiveRules.is_caught("bad"), "Good 이상 포획")

	check(DiveRules.clock_text(0.0, 360, 720) == "06:00", "시작 06:00")
	check(DiveRules.clock_text(0.5, 360, 720) == "09:00", "중간 09:00")
	check(DiveRules.clock_text(1.0, 360, 720) == "12:00", "끝 12:00")


func _test_kitchen_rules() -> void:
	# 손질
	var a := Vector2(0, 0)
	var b := Vector2(10, 0)
	check(is_equal_approx(KitchenRules.segment_t(Vector2(5, 0), a, b), 0.5), "칼선 중간 = 0.5")
	check(is_equal_approx(KitchenRules.point_segment_distance(Vector2(5, 3), a, b), 3.0), "칼선에서 3px")
	var on_line := PackedVector2Array([Vector2(0, 0), Vector2(5, 0), Vector2(10, 0)])
	check(is_equal_approx(KitchenRules.prep_deviation(on_line, a, b), 0.0), "선 위로 그으면 오차 0")
	check(is_equal_approx(KitchenRules.prep_coverage(on_line, a, b), 1.0), "끝까지 그으면 100%")
	check(KitchenRules.judge_prep(3.0, 1.0, 7.0, 18.0, 0.8) == "perfect", "손질 Perfect")
	check(KitchenRules.judge_prep(10.0, 1.0, 7.0, 18.0, 0.8) == "good", "손질 Good")
	check(KitchenRules.judge_prep(30.0, 1.0, 7.0, 18.0, 0.8) == "bad", "손질 Bad")
	check(KitchenRules.judge_prep(3.0, 0.5, 7.0, 18.0, 0.8) == "bad", "반만 그으면 Bad")

	# 굽기
	var g0 := KitchenRules.green_bounds(0.6, 0.8, 0.9, 0, 10.0)
	check(g0.is_equal_approx(Vector2(0.6, 0.8)), "화구 Lv0 초록 0.6~0.8")
	var g2 := KitchenRules.green_bounds(0.6, 0.8, 0.9, 2, 10.0)
	check(g2.is_equal_approx(Vector2(0.58, 0.82)), "화구 Lv2 초록 넓어짐")
	check(KitchenRules.grill_zone(0.5, 0.6, 0.8, 0.9) == "raw", "덜 익음")
	check(KitchenRules.grill_zone(0.7, 0.6, 0.8, 0.9) == "green", "적정")
	check(KitchenRules.grill_zone(0.85, 0.6, 0.8, 0.9) == "yellow", "과함")
	check(KitchenRules.grill_zone(0.95, 0.6, 0.8, 0.9) == "burnt", "탐")
	check(KitchenRules.judge_grill_side(0.7, 0.6, 0.8, 0.9, 0.5) == "perfect", "초록 중앙 Perfect")
	check(KitchenRules.judge_grill_side(0.62, 0.6, 0.8, 0.9, 0.5) == "good", "초록 가장자리 Good")
	check(KitchenRules.judge_grill_side(0.85, 0.6, 0.8, 0.9, 0.5) == "bad", "노랑 Bad")
	check(KitchenRules.judge_grill_side(0.3, 0.6, 0.8, 0.9, 0.5) == "bad", "덜 익음 Bad")
	check(KitchenRules.judge_grill_side(0.95, 0.6, 0.8, 0.9, 0.5) == "burnt", "빨강 탐")
	check(is_equal_approx(KitchenRules.grill_rate(7.0, 0.7, 1.0), 0.1), "중불 7초에 초록 중앙")

	# 재고
	var db = DataDBScript.new()
	db.load_all()
	var icebox := [
		{ "fish": "fish_001", "freshness": 100.0 },
		{ "fish": "fish_001", "freshness": 30.0 },
		{ "fish": "fish_003", "freshness": 100.0 },
		{ "fish": "fish_003", "freshness": 90.0 },
	]
	var counts := KitchenRules.usable_counts(icebox)
	check(int(counts.get("fish_001", 0)) == 1, "상한 고등어는 못 씀")
	check(KitchenRules.portions_available(db.recipes["rcp_001"], icebox, db.fish) == 1, "고등어구이 1인분")
	check(KitchenRules.portions_available(db.recipes["rcp_003"], icebox, db.fish) == 1, "새우 2마리 = 소금구이 1인분")
	check(KitchenRules.portions_available(db.recipes["rcp_005"], icebox, db.fish) == 0, "해물탕 재료 없음")
	var took := KitchenRules.take_ingredients(db.recipes["rcp_003"], icebox, db.fish)
	check(took["ok"] and took["icebox"].size() == 2, "새우 2마리 꺼냄")
	check(is_equal_approx(float(took["freshness"]), 95.0), "평균 신선도 95%")
	check(icebox.size() == 4, "원본 재고는 그대로")
	check(not KitchenRules.take_ingredients(db.recipes["rcp_002"], icebox, db.fish)["ok"], "전갱이 없으면 실패")
	db.free()

	# 계산·손님
	check(KitchenRules.payment(45, 1.2) == 54, "관광객 x1.2")
	check(KitchenRules.tip(54, 4, 0.6, 4, 0.5, 0.2) == 11, "4성 + 빠른 서빙 = 팁")
	check(KitchenRules.tip(54, 3, 0.9, 4, 0.5, 0.2) == 0, "3성은 팁 없음")
	check(KitchenRules.tip(54, 5, 0.3, 4, 0.5, 0.2) == 0, "늦으면 팁 없음")
	check(is_equal_approx(KitchenRules.satisfaction(5.0, 1.0), 5.0), "만족도 최대 5")
	check(is_equal_approx(KitchenRules.satisfaction(3.0, 0.5), 3.0), "보통 속도 = 품질 그대로")
	check(is_equal_approx(KitchenRules.weighted_average([5.0, 0.0], [1.0, 3.0]), 1.25), "평론가 3배 가중")
	check(KitchenRules.pick_weighted({ "a": 1, "b": 3 }, 0.1) == "a", "가중 선택 a")
	check(KitchenRules.pick_weighted({ "a": 1, "b": 3 }, 0.5) == "b", "가중 선택 b")
