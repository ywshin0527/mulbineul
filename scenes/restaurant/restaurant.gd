extends Node3D
## 밤 영업 씬 (M2): 고정 쿼터뷰 식당.
## 손님 입장 → 주문 → 조리 미니게임 → 서빙 → 식사·계산 → 퇴장.
## 수치는 data/restaurant.json, data/cooking.json, data/customers.json.

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const Scoring = preload("res://scripts/core/scoring.gd")
const CustomerScript = preload("res://scenes/restaurant/customer.gd")
const HudScript = preload("res://scenes/ui/restaurant_hud.gd")

const DOOR := Vector3(6.5, 0, 4.2)
const OUTSIDE := Vector3(9.5, 0, 4.2)
const AISLE_X := 4.2
const TABLES := [Vector3(-3.2, 0, -0.8), Vector3(0.8, 0, -0.8), Vector3(-3.2, 0, 2.6), Vector3(0.8, 0, 2.6)]
const SEAT_OFFSET := Vector3(0, 0, 0.95)

var rcfg: Dictionary
var ccfg: Dictionary
var hud
var rng := RandomNumberGenerator.new()

var menu: Array = []             # 오늘 파는 레시피 id
var specials: Dictionary = {}    # 오늘의 특선 레시피 id -> true
var table_users: Array = []      # 테이블별 손님 (없으면 null)
var customers: Array = []
var tickets: Array = []          # 주문표
var _next_ticket := 1
var cooking_ticket = null

var elapsed := 0.0
var spawn_t := 0.0
var service_over := false
var _out_of_stock_warned := false

var stats := {
	"served": 0, "angry": 0, "burnt": 0, "sales": 0, "tips": 0,
	"sat": [], "sat_w": [],
}


func _ready() -> void:
	rng.randomize()
	rcfg = DataDB.restaurant
	ccfg = DataDB.cooking
	var cooking_recipes: Dictionary = ccfg.get("recipes", {})
	if DayCycle.active:
		# 저녁 준비에서 고른 메뉴판
		for item in GameState.today_menu:
			if cooking_recipes.has(item["recipe"]):
				menu.append(item["recipe"])
				if item.get("special", false):
					specials[item["recipe"]] = true
	else:
		# 단독 테스트: 해금된 레시피 전부
		for rid in GameState.unlocked_recipes:
			if cooking_recipes.has(rid):
				menu.append(rid)
	for i in TABLES.size():
		table_users.append(null)

	var debug_stock := GameState.icebox.is_empty() and not DayCycle.active
	if debug_stock:
		var stock: Dictionary = rcfg.get("test_stock", {})
		for fid in stock:
			for n in int(stock[fid]):
				GameState.add_fish(fid)

	_build_world()
	hud = HudScript.new()
	add_child(hud)
	hud.setup()
	hud.cook_requested.connect(_on_cook)
	hud.serve_requested.connect(_on_serve)
	hud.restart_requested.connect(_on_results_primary)
	hud.menu_requested.connect(func(): DayCycle.quit_to_menu())
	hud.cook_overlay.done.connect(_on_cook_done)
	GameState.inventory_changed.connect(_refresh_stock)

	spawn_t = float(rcfg["first_spawn_sec"])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_stock()
	_refresh_tickets()
	if debug_stock:
		hud.show_message("아이스박스가 비어 있어 테스트용 재료를 채웠어요", 5.0)
	elif menu.is_empty():
		hud.show_message("메뉴판이 비어 있어 손님을 받을 수 없어요…", 5.0)
	else:
		hud.show_message("Day %d · 18:00 — 영업 시작!" % GameState.day, 3.0)


func _process(delta: float) -> void:
	if service_over:
		return
	elapsed += delta
	var progress := elapsed / float(rcfg["service_real_sec"])

	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = rng.randf_range(float(rcfg["spawn_interval_min"]), float(rcfg["spawn_interval_max"]))
		if progress < float(rcfg["last_call_progress"]):
			_try_spawn()

	hud.update_ticket_bars(tickets)
	var clock := _clock_text(progress)
	hud.update_top(clock, GameState.money, stats["sales"] + stats["tips"], stats["served"])

	if progress >= 1.0:
		_end_service()


# --- 손님 -----------------------------------------------------------------

