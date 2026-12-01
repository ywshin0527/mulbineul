extends PanelContainer
## 조리 창: 레시피의 단계를 순서대로 미니게임으로 진행하고 결과를 돌려준다.
##  done({ burnt: false, judgments, slow_steps, rescued })        — 완성
##  done({ burnt: true, rescue, fire, judgments })                 — 탔음 → 식당이 show_burnt_menu()
##  burnt_choice(action)  — "rescue" / "remake" / "swap" / "cat" / "discard"
##  fire_started          — 불이 났다 (식당이 화구를 잠근다)

signal done(result: Dictionary)
signal burnt_choice(action: String)
signal fire_started

const PrepGame = preload("res://scenes/restaurant/prep_game.gd")
const GrillGame = preload("res://scenes/restaurant/grill_game.gd")
const FryGame = preload("res://scenes/restaurant/fry_game.gd")
const SliceGame = preload("res://scenes/restaurant/slice_game.gd")
const BoilGame = preload("res://scenes/restaurant/boil_game.gd")
const PlateGame = preload("res://scenes/restaurant/plate_game.gd")

var _title: Label
var _step_label: Label
var _result_label: Label
var _slot: Control
var _steps: Array = []
var _cook_cfg: Dictionary = {}
var _ctx: Dictionary = {}        # knife_mult, stove_level, stove_pct, timer_warn, slow_step_sec
var _index := 0
var _judgments: Array = []
var _slow_steps := 0
var _step_started := 0.0
var _clock := 0.0
var _active := false
var _mode := "idle"              # idle / cooking / fire / menu / rescue
var _fire_left := 0
var _fire_t := 0.0
var _pending_burnt: Dictionary = {}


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


func _process(delta: float) -> void:
	_clock += delta
	if _mode == "fire":
		_fire_t -= delta
		_step_label.text = "불이야! Space/클릭 연타 — 남은 %d번 · %.1f초" % [_fire_left, maxf(_fire_t, 0.0)]
		if _fire_t <= 0.0:
			_end_fire(false)


