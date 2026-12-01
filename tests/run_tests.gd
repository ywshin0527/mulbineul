extends SceneTree
## 헤드리스 단위 테스트 실행기.
## 실행: godot --headless --path . --script res://tests/run_tests.gd
## 실패가 있으면 종료 코드 1.

const Scoring = preload("res://scripts/core/scoring.gd")
const DataDBScript = preload("res://scripts/autoload/data_db.gd")
const DiveRules = preload("res://scripts/core/dive_rules.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_test_data()
	_test_scoring()
	_test_dive_rules()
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