func _try_spawn() -> void:
	var table := table_users.find(null)
	if table == -1:
		return
	var recipe_id := _choose_recipe()
	if recipe_id == "":
		if not _out_of_stock_warned:
			hud.show_message("재료가 다 떨어져서 더 이상 손님을 받을 수 없어요", 4.0)
			_out_of_stock_warned = true
		return

	var type_id := KitchenRules.pick_weighted(rcfg["customer_weights"], rng.randf())
	var cdata: Dictionary = DataDB.customers[type_id]
	var interior := int(GameState.upgrade_levels.get("interior", 0))
	var patience_pct := float(DataDB.upgrades["interior"]["effect"]["patience_pct_per_level"])
	var patience := float(cdata["patience_sec"]) * (1.0 + interior * patience_pct / 100.0)
	var color := Color(String(rcfg["customer_colors"].get(type_id, "#ffffff")))

	var seat: Vector3 = TABLES[table] + SEAT_OFFSET
	var path := [Vector3(AISLE_X, 0, DOOR.z), Vector3(AISLE_X, 0, seat.z), seat]
	var exit_path := [Vector3(AISLE_X, 0, seat.z), Vector3(AISLE_X, 0, DOOR.z), DOOR, OUTSIDE]

	var c = CustomerScript.new()
	c.setup(type_id, cdata, color, path, exit_path, patience, float(rcfg["walk_speed"]), float(rcfg["eat_sec"]))
	c.recipe_id = recipe_id
	c.table_index = table
	c.position = DOOR
	add_child(c)
	c.arrived.connect(_on_arrived)
	c.angry.connect(_on_angry)
	c.finished_eating.connect(_on_finished_eating)
	c.left.connect(func(cust): customers.erase(cust))
	table_users[table] = c
	customers.append(c)


## 재고로 만들 수 있고, 이미 들어온 다른 손님 몫을 빼도 남는 메뉴 중 하나
func _choose_recipe() -> String:
	var candidates: Array = []
	for rid in menu:
		var avail := KitchenRules.portions_available(DataDB.recipes[rid], GameState.icebox, DataDB.fish)
		if avail - _pending_orders(rid) > 0:
			candidates.append(rid)
	if candidates.is_empty():
		return ""
	return candidates[rng.randi() % candidates.size()]


## 아직 요리하지 않은 주문 수 (걸어오는 손님 포함)
func _pending_orders(recipe_id: String) -> int:
	var n := 0
	for c in customers:
		if c.recipe_id == recipe_id and not c.cooked and c.state in ["walking_in", "waiting"]:
			n += 1
	return n


func _on_arrived(c) -> void:
	var recipe: Dictionary = DataDB.recipes[c.recipe_id]
	tickets.append({
		"id": _next_ticket, "customer": c, "table": c.table_index,
		"customer_name": c.data.get("name", ""), "recipe": c.recipe_id,
		"recipe_name": recipe["name"], "state": "waiting",
		"stars": 0, "quality": 0.0, "freshness": 100.0,
	})
	_next_ticket += 1
	c.start_waiting(recipe["name"])
	_refresh_tickets()


func _on_angry(c) -> void:
	stats["angry"] += 1
	stats["sat"].append(0.0)
	stats["sat_w"].append(float(c.data.get("review_weight", 1)))
	_free_table(c)
	var t = _ticket_for(c)
	if t != null:
		if t["state"] == "cooking":
			t["customer"] = null       # 요리는 끝까지 하지만 받을 손님이 없다
		else:
			tickets.erase(t)
	hud.show_message("%s 손님이 기다리다 화가 나서 떠났어요" % c.data.get("name", ""), 3.0)
	_refresh_tickets()


func _on_finished_eating(c) -> void:
	var recipe: Dictionary = DataDB.recipes[c.recipe_id]
	var price := KitchenRules.payment(_menu_price(c.recipe_id), float(c.data.get("pay_mult", 1.0)))
	var tip_cfg: Dictionary = rcfg["tip"]
	var tip := KitchenRules.tip(price, c.served_stars, c.served_patience_ratio,
		int(tip_cfg["min_stars"]), float(tip_cfg["min_patience_ratio"]), float(tip_cfg["ratio"]))
	GameState.add_money(price + tip)
	stats["sales"] += price
	stats["tips"] += tip
	stats["sat"].append(KitchenRules.satisfaction(c.served_quality, c.served_patience_ratio))
	stats["sat_w"].append(float(c.data.get("review_weight", 1)))
	_free_table(c)
	if tip > 0:
		hud.show_message("+%dG  (팁 +%dG)" % [price, tip], 2.5)
	else:
		hud.show_message("+%dG" % price, 2.0)


