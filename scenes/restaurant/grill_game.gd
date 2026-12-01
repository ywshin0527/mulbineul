extends Control
## 굽기 미니게임: 익힘 게이지가 오른다. 초록에서 뒤집기/꺼내기.
## 1/2/3 = 약불/중불/강불, Space(또는 버튼) = 뒤집기·꺼내기. 빨강에 닿으면 탄다.
## 결과: 면마다 판정 배열, 또는 { burnt, rescue, fire }.
## 빨강에 들어간 뒤 3초 안에 꺼내면 살리기 가능, 5초 넘게 두면 불이 난다.

signal finished(result)

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const W := 600.0
const H := 220.0
const BAR := Rect2(40, 170, 520, 22)
const HEAT_NAMES := ["약불", "중불", "강불"]

var cfg: Dictionary = {}
var sides: Array = [5]
var stove_level := 0
var stove_pct := 0.0

var side := 0
var doneness := 0.0
var heat := 1
var judgments: Array = []
var green := Vector2(0.6, 0.8)
var yellow_end := 0.9
var _done := false
var _red_t := 0.0
var timer_warn := false          # 타이머 종: 노랑 진입 1초 전에 알림
var _info: Label
var _flip_btn: Button
var _heat_btns: Array = []


func setup(step: Dictionary, grill_cfg: Dictionary, stove_lvl: int, stove_pct_per_level: float, warn: bool = false) -> void:
	timer_warn = warn
	cfg = grill_cfg
	sides = step.get("sides", [5])
	stove_level = stove_lvl
	stove_pct = stove_pct_per_level


func _ready() -> void:
	custom_minimum_size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_PASS
	yellow_end = float(cfg.get("yellow_end", 0.9))
	green = KitchenRules.green_bounds(float(cfg.get("green_start", 0.6)), float(cfg.get("green_end", 0.8)),
		yellow_end, stove_level, stove_pct)
	heat = int(cfg.get("default_heat", 1))

	_info = Label.new()
	_info.position = Vector2(40, 4)
	_info.size = Vector2(520, 24)
	add_child(_info)

	var row := HBoxContainer.new()
	row.position = Vector2(40, 124)
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for i in 3:
		var btn := Button.new()
		btn.text = "%d %s" % [i + 1, HEAT_NAMES[i]]
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = true
		btn.pressed.connect(_set_heat.bind(i))
		row.add_child(btn)
		_heat_btns.append(btn)
	_flip_btn = Button.new()
	_flip_btn.focus_mode = Control.FOCUS_NONE
	_flip_btn.pressed.connect(_flip)
	row.add_child(_flip_btn)
	_set_heat(heat)


func _process(delta: float) -> void:
	if _done:
		return
	var mults: Array = cfg.get("heat_mults", [0.6, 1.0, 1.6])
	var center := (green.x + green.y) / 2.0
	var rate := KitchenRules.grill_rate(float(sides[side]), center, float(mults[heat]))
	doneness += rate * delta
	var zone := KitchenRules.grill_zone(doneness, green.x, green.y, yellow_end)
	if zone == "burnt":
		_red_t += delta
		_info.text = "탄다! 빨리 꺼내요 (%.1f초)" % _red_t
		if _red_t >= float(cfg.get("fire_sec", 5.0)):
			_finish({ "burnt": true, "rescue": false, "fire": true })
	elif timer_warn and doneness < green.y and (green.y - doneness) / rate <= 1.0:
		_info.text = "땡! 곧 노랑이에요"
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _done or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1:
			_set_heat(0)
		KEY_2:
			_set_heat(1)
		KEY_3:
			_set_heat(2)
		KEY_SPACE:
			_flip()
		_:
			return
	get_viewport().set_input_as_handled()


func _set_heat(i: int) -> void:
	heat = i
	for k in _heat_btns.size():
		_heat_btns[k].button_pressed = (k == i)
	_update_info()


func _flip() -> void:
	if _done:
		return
	if KitchenRules.grill_zone(doneness, green.x, green.y, yellow_end) == "burnt":
		_finish({ "burnt": true, "rescue": _red_t <= float(cfg.get("rescue_sec", 3.0)), "fire": false })
		return
	judgments.append(KitchenRules.judge_grill_side(doneness, green.x, green.y, yellow_end,
		float(cfg.get("perfect_ratio", 0.5))))
	side += 1
	doneness = 0.0
	if side >= sides.size():
		_finish(judgments)
	else:
		_update_info()


func _update_info() -> void:
	if _info == null:
		return
	var last := side >= sides.size() - 1
	_flip_btn.text = "Space 꺼내기" if last else "Space 뒤집기"
	_info.text = "%d / %d면 · %s · 초록에서 %s" % [side + 1, sides.size(), HEAT_NAMES[heat], "꺼내기" if last else "뒤집기"]


func _draw() -> void:
	# 석쇠
	draw_rect(Rect2(150, 36, 300, 80), Color("2b2b2b"))
	for i in 7:
		var x := 160.0 + i * 46.0
		draw_line(Vector2(x, 36), Vector2(x, 116), Color("555555"), 3.0)
	# 불꽃 (불 세기만큼)
	for i in heat + 1:
		draw_rect(Rect2(170 + i * 90, 112, 70, 8), Color("ff7b2e"))
	# 생선: 익을수록 분홍 → 갈색 → 검정
	var c := Color("f2a7a0").lerp(Color("c06a2b"), clampf(doneness / green.y, 0.0, 1.0))
	if doneness > green.y:
		c = c.lerp(Color("1a1a1a"), clampf((doneness - green.y) / (yellow_end - green.y + 0.1), 0.0, 1.0))
	draw_rect(Rect2(200, 56, 200, 40), c)
	draw_colored_polygon(PackedVector2Array([Vector2(400, 76), Vector2(430, 58), Vector2(430, 94)]), c.darkened(0.2))
	# 익힘 게이지: 회색 / 초록 / 노랑 / 빨강
	var x0 := BAR.position.x
	var w := BAR.size.x
	draw_rect(Rect2(x0, BAR.position.y, w * green.x, BAR.size.y), Color("8d8d8d"))
	draw_rect(Rect2(x0 + w * green.x, BAR.position.y, w * (green.y - green.x), BAR.size.y), Color("4caf50"))
	draw_rect(Rect2(x0 + w * green.y, BAR.position.y, w * (yellow_end - green.y), BAR.size.y), Color("f2c14e"))
	draw_rect(Rect2(x0 + w * yellow_end, BAR.position.y, w * (1.0 - yellow_end), BAR.size.y), Color("e4572e"))
	var mx := x0 + w * clampf(doneness, 0.0, 1.0)
	draw_rect(Rect2(mx - 2, BAR.position.y - 6, 4, BAR.size.y + 12), Color.WHITE)


func _finish(result) -> void:
	if _done:
		return
	_done = true
	finished.emit(result)
