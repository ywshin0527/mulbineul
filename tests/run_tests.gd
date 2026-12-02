extends SceneTree
## 헤드리스 단위 테스트 실행기.
## 실행: godot --headless --path . --script res://tests/run_tests.gd
## 실패가 있으면 종료 코드 1.

const Scoring = preload("res://scripts/core/scoring.gd")
const DataDBScript = preload("res://scripts/autoload/data_db.gd")
const DiveRules = preload("res://scripts/core/dive_rules.gd")
const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const EconomyRules = preload("res://scripts/core/economy_rules.gd")
const GameStateScript = preload("res://scripts/autoload/game_state.gd")
const NpcRules = preload("res://scripts/core/npc_rules.gd")
const ContestRules = preload("res://scripts/core/contest_rules.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_test_data()
	_test_scoring()
	_test_dive_rules()
	_test_kitchen_rules()
	_test_economy_rules()
	_test_save_roundtrip()
	_test_m4_rules()
	_test_npc_rules()
	_test_contest_rules()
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
	check(db.dive.has("fish_ai") and db.dive["fish_ai"].size() == 9, "헤엄치는 물고기 AI 9종 (전복·문어·장어 제외)")
	check(db.cooking.get("recipes", {}).size() == 8, "조리 데이터 8종")
	check(db.restaurant.has("customer_weights"), "영업 데이터 로드")
	check(db.economy.has("daily_payment_base"), "정산 데이터 로드")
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


func _test_economy_rules() -> void:
	check(is_equal_approx(EconomyRules.reputation_after_day(1.0, 4.0, true, 0.3), 1.9), "평판 1.0 + 만족도 4 -> 1.9")
	check(is_equal_approx(EconomyRules.reputation_after_day(3.0, 0.0, false, 0.3), 3.0), "손님 없으면 평판 그대로")
	check(is_equal_approx(EconomyRules.reputation_after_day(4.9, 5.0, true, 1.0), 5.0), "평판 최대 5")
	check(is_equal_approx(EconomyRules.reputation_after_day(1.2, 0.0, true, 1.0), 1.0), "평판 최소 1")

	check(EconomyRules.payment_due(1, 80, 10, 0) == 80, "1일차 상환 80G")
	check(EconomyRules.payment_due(3, 80, 10, 50) == 150, "3일차 100G + 밀린 50G")
	var ok := EconomyRules.settle_payment(100, 80)
	check(ok["paid"] == 80 and ok["shortfall"] == 0 and ok["money"] == 20, "다 갚음")
	var short := EconomyRules.settle_payment(50, 80)
	check(short["paid"] == 50 and short["shortfall"] == 30 and short["money"] == 0, "30G 밀림")

	var ice := [{ "fish": "fish_001", "freshness": 100.0 }, { "fish": "fish_002", "freshness": 50.0 }]
	var d0 := EconomyRules.decay_icebox(ice, 0)
	check(d0["icebox"].size() == 1 and int(d0["spoiled"]) == 1, "50% 재료는 하루 지나 상함")
	check(is_equal_approx(float(d0["icebox"][0]["freshness"]), 70.0), "100% -> 70%")
	check(float(ice[0]["freshness"]) == 100.0, "원본 재고는 그대로")

	var db = DataDBScript.new()
	db.load_all()
	var unlocks := EconomyRules.new_unlocks(db.recipes, ["rcp_001", "rcp_002", "rcp_003"], 2.0, { "fish_005": 1 })
	check(unlocks.has("rcp_004"), "도미 첫 포획 -> 도미회")
	check(unlocks.has("rcp_006"), "평판 2성 -> 전복죽")
	check(not unlocks.has("rcp_008"), "평판 4성 전엔 아귀찜 없음")
	check(not unlocks.has("rcp_007"), "참치 안 잡았으면 초밥 없음")
	check(not unlocks.has("rcp_005"), "퀘스트 레시피는 자동 해금 안 됨")
	check(not unlocks.has("rcp_001"), "이미 가진 레시피 제외")

	check(EconomyRules.can_be_special(db.recipes["rcp_001"], ["fish_001"], db.fish, "common"), "오늘 잡은 고등어 -> 특선 가능")
	check(not EconomyRules.can_be_special(db.recipes["rcp_001"], ["fish_001"], db.fish, "rare"), "희귀 기준이면 고등어는 불가")
	check(not EconomyRules.can_be_special(db.recipes["rcp_001"], ["fish_002"], db.fish, "common"), "오늘 안 잡았으면 불가")
	check(EconomyRules.can_be_special(db.recipes["rcp_007"], ["fish_009"], db.fish, "rare"), "오늘 잡은 참치 -> 특선")
	db.free()


func _test_save_roundtrip() -> void:
	var a = GameStateScript.new()
	a.day = 7
	a.money = 1234
	a.reputation = 2.5
	a.arrears = 40
	a.icebox = [{ "fish": "fish_003", "freshness": 70.0 }]
	a.upgrade_levels = { "bag": 1 }
	a.dex = { "fish_003": 2 }
	a.unlocked_recipes = ["rcp_001", "rcp_004"]
	# JSON을 거쳐도 같은 상태로 돌아오는지
	var restored: Variant = JSON.parse_string(JSON.stringify(a.to_dict()))
	var b = GameStateScript.new()
	b.from_dict(restored)
	check(b.day == 7 and b.money == 1234 and b.arrears == 40, "저장: 날짜·돈·빚")
	check(is_equal_approx(b.reputation, 2.5), "저장: 평판")
	check(b.icebox.size() == 1 and b.icebox[0]["fish"] == "fish_003", "저장: 아이스박스")
	check(typeof(b.upgrade_levels["bag"]) == TYPE_INT and b.upgrade_levels["bag"] == 1, "저장: 업그레이드 레벨은 정수")
	check(b.dex.has("fish_003") and b.unlocked_recipes.has("rcp_004"), "저장: 도감·레시피")
	check(b.today.has("caught") and b.today_menu.is_empty(), "불러오면 오늘 기록은 새로")
	a.free()
	b.free()


func _test_m4_rules() -> void:
	var db = DataDBScript.new()
	db.load_all()
	var strips: Array = db.dive["world"]["strips"]
	check(DiveRules.strip_at(strips, 20.0)["zone"] == "shallow_reef", "보트 근처는 얕은 산호초")
	check(DiveRules.strip_at(strips, -60.0)["zone"] == "reef_cliff", "z=-60은 암초 절벽")
	check(DiveRules.strip_at(strips, -500.0)["zone"] == "deep_canyon", "끝을 넘으면 마지막 구역")
	var order := ["shallow_reef", "kelp_forest", "reef_cliff", "deep_canyon"]
	check(is_equal_approx(DiveRules.max_allowed_depth(db.zones, order, {}), 15.0), "기본 15m까지")
	check(is_equal_approx(DiveRules.max_allowed_depth(db.zones, order, { "suit_lv2": 1 }), 40.0), "잠수복 Lv2 -> 40m")
	check(is_equal_approx(DiveRules.max_allowed_depth(db.zones, order, { "suit_lv2": 1, "suit_lv3": 1 }), 40.0), "랜턴 없으면 40m")
	check(is_equal_approx(DiveRules.max_allowed_depth(db.zones, order, { "suit_lv2": 1, "suit_lv3": 1, "lantern": 1 }), 80.0), "Lv3+랜턴 -> 80m")
	check(DiveRules.max_allowed_depth(db.zones, order, { "suit_lv2": 1, "suit_lv3": 1, "lantern": 1, "suit_lv4": 1, "pressure_gear": 1 }) == INF, "심해 협곡은 제한 없음")

	check(DiveRules.tool_available(db.dive["tools"]["net"], {}), "뜰채 기본")
	check(not DiveRules.tool_available(db.dive["tools"]["harpoon"], {}), "작살총은 구매 필요")
	check(DiveRules.tool_available(db.dive["tools"]["harpoon"], { "harpoon_gun": 1 }), "작살총 구매 후 사용")

	var aim := DiveRules.harpoon_aim(Vector3.ZERO, Vector3(0, 0, -1), Vector3(0.3, 0, -10), 14.0, 0.9)
	check(aim["hit"] and is_equal_approx(aim["offset"], 0.3), "조준선 0.3m 옆 -> 명중")
	check(not DiveRules.harpoon_aim(Vector3.ZERO, Vector3(0, 0, -1), Vector3(0, 0, 5), 14.0, 0.9)["hit"], "뒤쪽은 못 맞힘")
	check(not DiveRules.harpoon_aim(Vector3.ZERO, Vector3(0, 0, -1), Vector3(0, 0, -20), 14.0, 0.9)["hit"], "사거리 밖")
	check(DiveRules.harpoon_judgment(0.2, 0.9, 0.35) == "perfect", "정중앙 Perfect")
	check(DiveRules.harpoon_judgment(0.6, 0.9, 0.35) == "good", "가장자리 Good")

	check(DiveRules.trap_result(["fish_008", "fish_010"], 0.75, 0.5, 0.9) == "fish_010", "덫 성공 -> 장어")
	check(DiveRules.trap_result(["fish_008", "fish_010"], 0.75, 0.8, 0.1) == "", "덫 실패")
	check(DiveRules.trap_result([], 1.0, 0.0, 0.0) == "", "덫 어종 없는 구역")
	check(DiveRules.spawns_today(db.dive["fish_ai"]["fish_012"], 7), "금눈돔 7일차 출현")
	check(not DiveRules.spawns_today(db.dive["fish_ai"]["fish_012"], 8), "금눈돔 8일차 없음")
	check(DiveRules.spawns_today(db.dive["fish_ai"]["fish_001"], 3), "보통 물고기는 매일")

	check(KitchenRules.summarize(["perfect", "perfect", "good"], 4.2, 2.6) == "perfect", "요약: 5,5,3 -> Perfect")
	check(KitchenRules.summarize(["good", "bad", "perfect"], 4.2, 2.6) == "good", "요약: 3,1,5 -> Good")
	check(KitchenRules.summarize(["bad", "bad", "good"], 4.2, 2.6) == "bad", "요약: 1,1,3 -> Bad")
	check(KitchenRules.judge_error(-0.05, 0.08, 0.18) == "perfect", "박자 0.05초 빠름 Perfect")
	check(KitchenRules.judge_error(0.15, 0.08, 0.18) == "good", "박자 0.15초 Good")
	check(KitchenRules.fry_zone(0.5, 0.45, 0.65, 0.85) == "green", "기름 적정")
	check(KitchenRules.fry_zone(0.9, 0.45, 0.65, 0.85) == "red", "기름 너무 뜨거움")
	check(KitchenRules.judge_ratio(0.85, 0.8, 0.55) == "perfect", "초록 85% 유지 Perfect")
	check(KitchenRules.judge_ratio(0.4, 0.8, 0.55) == "bad", "초록 40% Bad")
	check(KitchenRules.judge_mistakes(0) == "perfect" and KitchenRules.judge_mistakes(1) == "good" and KitchenRules.judge_mistakes(3) == "bad", "투입 순서 실수 판정")
	check(KitchenRules.needs_fire(db.cooking["recipes"]["rcp_001"]), "고등어구이는 불 사용")
	check(not KitchenRules.needs_fire(db.cooking["recipes"]["rcp_004"]), "도미회는 불 안 씀")
	check(is_equal_approx(KitchenRules.knife_mult(2, 10.0), 1.2), "칼 Lv2 -> 판정 1.2배")

	var bag_up: Dictionary = db.upgrades["bag"]
	check(EconomyRules.upgrade_cost(bag_up, 0) == 150 and EconomyRules.upgrade_cost(bag_up, 2) == 450, "업그레이드 가격 단계별 증가")
	var st := EconomyRules.upgrade_status(db.upgrades["suit_lv3"], {}, 9999)
	check(not st["can"] and st["reason"] == "선행 필요", "잠수복 Lv3는 Lv2 먼저")
	var st2 := EconomyRules.upgrade_status(db.upgrades["suit_lv2"], {}, 100)
	check(not st2["can"] and st2["reason"] == "돈 부족", "돈 부족")
	var st3 := EconomyRules.upgrade_status(db.upgrades["suit_lv2"], { "suit_lv2": 1 }, 9999)
	check(not st3["can"] and st3["reason"] == "최대", "이미 산 장비")
	check(EconomyRules.upgrade_status(db.upgrades["lantern"], {}, 9999)["can"], "랜턴 구매 가능")
	check(is_equal_approx(EconomyRules.fire_penalty(3.0, 1, 0.1), 2.9), "불난 날 평판 -0.1")
	check(is_equal_approx(EconomyRules.fire_penalty(3.0, 0, 0.1), 3.0), "불 안 나면 그대로")
	db.free()


func _test_npc_rules() -> void:
	var db = DataDBScript.new()
	db.load_all()
	check(db.npcs.size() == 3, "단골 3명")
	var list: Array = db.npc_cfg["npcs"]
	var gain: Dictionary = db.npc_cfg["affinity_gain"]
	check(NpcRules.pick_regular(list, [], 0.0) == "npc_grandma", "첫 단골 선택")
	check(NpcRules.pick_regular(list, ["npc_grandma"], 0.0) == "npc_captain", "오늘 온 단골은 제외")
	check(NpcRules.pick_regular(list, ["npc_grandma", "npc_captain", "npc_blogger"], 0.5) == "", "다 왔으면 없음")
	check(is_equal_approx(NpcRules.affinity_delta(4.5, false, gain), 1.0), "아주 만족 +1")
	check(is_equal_approx(NpcRules.affinity_delta(4.5, true, gain), 1.5), "좋아하는 메뉴 보너스")
	check(is_equal_approx(NpcRules.affinity_delta(3.0, false, gain), 0.5), "보통 +0.5")
	check(is_equal_approx(NpcRules.affinity_delta(1.0, true, gain), -0.5), "불만이면 보너스 없이 -0.5")
	check(NpcRules.mood(4.2, gain) == "great" and NpcRules.mood(3.0, gain) == "ok" and NpcRules.mood(0.0, gain) == "bad", "대사 종류")
	var grandma: Dictionary = db.npcs["npc_grandma"]
	check(not NpcRules.reward_due(grandma, { "affinity": 2.5 }), "호감도 2.5는 아직")
	check(NpcRules.reward_due(grandma, { "affinity": 3.0 }), "호감도 3이면 보상")
	check(not NpcRules.reward_due(grandma, { "affinity": 5.0, "rewarded": true }), "보상은 한 번만")
	check(NpcRules.pick_line(grandma, "arrive", 0.0) != "", "대사 고르기")
	check(grandma["reward"]["recipe"] == "rcp_005", "할머니 보상 = 해물탕")
	db.free()


func _test_contest_rules() -> void:
	var w := { "dex": 0.3, "reputation": 0.3, "dish": 0.4 }
	var full := ContestRules.score(12, 12, 5.0, 5.0, w)
	check(is_equal_approx(float(full["total"]), 100.0), "만점 100")
	var zero := ContestRules.score(0, 12, 1.0, 0.0, w)
	check(is_equal_approx(float(zero["total"]), 0.0), "최저 0")
	var mid := ContestRules.score(6, 12, 3.0, 4.0, w)
	check(is_equal_approx(float(mid["total"]), 15.0 + 15.0 + 32.0), "도감 절반·평판 3·요리 4 = 62")
	var rivals := [{ "score": 52 }, { "score": 66 }, { "score": 80 }]
	check(ContestRules.rank(85.0, rivals) == 1, "85점 우승")
	check(ContestRules.rank(80.0, rivals) == 1, "동점이면 플레이어 승")
	check(ContestRules.rank(70.0, rivals) == 2, "70점 준우승")
	check(ContestRules.rank(10.0, rivals) == 4, "10점 4위")
	check(ContestRules.is_bankrupt(3, 3) and not ContestRules.is_bankrupt(2, 3), "연속 3일 미상환이면 파산")
	check(ContestRules.days_until(25, 30) == 5, "대회까지 5일")
	check(EconomyRules.payment_due(30, 80, 10, 0, 300) == 300, "상환액 상한 300")
	check(EconomyRules.payment_due(30, 80, 10, 50, 300) == 350, "상한 + 밀린 돈")
	var db = DataDBScript.new()
	db.load_all()
	var ctx := KitchenRules.cook_context({ "knife": 2, "kitchen_timer": 1 }, db.upgrades, { "step_sec": 8 })
	check(is_equal_approx(float(ctx["knife_mult"]), 1.2) and ctx["timer_warn"] and is_equal_approx(float(ctx["slow_step_sec"]), 8.0), "조리 컨텍스트")
	check(db.economy["contest"]["rivals"].size() == 3, "라이벌 3명")
	db.free()
