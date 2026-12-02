extends Control
## 시작 화면: 뒤에는 천천히 도는 3D 바다(수면·보트·물고기), 앞에는 Dive 로고와 메뉴.
## 새 게임 / 이어하기 / 조작법 / 설정 + 개발용 단독 테스트 버튼(작게).

const FishModel = preload("res://scenes/ocean/fish_model.gd")

@onready var label: Label = $Label

var _cam: Camera3D
var _fish: Array = []
var _t := 0.0
var _logo: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	Overlay.paused_allowed = false
	_build_backdrop()
	_build_ui()
	Sfx.stop_all_loops()
	Sfx.loop("bgm", "bgm_day", -14.0)


func _process(delta: float) -> void:
	_t += delta
	# 카메라가 천천히 보트 주위를 돈다
	var a := _t * 0.06
	_cam.look_at_from_position(Vector3(sin(a) * 14.0, 3.2, cos(a) * 14.0), Vector3(0, 0.3, 0), Vector3.UP)
	for i in _fish.size():
		var f: Node3D = _fish[i]
		var r := 4.0 + i * 0.9
		var ang := _t * (0.35 + i * 0.04) + i
		f.position = Vector3(cos(ang) * r, -1.6 - i * 0.35, sin(ang) * r)
		f.rotation.y = -ang
	_logo.position.y = 70.0 + sin(_t * 1.2) * 6.0


func _build_backdrop() -> void:
	var world := Node3D.new()
	add_child(world)
	move_child(world, 0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8fd0ea")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("cfeefa")
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color("bfe7f5")
	env.fog_density = 0.02
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_color = Color("fff1d6")
	sun.light_energy = 1.2
	world.add_child(sun)

	var sea_mesh := PlaneMesh.new()
	sea_mesh.size = Vector2(120, 120)
	sea_mesh.subdivide_width = 80
	sea_mesh.subdivide_depth = 80
	var sea := MeshInstance3D.new()
	sea.mesh = sea_mesh
	sea.material_override = Look.water()
	world.add_child(sea)

	# 보트
	var hull := BoxMesh.new()
	hull.size = Vector3(3.2, 0.7, 1.6)
	var boat := MeshInstance3D.new()
	boat.mesh = hull
	boat.material_override = Look.mat(Color("8b5a2b"))
	boat.position = Vector3(0, 0.25, 0)
	world.add_child(boat)
	var mast := BoxMesh.new()
	mast.size = Vector3(0.08, 2.2, 0.08)
	var mast_mi := MeshInstance3D.new()
	mast_mi.mesh = mast
	mast_mi.material_override = Look.mat(Color("f2efe6"))
	mast_mi.position = Vector3(0.4, 1.6, 0)
	world.add_child(mast_mi)
	var flag := BoxMesh.new()
	flag.size = Vector3(0.9, 0.5, 0.03)
	var flag_mi := MeshInstance3D.new()
	flag_mi.mesh = flag
	flag_mi.material_override = Look.mat(Color("f4a259"))
	flag_mi.position = Vector3(0.88, 2.4, 0)
	world.add_child(flag_mi)

	# 물속을 도는 물고기들 (수면이 반투명이라 비쳐 보인다)
	var kinds := [["fish", Vector3(0.25, 0.35, 0.9), "4f7ea8"], ["deep", Vector3(0.3, 0.5, 1.0), "e5989b"],
		["fish", Vector3(0.4, 0.5, 1.6), "34495e"], ["deep", Vector3(0.3, 0.5, 0.9), "f4c542"], ["squid", Vector3(0.3, 0.3, 0.9), "f2e9e4"]]
	for k in kinds:
		var model := FishModel.build(k[0], k[1], Color(k[2]), 0.3)
		var f: Node3D = model["root"]
		world.add_child(f)
		_fish.append(f)

	_cam = Camera3D.new()
	_cam.fov = 55.0
	world.add_child(_cam)
	_cam.current = true


func _build_ui() -> void:
	_logo = Label.new()
	_logo.text = "Dive"
	_logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_logo.anchor_left = 0.5
	_logo.anchor_right = 0.5
	_logo.offset_left = -400
	_logo.offset_right = 400
	_logo.position.y = 70
	_logo.add_theme_font_size_override("font_size", 120)
	_logo.add_theme_color_override("font_color", Color("fbf3e4"))
	_logo.add_theme_constant_override("outline_size", 28)
	_logo.add_theme_color_override("font_outline_color", Color("1d4e63"))
	_logo.add_theme_constant_override("shadow_offset_y", 6)
	_logo.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	add_child(_logo)

	var sub := Label.new()
	sub.text = "낮엔 잠수, 밤엔 요리"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.anchor_left = 0.5
	sub.anchor_right = 0.5
	sub.offset_left = -400
	sub.offset_right = 400
	sub.offset_top = 230
	sub.add_theme_font_size_override("font_size", 28)
	sub.add_theme_constant_override("outline_size", 10)
	sub.add_theme_color_override("font_outline_color", Color("1d4e63"))
	add_child(sub)

	var box := VBoxContainer.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -170
	box.offset_right = 170
	box.offset_top = 0
	box.offset_bottom = 260
	box.add_theme_constant_override("separation", 12)
	add_child(box)

	var new_btn := _button("새 게임", 54)
	new_btn.pressed.connect(_on_new)
	box.add_child(new_btn)
	var save_day: int = GameState.peek_save_day()
	var cont := _button("이어하기 — Day %d" % save_day if save_day > 0 else "이어하기 (저장 없음)", 54)
	cont.disabled = save_day <= 0
	cont.pressed.connect(_on_continue)
	box.add_child(cont)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var help := _button("조작법", 44)
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help.pressed.connect(func(): Overlay.show_card("조작법", Overlay.HELP_TEXT))
	row.add_child(help)
	var opts := _button("설정", 44)
	opts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opts.pressed.connect(func(): Overlay.open_settings())
	row.add_child(opts)

	# 개발용 단독 테스트 (오른쪽 아래, 작게)
	var dev := HBoxContainer.new()
	dev.anchor_left = 1.0
	dev.anchor_right = 1.0
	dev.anchor_top = 1.0
	dev.anchor_bottom = 1.0
	dev.offset_left = -260
	dev.offset_right = -16
	dev.offset_top = -48
	dev.offset_bottom = -12
	dev.modulate = Color(1, 1, 1, 0.55)
	add_child(dev)
	var dive := _button("잠수만", 32)
	dive.pressed.connect(func(): DayCycle.test_scene("morning"))
	dev.add_child(dive)
	var night := _button("영업만", 32)
	night.pressed.connect(func(): DayCycle.test_scene("night"))
	dev.add_child(night)

	# 데이터 오류가 있을 때만 왼쪽 아래에 표시
	var db = get_node("/root/DataDB")
	label.anchor_left = 0.0
	label.anchor_right = 0.0
	label.anchor_top = 1.0
	label.anchor_bottom = 1.0
	label.offset_left = 16
	label.offset_right = 700
	label.offset_top = -120
	label.offset_bottom = -12
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.add_theme_font_size_override("font_size", 14)
	if db.errors.is_empty():
		label.text = ""
	else:
		label.text = "데이터 오류 %d건:\n%s" % [db.errors.size(), "\n".join(db.errors)]
		label.modulate = Color("ff8a80")
	new_btn.grab_focus()


func _on_new() -> void:
	Sfx.play("splash", -4.0)
	DayCycle.new_game()


func _on_continue() -> void:
	Sfx.play("splash", -4.0)
	DayCycle.continue_game()


func _button(text: String, height: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_size_override("font_size", 22 if height >= 44 else 15)
	return b
