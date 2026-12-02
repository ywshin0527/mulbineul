extends Node
## 스모크 테스트: 실제 엔진에서 모든 씬을 띄우고 하루 사이클을 한 바퀴 돌린다.
## 실행: godot --headless --path . res://tests/smoke.tscn
## 씬 전환(change_scene) 대신 루트에 직접 붙였다 떼서, 이 노드가 끝까지 살아 있게 한다.

var _failed := 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	print("[smoke] 시작")
	# 튜토리얼 카드는 게임을 일시정지시키므로 스모크 테스트에선 이미 본 것으로
	Settings.seen = { "tut_dive": true, "tut_night": true }
	check(AudioServer.get_bus_index("Music") != -1 and AudioServer.get_bus_index("SFX") != -1, "오디오 버스(배경음·효과음)")
	Overlay.popup_center("smoke")
	Overlay.flash()
	check(Sfx.streams.size() >= 10, "효과음 %d개 합성" % Sfx.streams.size())
	check(get_tree().root.theme != null, "UI 테마 적용")
	DayCycle.active = true
	GameState.reset()

	# 시작 화면
	var main = await _mount("res://scenes/main.tscn", 0.3)
	_unmount(main)

	# 아침 잠수: 물고기를 잡아 보트에 보관한 것처럼
	GameState.upgrade_levels = { "harpoon_gun": 1, "trap": 1, "lantern": 1, "suit_lv2": 1 }
	var ocean = await _mount("res://scenes/ocean/ocean.tscn", 1.0)
	if ocean:
		check(ocean.fishes.size() > 0, "물고기가 생성됨")
		var species := {}
		for f in ocean.fishes:
			species[f.fish_id] = true
		check(species.size() >= 8, "여러 구역의 물고기 %d종 생성" % species.size())
		check(ocean.pickups.size() > 0 and ocean.jellies.size() > 0 and ocean.predators.size() > 0, "전복·해파리·포식자 생성")
		check(is_equal_approx(ocean.allowed_depth, 40.0), "잠수복 Lv2 -> 40m 제한")
		ocean._select_tool("harpoon")
		check(ocean.tool == "harpoon", "작살총 선택")
		var ammo_before: int = ocean.ammo
		ocean._fire_harpoon()
		check(ocean.ammo == ammo_before - 1, "작살 발사")
		ocean._select_tool("hand")
		ocean._pick_up()
		ocean._select_tool("trap")
		ocean.diver.teleport(Vector3(0, -14.0, 10))
		ocean._use_trap()
		check(GameState.traps.size() == 1, "덫 설치")
		ocean.diver.teleport(Vector3(0, -0.5, 22))
		await _wait(0.3)
		ocean.bag.append({ "fish": "fish_001", "size": 1 })
		ocean.bag.append({ "fish": "fish_001", "size": 1 })
		ocean.bag.append({ "fish": "fish_003", "size": 1 })
		ocean.bag.append({ "fish": "fish_003", "size": 1 })
		ocean._bank_bag()
		ocean._end_morning()
		await _wait(0.2)
		check(GameState.today["caught"].size() == 4, "오늘 잡은 것 기록")
		_unmount(ocean)

	# 저녁 준비
	var board = await _mount("res://scenes/ui/menu_board.tscn", 0.3)
	if board:
		check(board.rows.size() >= 1, "메뉴판 행 생성")
		_unmount(board)
	GameState.today_menu = [{ "recipe": "rcp_001", "special": true }, { "recipe": "rcp_003", "special": false }]

	# 밤 영업: 손님 둘 → 조리 → 서빙 → 식사 → 계산
	var rest = await _mount("res://scenes/restaurant/restaurant.tscn", 0.3)
	if rest:
		rest._try_spawn()
		rest._try_spawn()
		await _wait(8.0)
		check(rest.tickets.size() >= 1, "손님이 자리에 앉아 주문함")
		if rest.tickets.size() >= 1:
			var t = rest.tickets[0]
			rest._on_cook(int(t["id"]))
			await _wait(0.5)
			check(rest.hud.cook_overlay.is_active(), "조리 창 열림")
			rest.hud.cook_overlay.abort()
			rest._on_cook_done({ "burnt": false, "judgments": ["perfect", "good"] })
			await _wait(0.2)
			rest._on_serve(int(t["id"]))
			await _wait(7.0)
			check(int(rest.stats["served"]) == 1, "서빙 1명")
			check(int(rest.stats["sales"]) > 0, "매출 발생")
		rest._end_service()
		await _wait(0.2)
		_unmount(rest)

	# 탄 요리 대처 + 화재 + 서비스 반찬 (새 식당)
	GameState.icebox = []
	for fid in ["fish_001", "fish_001", "fish_001", "fish_003", "fish_003"]:
		GameState.add_fish(fid)
	GameState.today_menu = [{ "recipe": "rcp_001", "special": false }, { "recipe": "rcp_003", "special": false }]
	var rest2 = await _mount("res://scenes/restaurant/restaurant.tscn", 0.3)
	if rest2:
		rest2._try_spawn()
		await _wait(8.0)          # 문에서 1번 테이블까지 약 6.3초
		if rest2.tickets.size() >= 1:
			var t2 = rest2.tickets[0]
			var id2 := int(t2["id"])
			rest2._on_side_dish(id2)
			check(int(rest2.stats["side_dishes"]) == 1, "서비스 반찬")
			rest2._on_cook(id2)
			await _wait(0.2)
			rest2.hud.cook_overlay.abort()
			rest2._on_cook_done({ "burnt": true, "rescue": true, "fire": false, "judgments": [] })
			await _wait(0.2)
			check(rest2.hud.cook_overlay.is_active(), "탄 요리 대처 메뉴 열림")
			var cat_before: int = GameState.cat_fed
			rest2.hud.cook_overlay._on_choice("cat")
			await _wait(0.2)
			check(GameState.cat_fed == cat_before + 1, "길고양이에게 주기")
			check(rest2.cooking_ticket == null and t2["state"] == "waiting", "주문이 다시 대기 상태")
			rest2._on_fire()
			check(rest2._cook_block(t2) != "", "불난 뒤 화구 잠김")
			# 단골: 순자 할머니에게 세 번 아주 만족 → 해물탕 비법
			var fake = preload("res://scenes/restaurant/customer.gd").new()
			fake.npc_id = "npc_grandma"
			fake.recipe_id = "rcp_001"
			for n in 3:
				rest2._npc_after_meal(fake, 5.0)
			check(GameState.unlocked_recipes.has("rcp_005"), "단골 보상으로 해물탕 해금")
			check(bool(GameState.npc("npc_grandma")["rewarded"]), "보상은 한 번")
			fake.free()
		else:
			check(false, "두 번째 식당 손님 주문")
		rest2._end_service()
		await _wait(0.2)
		_unmount(rest2)

	# 새 미니게임 단독
	var cook: Dictionary = DataDB.cooking
	var results := []
	var fry = preload("res://scenes/restaurant/fry_game.gd").new()
	fry.setup({ "sec": 0.3 }, cook["fry"])
	fry.finished.connect(func(r): results.append(["fry", r]))
	add_child(fry)
	var slice = preload("res://scenes/restaurant/slice_game.gd").new()
	slice.setup({ "mode": "gauge", "count": 2 }, cook["slice"], 1.0, cook["summary"])
	slice.finished.connect(func(r): results.append(["slice", r]))
	add_child(slice)
	var rhythm = preload("res://scenes/restaurant/slice_game.gd").new()
	rhythm.setup({ "mode": "rhythm", "count": 2 }, cook["slice"], 1.0, cook["summary"])
	rhythm.finished.connect(func(r): results.append(["rhythm", r]))
	add_child(rhythm)
	var order = preload("res://scenes/restaurant/boil_game.gd").new()
	order.setup(cook["recipes"]["rcp_005"][1], cook["boil"])
	order.finished.connect(func(r): results.append(["order", r]))
	add_child(order)
	var reduce = preload("res://scenes/restaurant/boil_game.gd").new()
	reduce.setup(cook["recipes"]["rcp_008"][1], cook["boil"])
	reduce.finished.connect(func(r): results.append(["reduce", r]))
	add_child(reduce)
	var plate = preload("res://scenes/restaurant/plate_game.gd").new()
	plate.setup({ "items": 2 }, cook["plate"])
	plate.finished.connect(func(r): results.append(["plate", r]))
	add_child(plate)
	fry.temp = 0.55              # 초록 구간에서 시작
	await _wait(0.3)
	slice._press()
	slice._press()
	for ing in cook["recipes"]["rcp_005"][1]["order"]:
		var dummy := Button.new()
		order._on_ingredient(ing, dummy)
		dummy.free()
	reduce._turn_off()
	plate.placed = [plate.targets[0], plate.targets[1]]
	plate._finish()
	await _wait(3.0)
	var kinds := {}
	for r in results:
		kinds[r[0]] = r[1]
	check(kinds.get("slice") in ["perfect", "good", "bad"], "썰기(게이지) 판정")
	check(kinds.get("rhythm") is String, "썰기(박자) 놓치면 끝남")
	check(kinds.get("order") == "perfect", "끓이기 순서 정확 -> Perfect")
	check(kinds.get("reduce") == "bad", "바로 불 끄면 Bad")
	check(kinds.get("plate") == "perfect", "정확히 놓으면 Perfect")
	check(kinds.has("fry"), "튀기기 끝남")
	for g in [fry, slice, rhythm, order, reduce, plate]:
		g.queue_free()

	# 조리 미니게임 단독
	var grill = preload("res://scenes/restaurant/grill_game.gd").new()
	grill.setup({ "sides": [1.0, 1.0] }, DataDB.cooking["grill"], 0, 10.0)
	var grill_result := []
	grill.finished.connect(func(r): grill_result.append(r))
	add_child(grill)
	await _wait(0.25)
	grill._flip()
	await _wait(0.25)
	grill._flip()
	check(grill_result.size() == 1 and typeof(grill_result[0]) == TYPE_ARRAY, "굽기 2면 판정")
	grill.queue_free()

	var prep = preload("res://scenes/restaurant/prep_game.gd").new()
	prep.setup(DataDB.cooking["prep"])
	add_child(prep)
	await _wait(0.1)
	prep.queue_free()

	# 정산 → 다음 날 + 저장
	var day_before: int = GameState.day
	GameState.money = 5000
	var settle = await _mount("res://scenes/ui/settlement.tscn", 0.3)
	if settle:
		check(GameState.day == day_before + 1, "다음 날로 넘어감")
		settle._buy("bag")
		check(int(GameState.upgrade_levels.get("bag", 0)) == 1, "상점에서 가방 구매")
		await _wait(0.2)
		_unmount(settle)
	check(GameState.has_save(), "저장 파일 생성")
	var money: int = GameState.money
	GameState.money = -1
	check(GameState.load_game() and GameState.money == money, "불러오기")

	# 30일 차 요리 대회
	GameState.day = 30
	GameState.contest_done = false
	GameState.unlocked_recipes = ["rcp_001", "rcp_002", "rcp_003"]
	GameState.icebox = []
	GameState.add_fish("fish_001")
	check(GameState.is_contest_day(), "30일 차는 대회 날")
	var contest = await _mount("res://scenes/ui/contest.tscn", 0.3)
	if contest:
		contest.choose("rcp_001")
		await _wait(0.2)
		check(contest.overlay.is_active(), "대회 요리 조리 시작")
		contest.overlay.abort()
		contest._on_cook_done({ "burnt": false, "judgments": ["perfect", "perfect"], "slow_steps": 0, "rescued": false })
		await _wait(0.2)
		check(GameState.contest_done and int(contest.result.get("rank", 0)) >= 1, "대회 순위 %d위, %.0f점" % [int(contest.result.get("rank", 0)), float(contest.result.get("total", 0))])
		contest._advance_and_save()
		check(GameState.day == 31 and not GameState.is_contest_day(), "대회 뒤 자유 플레이 31일 차")
		_unmount(contest)

	# 파산: 3일 연속 상환 실패
	GameState.money = 0
	GameState.missed_streak = 2
	var day_b: int = GameState.day
	var broke = await _mount("res://scenes/ui/settlement.tscn", 0.3)
	if broke:
		check(broke.game_over and GameState.day == day_b, "3일 연속 미상환 → 파산, 날짜 안 넘어감")
		_unmount(broke)

	# 일시정지·설정 메뉴
	Overlay.paused_allowed = true
	Overlay.toggle_pause()
	check(get_tree().paused, "Esc 일시정지")
	Overlay.toggle_pause()
	check(not get_tree().paused, "일시정지 해제")
	Overlay.paused_allowed = false
	await _wait(4.0)
	check(Sfx.streams.has("bgm_night") and Sfx.streams.has("bgm_day"), "배경음 나눠서 합성 완료")

	await _wait(0.3)          # queue_free된 노드가 정리되도록
	print("[smoke] 끝 — 실패 %d건" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)


func check(cond: bool, name: String) -> void:
	if cond:
		print("[smoke] ok: " + name)
	else:
		_failed += 1
		printerr("[smoke] FAIL: " + name)


func _mount(path: String, settle_sec: float):
	var packed = load(path)
	if packed == null:
		check(false, "씬 로드: " + path)
		return null
	var node = packed.instantiate()
	get_tree().root.add_child(node)
	await _wait(settle_sec)
	check(true, "씬 실행: " + path)
	return node


func _unmount(node) -> void:
	if node != null and is_instance_valid(node):
		node.queue_free()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout
