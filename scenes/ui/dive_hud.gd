extends CanvasLayer
## 잠수 HUD: 좌상단 산소, 우상단 시계·수심, 하단 가방 칸, 산소 경고 비네팅,
## 뜰채 타이밍 바, 아침 결과 화면. 노드는 전부 코드로 만든다.

signal restart_requested
signal menu_requested

const NET_W := 420.0
const SLOT := 40.0
const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float intensity = 0.0;
void fragment() {
	float d = length(UV - vec2(0.5)) * 1.45;
	COLOR = vec4(0.55, 0.0, 0.05, smoothstep(0.45, 1.0, d) * intensity);
}
"""

var _root: Control
var _oxy_bar: ProgressBar
var _oxy_fill: StyleBoxFlat
var _status: Label
var _bag_box: HBoxContainer
var _bag_label: Label
var _prompt: Label
var _tool: Label
var _msg: Label
var _msg_t := 0.0
var _vig_mat: ShaderMaterial
var _net_panel: Control
var _net_zone: ColorRect
var _net_perfect: ColorRect
var _net_needle: ColorRect
var _results: PanelContainer
var _results_title: Label
var _results_body: Label
var _primary_btn: Button
var _secondary_btn: Button


func setup(bag_cap: int) -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_root, 0, 0, 1, 1, 0, 0, 0, 0)
	add_child(_root)

	# 산소 경고 비네팅
	var vig := ColorRect.new()
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(vig, 0, 0, 1, 1, 0, 0, 0, 0)
	var shader := Shader.new()
	shader.code = VIGNETTE_SHADER
	_vig_mat = ShaderMaterial.new()
	_vig_mat.shader = shader
	vig.material = _vig_mat
	_root.add_child(vig)

	# 산소 게이지 (좌상단)
	var oxy_box := VBoxContainer.new()
	_place(oxy_box, 0, 0, 0, 0, 20, 16, 300, 70)
	_root.add_child(oxy_box)
	oxy_box.add_child(_label("산소", 18))
	_oxy_bar = ProgressBar.new()
	_oxy_bar.custom_minimum_size = Vector2(280, 22)
	_oxy_bar.show_percentage = false
	_oxy_fill = StyleBoxFlat.new()
	_oxy_fill.bg_color = Color("4cd3a5")
	_oxy_fill.set_corner_radius_all(6)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.4)
	bg.set_corner_radius_all(6)
	_oxy_bar.add_theme_stylebox_override("fill", _oxy_fill)
	_oxy_bar.add_theme_stylebox_override("background", bg)
	oxy_box.add_child(_oxy_bar)

	# 시계·수심 (우상단)
	_status = _label("", 22)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_status, 1, 0, 1, 0, -360, 16, -20, 110)
	_root.add_child(_status)

	# 메시지 (상단 중앙)
	_msg = _label("", 20)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_msg, 0.5, 0, 0.5, 0, -450, 70, 450, 110)
	_root.add_child(_msg)

	# 조준점
	var cross := _label("+", 22)
	cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cross.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(cross, 0.5, 0.5, 0.5, 0.5, -12, -16, 12, 16)
	_root.add_child(cross)

	# 행동 안내 (하단 중앙)
	_prompt = _label("", 20)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_prompt, 0.5, 1, 0.5, 1, -350, -130, 350, -95)
	_root.add_child(_prompt)

	# 가방 (하단)
	_bag_box = HBoxContainer.new()
	_bag_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_bag_box.add_theme_constant_override("separation", 4)
	_place(_bag_box, 0.5, 1, 0.5, 1, -400, -80, 400, -80 + SLOT)
	_root.add_child(_bag_box)
	_bag_label = _label("", 16)
	_bag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_bag_label, 0.5, 1, 0.5, 1, -200, -36, 200, -12)
	_root.add_child(_bag_label)

	# 도구 (하단 중앙, 가방 위)
	_tool = _label("", 17)
	_tool.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_tool, 0.5, 1, 0.5, 1, -400, -165, 400, -135)
	_root.add_child(_tool)

	# 조작 안내 (좌하단)
	var help := _label("WASD 이동 · Space/Ctrl 상승/하강 · Shift 대시\n1~4/휠 도구 · E/클릭 사용 · Q 놓아주기 · Esc 마우스", 14)
	help.modulate = Color(1, 1, 1, 0.75)
	_place(help, 0, 1, 0, 1, 20, -60, 520, -12)
	_root.add_child(help)

	_build_net_panel()
	_build_results()
	update_bag([], bag_cap)


func _process(delta: float) -> void:
	if _msg_t > 0.0:
		_msg_t -= delta
		_msg.modulate.a = clampf(_msg_t, 0.0, 1.0)


func show_message(text: String, seconds: float = 3.0) -> void:
	_msg.text = text
	_msg_t = seconds
	_msg.modulate.a = 1.0


func set_prompt(text: String) -> void:
	_prompt.text = text


func set_tool(text: String) -> void:
	_tool.text = text


func update_status(oxygen: float, oxygen_max: float, depth: float, clock: String, at_boat: bool, zone_name: String = "") -> void:
	_oxy_bar.max_value = oxygen_max
	_oxy_bar.value = oxygen
	var ratio := oxygen / oxygen_max if oxygen_max > 0.0 else 0.0
	if ratio > 0.5:
		_oxy_fill.bg_color = Color("4cd3a5")
	elif ratio > 0.25:
		_oxy_fill.bg_color = Color("f2c14e")
	else:
		_oxy_fill.bg_color = Color("e4572e")
	var text := "%s\n%s · 수심 %.1f m" % [clock, zone_name, depth]
	if at_boat:
		text += "\n[보트]"
	_status.text = text
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 1000.0 * 6.0)
	_vig_mat.set_shader_parameter("intensity", clampf((0.25 - ratio) / 0.25, 0.0, 1.0) * pulse)


## bag: [{ "fish": id, "size": int }, ...]
func update_bag(bag: Array, capacity: int) -> void:
	for c in _bag_box.get_children():
		_bag_box.remove_child(c)
		c.queue_free()
	var slots: Array = []
	for n in capacity:
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(SLOT, SLOT)
		r.color = Color(0, 0, 0, 0.35)
		_bag_box.add_child(r)
		slots.append(r)
	var i := 0
	var fish_ai: Dictionary = DataDB.dive.get("fish_ai", {})
	for it in bag:
		var id := String(it.get("fish", ""))
		var color := Color(String(fish_ai.get(id, {}).get("color", "#cccccc")))
		var size := int(it.get("size", 1))
		for k in size:
			if i + k < slots.size():
				slots[i + k].color = color
		if i < slots.size():
			var name_label := _label(String(DataDB.get_fish(id).get("name", "?")).left(2), 13)
			name_label.size = Vector2(SLOT, SLOT)
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			slots[i].add_child(name_label)
		i += size
	_bag_label.text = "가방 %d / %d칸" % [i, capacity]


func show_net(on: bool) -> void:
	_net_panel.visible = on


func update_net(needle: float, zone_center: float, zone_width: float, perfect_ratio: float) -> void:
	_net_zone.position.x = (zone_center - zone_width / 2.0) * NET_W
	_net_zone.size.x = zone_width * NET_W
	var pw := zone_width * perfect_ratio
	_net_perfect.position.x = (zone_center - pw / 2.0) * NET_W
	_net_perfect.size.x = pw * NET_W
	_net_needle.position.x = needle * NET_W - 2.0


func show_results(title: String, lines: PackedStringArray, primary: String = "다시 잠수", secondary: String = "처음 화면") -> void:
	_primary_btn.text = primary
	_secondary_btn.text = secondary
	_results_title.text = title
	_results_body.text = "\n".join(lines)
	_results.visible = true
	show_net(false)
	set_prompt("")


# --- 만들기 -------------------------------------------------------------

func _build_net_panel() -> void:
	_net_panel = Control.new()
	_net_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_net_panel, 0.5, 0.5, 0.5, 0.5, -NET_W / 2.0, 60, NET_W / 2.0, 140)
	_root.add_child(_net_panel)
	var title := _label("뜰채! 바늘이 초록에 올 때 E / 클릭", 18)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size = Vector2(NET_W, 26)
	_net_panel.add_child(title)
	var bar := ColorRect.new()
	bar.color = Color(0, 0, 0, 0.55)
	bar.position = Vector2(0, 34)
	bar.size = Vector2(NET_W, 26)
	_net_panel.add_child(bar)
	_net_zone = ColorRect.new()
	_net_zone.color = Color("6fcf73")
	_net_zone.position = Vector2(0, 34)
	_net_zone.size = Vector2(60, 26)
	_net_panel.add_child(_net_zone)
	_net_perfect = ColorRect.new()
	_net_perfect.color = Color("2f9e44")
	_net_perfect.position = Vector2(0, 34)
	_net_perfect.size = Vector2(20, 26)
	_net_panel.add_child(_net_perfect)
	_net_needle = ColorRect.new()
	_net_needle.color = Color.WHITE
	_net_needle.position = Vector2(0, 28)
	_net_needle.size = Vector2(4, 38)
	_net_panel.add_child(_net_needle)
	_net_panel.visible = false


func _build_results() -> void:
	_results = PanelContainer.new()
	_place(_results, 0.5, 0.5, 0.5, 0.5, -280, -200, 280, 200)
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
	again.text = "다시 잠수"
	again.pressed.connect(func(): restart_requested.emit())
	buttons.add_child(again)
	_primary_btn = again
	var menu := Button.new()
	menu.text = "처음 화면"
	menu.pressed.connect(func(): menu_requested.emit())
	buttons.add_child(menu)
	_secondary_btn = menu
	_results.visible = false


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", 6)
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
