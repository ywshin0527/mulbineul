extends Control
## 플레이팅: 접시 위 표시 위치에 재료를 차례로 클릭해 놓는다. 평균 거리로 판정.

signal finished(result)

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const W := 600.0
const H := 220.0
const CENTER := Vector2(300, 115)

var cfg: Dictionary = {}
var items := 3
var strict := false
var targets: Array = []
var placed: Array = []
var _t := 0.0
var _done := false


func setup(step: Dictionary, plate_cfg: Dictionary) -> void:
	cfg = plate_cfg
	items = int(step.get("items", 3))
	strict = bool(step.get("strict", false))


func _ready() -> void:
	custom_minimum_size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var start := randf() * TAU
	for i in items:
		var a := start + TAU * i / items
		targets.append(CENTER + Vector2(cos(a) * 55.0, sin(a) * 35.0))


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if _t >= float(cfg.get("time_limit_sec", 8)):
		_finish()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		placed.append(event.position)
		accept_event()
		if placed.size() >= items:
			_finish()


func _draw() -> void:
	draw_circle(CENTER, 100, Color("f5f1e8"))
	draw_arc(CENTER, 100, 0, TAU, 48, Color("c9c2b0"), 3.0)
	for i in targets.size():
		var c: Vector2 = targets[i]
		var col := Color("c0392b") if i == placed.size() else Color(0.75, 0.2, 0.17, 0.35)
		draw_arc(c, 14, 0, TAU, 24, col, 2.0)
	for p in placed:
		draw_circle(p, 12, Color("e88d6a"))
	var font := get_theme_default_font()
	draw_string(font, Vector2(20, 22), "빨간 원 위치를 차례로 클릭 · %.1f초" % maxf(0.0, float(cfg.get("time_limit_sec", 8)) - _t),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16)


func _finish() -> void:
	if _done:
		return
	_done = true
	var total := 0.0
	for i in items:
		if i < placed.size():
			total += (placed[i] as Vector2).distance_to(targets[i])
		else:
			total += 999.0
	var m := float(cfg.get("strict_mult", 0.6)) if strict else 1.0
	finished.emit(KitchenRules.judge_error(total / items, float(cfg.get("perfect_px", 12)) * m, float(cfg.get("good_px", 28)) * m))
