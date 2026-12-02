extends Control
## 30일 차 바다 축제 요리 대회: 대표 요리 하나를 골라 조리 → 도감·평판·요리 품질 점수로 라이벌과 순위 → 엔딩.
## 대회가 끝나면 contest_done = true, 다음 날로 넘겨 자유 플레이를 이어갈 수 있다.

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const ContestRules = preload("res://scripts/core/contest_rules.gd")
const Scoring = preload("res://scripts/core/scoring.gd")
const CookOverlay = preload("res://scenes/restaurant/cook_overlay.gd")

var cfg: Dictionary = {}
var overlay: PanelContainer
var result: Dictionary = {}
var _body: VBoxContainer
var _chosen := ""
var _freshness := 100.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cfg = DataDB.economy.get("contest", {})
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("1d2a4a")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -420
	panel.offset_right = 420
	panel.offset_top = 24
	panel.offset_bottom = -24
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 22)
	panel.add_child(margin)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 10)
	margin.add_child(_body)

	overlay = CookOverlay.new()
	overlay.anchor_left = 0.5
	overlay.anchor_right = 0.5
	overlay.anchor_top = 1.0
	overlay.anchor_bottom = 1.0
	overlay.offset_left = -330
	overlay.offset_right = 290
	overlay.offset_top = -400
	overlay.offset_bottom = -40
	add_child(overlay)
	overlay.done.connect(_on_cook_done)
	overlay.burnt_choice.connect(func(_a): _finish_dish(0.0))

	Sfx.stop("amb")
	Sfx.stop("heart")
	Sfx.loop("bgm", "bgm_day", -12.0)
	_show_choices()


func _show_choices() -> void:
	_clear()
	_body.add_child(_label("Day %d · 바다 축제 요리 대회" % GameState.day, 30))
	_body.add_child(_label("심사 기준: 물고기 도감 %d%% · 식당 평판 %d%% · 대표 요리 품질 %d%%" % [
		int(float(cfg["weights"]["dex"]) * 100), int(float(cfg["weights"]["reputation"]) * 100), int(float(cfg["weights"]["dish"]) * 100)], 16))
	_body.add_child(_label("도감 %d / %d종 · 평판 %.1f성" % [GameState.dex.size(), DataDB.fish.size(), GameState.reputation], 18))
	_body.add_child(HSeparator.new())
	_body.add_child(_label("대표 요리를 하나 고르세요 (한 번만 조리해요)", 20))
	var any := false
	var cooking_recipes: Dictionary = DataDB.cooking.get("recipes", {})
	for rid in GameState.unlocked_recipes:
		if not cooking_recipes.has(rid):
			continue
		var r: Dictionary = DataDB.recipes[rid]
		var n := KitchenRules.portions_available(r, GameState.icebox, DataDB.fish)
		var b := Button.new()
		b.text = "%s  (기본가 %dG · %d인분 가능)" % [r["name"], int(r["base_price"]), n]
		b.disabled = n <= 0
		b.pressed.connect(choose.bind(String(rid)))
		_body.add_child(b)
		any = any or n > 0
	if not any:
		_body.add_child(_label("재료가 없어 요리를 낼 수 없어요… 도감과 평판만으로 심사받아요.", 16))
		var skip := Button.new()
		skip.text = "빈손으로 심사받기"
		skip.pressed.connect(func(): _finish_dish(0.0))
		_body.add_child(skip)


func choose(recipe_id: String) -> void:
	var res := KitchenRules.take_ingredients(DataDB.recipes[recipe_id], GameState.icebox, DataDB.fish)
	if not res["ok"]:
		return
	GameState.icebox = res["icebox"]
	_chosen = recipe_id
	_freshness = float(res["freshness"])
	_clear()
	_body.add_child(_label("대표 요리: %s — 심사위원이 지켜보고 있어요!" % DataDB.recipes[recipe_id]["name"], 22))
	var slow: Dictionary = DataDB.cooking.get("slow_penalty", {}).get(recipe_id, {})
	overlay.start(DataDB.recipes[recipe_id]["name"], DataDB.cooking["recipes"][recipe_id], DataDB.cooking,
		KitchenRules.cook_context(GameState.upgrade_levels, DataDB.upgrades, slow))


