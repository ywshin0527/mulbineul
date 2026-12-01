extends PanelContainer
## 조리 창: 레시피의 단계를 순서대로 미니게임으로 진행하고 결과를 돌려준다.
## done({ "burnt": bool, "judgments": Array })

signal done(result: Dictionary)

const PrepGame = preload("res://scenes/restaurant/prep_game.gd")
const GrillGame = preload("res://scenes/restaurant/grill_game.gd")

var _title: Label
var _step_label: Label
var _result_label: Label
var _slot: Control
var _steps: Array = []
var _cook_cfg: Dictionary = {}
var _stove_level := 0
var _stove_pct := 0.0
var _index := 0
var _judgments: Array = []
var _active := false


func _ready() -> void:
	visible = false
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	margin.add_child(vb)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	vb.add_child(_title)
	_step_label = Label.new()
	vb.add_child(_step_label)
	_slot = Control.new()
	_slot.custom_minimum_size = Vector2(600, 220)
	vb.add_child(_slot)
	_result_label = Label.new()
	vb.add_child(_result_label)


func is_active() -> bool:
	return _active


func start(recipe_name: String, steps: Array, cook_cfg: Dictionary, stove_level: int, stove_pct: float) -> void:
	_title.text = recipe_name
	_steps = steps
	_cook_cfg = cook_cfg
	_stove_level = stove_level
	_stove_pct = stove_pct
	_index = 0
	_judgments = []
	_result_label.text = ""
	_active = true
	visible = true
	_run_step()


func abort() -> void:
	_clear_slot()
	_active = false
	visible = false


func _run_step() -> void:
	_clear_slot()
	if _index >= _steps.size():
		_finish(false)
		return
	var step: Dictionary = _steps[_index]
	_step_label.text = "%d / %d단계 · %s" % [_index + 1, _steps.size(), step.get("label", "")]
	match String(step.get("type", "")):
		"prep":
			var g = PrepGame.new()
			g.setup(_cook_cfg.get("prep", {}))
			g.finished.connect(_on_step_finished)
			_slot.add_child(g)
		"grill":
			var g = GrillGame.new()
			g.setup(step, _cook_cfg.get("grill", {}), _stove_level, _stove_pct)
			g.finished.connect(_on_step_finished)
			_slot.add_child(g)
		_:
			# 플레이팅 등 아직 없는 미니게임은 M4 전까지 자동 Good
			_on_step_finished("good")


func _on_step_finished(result) -> void:
	if typeof(result) == TYPE_STRING and result == "burnt":
		_finish(true)
		return
	if typeof(result) == TYPE_ARRAY:
		_judgments.append_array(result)
	else:
		_judgments.append(result)
	_result_label.text = "판정: " + ", ".join(PackedStringArray(_judgments.map(func(j): return String(j).capitalize())))
	_index += 1
	# 다음 단계는 다음 프레임에 (시그널 처리 중 노드 교체 방지)
	call_deferred("_run_step")


func _finish(burnt: bool) -> void:
	call_deferred("_clear_slot")
	_active = false
	visible = false
	done.emit({ "burnt": burnt, "judgments": _judgments })


func _clear_slot() -> void:
	for c in _slot.get_children():
		_slot.remove_child(c)
		c.queue_free()
