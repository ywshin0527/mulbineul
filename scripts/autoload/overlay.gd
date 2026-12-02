extends CanvasLayer
## 화면 위 공용 레이어 (오토로드 이름: Overlay)
##  - 장면 전환 페이드, "Day N · 아침" 타이틀 카드
##  - Esc 일시정지 메뉴 (계속하기 · 설정 · 조작법 · 처음 화면)
##  - 튜토리얼 카드, 떠오르는 글자(팝업), 화면 번쩍임
## 일시정지 중에도 움직이도록 PROCESS_MODE_ALWAYS.

signal resumed

const HELP_TEXT := """[아침 · 잠수]
WASD 이동 · 마우스 시점 · Space/Ctrl 위/아래 · Shift 대시(산소 2배)
1~4 또는 휠: 뜰채 · 작살총 · 덫 · 맨손 / E·클릭: 사용 / Q: 가방 마지막 물고기 놓아주기
보트(노란 줄)로 돌아오면 산소가 차고 물고기가 보관돼요. 산소가 0이면 가방 물고기 절반을 잃어요.

[저녁 · 메뉴판]
아이스박스 재고를 보고 메뉴를 최대 4개. 오늘 잡은 희귀 물고기 요리는 '오늘의 특선' +30%.

[밤 · 영업]
주문표 [조리] → 미니게임 → [서빙]. 손님 머리 위 ■ 막대가 인내심.
손질: 점선 드래그 · 굽기: 1/2/3 불, Space 뒤집기 · 튀기기: Space 누르고 있기
썰기·젓기·불 끄기: Space · 플레이팅: 빨간 원 클릭 · [반찬]: 하루 3번 인내심 회복

[정산]
매일 빚을 갚아요 (3일 연속 못 갚으면 파산). 상점에서 장비·주방·식당 업그레이드.
30일 차 밤은 바다 축제 요리 대회!"""

var paused_allowed := false       # 잠수·영업 씬에서만 Esc 일시정지
var _fade: ColorRect
var _card: Label
var _flash: ColorRect
var _pause: PanelContainer
var _pause_box: VBoxContainer
var _popups: Control
var _busy := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_popups = Control.new()
	_popups.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popups.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_popups)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 0, 0, 0)
	add_child(_flash)

	_card = Label.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.add_theme_font_size_override("font_size", 56)
	_card.add_theme_constant_override("outline_size", 12)
	_card.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_card.modulate.a = 0.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)

	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color("0b1a2a")
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	_build_pause()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and (paused_allowed or _pause.visible):
		toggle_pause()
		get_viewport().set_input_as_handled()


# --- 전환 ---------------------------------------------------------------------

## 페이드 아웃 → 장면 교체 → 페이드 인
func change_scene(path: String) -> void:
	if _busy:
		return
	_busy = true
	paused_allowed = false
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.35)
	await tw.finished
	get_tree().paused = false
	_pause.visible = false
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	var tw2 := create_tween()
	tw2.tween_property(_fade, "modulate:a", 0.0, 0.45)
	await tw2.finished
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false


func title_card(text: String) -> void:
	_card.text = text
	var tw := create_tween()
	tw.tween_property(_card, "modulate:a", 1.0, 0.4)
	tw.tween_interval(1.3)
	tw.tween_property(_card, "modulate:a", 0.0, 0.6)


func flash(color: Color = Color(1, 0.1, 0.1), strength: float = 0.35) -> void:
	_flash.color = Color(color.r, color.g, color.b, strength)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.0, 0.4)


## 화면 좌표에 떠오르는 글자
func popup(text: String, screen_pos: Vector2, color: Color = Color("ffe08a"), size: int = 26) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popups.add_child(l)
	l.position = screen_pos - Vector2(l.get_minimum_size().x / 2.0, 0)
	l.scale = Vector2(0.6, 0.6)
	l.pivot_offset = l.get_minimum_size() / 2.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y - 60.0, 1.1).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.6)
	tw.chain().tween_callback(l.queue_free)


