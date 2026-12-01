extends Control
## 썰기: rhythm = 박자에 맞춰 Space/클릭 count번 (회), gauge = 두께 게이지 중앙에서 멈추기 count번 (초밥).

signal finished(result)

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const W := 600.0
const H := 220.0

var cfg: Dictionary = {}
var mode := "rhythm"
var count := 8
var knife := 1.0
var summary: Dictionary = {}
var judgments: Array = []
var _t := 0.0
var _beats: Array = []           # 박자 시각
var _beat_done: Array = []
var _interval := 0.6
var _done := false
var _flash := ""
var _flash_t := 0.0


func setup(step: Dictionary, slice_cfg: Dictionary, knife_mult: float, summary_cfg: Dictionary) -> void:
	cfg = slice_cfg
	mode = String(step.get("mode", "rhythm"))
	count = int(step.get("count", 8))
	knife = knife_mult
	summary = summary_cfg


func _ready() -> void:
	custom_minimum_size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_interval = 60.0 / float(cfg.get("bpm", 100))
	var lead := float(cfg.get("lead_beats", 2)) * _interval
	for i in count:
		_beats.append(lead + i * _interval)
		_beat_done.append(false)


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_flash_t = maxf(0.0, _flash_t - delta)
	if mode == "rhythm":
		var miss := float(cfg.get("miss_sec", 0.3))
		for i in _beats.size():
			if not _beat_done[i] and _t > float(_beats[i]) + miss:
				_beat_done[i] = true
				_judge("bad")
		if judgments.size() >= count:
			_finish()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_press()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		_press()
		get_viewport().set_input_as_handled()


func _press() -> void:
	if _done:
		return
	if mode == "rhythm":
		var best := -1
		var best_err := INF
		for i in _beats.size():
			if _beat_done[i]:
				continue
			var err := absf(_t - float(_beats[i]))
			if err < best_err:
				best_err = err
				best = i
		if best == -1 or best_err > float(cfg.get("miss_sec", 0.3)):
			return
		_beat_done[best] = true
		_judge(KitchenRules.judge_error(best_err, float(cfg.get("perfect_sec", 0.08)) * knife, float(cfg.get("good_sec", 0.18)) * knife))
	else:
		var dist := _needle() - 0.5
		_judge(KitchenRules.judge_error(dist, float(cfg.get("gauge_perfect", 0.04)) * knife, float(cfg.get("gauge_good", 0.1)) * knife))
		if judgments.size() >= count:
			_finish()


func _needle() -> float:
	return pingpong(_t * float(cfg.get("gauge_speed", 1.3)), 1.0)


func _judge(j: String) -> void:
	judgments.append(j)
	_flash = j.capitalize()
	_flash_t = 0.4


func _draw() -> void:
	var font := get_theme_default_font()
	draw_string(font, Vector2(40, 22), "%d / %d" % [judgments.size(), count], HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
	if _flash_t > 0.0:
		draw_string(font, Vector2(260, 22), _flash, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	if mode == "rhythm":
		# 도마 위 생선 + 판정선, 박자 표시가 오른쪽에서 다가온다
		draw_rect(Rect2(40, 60, 520, 110), Color("c8a27a"))
		draw_rect(Rect2(60, 90, 160, 50), Color("e5989b"))
		var hit_x := 240.0
		draw_line(Vector2(hit_x, 50), Vector2(hit_x, 180), Color.WHITE, 3.0)
		for i in _beats.size():
			if _beat_done[i]:
				continue
			var x := hit_x + (float(_beats[i]) - _t) * 220.0
			if x < 600.0:
				draw_circle(Vector2(x, 115), 14, Color("c0392b"))
		var pulse := 1.0 - fmod(_t, _interval) / _interval
		draw_circle(Vector2(hit_x, 115), 8 + 8 * pulse, Color(1, 1, 1, 0.5))
	else:
		# 두께 게이지: 가운데가 정답
		draw_rect(Rect2(40, 90, 520, 30), Color(0, 0, 0, 0.5))
		var g := float(cfg.get("gauge_good", 0.1)) * knife
		var p := float(cfg.get("gauge_perfect", 0.04)) * knife
		draw_rect(Rect2(40 + 520 * (0.5 - g), 90, 520 * g * 2.0, 30), Color("6fcf73"))
		draw_rect(Rect2(40 + 520 * (0.5 - p), 90, 520 * p * 2.0, 30), Color("2f9e44"))
		draw_rect(Rect2(40 + 520 * _needle() - 2, 82, 4, 46), Color.WHITE)
		draw_string(font, Vector2(40, 160), "Space / 클릭 — 가운데에서 멈추기", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit(KitchenRules.summarize(judgments, float(summary.get("perfect_min", 4.2)), float(summary.get("good_min", 2.6))))
