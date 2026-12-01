extends Node
## 스모크 테스트: 실제 엔진에서 모든 씬을 띄우고 하루 사이클을 한 바퀴 돌린다.
## 실행: godot --headless --path . res://tests/smoke.tscn
## 씬 전환(change_scene) 대신 루트에 직접 붙였다 떼서, 이 노드가 끝까지 살아 있게 한다.

var _failed := 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	print("[smoke] 시작")
	DayCycle.active = true
	GameState.reset()

	# 시작 화면
	var main = await _mount("res://scenes/main.tscn", 0.3)
	_unmount(main)

	# 아침 잠수: 물고기를 잡아 보트에 보관한 것처럼
	var ocean = await _mount("res://scenes/ocean/ocean.tscn", 1.0)
	if ocean:
		check(ocean.fishes.size() > 0, "물고기가 생성됨")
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
		await _wait(6.0)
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
	var settle = await _mount("res://scenes/ui/settlement.tscn", 0.3)
	if settle:
		check(GameState.day == day_before + 1, "다음 날로 넘어감")
		_unmount(settle)
	check(GameState.has_save(), "저장 파일 생성")
	var money: int = GameState.money
	GameState.money = -1
	check(GameState.load_game() and GameState.money == money, "불러오기")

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
