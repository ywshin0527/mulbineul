extends Control
## 정산 (24:00 이후): 오늘의 기록 요약, 평판 반영, 신선도 하락·상한 재료 폐기,
## 빚 상환, 레시피 해금. 적용 후 다음 날로 넘기고 자동 저장한다.
## 오른쪽은 업그레이드 상점: 사면 바로 반영되고 다시 저장한다.

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const EconomyRules = preload("res://scripts/core/economy_rules.gd")
const ContestRules = preload("res://scripts/core/contest_rules.gd")
const CATEGORY_NAMES := { "dive": "잠수 장비", "kitchen": "주방", "restaurant": "식당" }

var game_over := false
var _shop_list: VBoxContainer
var _money_label: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var lines := _apply_settlement()

	var bg := ColorRect.new()
	bg.color = Color("141a2e")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -600
	panel.offset_right = 600
	panel.offset_top = -310
	panel.offset_bottom = 310
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	margin.add_child(vb)

	vb.add_child(_label(("Day %d 정산 — 파산" % GameState.day) if game_over else ("Day %d 정산" % (GameState.day - 1)), 28))
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 24)
	vb.add_child(cols)
	var body := _label("\n".join(lines), 16)
	body.custom_minimum_size = Vector2(520, 0)
	cols.add_child(body)
	var shop_box := VBoxContainer.new()
	shop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(shop_box)
	_money_label = _label("", 20)
	shop_box.add_child(_money_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shop_box.add_child(scroll)
	_shop_list = VBoxContainer.new()
	_shop_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_shop_list)
	if game_over:
		_money_label.text = "식당 문을 닫았어요"
	else:
		_refresh_shop()

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	vb.add_child(buttons)
	var next := Button.new()
	next.custom_minimum_size = Vector2(200, 44)
	if game_over:
		next.text = "마지막 저장에서 다시"
		next.disabled = not GameState.has_save()
		next.pressed.connect(func(): DayCycle.continue_game())
		var fresh := Button.new()
		fresh.text = "새 게임"
		fresh.custom_minimum_size = Vector2(160, 44)
		fresh.pressed.connect(func(): DayCycle.new_game())
		buttons.add_child(next)
		buttons.add_child(fresh)
	else:
		next.text = "Day %d 시작" % GameState.day
		next.pressed.connect(func(): DayCycle.go("morning"))
		buttons.add_child(next)
	var menu := Button.new()
	menu.text = "처음 화면"
	menu.custom_minimum_size = Vector2(160, 44)
	menu.pressed.connect(func(): DayCycle.quit_to_menu())
	buttons.add_child(menu)


## 정산을 적용하고 화면에 보여줄 줄들을 돌려준다
func _apply_settlement() -> PackedStringArray:
	var eco: Dictionary = DataDB.economy
	var t: Dictionary = GameState.today
	var lines := PackedStringArray()

	# 잡은 것 / 판 것
	var caught: Array = t.get("caught", [])
	lines.append("잡은 물고기  %d마리 · 서빙 %d명 · 화나서 떠남 %d명 · 탄 요리 %d개" % [
		caught.size(), int(t.get("served", 0)), int(t.get("angry", 0)), int(t.get("burnt", 0))])
	var income := int(t.get("sales", 0)) + int(t.get("tips", 0))
	lines.append("수입  %dG  (매출 %dG + 팁 %dG)" % [income, int(t.get("sales", 0)), int(t.get("tips", 0))])

	# 빚 상환
	var due := EconomyRules.payment_due(GameState.day, int(eco.get("daily_payment_base", 80)),
		int(eco.get("daily_payment_growth", 10)), GameState.arrears, int(eco.get("daily_payment_max", 999999)))
	var pay := EconomyRules.settle_payment(GameState.money, due)
	GameState.money = int(pay["money"])
	GameState.money_changed.emit(GameState.money)
	GameState.arrears = int(pay["shortfall"])
	lines.append("빚 상환  %dG / %dG" % [int(pay["paid"]), due])
	var max_missed := int(eco.get("max_missed_days", 3))
	if GameState.arrears > 0:
		GameState.missed_streak += 1
		lines.append("   → %dG를 못 갚았어요. 내일 상환액에 더해져요. (연속 %d/%d일)" % [GameState.arrears, GameState.missed_streak, max_missed])
	else:
		GameState.missed_streak = 0
		lines.append("   → 오늘 상환 목표 달성!")
	lines.append("남은 돈  %dG" % GameState.money)
	lines.append("")

	# 평판
	var sat: Array = t.get("sat", [])
	var avg := KitchenRules.weighted_average(sat, t.get("sat_w", []))
	var before := GameState.reputation
	var after := EconomyRules.reputation_after_day(before, avg, not sat.is_empty(), float(eco.get("reputation_rate", 0.3)))
	GameState.set_reputation(after)
	var fires := int(t.get("fires", 0))
	if fires > 0:
		after = EconomyRules.fire_penalty(after, fires, float(eco.get("fire_reputation_penalty", 0.1)))
		GameState.set_reputation(after)
	if sat.is_empty():
		lines.append("평판  %.2f성 (손님이 없어 변화 없음)" % after)
	else:
		lines.append("평판  %.2f → %.2f성  (오늘 평균 만족도 %.1f)" % [before, after, avg])
	if fires > 0:
		lines.append("   → 오늘 불이 나서 평판 -%.1f" % float(eco.get("fire_reputation_penalty", 0.1)))

	# 신선도 하락
	var fridge := int(GameState.upgrade_levels.get("fridge", 0))
	var decay := EconomyRules.decay_icebox(GameState.icebox, fridge)
	GameState.icebox = decay["icebox"]
	GameState.inventory_changed.emit()
	lines.append("아이스박스  %d개 남음 (신선도 하락)" % GameState.icebox.size())
	if int(decay["spoiled"]) > 0:
		lines.append("   → 상한 재료 %d개를 버렸어요" % int(decay["spoiled"]))

	# 레시피 해금
	var unlocked := EconomyRules.new_unlocks(DataDB.recipes, GameState.unlocked_recipes, GameState.reputation, GameState.dex)
	for rid in unlocked:
		GameState.unlocked_recipes.append(rid)
		var note := "" if DataDB.cooking.get("recipes", {}).has(rid) else " (조리는 M4부터 가능)"
		lines.append("새 레시피: %s%s" % [DataDB.recipes[rid]["name"], note])

	lines.append("")
	lines.append("도감 %d / %d종" % [GameState.dex.size(), DataDB.fish.size()])
	var visited: Array = t.get("regulars", [])
	if not visited.is_empty():
		var parts := PackedStringArray()
		for nid in visited:
			parts.append("%s %.1f" % [DataDB.npcs[nid]["name"], float(GameState.npc(nid)["affinity"])])
		lines.append("오늘 온 단골 (호감도): " + ", ".join(parts))

	# 빚을 연속으로 못 갚으면 파산 (다음 날로 넘기지 않고, 저장도 하지 않는다)
	if ContestRules.is_bankrupt(GameState.missed_streak, max_missed):
		game_over = true
		lines.append("")
		lines.append("빚을 %d일 연속 갚지 못해 식당을 넘기게 됐어요…" % max_missed)
		return lines

	var dleft := GameState.days_to_contest() - 1
	if dleft == 0:
		lines.append("내일은 바다 축제 요리 대회!")
	elif dleft > 0 and dleft <= 7:
		lines.append("요리 대회까지 D-%d" % dleft)

	# 다음 날로 넘기고 저장
	GameState.advance_day()
	if DayCycle.active:
		if GameState.save_game():
			lines.append("Day %d 시작 전 자동 저장했어요" % GameState.day)
		else:
			lines.append("저장에 실패했어요!")
	return lines