func _unhandled_input(event: InputEvent) -> void:
	if _mode != "fire":
		return
	if (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		_fire_left -= 1
		get_viewport().set_input_as_handled()
		if _fire_left <= 0:
			_end_fire(true)


func is_active() -> bool:
	return _active


func start(recipe_name: String, steps: Array, cook_cfg: Dictionary, ctx: Dictionary) -> void:
	_title.text = recipe_name
	_steps = steps
	_cook_cfg = cook_cfg
	_ctx = ctx
	_index = 0
	_judgments = []
	_slow_steps = 0
	_result_label.text = ""
	_active = true
	_mode = "cooking"
	visible = true
	_run_step()


func abort() -> void:
	_clear_slot()
	_active = false
	_mode = "idle"
	visible = false


# --- 단계 진행 -------------------------------------------------------------

func _run_step() -> void:
	_clear_slot()
	if _index >= _steps.size():
		_finish({ "burnt": false, "judgments": _judgments, "slow_steps": _slow_steps, "rescued": false })
		return
	var step: Dictionary = _steps[_index]
	_step_label.text = "%d / %d단계 · %s" % [_index + 1, _steps.size(), step.get("label", "")]
	_step_started = _clock
	var g = _make_game(step)
	g.finished.connect(_on_step_finished)
	_slot.add_child(g)


func _make_game(step: Dictionary) -> Variant:
	var knife := float(_ctx.get("knife_mult", 1.0))
	match String(step.get("type", "")):
		"prep":
			var g = PrepGame.new()
			g.setup(_scaled_prep(knife), int(step.get("cuts", 1)))
			return g
		"grill":
			var g = GrillGame.new()
			g.setup(step, _cook_cfg.get("grill", {}), int(_ctx.get("stove_level", 0)), float(_ctx.get("stove_pct", 0.0)), bool(_ctx.get("timer_warn", false)))
			return g
		"fry":
			var g = FryGame.new()
			g.setup(step, _cook_cfg.get("fry", {}))
			return g
		"slice":
			var g = SliceGame.new()
			g.setup(step, _cook_cfg.get("slice", {}), knife, _cook_cfg.get("summary", {}))
			return g
		"boil":
			var g = BoilGame.new()
			g.setup(step, _cook_cfg.get("boil", {}))
			return g
		_:
			var g = PlateGame.new()
			g.setup(step, _cook_cfg.get("plate", {}))
			return g


func _scaled_prep(knife: float) -> Dictionary:
	var prep: Dictionary = _cook_cfg.get("prep", {}).duplicate()
	prep["perfect_px"] = float(prep.get("perfect_px", 7)) * knife
	prep["good_px"] = float(prep.get("good_px", 18)) * knife
	return prep


func _on_step_finished(result) -> void:
	if typeof(result) == TYPE_DICTIONARY and result.get("burnt", false):
		_pending_burnt = result
		if result.get("fire", false):
			call_deferred("_start_fire")
		else:
			call_deferred("_finish", _burnt_result())
		return
	if typeof(result) == TYPE_ARRAY:
		_judgments.append_array(result)
	else:
		_judgments.append(result)
	var slow_sec := float(_ctx.get("slow_step_sec", 0.0))
	if slow_sec > 0.0 and _clock - _step_started > slow_sec:
		_slow_steps += 1
	_result_label.text = "판정: " + ", ".join(PackedStringArray(_judgments.map(func(j): return String(j).capitalize())))
	_index += 1
	# 다음 단계는 다음 프레임에 (시그널 처리 중 노드 교체 방지)
	call_deferred("_run_step")


func _burnt_result() -> Dictionary:
	return { "burnt": true, "rescue": _pending_burnt.get("rescue", false), "fire": _pending_burnt.get("fire", false), "judgments": _judgments }


# --- 불 ---------------------------------------------------------------------

func _start_fire() -> void:
	_clear_slot()
	_mode = "fire"
	var fire_cfg: Dictionary = _cook_cfg.get("fire", {})
	_fire_left = int(fire_cfg.get("presses", 10))
	_fire_t = float(fire_cfg.get("time_limit_sec", 4))
	_result_label.text = "소화기를 연타해서 불을 꺼요!"
	fire_started.emit()


func _end_fire(success: bool) -> void:
	_mode = "cooking"
	_result_label.text = "불을 껐어요. 화구는 잠시 쓸 수 없어요." if success else "겨우 불을 껐어요… 화구는 잠시 쓸 수 없어요."
	_finish(_burnt_result())


# --- 탄 요리 대처 -----------------------------------------------------------

## options: { rescue, remake, swap } — 가능한 대처만 버튼으로 보여준다
func show_burnt_menu(options: Dictionary) -> void:
	_clear_slot()
	_active = true
	_mode = "menu"
	visible = true
	_step_label.text = "앗, 탔어요! 어떻게 할까요?"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_slot.add_child(box)
	var choices := [
		["rescue", "살리기 — 탄 부분 도려내기 (칼 1회, 성공하면 최대 2성·가격 -30%)", options.get("rescue", false)],
		["remake", "다시 만들기 — 재료 1개 더 소모", options.get("remake", false)],
		["swap", "메뉴 바꿔 권하기 — 손님 인내심 회복, 만족도 조금 감소", options.get("swap", false)],
		["cat", "길고양이에게 주기 — 재료는 잃지만 고양이와 친해져요", true],
		["discard", "버리기 — 재료 손실, 손님은 계속 기다림", true],
	]
	for c in choices:
		var b := Button.new()
		b.text = c[1]
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = not c[2]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_on_choice.bind(String(c[0])))
		box.add_child(b)


func _on_choice(action: String) -> void:
	if _mode != "menu":
		return
	if action == "rescue":
		_mode = "rescue"
		_clear_slot()
		_step_label.text = "살리기 — 탄 부분을 칼선 따라 도려내기"
		var g = PrepGame.new()
		g.setup(_scaled_prep(float(_ctx.get("knife_mult", 1.0))), 1)
		g.finished.connect(_on_rescue_finished)
		_slot.add_child(g)
		return
	_clear_slot()
	_active = false
	_mode = "idle"
	visible = false
	burnt_choice.emit(action)


func _on_rescue_finished(result) -> void:
	var j := String(result[0]) if typeof(result) == TYPE_ARRAY else String(result)
	if j == "perfect" or j == "good":
		_judgments.append(j)
		call_deferred("_finish", { "burnt": false, "judgments": _judgments, "slow_steps": _slow_steps, "rescued": true })
	else:
		_pending_burnt = { "rescue": false, "fire": false }
		call_deferred("_finish", { "burnt": true, "rescue": false, "fire": false, "judgments": _judgments, "rescue_failed": true })


func _finish(result: Dictionary) -> void:
	call_deferred("_clear_slot")
	_active = false
	_mode = "idle"
	visible = false
	done.emit(result)


func _clear_slot() -> void:
	for c in _slot.get_children():
		_slot.remove_child(c)
		c.queue_free()
