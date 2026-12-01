extends Control
## 시작 화면: 새 게임 / 이어하기 + 개발용 단독 테스트 버튼, 데이터 검증 결과.

@onready var label: Label = $Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var db = get_node("/root/DataDB")

	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -170
	box.offset_right = 170
	box.offset_top = -40
	box.offset_bottom = 300
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	var new_btn := _button("새 게임", 52)
	new_btn.pressed.connect(func(): DayCycle.new_game())
	box.add_child(new_btn)

	var save_day: int = GameState.peek_save_day()
	var cont := _button("이어하기 — Day %d" % save_day if save_day > 0 else "이어하기 (저장 없음)", 52)
	cont.disabled = save_day <= 0
	cont.pressed.connect(func(): DayCycle.continue_game())
	box.add_child(cont)

	box.add_child(HSeparator.new())
	var dev := Label.new()
	dev.text = "개발용 단독 테스트 (저장 안 됨)"
	dev.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dev.modulate = Color(1, 1, 1, 0.6)
	box.add_child(dev)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var dive := _button("잠수만", 36)
	dive.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dive.pressed.connect(func(): DayCycle.test_scene("morning"))
	row.add_child(dive)
	var night := _button("영업만", 36)
	night.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	night.pressed.connect(func(): DayCycle.test_scene("night"))
	row.add_child(night)

	var lines := PackedStringArray(["물비늘 식당", "낮엔 잠수, 밤엔 요리", ""])
	if db.errors.is_empty():
		lines.append("데이터 검증: OK")
	else:
		lines.append("데이터 오류 %d건:" % db.errors.size())
		lines.append_array(db.errors)
	label.text = "\n".join(lines)
	label.offset_top = -260
	label.offset_bottom = -50
	label.add_theme_font_size_override("font_size", 22)
	new_btn.grab_focus()


func _button(text: String, height: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	return b
