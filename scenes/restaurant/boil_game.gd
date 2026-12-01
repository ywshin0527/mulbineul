extends Control
## 끓이기 3종
##  order  — 처음에 보여준 순서대로 재료 넣기 (해물탕). 시간 초과면 졸아붙음(탐).
##  stir   — 신호가 오면 Space/버튼으로 젓기 (전복죽). 여러 번 놓치면 눌어붙음(탐).
##  reduce — 국물이 목표(1/3)만큼 남았을 때 불 끄기 (아귀찜). 다 졸면 탐.

signal finished(result)

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const W := 600.0
const H := 220.0

var cfg: Dictionary = {}
var step: Dictionary = {}
var mode := "order"
var _t := 0.0
var _done := false
var _info: Label
var _row: HBoxContainer

# order
var _order: Array = []
var _next := 0
var _mistakes := 0
# stir
var _prompts := 0
var _hits := 0
var _misses := 0
var _prompt_open := false
var _prompt_t := 0.0
var _next_prompt := 1.0
# reduce
var level := 1.0


func setup(step_cfg: Dictionary, boil_cfg: Dictionary) -> void:
	step = step_cfg
	cfg = boil_cfg
	mode = String(step.get("mode", "order"))


func _ready() -> void:
	custom_minimum_size = Vector2(W, H)
	_info = Label.new()
	_info.position = Vector2(40, 4)
	_info.size = Vector2(520, 24)
	add_child(_info)
	_row = HBoxContainer.new()
	_row.position = Vector2(40, 160)
	_row.add_theme_constant_override("separation", 8)
	add_child(_row)
	match mode:
		"order":
			_order = step.get("order", [])
			var shuffled := _order.duplicate()
			shuffled.shuffle()
			for ing in shuffled:
				var b := _button(String(ing))
				b.pressed.connect(_on_ingredient.bind(String(ing), b))
				_row.add_child(b)
		"stir":
			_next_prompt = float(step.get("interval", 1.5))
			var b := _button("Space 젓기")
			b.pressed.connect(_stir)
			_row.add_child(b)
		"reduce":
			var b := _button("Space 불 끄기")
			b.pressed.connect(_turn_off)
			_row.add_child(b)


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	match mode:
		"order":
			var show_sec := float(cfg.get("order_show_sec", 3.0))
			if _t < show_sec:
				_info.text = "순서를 기억하세요: " + " → ".join(PackedStringArray(_order))
			else:
				_info.text = "넣은 재료 %d / %d · 실수 %d" % [_next, _order.size(), _mistakes]
			for c in _row.get_children():
				c.disabled = _t < show_sec or c.get_meta("used", false)
			if _t >= float(cfg.get("order_time_limit", 14)):
				_finish({ "burnt": true, "rescue": false, "fire": false })
		"stir":
			if _prompt_open:
				_prompt_t -= delta
				if _prompt_t <= 0.0:
					_prompt_open = false
					_misses += 1
					if _misses >= int(step.get("miss_burn", 2)):
						_finish({ "burnt": true, "rescue": false, "fire": false })
						return
			elif _t >= _next_prompt and _t < float(step.get("duration", 9)):
				_prompt_open = true
				_prompts += 1
				_prompt_t = float(cfg.get("stir_window", 0.6))
				_next_prompt = _t + float(step.get("interval", 1.5))
			_info.text = "젓기 %d / %d · 놓침 %d" % [_hits, _prompts, _misses] + ("   지금 저어요!" if _prompt_open else "")
			if _t >= float(step.get("duration", 9)) and not _prompt_open:
				_finish(KitchenRules.judge_ratio(float(_hits) / maxf(1.0, _prompts), 0.99, 0.7))
		"reduce":
			level = maxf(0.0, 1.0 - _t / float(step.get("duration", 8)))
			_info.text = "국물이 표시선(1/3)까지 줄면 불 끄기"
			if level <= 0.0:
				_finish({ "burnt": true, "rescue": false, "fire": false })
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _done or not (event is InputEventKey) or not event.pressed or event.echo or event.keycode != KEY_SPACE:
		return
	if mode == "stir":
		_stir()
	elif mode == "reduce":
		_turn_off()
	else:
		return
	get_viewport().set_input_as_handled()


func _on_ingredient(ing: String, b: Button) -> void:
	if _done:
		return
	if _next < _order.size() and ing == String(_order[_next]):
		_next += 1
		b.set_meta("used", true)
		if _next >= _order.size():
			_finish(KitchenRules.judge_mistakes(_mistakes))
	else:
		_mistakes += 1


func _stir() -> void:
	if _done:
		return
	if _prompt_open:
		_hits += 1
		_prompt_open = false


func _turn_off() -> void:
	if _done:
		return
	_finish(KitchenRules.judge_error(level - float(step.get("target", 0.333)),
		float(cfg.get("reduce_perfect", 0.04)), float(cfg.get("reduce_good", 0.1))))


func _draw() -> void:
	# 냄비
	draw_rect(Rect2(150, 40, 300, 110), Color("3a3a3a"))
	var fill := 1.0
	if mode == "order":
		fill = clampf(float(_next) / maxf(1.0, _order.size()), 0.2, 1.0)
	elif mode == "reduce":
		fill = level
	var soup_h := 100.0 * fill
	draw_rect(Rect2(160, 145 - soup_h, 280, soup_h), Color("c0522b") if mode != "stir" else Color("efe6d2"))
	if mode == "reduce":
		var ty := 145.0 - 100.0 * float(step.get("target", 0.333))
		draw_line(Vector2(150, ty), Vector2(450, ty), Color.WHITE, 2.0)
	if mode == "stir" and _prompt_open:
		draw_circle(Vector2(300, 95), 26, Color(1, 1, 1, 0.6))


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	return b


func _finish(result) -> void:
	if _done:
		return
	_done = true
	finished.emit(result)
