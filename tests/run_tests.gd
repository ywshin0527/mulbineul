extends SceneTree
## 헤드리스 단위 테스트 실행기.
## 실행: godot --headless --path . --script res://tests/run_tests.gd
## 실패가 있으면 종료 코드 1.

const Scoring = preload("res://scripts/core/scoring.gd")
const DataDBScript = preload("res://scripts/autoload/data_db.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_test_data()
	_test_scoring()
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
