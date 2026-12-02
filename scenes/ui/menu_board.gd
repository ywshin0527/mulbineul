extends Control
## 저녁 준비 (12:00~18:00): 아이스박스 재고를 보고 오늘 낼 메뉴를 최대 4개 고른다.
## 오늘 잡은 물고기를 쓰는 메뉴는 "오늘의 특선"으로 지정해 가격 +30%.

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const EconomyRules = preload("res://scripts/core/economy_rules.gd")
const Scoring = preload("res://scripts/core/scoring.gd")

var rows: Array = []             # [{ recipe, portions, pick: CheckBox, special: CheckBox }]
var max_menu := 4
var max_specials := 1
var _info: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var eco: Dictionary = DataDB.economy
	max_menu = int(eco.get("max_menu", 4))
	max_specials = int(eco.get("max_specials", 1))
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color("2a1d14")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -360
	panel.offset_right = 360
	panel.offset_top = -300
	panel.offset_bottom = 300
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	vb.add_child(_label("Day %d · 12:00 저녁 준비" % GameState.day, 28))
	var dleft := GameState.days_to_contest()
	if GameState.is_contest_day():
		var notice := _label("오늘은 바다 축제 요리 대회 날! 영업 대신 대회에 나가요. 대표 요리 한 가지를 대회장에서 골라요.", 18)
		notice.modulate = Color("f2c14e")
		vb.add_child(notice)
	elif dleft > 0:
		vb.add_child(_label("바다 축제 요리 대회까지 D-%d" % dleft, 16))
	vb.add_child(_label("평판 %.1f성 · 소지금 %dG" % [GameState.reputation, GameState.money], 16))
	vb.add_child(_label("오늘 잡은 것: " + _caught_text(), 16))
	vb.add_child(HSeparator.new())
	vb.add_child(_label("메뉴판 — 최대 %d개, 오늘의 특선 최대 %d개 (+30%%)" % [max_menu, max_specials], 18))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)

	var caught: Array = GameState.today.get("caught", [])
	var min_rarity := String(DataDB.economy.get("special_min_rarity", "rare"))
	var cooking_recipes: Dictionary = DataDB.cooking.get("recipes", {})
	var picked := 0
	for rid in GameState.unlocked_recipes:
		if not cooking_recipes.has(rid):
			continue    # 조리 미니게임이 아직 없는 레시피는 M4에서
		var r: Dictionary = DataDB.recipes[rid]
		var portions := KitchenRules.portions_available(r, GameState.icebox, DataDB.fish)
		var pick := CheckBox.new()
		pick.text = "%s  %dG" % [r["name"], int(r["base_price"])]
		pick.disabled = portions <= 0
		if portions > 0 and picked < max_menu:
			pick.button_pressed = true
			picked += 1
		grid.add_child(pick)
		var amount := _label("%d인분" % portions, 16)
		if portions <= 0:
			amount.modulate = Color(1, 1, 1, 0.4)
			pick.modulate = Color(1, 1, 1, 0.5)
		grid.add_child(amount)
		var special := CheckBox.new()
		special.text = "오늘의 특선"
		special.disabled = portions <= 0 or not EconomyRules.can_be_special(r, caught, DataDB.fish, min_rarity)
		grid.add_child(special)
		var row := { "recipe": rid, "portions": portions, "pick": pick, "special": special }
		rows.append(row)
		pick.toggled.connect(_on_pick_toggled.bind(row))
		special.toggled.connect(_on_special_toggled.bind(row))

	if rows.is_empty():
		vb.add_child(_label("만들 수 있는 레시피가 없어요", 16))

	_info = _label("", 16)
	_info.modulate = Color("f2c14e")
	vb.add_child(_info)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)
	var start := Button.new()
	start.text = "대회장으로" if GameState.is_contest_day() else "18:00 영업 시작"
	start.custom_minimum_size = Vector2(0, 48)
	start.pressed.connect(_on_start)
	vb.add_child(start)
	_update_info()


func _on_pick_toggled(on: bool, row: Dictionary) -> void:
	if on and _count("pick") > max_menu:
		row["pick"].set_pressed_no_signal(false)
		_info.text = "메뉴는 최대 %d개까지예요" % max_menu
		return
	if not on:
		row["special"].set_pressed_no_signal(false)
	_update_info()


func _on_special_toggled(on: bool, row: Dictionary) -> void:
	if on and _count("special") > max_specials:
		row["special"].set_pressed_no_signal(false)
		_info.text = "오늘의 특선은 최대 %d개예요" % max_specials
		return
	if on and not row["pick"].button_pressed:
		if _count("pick") >= max_menu:
			row["special"].set_pressed_no_signal(false)
			_info.text = "메뉴판이 가득 찼어요 — 다른 메뉴를 먼저 빼 주세요"
			return
		row["pick"].set_pressed_no_signal(true)
	_update_info()


func _count(key: String) -> int:
	var n := 0
	for row in rows:
		if row[key].button_pressed:
			n += 1
	return n


func _update_info() -> void:
	var total_portions := 0
	for row in rows:
		if row["pick"].button_pressed:
			total_portions += int(row["portions"])
	_info.text = "선택 %d / %d · 최대 %d인분 (메뉴끼리 재료가 겹치면 줄어들 수 있어요)" % [_count("pick"), max_menu, total_portions]


func _on_start() -> void:
	if GameState.is_contest_day():
		DayCycle.go("contest")
		return
	var menu: Array = []
	for row in rows:
		if row["pick"].button_pressed:
			menu.append({ "recipe": row["recipe"], "special": row["special"].button_pressed })
	var any_stock := false
	for row in rows:
		if int(row["portions"]) > 0:
			any_stock = true
	if menu.is_empty() and any_stock:
		_info.text = "메뉴를 하나 이상 골라 주세요"
		return
	GameState.today_menu = menu
	DayCycle.go("night")


func _caught_text() -> String:
	var caught: Array = GameState.today.get("caught", [])
	if caught.is_empty():
		return "없음"
	var counts := {}
	for id in caught:
		counts[id] = int(counts.get(id, 0)) + 1
	var parts := PackedStringArray()
	for id in counts:
		parts.append("%s ×%d" % [DataDB.get_fish(id).get("name", id), counts[id]])
	return ", ".join(parts)


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	return l