func _menu_price(recipe_id: String) -> int:
	return Scoring.menu_price(int(DataDB.recipes[recipe_id]["base_price"]), specials.has(recipe_id))


func _free_table(c) -> void:
	if c.table_index >= 0 and table_users[c.table_index] == c:
		table_users[c.table_index] = null


# --- 주문·조리·서빙 ---------------------------------------------------------

func _on_cook(ticket_id: int) -> void:
	if cooking_ticket != null or service_over:
		return
	var t = _ticket_by_id(ticket_id)
	if t == null or t["state"] != "waiting":
		return
	var recipe: Dictionary = DataDB.recipes[t["recipe"]]
	var res := KitchenRules.take_ingredients(recipe, GameState.icebox, DataDB.fish)
	if not res["ok"]:
		hud.show_message("재료가 부족해요", 2.0)
		return
	GameState.icebox = res["icebox"]
	GameState.inventory_changed.emit()
	t["state"] = "cooking"
	t["freshness"] = res["freshness"]
	if t["customer"] != null:
		t["customer"].cooked = true
	cooking_ticket = t
	var stove := int(GameState.upgrade_levels.get("stove", 0))
	var stove_pct := float(DataDB.upgrades["stove"]["effect"]["green_zone_pct_per_level"])
	hud.cook_overlay.start(recipe["name"], ccfg["recipes"][t["recipe"]], ccfg, stove, stove_pct)
	_refresh_tickets()


func _on_cook_done(result: Dictionary) -> void:
	var t = cooking_ticket
	cooking_ticket = null
	if t == null:
		return
	var c = t["customer"]
	if result["burnt"]:
		stats["burnt"] += 1
		if c != null and is_instance_valid(c):
			t["state"] = "waiting"
			c.cooked = false
			hud.show_message("앗, 탔어요! 재료를 버렸어요 — 재고가 있으면 다시 만들 수 있어요", 3.5)
		else:
			tickets.erase(t)
		_refresh_tickets()
		return
	var stars := Scoring.judgments_to_stars(result["judgments"])
	var quality := Scoring.final_quality(stars, float(t["freshness"]))
	if c == null or not is_instance_valid(c):
		tickets.erase(t)
		hud.show_message("손님이 떠나서 요리가 남았어요…", 2.5)
		_refresh_tickets()
		return
	t["state"] = "ready"
	t["stars"] = stars
	t["quality"] = quality
	hud.show_message("%s 완성! %d성 — [서빙]을 눌러 주세요" % [t["recipe_name"], stars], 2.5)
	_refresh_tickets()


func _on_serve(ticket_id: int) -> void:
	var t = _ticket_by_id(ticket_id)
	if t == null or t["state"] != "ready":
		return
	var c = t["customer"]
	tickets.erase(t)
	if c != null and is_instance_valid(c) and c.state == "waiting":
		c.serve(int(t["stars"]), float(t["quality"]))
		stats["served"] += 1
	_refresh_tickets()


func _ticket_by_id(id: int):
	for t in tickets:
		if int(t["id"]) == id:
			return t
	return null


func _ticket_for(c):
	for t in tickets:
		if t["customer"] == c:
			return t
	return null


func _can_cook(t) -> bool:
	return KitchenRules.portions_available(DataDB.recipes[t["recipe"]], GameState.icebox, DataDB.fish) > 0


func _refresh_tickets() -> void:
	# 버튼의 pressed 처리 도중 그 버튼을 지우지 않도록 다음 프레임에 다시 그린다
	hud.call_deferred("refresh_tickets", tickets, cooking_ticket != null, _can_cook)


func _refresh_stock() -> void:
	var lines := PackedStringArray(["아이스박스"])
	var counts := KitchenRules.usable_counts(GameState.icebox)
	if counts.is_empty():
		lines.append("  (비어 있음)")
	for fid in counts:
		lines.append("  %s × %d" % [DataDB.get_fish(fid).get("name", fid), counts[fid]])
	lines.append("")
	lines.append("오늘의 메뉴")
	for rid in menu:
		var r: Dictionary = DataDB.recipes[rid]
		var n := KitchenRules.portions_available(r, GameState.icebox, DataDB.fish)
		var mark := " [특선]" if specials.has(rid) else ""
		lines.append("  %s%s  %dG  · %d인분" % [r["name"], mark, _menu_price(rid), n])
	hud.update_stock(lines)
	if hud != null and tickets.size() > 0:
		_refresh_tickets()


# --- 영업 종료 ---------------------------------------------------------------

