extends Control
## 정산 (24:00 이후): 오늘의 기록 요약, 평판 반영, 신선도 하락·상한 재료 폐기,
## 빚 상환, 레시피 해금. 적용 후 다음 날로 넘기고 자동 저장한다.

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const EconomyRules = preload("res://scripts/core/economy_rules.gd")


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
	panel.offset_left = -340
	panel.offset_right = 340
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

	vb.add_child(_label("Day %d 정산" % (GameState.day - 1), 28))
	var body := _label("\n".join(lines), 17)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	vb.add_child(buttons)
	var next := Button.new()
	next.text = "Day %d 시작" % GameState.day
	next.custom_minimum_size = Vector2(200, 44)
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
		int(eco.get("daily_payment_growth", 10)), GameState.arrears)
	var pay := EconomyRules.settle_payment(GameState.money, due)
	GameState.money = int(pay["money"])
	GameState.money_changed.emit(GameState.money)
	GameState.arrears = int(pay["shortfall"])
	lines.append("빚 상환  %dG / %dG" % [int(pay["paid"]), due])
	if GameState.arrears > 0:
		lines.append("   → %dG를 못 갚았어요. 내일 상환액에 더해져요." % GameState.arrears)
	else:
		lines.append("   → 오늘 상환 목표 달성!")
	lines.append("남은 돈  %dG" % GameState.money)
	lines.append("")

	# 평판
	var sat: Array = t.get("sat", [])
	var avg := KitchenRules.weighted_average(sat, t.get("sat_w", []))
	var before := GameState.reputation
	var after := EconomyRules.reputation_after_day(before, avg, not sat.is_empty(), float(eco.get("reputation_rate", 0.3)))
	GameState.set_reputation(after)
	if sat.is_empty():
		lines.append("평판  %.2f성 (손님이 없어 변화 없음)" % after)
	else:
		lines.append("평판  %.2f → %.2f성  (오늘 평균 만족도 %.1f)" % [before, after, avg])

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

	# 다음 날로 넘기고 저장
	GameState.advance_day()
	if DayCycle.active:
		if GameState.save_game():
			lines.append("Day %d 시작 전 자동 저장했어요" % GameState.day)
		else:
			lines.append("저장에 실패했어요!")
	return lines


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	return l
