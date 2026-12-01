extends CanvasLayer
## 식당 HUD: 상단 시계·돈·매출, 좌측 아이스박스·메뉴, 우측 주문표(조리/서빙 버튼),
## 하단 조리 창, 메시지, 영업 결과. 노드는 전부 코드로 만든다.

signal cook_requested(ticket_id: int)
signal serve_requested(ticket_id: int)
signal side_dish_requested(ticket_id: int)
signal restart_requested
signal menu_requested

const CookOverlay = preload("res://scenes/restaurant/cook_overlay.gd")

var cook_overlay: PanelContainer

var _root: Control
var _top: Label
var _stock: Label
var _tickets_box: VBoxContainer
var _msg: Label
var _msg_t := 0.0
var _results: PanelContainer
var _results_title: Label
var _results_body: Label
var _primary_btn: Button
var _secondary_btn: Button
var _bars := {}                  # ticket id -> ProgressBar


func setup() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_root, 0, 0, 1, 1, 0, 0, 0, 0)
	add_child(_root)

	_top = _label("", 22)
	_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_top, 0.5, 0, 0.5, 0, -400, 10, 400, 44)
	_root.add_child(_top)

	_msg = _label("", 20)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_msg, 0.5, 0, 0.5, 0, -450, 48, 450, 82)
	_root.add_child(_msg)

	# 좌측: 아이스박스·메뉴
	var left := _panel()
	_place(left, 0, 0, 0, 0, 12, 12, 262, 320)
	_root.add_child(left)
	_stock = _label("", 16)
	left.add_child(_stock)

	# 우측: 주문표
	var right := _panel()
	_place(right, 1, 0, 1, 1, -312, 12, -12, -12)
	_root.add_child(right)
	var rv := VBoxContainer.new()
	right.add_child(rv)
	rv.add_child(_label("주문", 20))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rv.add_child(scroll)
	_tickets_box = VBoxContainer.new()
	_tickets_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tickets_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_tickets_box)

	# 조작 안내
	var help := _label("주문표 [조리] → 미니게임 → [서빙] · [반찬]은 하루 3번 인내심 회복\n손질: 점선 드래그 · 굽기: 1/2/3 불, Space 뒤집기 · 튀기기: Space 누르고 있기 · 썰기·젓기·불 끄기: Space", 14)
	help.modulate = Color(1, 1, 1, 0.8)
	_place(help, 0, 1, 0, 1, 16, -56, 620, -10)
	_root.add_child(help)

	# 조리 창 (하단 중앙)
	cook_overlay = CookOverlay.new()
	_place(cook_overlay, 0.5, 1, 0.5, 1, -330, -400, 290, -64)
	_root.add_child(cook_overlay)

	_build_results()


func _process(delta: float) -> void:
	if _msg_t > 0.0:
		_msg_t -= delta
		_msg.modulate.a = clampf(_msg_t, 0.0, 1.0)


func show_message(text: String, seconds: float = 3.0) -> void:
	_msg.text = text
	_msg_t = seconds
	_msg.modulate.a = 1.0


func update_top(clock: String, money: int, sales: int, served: int) -> void:
	_top.text = "%s   ·   소지금 %dG   ·   오늘 매출 %dG   ·   서빙 %d명" % [clock, money, sales, served]


## stock_lines: 좌측 패널에 보여줄 줄들
func update_stock(stock_lines: PackedStringArray) -> void:
	_stock.text = "\n".join(stock_lines)


## tickets: restaurant.gd 의 주문표 배열.
## cook_block(ticket) -> String: 조리할 수 없는 이유 (빈 문자열이면 조리 가능)
## side_left: 오늘 남은 서비스 반찬 수
func refresh_tickets(tickets: Array, cooking_busy: bool, cook_block: Callable, side_left: int = 0) -> void:
	for c in _tickets_box.get_children():
		_tickets_box.remove_child(c)
		c.queue_free()
	_bars.clear()
	if tickets.is_empty():
		_tickets_box.add_child(_label("손님을 기다리는 중…", 16))
		return
	for t in tickets:
		var card := _panel()
		var vb := VBoxContainer.new()
		card.add_child(vb)
		var title := "테이블 %d · %s" % [int(t["table"]) + 1, t["customer_name"]]
		vb.add_child(_label(title, 15))
		var dish := String(t["recipe_name"])
		if t["state"] == "ready":
			dish += "  (%d성 완성)" % int(t["stars"])
		vb.add_child(_label(dish, 18))
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(250, 10)
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.step = 0.0
		vb.add_child(bar)
		_bars[t["id"]] = bar
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		var id := int(t["id"])
		match String(t["state"]):
			"waiting":
				var reason: String = cook_block.call(t)
				btn.text = "조리" if reason == "" else reason
				btn.disabled = cooking_busy or reason != ""
				btn.pressed.connect(func(): cook_requested.emit(id))
			"cooking":
				btn.text = "조리 중…"
				btn.disabled = true
			"ready":
				btn.text = "서빙"
				btn.pressed.connect(func(): serve_requested.emit(id))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(btn)
		if t["state"] in ["waiting", "cooking"] and side_left > 0:
			var side := Button.new()
			side.focus_mode = Control.FOCUS_NONE
			side.text = "반찬 (%d)" % side_left
			side.tooltip_text = "서비스 반찬: 인내심 회복"
			side.pressed.connect(func(): side_dish_requested.emit(id))
			row.add_child(side)
		vb.add_child(row)
		_tickets_box.add_child(card)


## 매 프레임 인내심 막대만 갱신
func update_ticket_bars(tickets: Array) -> void:
	for t in tickets:
		var bar = _bars.get(t["id"])
		var c = t["customer"]
		if bar != null and c != null and is_instance_valid(c):
			var r: float = c.patience_ratio()
			bar.value = r
			bar.modulate = Color("8ee58e") if r > 0.5 else (Color("f2c14e") if r > 0.25 else Color("ff6b5b"))


func show_results(title: String, lines: PackedStringArray, primary: String = "다시 영업", secondary: String = "처음 화면") -> void:
	_primary_btn.text = primary
	_secondary_btn.text = secondary
	_results_title.text = title
	_results_body.text = "\n".join(lines)
	_results.visible = true
	cook_overlay.abort()


func _build_results() -> void:
	_results = PanelContainer.new()
	_place(_results, 0.5, 0.5, 0.5, 0.5, -280, -220, 280, 220)
	_root.add_child(_results)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 20)
	_results.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	margin.add_child(vb)
	_results_title = _label("", 26)
	_results_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_results_title)
	_results_body = _label("", 18)
	_results_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_results_body)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	vb.add_child(buttons)
	var again := Button.new()
	again.text = "다시 영업"
	again.pressed.connect(func(): restart_requested.emit())
	buttons.add_child(again)
	_primary_btn = again
	var menu := Button.new()
	menu.text = "처음 화면"
	menu.pressed.connect(func(): menu_requested.emit())
	buttons.add_child(menu)
	_secondary_btn = menu
	_results.visible = false


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.05, 0.78)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	return p


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	return l


func _place(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, o_r: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = o_r
	c.offset_bottom = ob
