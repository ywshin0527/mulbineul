extends Node3D
## 밤 영업 씬 (M2): 고정 쿼터뷰 식당.
## 손님 입장 → 주문 → 조리 미니게임 → 서빙 → 식사·계산 → 퇴장.
## 수치는 data/restaurant.json, data/cooking.json, data/customers.json.

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const Scoring = preload("res://scripts/core/scoring.gd")
const CustomerScript = preload("res://scenes/restaurant/customer.gd")
const HudScript = preload("res://scenes/ui/restaurant_hud.gd")
const NpcRules = preload("res://scripts/core/npc_rules.gd")

const DOOR := Vector3(6.5, 0, 4.2)
const OUTSIDE := Vector3(9.5, 0, 4.2)
const AISLE_X := 4.2
const TABLES := [Vector3(-3.2, 0, -0.8), Vector3(0.8, 0, -0.8), Vector3(-3.2, 0, 2.6), Vector3(0.8, 0, 2.6),
	Vector3(-5.7, 0, 0.9), Vector3(-5.7, 0, 3.6)]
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
var stove_lock := 0.0            # 불이 난 뒤 화구를 못 쓰는 남은 시간
var _lock_refresh := 0.0
var table_count := 4
var _cam: Camera3D
var _steam: CPUParticles3D