## 화면 가운데 위쪽에 띄우는 팝업
func popup_center(text: String, color: Color = Color("ffe08a"), size: int = 30) -> void:
	var vs := get_viewport().get_visible_rect().size
	popup(text, Vector2(vs.x / 2.0, vs.y * 0.38), color, size)


# --- 일시정지 · 설정 · 조작법 -------------------------------------------------

func toggle_pause() -> void:
	if _pause.visible:
		_pause.visible = false
		get_tree().paused = false
		resumed.emit()
	else:
		_show_pause_main()
		_pause.visible = true
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## 튜토리얼·조작법 카드 (일시정지 상태로 띄우고 확인을 누르면 계속)
func show_card(title: String, body: String) -> void:
	_clear_pause()
	_pause_box.add_child(_title(title))
	var l := Label.new()
	l.text = body
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(640, 0)
	_pause_box.add_child(l)
	_pause_box.add_child(_btn("알겠어요!", toggle_pause))
	_pause.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _build_pause() -> void:
	_pause = PanelContainer.new()
	_pause.anchor_left = 0.5
	_pause.anchor_right = 0.5
	_pause.anchor_top = 0.5
	_pause.anchor_bottom = 0.5
	_pause.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause.visible = false
	add_child(_pause)
	move_child(_pause, _fade.get_index())
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 24)
	_pause.add_child(margin)
	_pause_box = VBoxContainer.new()
	_pause_box.add_theme_constant_override("separation", 12)
	margin.add_child(_pause_box)


func _clear_pause() -> void:
	for c in _pause_box.get_children():
		c.visible = false
		c.queue_free()


func _show_pause_main() -> void:
	_clear_pause()
	_pause_box.add_child(_title("일시정지"))
	_pause_box.add_child(_btn("계속하기", toggle_pause))
	_pause_box.add_child(_btn("설정", _show_settings))
	_pause_box.add_child(_btn("조작법", func(): show_card("조작법", HELP_TEXT)))
	_pause_box.add_child(_btn("처음 화면 (오늘 진행은 저장 안 됨)", _on_quit))


## 설정 화면 (시작 화면에서도 사용)
func open_settings() -> void:
	_show_settings()
	_pause.visible = true
	get_tree().paused = true


func _show_settings() -> void:
	_clear_pause()
	_pause_box.add_child(_title("설정"))
	_pause_box.add_child(_slider("배경음", Settings.music_volume, 0.0, 1.0, _on_music))
	_pause_box.add_child(_slider("효과음", Settings.sfx_volume, 0.0, 1.0, _on_sfx))
	_pause_box.add_child(_slider("마우스 감도", Settings.mouse_mult, 0.3, 2.0, _on_mouse))
	var fs := CheckBox.new()
	fs.text = "전체화면"
	fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(_on_fullscreen)
	_pause_box.add_child(fs)
	_pause_box.add_child(_btn("확인", _on_settings_ok))


func _on_quit() -> void:
	_pause.visible = false
	get_tree().paused = false
	DayCycle.quit_to_menu()


func _on_music(v: float) -> void:
	Settings.music_volume = v
	Settings.apply()


func _on_sfx(v: float) -> void:
	Settings.sfx_volume = v
	Settings.apply()
	Sfx.play("good")


func _on_mouse(v: float) -> void:
	Settings.mouse_mult = v


func _on_fullscreen(on: bool) -> void:
	Settings.fullscreen = on
	Settings.apply()


func _on_settings_ok() -> void:
	Settings.save_settings()
	toggle_pause()


func _slider(label: String, value: float, lo: float, hi: float, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(140, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(300, 24)
	s.value_changed.connect(on_change)
	row.add_child(s)
	return row


func _title(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 32)
	return l


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 46)
	b.pressed.connect(cb)
	return b
