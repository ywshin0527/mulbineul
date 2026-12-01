extends Control
## 손질 미니게임: 점선 칼선을 따라 마우스로 드래그한다.
## 판정은 칼선에서 벗어난 평균 거리 + 칼선을 덮은 비율.

signal finished(judgment: String)

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const W := 600.0
const H := 220.0

var cfg: Dictionary = {}
var cuts := 1
var _results: Array = []
var a := Vector2.ZERO
var b := Vector2.ZERO
var points := PackedVector2Array()
var _drawing := false
var _done := false
var _time_left := 6.0
var _timer_label: Label


func setup(prep_cfg: Dictionary, cut_count: int = 1) -> void:
	cfg = prep_cfg
	cuts = maxi(1, cut_count)


func _ready() -> void:
	custom_minimum_size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_new_line()
	_timer_label = Label.new()
	_timer_label.position = Vector2(W - 150, 4)
	_timer_label.size = Vector2(140, 24)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_timer_label)


func _new_line() -> void:
	_time_left = float(cfg.get("time_limit_sec", 6.0))
	a = Vector2(120, 110 + randf_range(-35, 35))
	b = Vector2(480, 110 + randf_range(-35, 35))
	points = PackedVector2Array()


func _process(delta: float) -> void:
	if _done:
		return
	_time_left -= delta
	_timer_label.text = "칼선 %d/%d · %.1f초" % [_results.size() + 1, cuts, maxf(_time_left, 0.0)]
	if _time_left <= 0.0:
		_finish("bad")


func _gui_input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drawing = true
			points = PackedVector2Array([event.position])
		elif _drawing:
			_drawing = false
			var dev := KitchenRules.prep_deviation(points, a, b)
			var cov := KitchenRules.prep_coverage(points, a, b)
			_finish(KitchenRules.judge_prep(dev, cov, float(cfg.get("perfect_px", 7)),
				float(cfg.get("good_px", 18)), float(cfg.get("min_coverage", 0.8))))
		queue_redraw()
	elif event is InputEventMouseMotion and _drawing:
		points.append(event.position)
		queue_redraw()


func _draw() -> void:
	# 도마
	draw_rect(Rect2(40, 20, W - 80, H - 40), Color("c8a27a"))
	# 생선 몸통 + 꼬리
	draw_rect(Rect2(90, 70, 400, 80), Color("8fb3c9"))
	draw_colored_polygon(PackedVector2Array([Vector2(490, 110), Vector2(540, 75), Vector2(540, 145)]), Color("6f93a9"))
	draw_circle(Vector2(115, 100), 6, Color("1f2a30"))
	# 점선 칼선
	var n := 18
	for i in n:
		if i % 2 == 0:
			draw_line(a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n), Color("c0392b"), 3.0)
	draw_circle(a, 7, Color("c0392b"))
	draw_circle(b, 7, Color("c0392b"))
	# 내가 그은 선
	if points.size() >= 2:
		draw_polyline(points, Color.WHITE, 3.0)


func _finish(judgment: String) -> void:
	if _done:
		return
	_results.append(judgment)
	if _results.size() < cuts:
		_new_line()
		queue_redraw()
		return
	_done = true
	finished.emit(judgment if cuts == 1 else _results)