var stats := {
	"served": 0, "angry": 0, "burnt": 0, "sales": 0, "tips": 0,
	"sat": [], "sat_w": [], "fires": 0, "side_dishes": 0, "cat_fed": 0,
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
		# 단독 테스트: 조리 데이터가 있는 레시피 전부
		for rid in cooking_recipes:
			menu.append(rid)
	table_count = mini(TABLES.size(), int(rcfg["base_tables"]) + int(GameState.upgrade_levels.get("table", 0)))
	for i in table_count:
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
	hud.side_dish_requested.connect(_on_side_dish)
	hud.cook_overlay.done.connect(_on_cook_done)
	hud.cook_overlay.burnt_choice.connect(_on_burnt_choice)
	hud.cook_overlay.fire_started.connect(_on_fire)
	GameState.inventory_changed.connect(_refresh_stock)

	spawn_t = float(rcfg["first_spawn_sec"])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_stock()
	_refresh_tickets()
	Sfx.stop("amb")
	Sfx.stop("heart")
	Sfx.loop("bgm", "bgm_night", -14.0)
	Overlay.paused_allowed = true
	if DayCycle.active and Settings.first_time("tut_night"):
		Overlay.call_deferred("show_card", "첫 영업", "손님이 자리에 앉으면 오른쪽 주문표에 주문이 떠요.\n\n[조리] → 미니게임 → 완성되면 [서빙]!\n손님 머리 위 ■ 막대는 인내심이에요. 다 떨어지면 화내며 떠나요.\n급하면 [반찬]으로 시간을 벌 수 있어요 (하루 3번).\n\n굽기: 1/2/3 불 세기, Space 뒤집기 · Esc: 일시정지")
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

	var sizzling: bool = cooking_ticket != null and hud.cook_overlay.is_active() \
		and KitchenRules.needs_fire(ccfg["recipes"].get(cooking_ticket["recipe"], []))
	if sizzling:
		Sfx.loop("sizzle", "sizzle", -16.0)
	else:
		Sfx.stop("sizzle")
	if _steam != null:
		_steam.emitting = sizzling
	if stove_lock > 0.0:
		stove_lock -= delta
		_lock_refresh -= delta
		if _lock_refresh <= 0.0 or stove_lock <= 0.0:
			_lock_refresh = 1.0
			_refresh_tickets()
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
	var base_patience := float(cdata["patience_sec"])
	var color := Color(String(rcfg["customer_colors"].get(type_id, "#ffffff")))
	# 단골 NPC 방문
	var npc_id := ""
	if rng.randf() < float(DataDB.npc_cfg.get("visit_chance", 0.0)):
		npc_id = NpcRules.pick_regular(DataDB.npc_cfg.get("npcs", []), GameState.today["regulars"], rng.randf())
	if npc_id != "":
		var npc: Dictionary = DataDB.npcs[npc_id]
		type_id = "regular"
		cdata = DataDB.customers["regular"].duplicate()
		cdata["name"] = npc["name"]
		base_patience = float(npc["patience_sec"])
		color = Color(String(npc["color"]))
		GameState.today["regulars"].append(npc_id)
		var fav := String(npc["favorite"])
		if menu.has(fav) and KitchenRules.portions_available(DataDB.recipes[fav], GameState.icebox, DataDB.fish) - _pending_orders(fav) > 0:
			recipe_id = fav
	var interior := int(GameState.upgrade_levels.get("interior", 0))
	var patience_pct := float(DataDB.upgrades["interior"]["effect"]["patience_pct_per_level"])
	var patience := base_patience * (1.0 + interior * patience_pct / 100.0)

	var seat: Vector3 = TABLES[table] + SEAT_OFFSET
	var path := [Vector3(AISLE_X, 0, DOOR.z), Vector3(AISLE_X, 0, seat.z), seat]
	var exit_path := [Vector3(AISLE_X, 0, seat.z), Vector3(AISLE_X, 0, DOOR.z), DOOR, OUTSIDE]

	var c = CustomerScript.new()
	c.setup(type_id, cdata, color, path, exit_path, patience, float(rcfg["walk_speed"]), float(rcfg["eat_sec"]))
	c.recipe_id = recipe_id
	c.npc_id = npc_id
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
	if c.npc_id != "":
		var npc: Dictionary = DataDB.npcs[c.npc_id]
		hud.show_message("%s: \"%s\"" % [npc["name"], NpcRules.pick_line(npc, "arrive", rng.randf())], 4.0)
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
	Sfx.play("angry")
	_popup_at(c, "화났어요!", Color("ff6b5b"))
	if c.npc_id != "":
		_npc_after_meal(c, 0.0)
	else:
		hud.show_message("%s 손님이 기다리다 화가 나서 떠났어요" % c.data.get("name", ""), 3.0)
	_refresh_tickets()


func _on_finished_eating(c) -> void:
	var recipe: Dictionary = DataDB.recipes[c.recipe_id]
	var price := roundi(KitchenRules.payment(_menu_price(c.recipe_id), float(c.data.get("pay_mult", 1.0))) * c.price_mult)
	var tip_cfg: Dictionary = rcfg["tip"]
	var tip := KitchenRules.tip(price, c.served_stars, c.served_patience_ratio,
		int(tip_cfg["min_stars"]), float(tip_cfg["min_patience_ratio"]), float(tip_cfg["ratio"]))
	GameState.add_money(price + tip)
	stats["sales"] += price
	stats["tips"] += tip
	var sat := maxf(0.0, KitchenRules.satisfaction(c.served_quality, c.served_patience_ratio) - c.sat_penalty)
	stats["sat"].append(sat)
	stats["sat_w"].append(float(c.data.get("review_weight", 1)))
	_free_table(c)
	Sfx.play("coin")
	_popup_at(c, "+%dG" % (price + tip), Color("ffe08a"))
	if c.npc_id != "":
		_npc_after_meal(c, sat)
	elif tip > 0:
		hud.show_message("+%dG  (팁 +%dG)" % [price, tip], 2.5)
	else:
		hud.show_message("+%dG" % price, 2.0)


## 단골: 대사, 호감도 변화, 보상
func _npc_after_meal(c, sat: float) -> void:
	var npc: Dictionary = DataDB.npcs[c.npc_id]
	var gain: Dictionary = DataDB.npc_cfg.get("affinity_gain", {})
	var st := GameState.npc(c.npc_id)
	var delta := NpcRules.affinity_delta(sat, c.recipe_id == npc["favorite"] and sat > 0.0, gain)
	st["affinity"] = float(st["affinity"]) + delta
	st["visits"] = int(st["visits"]) + 1
	var line := NpcRules.pick_line(npc, NpcRules.mood(sat, gain), rng.randf())
	hud.show_message("%s: \"%s\"  (호감도 %+.1f → %.1f)" % [npc["name"], line, delta, st["affinity"]], 4.5)
	if NpcRules.reward_due(npc, st):
		st["rewarded"] = true
		_grant_npc_reward(npc)


func _grant_npc_reward(npc: Dictionary) -> void:
	var rw: Dictionary = npc["reward"]
	var result := ""
	match String(rw.get("type", "")):
		"recipe":
			var rid := String(rw["recipe"])
			if not GameState.unlocked_recipes.has(rid):
				GameState.unlocked_recipes.append(rid)
			result = "새 레시피: %s" % DataDB.recipes[rid]["name"]
		"upgrade":
			var uid := String(rw["upgrade"])
			if int(GameState.upgrade_levels.get(uid, 0)) <= 0:
				GameState.upgrade_levels[uid] = 1
				result = "선물: %s" % DataDB.upgrades[uid]["name"]
			else:
				GameState.add_money(int(rw.get("gold", 0)))
				result = "선물: %dG" % int(rw.get("gold", 0))
		"reputation":
			GameState.set_reputation(GameState.reputation + float(rw.get("amount", 0.0)))
			result = "평판 +%.1f" % float(rw.get("amount", 0.0))
	Sfx.play("perfect", -2.0)
	hud.show_message("%s: \"%s\"  — %s!" % [npc["name"], rw.get("text", ""), result], 7.0)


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
	if t == null or t["state"] != "waiting" or _cook_block(t) != "":
		return
	if not _take_for(t):
		hud.show_message("재료가 부족해요", 2.0)
		return
	cooking_ticket = t
	_start_overlay(t)
	_refresh_tickets()


## 재료를 꺼내 주문에 연결한다
func _take_for(t) -> bool:
	var recipe: Dictionary = DataDB.recipes[t["recipe"]]
	var res := KitchenRules.take_ingredients(recipe, GameState.icebox, DataDB.fish)
	if not res["ok"]:
		return false
	GameState.icebox = res["icebox"]
	GameState.inventory_changed.emit()
	t["state"] = "cooking"
	t["freshness"] = res["freshness"]
	if t["customer"] != null and is_instance_valid(t["customer"]):
		t["customer"].cooked = true
	return true


func _start_overlay(t) -> void:
	var slow: Dictionary = ccfg.get("slow_penalty", {}).get(t["recipe"], {})
	var ctx := KitchenRules.cook_context(GameState.upgrade_levels, DataDB.upgrades, slow)
	hud.cook_overlay.start(DataDB.recipes[t["recipe"]]["name"], ccfg["recipes"][t["recipe"]], ccfg, ctx)


func _on_cook_done(result: Dictionary) -> void:
	var t = cooking_ticket
	if t == null:
		return
	var c = t["customer"]
	var alive: bool = c != null and is_instance_valid(c)
	if result["burnt"]:
		if not result.get("rescue_failed", false):
			stats["burnt"] += 1
		var others := _swap_candidates(t)
		hud.cook_overlay.show_burnt_menu({
			"rescue": result.get("rescue", false),
			"remake": alive and KitchenRules.portions_available(DataDB.recipes[t["recipe"]], GameState.icebox, DataDB.fish) > 0,
			"swap": alive and not others.is_empty(),
		})
		return
	cooking_ticket = null
	var stars := Scoring.judgments_to_stars(result["judgments"])
	var freshness := maxf(0.0, float(t["freshness"]) - _slow_freshness(t, int(result.get("slow_steps", 0))))
	var price_mult := 1.0
	if result.get("rescued", false):
		var capped := Scoring.rescue_burnt(stars, 100)
		stars = int(capped[0])
		price_mult = float(capped[1]) / 100.0
	var quality := Scoring.final_quality(stars, freshness)
	if not alive:
		tickets.erase(t)
		hud.show_message("손님이 떠나서 요리가 남았어요…", 2.5)
		_refresh_tickets()
		return
	t["state"] = "ready"
	t["stars"] = stars
	t["quality"] = quality
	t["price_mult"] = price_mult
	Sfx.play("perfect" if stars >= 4 else ("good" if stars >= 2 else "bad"))
	var note := " (살린 요리: 가격 -30%)" if result.get("rescued", false) else ""
	hud.show_message("%s 완성! %d성%s — [서빙]을 눌러 주세요" % [t["recipe_name"], stars, note], 2.5)
	_refresh_tickets()


func _slow_freshness(t, slow_steps: int) -> float:
	var slow: Dictionary = ccfg.get("slow_penalty", {}).get(t["recipe"], {})
	return float(slow.get("freshness", 0.0)) * slow_steps


## 탄 요리 대처 선택
func _on_burnt_choice(action: String) -> void:
	var t = cooking_ticket
	if t == null:
		return
	var c = t["customer"]
	var alive: bool = c != null and is_instance_valid(c)
	match action:
		"rescue":
			return     # 조리 창이 살리기 미니게임을 이어서 진행
		"remake":
			if alive and _take_for(t):
				hud.show_message("다시 만들어요 — 재료 1개 더 썼어요", 2.0)
				_start_overlay(t)
				_refresh_tickets()
				return
			hud.show_message("재료가 없어서 다시 만들 수 없어요", 2.0)
		"swap":
			var others := _swap_candidates(t)
			if alive and not others.is_empty():
				var eco: Dictionary = DataDB.economy
				var rid: String = others[rng.randi() % others.size()]
				t["recipe"] = rid
				t["recipe_name"] = DataDB.recipes[rid]["name"]
				c.recipe_id = rid
				c.sat_penalty += float(eco.get("swap_satisfaction_penalty", 0.5))
				c.start_waiting(t["recipe_name"])
				c.add_patience(float(eco.get("swap_patience", 0.5)))
				hud.show_message("%s(으)로 바꿔 권했어요" % t["recipe_name"], 2.5)
		"cat":
			GameState.cat_fed += 1
			stats["cat_fed"] += 1
			var need := int(DataDB.dive["cat"]["feed_to_befriend"])
			if GameState.cat_fed == need:
				hud.show_message("길고양이가 단골이 됐어요! 가끔 아침에 희귀 물고기 위치를 알려줄 거예요", 4.0)
			else:
				hud.show_message("길고양이가 맛있게 먹었어요 (%d/%d)" % [mini(GameState.cat_fed, need), need], 2.5)
		_:
			hud.show_message("탄 요리를 버렸어요", 2.0)
	cooking_ticket = null
	if alive:
		t["state"] = "waiting"
		c.cooked = false
	else:
		tickets.erase(t)
	_refresh_tickets()


func _swap_candidates(t) -> Array:
	var out: Array = []
	for rid in menu:
		if rid != t["recipe"] and KitchenRules.portions_available(DataDB.recipes[rid], GameState.icebox, DataDB.fish) - _pending_orders(rid) > 0:
			out.append(rid)
	return out


func _on_fire() -> void:
	Sfx.play("fire", 0.0)
	stove_lock = float(ccfg["fire"]["lockout_sec"])
	_lock_refresh = 0.0
	stats["fires"] += 1
	hud.show_message("불이 났어요! 화구는 %d초 동안 쓸 수 없어요" % int(stove_lock), 3.0)


func _on_side_dish(ticket_id: int) -> void:
	var t = _ticket_by_id(ticket_id)
	if t == null or _side_left() <= 0:
		return
	var c = t["customer"]
	if c == null or not is_instance_valid(c):
		return
	c.add_patience(float(DataDB.economy.get("side_dish_patience", 0.3)))
	stats["side_dishes"] += 1
	hud.show_message("서비스 반찬을 냈어요 — %s 손님이 조금 더 기다려 줘요" % c.data.get("name", ""), 2.0)
	_refresh_tickets()


func _side_left() -> int:
	return int(DataDB.economy.get("side_dishes_per_day", 3)) - int(stats["side_dishes"])


func _on_serve(ticket_id: int) -> void:
	var t = _ticket_by_id(ticket_id)
	if t == null or t["state"] != "ready":
		return
	var c = t["customer"]
	tickets.erase(t)
	if c != null and is_instance_valid(c) and c.state == "waiting":
		c.serve(int(t["stars"]), float(t["quality"]), float(t.get("price_mult", 1.0)))
		stats["served"] += 1
	_refresh_tickets()


func _ticket_by_id(id: int) -> Variant:
	for t in tickets:
		if int(t["id"]) == id:
			return t
	return null


func _ticket_for(c) -> Variant:
	for t in tickets:
		if t["customer"] == c:
			return t
	return null


## 조리할 수 없는 이유 (빈 문자열이면 가능)
func _cook_block(t) -> String:
	if KitchenRules.portions_available(DataDB.recipes[t["recipe"]], GameState.icebox, DataDB.fish) <= 0:
		return "재료 부족"
	if stove_lock > 0.0 and KitchenRules.needs_fire(ccfg["recipes"][t["recipe"]]):
		return "화구 정리 중 %d초" % ceili(stove_lock)
	return ""


func _refresh_tickets() -> void:
	# 버튼의 pressed 처리 도중 그 버튼을 지우지 않도록 다음 프레임에 다시 그린다
	hud.call_deferred("refresh_tickets", tickets, cooking_ticket != null, _cook_block, _side_left())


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

## 손님 머리 위에 떠오르는 글자
func _popup_at(c, text: String, color: Color) -> void:
	if _cam == null or c == null or not is_instance_valid(c):
		return
	var world_pos: Vector3 = c.global_position + Vector3(0, 2.3, 0)
	if _cam.is_position_behind(world_pos):
		return
	Overlay.popup(text, _cam.unproject_position(world_pos), color, 28)


func _end_service() -> void:
	service_over = true
	Overlay.paused_allowed = false
	Sfx.stop("sizzle")
	cooking_ticket = null
	for c in customers:
		if is_instance_valid(c):
			c.leave_quietly()
	tickets.clear()
	_refresh_tickets()

	# 오늘 기록을 정산으로 넘긴다
	for key in ["served", "angry", "burnt", "sales", "tips", "fires", "side_dishes", "cat_fed"]:
		GameState.today[key] = stats[key]
	GameState.today["sat"] = stats["sat"]
	GameState.today["sat_w"] = stats["sat_w"]

	var avg := KitchenRules.weighted_average(stats["sat"], stats["sat_w"])
	var lines := PackedStringArray([
		"서빙한 손님  %d명" % stats["served"],
		"화나서 떠난 손님  %d명" % stats["angry"],
		"탄 요리  %d개 · 불 %d번 · 서비스 반찬 %d번" % [stats["burnt"], stats["fires"], stats["side_dishes"]],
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
	for i in table_count:
		var tpos: Vector3 = TABLES[i]
		_box(tpos + Vector3(0, 0.75, 0), Vector3(1.4, 0.08, 1.0), Color("c08a5b"))
		_box(tpos + Vector3(0, 0.37, 0), Vector3(0.15, 0.74, 0.15), Color("7a5232"))
		_box(tpos + SEAT_OFFSET + Vector3(0, 0.25, 0.15), Vector3(0.5, 0.5, 0.5), Color("7a5232"))

	# 입구 매트
	_box(DOOR + Vector3(-0.5, 0.01, 0), Vector3(1.4, 0.02, 1.0), Color("a33b3b"))

	_decorate()

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 14.0
	add_child(cam)
	cam.look_at_from_position(Vector3(9, 11, 11), Vector3(-0.5, 0, 0.3), Vector3.UP)
	cam.current = true
	_cam = cam


## 인테리어: 벽 장식, 창문, 조명 갓, 화분, 선반, 메뉴판, 간판, 요리사, 화구 김
func _decorate() -> void:
	# 벽 아래 나무 판자 + 몰딩
	_box(Vector3(0, 0.5, -5.12), Vector3(14, 1.0, 0.06), Color("8a5a3b"))
	_box(Vector3(-6.97, 0.5, 0), Vector3(0.06, 1.0, 10.4), Color("8a5a3b"))
	_box(Vector3(0, 1.03, -5.1), Vector3(14, 0.06, 0.1), Color("5b3a29"))
	_box(Vector3(-6.95, 1.03, 0), Vector3(0.1, 0.06, 10.4), Color("5b3a29"))
	# 창문 틀 + 달
	_box(Vector3(1.5, 1.9, -5.09), Vector3(2.6, 1.4, 0.04), Color("5b3a29"))
	_box(Vector3(1.5, 1.9, -5.07), Vector3(2.3, 1.1, 0.04), Color("24345c"))
	_box(Vector3(1.5, 1.9, -5.05), Vector3(0.06, 1.1, 0.04), Color("5b3a29"))
	var moon_mesh := SphereMesh.new()
	moon_mesh.radius = 0.16
	moon_mesh.height = 0.32
	var moon := MeshInstance3D.new()
	moon.mesh = moon_mesh
	moon.material_override = Look.mat(Color("fff4c2"), 2.0)
	moon.position = Vector3(2.1, 2.2, -5.04)
	add_child(moon)
	# 조명 갓 (테이블 위)
	for i in table_count:
		var tpos: Vector3 = TABLES[i]
		var shade := CylinderMesh.new()
		shade.top_radius = 0.12
		shade.bottom_radius = 0.38
		shade.height = 0.3
		shade.radial_segments = 10
		var lamp := MeshInstance3D.new()
		lamp.mesh = shade
		lamp.material_override = Look.mat(Color("f4a259"), 0.6)
		lamp.position = tpos + Vector3(0, 2.6, 0)
		add_child(lamp)
		_box(tpos + Vector3(0, 2.95, 0), Vector3(0.02, 0.5, 0.02), Color("3a2a20"))
	# 화분
	for p in [Vector3(-6.4, 0, 4.6), Vector3(3.3, 0, -4.6), Vector3(-6.4, 0, -1.8)]:
		var pot := CylinderMesh.new()
		pot.top_radius = 0.28
		pot.bottom_radius = 0.2
		pot.height = 0.45
		var pot_mi := MeshInstance3D.new()
		pot_mi.mesh = pot
		pot_mi.material_override = Look.mat(Color("b5651d"))
		pot_mi.position = p + Vector3(0, 0.22, 0)
		add_child(pot_mi)
		for k in 3:
			var leaf := SphereMesh.new()
			leaf.radius = 0.3
			leaf.height = 0.6
			leaf.radial_segments = 6
			leaf.rings = 3
			var leaf_mi := MeshInstance3D.new()
			leaf_mi.mesh = leaf
			leaf_mi.material_override = Look.mat(Color("4f9a4b").lerp(Color("7fb069"), k / 3.0))
			leaf_mi.position = p + Vector3(randf_range(-0.12, 0.12), 0.65 + k * 0.22, randf_range(-0.12, 0.12))
			add_child(leaf_mi)
	# 선반과 병들 (주방 벽)
	_box(Vector3(-3.5, 2.1, -5.0), Vector3(4.0, 0.08, 0.35), Color("6e4b2e"))
	var jar_colors := [Color("d9a066"), Color("c0392b"), Color("f2efe6"), Color("7fb069"), Color("e5c07b")]
	for i in 8:
		var jar := CylinderMesh.new()
		jar.top_radius = 0.1
		jar.bottom_radius = 0.12
		jar.height = randf_range(0.25, 0.45)
		var jar_mi := MeshInstance3D.new()
		jar_mi.mesh = jar
		jar_mi.material_override = Look.mat(jar_colors[i % jar_colors.size()])
		jar_mi.position = Vector3(-5.2 + i * 0.48, 2.14 + jar.height / 2.0, -4.95)
		add_child(jar_mi)
	# 칠판 메뉴판
	_box(Vector3(4.2, 1.9, -5.08), Vector3(1.8, 1.2, 0.05), Color("2f3b33"))
	var menu_text := PackedStringArray(["오늘의 메뉴"])
	for rid in menu:
		menu_text.append(String(DataDB.recipes[rid]["name"]) + (" ★" if specials.has(rid) else ""))
	var board := Label3D.new()
	board.text = "\n".join(menu_text)
	board.font_size = 28
	board.pixel_size = 0.0045
	board.modulate = Color("f2efe6")
	board.position = Vector3(4.2, 1.95, -5.04)
	add_child(board)
	# 요리사 (화구 앞)
	var chef_body := CapsuleMesh.new()
	chef_body.radius = 0.3
	chef_body.height = 1.2
	var chef := MeshInstance3D.new()
	chef.mesh = chef_body
	chef.material_override = Look.mat(Color("f7f7f2"))
	chef.position = Vector3(-5.2, 0.6, -3.2)
	add_child(chef)
	var head := SphereMesh.new()
	head.radius = 0.22
	head.height = 0.44
	var head_mi := MeshInstance3D.new()
	head_mi.mesh = head
	head_mi.material_override = Look.mat(Color("f1c27d"))
	head_mi.position = Vector3(-5.2, 1.4, -3.2)
	add_child(head_mi)
	var hat := CylinderMesh.new()
	hat.top_radius = 0.24
	hat.bottom_radius = 0.17
	hat.height = 0.35
	var hat_mi := MeshInstance3D.new()
	hat_mi.mesh = hat
	hat_mi.material_override = Look.mat(Color.WHITE)
	hat_mi.position = Vector3(-5.2, 1.75, -3.2)
	add_child(hat_mi)
	# 화구 김
	_steam = CPUParticles3D.new()
	_steam.amount = 30
	_steam.lifetime = 1.8
	_steam.emitting = false
	_steam.position = Vector3(-5.2, 1.2, -4.3)
	_steam.direction = Vector3(0, 1, 0)
	_steam.spread = 15.0
	_steam.initial_velocity_min = 0.4
	_steam.initial_velocity_max = 0.8
	_steam.gravity = Vector3(0, 0.3, 0)
	_steam.scale_amount_min = 0.6
	_steam.scale_amount_max = 1.6
	var puff := SphereMesh.new()
	puff.radius = 0.12
	puff.height = 0.24
	puff.radial_segments = 6
	puff.rings = 3
	var puff_mat := StandardMaterial3D.new()
	puff_mat.albedo_color = Color(1, 1, 1, 0.35)
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = puff_mat
	_steam.mesh = puff
	add_child(_steam)
	# 입구 간판
	var signboard := Label3D.new()
	signboard.text = "우리 식당"
	signboard.font_size = 64
	signboard.pixel_size = 0.006
	signboard.modulate = Color("ffd28a")
	signboard.outline_size = 12
	signboard.position = DOOR + Vector3(-0.5, 2.6, 0)
	signboard.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(signboard)


func _box(pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = Look.mat(color)
	mi.position = pos
	add_child(mi)
	return mi