# --- 업그레이드 상점 ---------------------------------------------------------

func _refresh_shop() -> void:
	_money_label.text = "업그레이드 상점 · 소지금 %dG" % GameState.money
	for c in _shop_list.get_children():
		_shop_list.remove_child(c)
		c.queue_free()
	for cat in CATEGORY_NAMES:
		var header := _label(CATEGORY_NAMES[cat], 17)
		header.modulate = Color("f2c14e")
		_shop_list.add_child(header)
		for id in DataDB.upgrades:
			var up: Dictionary = DataDB.upgrades[id]
			if up.get("category", "") != cat:
				continue
			var st := EconomyRules.upgrade_status(up, GameState.upgrade_levels, GameState.money)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var lv := ""
			if int(st["max"]) > 1:
				lv = " Lv.%d/%d" % [int(st["level"]), int(st["max"])]
			var name_label := _label("%s%s — %s" % [up["name"], lv, _effect_text(up)], 15)
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(name_label)
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(130, 0)
			if st["reason"] == "최대":
				btn.text = "보유" if int(st["max"]) == 1 else "최대"
				btn.disabled = true
			else:
				btn.text = "%dG" % int(st["cost"]) if st["can"] else "%dG (%s)" % [int(st["cost"]), st["reason"]]
				btn.disabled = not st["can"]
				btn.pressed.connect(_buy.bind(String(id)))
			row.add_child(btn)
			_shop_list.add_child(row)


func _buy(id: String) -> void:
	var up: Dictionary = DataDB.upgrades[id]
	var st := EconomyRules.upgrade_status(up, GameState.upgrade_levels, GameState.money)
	if not st["can"]:
		return
	GameState.add_money(-int(st["cost"]))
	GameState.upgrade_levels[id] = int(st["level"]) + 1
	if DayCycle.active:
		GameState.save_game()
	call_deferred("_refresh_shop")


func _effect_text(up: Dictionary) -> String:
	var e: Dictionary = up.get("effect", {})
	if e.has("unlock_zone"):
		return "%s 해금" % DataDB.zones.get(e["unlock_zone"], {}).get("name", "")
	if e.has("unlock_tool"):
		return "%s 사용" % DataDB.dive["tools"].get(e["unlock_tool"], {}).get("name", "")
	if e.has("max_oxygen_pct_per_level"):
		return "최대 산소 +%d%%" % int(e["max_oxygen_pct_per_level"])
	if e.has("slots_per_level"):
		return "가방 +%d칸" % int(e["slots_per_level"])
	if e.has("vision"):
		return "어두운 곳 시야 (암초 절벽 해금 조건)"
	if e.has("judge_window_pct_per_level"):
		return "손질·썰기 판정 +%d%%" % int(e["judge_window_pct_per_level"])
	if e.has("green_zone_pct_per_level"):
		return "굽기 초록 구간 +%d%%" % int(e["green_zone_pct_per_level"])
	if e.has("freshness_decay_reduce_per_level"):
		return "신선도 하락 -%d%%p/일" % int(e["freshness_decay_reduce_per_level"])
	if e.has("warn_before_yellow_sec"):
		return "굽기가 노랑 되기 1초 전 알림"
	if e.has("tables_per_level"):
		return "테이블 +%d" % int(e["tables_per_level"])
	if e.has("patience_pct_per_level"):
		return "손님 인내심 +%d%%" % int(e["patience_pct_per_level"])
	return "심해 협곡 해금 조건"


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	return l
