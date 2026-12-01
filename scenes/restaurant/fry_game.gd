extends Control
## 튀기기: Space(또는 버튼)를 누르고 있으면 기름이 데워지고, 떼면 식는다.
## 초록 구간에서 sec초를 채우면 끝. 초록 유지 비율로 판정. 빨강에 오래 있으면 탄다.

signal finished(result)

const KitchenRules = preload("res://scripts/core/kitchen_rules.gd")
const W := 600.0
const H := 220.0

var cfg: Dictionary = {}
var target_sec := 5.0
var temp := 0.3
var progress := 0.0
var _total := 0.0
var _green := 0.0
var _red := 0.0
var _done := false
var _btn: Button
var _info: Label


func setup(step: Dictionary, fry_cfg: Dictionary) -> void:
	cfg = fry_cfg
	target_sec = float(step.get("sec", 5))


func _ready() -> void:
	custom_minimum_size = Vector2(W, H)
	temp = float(cfg.get("start_temp", 0.3))
	_info = Label.new()
	_info.position = Vector2(40, 4)
	_info.size = Vector2(520, 24)
	add_child(_info)
	_btn = Button.new()
	_btn.text = "Space 누르고 있기 — 불 올리기"
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.position = Vector2(330, 150)
	_btn.size = Vector2(240, 40)
	add_child(_btn)


func _process(delta: float) -> void:
	if _done:
		return
	var heating := Input.is_key_pressed(KEY_SPACE) or _btn.button_pressed
	var rate := float(cfg.get("heat_rate", 0.22)) if heating else -float(cfg.get("cool_rate", 0.15))
	temp = clampf(temp + rate * delta, 0.0, 1.0)
	_total += delta
	var zone := KitchenRules.fry_zone(temp, float(cfg.get("green_start", 0.45)), float(cfg.get("green_end", 0.65)), float(cfg.get("red_start", 0.85)))
	if zone == "green":
		_green += delta
		progress += delta
	elif zone == "hot":
		progress += delta * 0.5
	elif zone == "red":
		_red += delta
	_info.text = "튀김 %.1f / %.1f초 · %s" % [progress, target_sec, {"cold": "기름이 차가워요", "green": "좋아요!", "hot": "조금 뜨거워요", "red": "너무 뜨거워요!"}[zone]]
	if _red >= float(cfg.get("burn_sec", 1.5)):
		_finish({ "burnt": true, "rescue": true, "fire": false })
	elif progress >= target_sec or _total >= float(cfg.get("time_limit_sec", 16)):
		_finish(KitchenRules.judge_ratio(_green / maxf(_total, 0.01), float(cfg.get("perfect_ratio", 0.8)), float(cfg.get("good_ratio", 0.55))))
	queue_redraw()


func _draw() -> void:
	# 냄비와 기름
	draw_rect(Rect2(60, 40, 220, 140), Color("3a3a3a"))
	draw_rect(Rect2(70, 60, 200, 110), Color("e0a82e").lerp(Color("8c3b0a"), temp))
	draw_rect(Rect2(110, 95, 120, 40), Color("d9a066").lerp(Color("6b3a1a"), clampf(progress / target_sec, 0.0, 1.0)))
	# 온도 게이지 (세로): 아래 차가움 → 위 뜨거움
	var gx := 300.0
	var gy := 40.0
	var gh := 140.0
	var gs := float(cfg.get("green_start", 0.45))
	var ge := float(cfg.get("green_end", 0.65))
	var rs := float(cfg.get("red_start", 0.85))
	draw_rect(Rect2(gx, gy, 20, gh * (1.0 - rs)), Color("e4572e"))
	draw_rect(Rect2(gx, gy + gh * (1.0 - rs), 20, gh * (rs - ge)), Color("f2c14e"))
	draw_rect(Rect2(gx, gy + gh * (1.0 - ge), 20, gh * (ge - gs)), Color("4caf50"))
	draw_rect(Rect2(gx, gy + gh * (1.0 - gs), 20, gh * gs), Color("5c7aa8"))
	draw_rect(Rect2(gx - 4, gy + gh * (1.0 - temp) - 2, 28, 4), Color.WHITE)
	# 진행 막대
	draw_rect(Rect2(340, 110, 220, 14), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(340, 110, 220 * clampf(progress / target_sec, 0.0, 1.0), 14), Color("ffd23f"))


func _finish(result) -> void:
	if _done:
		return
	_done = true
	finished.emit(result)