func _end_service() -> void:
	service_over = true
	cooking_ticket = null
	for c in customers:
		if is_instance_valid(c):
			c.leave_quietly()
	tickets.clear()
	_refresh_tickets()

	# 오늘 기록을 정산으로 넘긴다
	for key in ["served", "angry", "burnt", "sales", "tips"]:
		GameState.today[key] = stats[key]
	GameState.today["sat"] = stats["sat"]
	GameState.today["sat_w"] = stats["sat_w"]

	var avg := KitchenRules.weighted_average(stats["sat"], stats["sat_w"])
	var lines := PackedStringArray([
		"서빙한 손님  %d명" % stats["served"],
		"화나서 떠난 손님  %d명" % stats["angry"],
		"탄 요리  %d개" % stats["burnt"],
		"",
		"매출  %dG   ·   팁  %dG" % [stats["sales"], stats["tips"]],
		"합계  %dG   (소지금 %dG)" % [stats["sales"] + stats["tips"], GameState.money],
		"",
		"평균 만족도  %.1f / 5" % avg if not stats["sat"].is_empty() else "평균 만족도  -",
		"",
	])
	if DayCycle.active:
		hud.show_results("24:00 — 영업 끝", lines, "정산하기", "처음 화면 (오늘 진행 취소)")
	else:
		hud.show_results("24:00 — 영업 끝", lines)


func _on_results_primary() -> void:
	if DayCycle.active:
		DayCycle.go("settlement")
	else:
		get_tree().reload_current_scene()


func _clock_text(progress: float) -> String:
	var m := int(lerpf(float(rcfg["clock_start_min"]), float(rcfg["clock_end_min"]), clampf(progress, 0.0, 1.0)))
	return "%02d:%02d" % [m / 60, m % 60]


# --- 월드 -----------------------------------------------------------------

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("141a2e")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffcf99")
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-55, -35, 0)
	moon.light_color = Color("9fb4ff")
	moon.light_energy = 0.35
	add_child(moon)
	for p in [Vector3(-3.2, 3.2, 0.9), Vector3(0.8, 3.2, 0.9), Vector3(-3.5, 3.0, -3.8)]:
		var lamp := OmniLight3D.new()
		lamp.position = p
		lamp.light_color = Color("ffb36b")
		lamp.light_energy = 1.6
		lamp.omni_range = 7.0
		lamp.shadow_enabled = true
		add_child(lamp)
		_box(p + Vector3(0, 0.25, 0), Vector3(0.3, 0.2, 0.3), Color("ffe1a8"))

	# 바닥·벽
	_box(Vector3(0, -0.05, 0), Vector3(14, 0.1, 10.4), Color("9c6b43"))
	_box(Vector3(0, 1.6, -5.25), Vector3(14, 3.2, 0.2), Color("e8d5b5"))
	_box(Vector3(-7.05, 1.6, 0), Vector3(0.2, 3.2, 10.4), Color("dcc7a5"))
	_box(Vector3(1.5, 1.9, -5.12), Vector3(2.4, 1.2, 0.05), Color("24345c"))  # 밤바다 창문

	# 주방: 조리대 + 화구 + 아이스박스
	_box(Vector3(-3.5, 0.5, -4.3), Vector3(6.4, 1.0, 1.4), Color("6e4b2e"))
	_box(Vector3(-5.2, 1.05, -4.3), Vector3(1.2, 0.1, 0.9), Color("2b2b2b"))
	_box(Vector3(-5.2, 1.11, -4.3), Vector3(0.5, 0.02, 0.5), Color("ff5a1f"))
	_box(Vector3(-1.2, 0.5, -4.3), Vector3(1.2, 1.0, 1.0), Color("8fd3e8"))

	# 테이블과 의자
	for tpos in TABLES:
		_box(tpos + Vector3(0, 0.75, 0), Vector3(1.4, 0.08, 1.0), Color("c08a5b"))
		_box(tpos + Vector3(0, 0.37, 0), Vector3(0.15, 0.74, 0.15), Color("7a5232"))
		_box(tpos + SEAT_OFFSET + Vector3(0, 0.25, 0.15), Vector3(0.5, 0.5, 0.5), Color("7a5232"))

	# 입구 매트
	_box(DOOR + Vector3(-0.5, 0.01, 0), Vector3(1.4, 0.02, 1.0), Color("a33b3b"))

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 14.0
	add_child(cam)
	cam.look_at_from_position(Vector3(9, 11, 11), Vector3(-0.5, 0, 0.3), Vector3.UP)
	cam.current = true


func _box(pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = m
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi
