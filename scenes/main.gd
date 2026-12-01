extends Control
## 시작 화면: 데이터 로딩 결과 + 잠수 시작 버튼.

const OCEAN_SCENE := "res://scenes/ocean/ocean.tscn"
const RESTAURANT_SCENE := "res://scenes/restaurant/restaurant.tscn"

@onready var label: Label = $Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var db = get_node("/root/DataDB")
	var gs = get_node("/root/GameState")
	var lines := PackedStringArray([
		"물비늘 식당 — M2 식당 프로토타입",
		"구역 %d · 물고기 %d · 레시피 %d · 손님 %d · 업그레이드 %d" % [
			db.zones.size(), db.fish.size(), db.recipes.size(),
			db.customers.size(), db.upgrades.size()],
		"아이스박스 %d마리 · 도감 %d종" % [gs.icebox.size(), gs.dex.size()],
	])
	if db.errors.is_empty():
		lines.append("데이터 검증: OK")
	else:
		lines.append("데이터 오류 %d건:" % db.errors.size())
		lines.append_array(db.errors)
	label.text = "\n".join(lines)

	var start := Button.new()
	start.text = "아침 잠수 시작"
	start.custom_minimum_size = Vector2(220, 48)
	start.anchor_left = 0.5
	start.anchor_right = 0.5
	start.anchor_top = 0.5
	start.anchor_bottom = 0.5
	start.offset_left = -110
	start.offset_right = 110
	start.offset_top = 140
	start.offset_bottom = 188
	start.pressed.connect(func(): get_tree().change_scene_to_file(OCEAN_SCENE))
	add_child(start)
	start.grab_focus()

	var night := Button.new()
	night.text = "밤 영업 시작"
	night.anchor_left = 0.5
	night.anchor_right = 0.5
	night.anchor_top = 0.5
	night.anchor_bottom = 0.5
	night.offset_left = -110
	night.offset_right = 110
	night.offset_top = 200
	night.offset_bottom = 248
	night.pressed.connect(func(): get_tree().change_scene_to_file(RESTAURANT_SCENE))
	add_child(night)