func _on_cook_done(res: Dictionary) -> void:
	if res.get("burnt", false):
		# 대회에서는 다시 만들 수 없다 — 탄 요리로 심사
		Sfx.play("bad")
		_finish_dish(Scoring.final_quality(1, _freshness))
		return
	var stars := Scoring.judgments_to_stars(res.get("judgments", []))
	if res.get("rescued", false):
		stars = mini(stars, 2)
	_finish_dish(Scoring.final_quality(stars, _freshness))


func _finish_dish(quality: float) -> void:
	overlay.abort()
	var sc := ContestRules.score(GameState.dex.size(), DataDB.fish.size(), GameState.reputation, quality, cfg["weights"])
	var rivals: Array = cfg["rivals"]
	var place := ContestRules.rank(float(sc["total"]), rivals)
	result = { "rank": place, "total": float(sc["total"]), "recipe": _chosen, "quality": quality, "day": GameState.day }
	GameState.contest_done = true
	GameState.contest_result = result
	Sfx.play("perfect" if place == 1 else ("good" if place <= 2 else "bad"), 0.0)
	_show_result(sc, rivals, place)


func _show_result(sc: Dictionary, rivals: Array, place: int) -> void:
	_clear()
	_body.add_child(_label("심사 결과", 30))
	var dish_name := String(DataDB.recipes.get(_chosen, {}).get("name", "없음"))
	_body.add_child(_label("대표 요리: %s (품질 %.1f / 5)" % [dish_name, float(result["quality"])], 18))
	_body.add_child(_label("도감 %.0f점 + 평판 %.0f점 + 요리 %.0f점 = %.0f점" % [sc["dex"], sc["reputation"], sc["dish"], sc["total"]], 20))
	_body.add_child(HSeparator.new())
	var board: Array = rivals.duplicate()
	board.append({ "name": "물비늘 식당 (나)", "score": float(sc["total"]), "me": true })
	board.sort_custom(func(a, b): return float(a["score"]) > float(b["score"]) or (float(a["score"]) == float(b["score"]) and a.get("me", false)))
	for i in board.size():
		var row := _label("%d위  %s — %.0f점" % [i + 1, board[i]["name"], float(board[i]["score"])], 18)
		if board[i].get("me", false):
			row.modulate = Color("f2c14e")
		_body.add_child(row)
	_body.add_child(HSeparator.new())
	var ending := _label(String(cfg["endings"].get(str(place), "")), 20)
	ending.modulate = Color("8fd3e8")
	_body.add_child(ending)
	_body.add_child(_label("Day %d · 소지금 %dG · 단골 %d명과 함께한 30일" % [GameState.day, GameState.money, _friend_count()], 16))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(spacer)
	var row_btn := HBoxContainer.new()
	row_btn.alignment = BoxContainer.ALIGNMENT_CENTER
	row_btn.add_theme_constant_override("separation", 16)
	_body.add_child(row_btn)
	var cont := Button.new()
	cont.text = "계속 플레이 (Day %d~)" % (GameState.day + 1)
	cont.pressed.connect(_continue)
	row_btn.add_child(cont)
	var menu := Button.new()
	menu.text = "처음 화면"
	menu.pressed.connect(_to_menu)
	row_btn.add_child(menu)


## 대회 날은 영업 대신이므로, 신선도만 하루치 떨어뜨리고 다음 날로 넘겨 저장한다
func _advance_and_save() -> void:
	if GameState.today.get("advanced", false):
		return
	GameState.today["advanced"] = true
	var decay := preload("res://scripts/core/economy_rules.gd").decay_icebox(GameState.icebox, int(GameState.upgrade_levels.get("fridge", 0)))
	GameState.icebox = decay["icebox"]
	GameState.advance_day()
	if DayCycle.active:
		GameState.save_game()


func _to_menu() -> void:
	_advance_and_save()
	DayCycle.quit_to_menu()


func _continue() -> void:
	_advance_and_save()
	DayCycle.go("morning")


func _friend_count() -> int:
	var n := 0
	for id in GameState.npc_state:
		if bool(GameState.npc_state[id].get("rewarded", false)):
			n += 1
	return n


## 버튼 pressed 처리 중에 불려도 안전하도록 숨기고 프레임 끝에 지운다
func _clear() -> void:
	for c in _body.get_children():
		c.visible = false
		c.queue_free()


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	return l
