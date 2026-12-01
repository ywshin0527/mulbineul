extends Node3D
## 아침 잠수 씬 (M1): 얕은 산호초 1구역.
## 산소·가방·뜰채 포획·보트 귀환·강제 귀환·아침 타이머를 관리한다.
## 월드와 물고기는 코드로 만든다. 수치는 data/dive.json.

const DiveRules = preload("res://scripts/core/dive_rules.gd")
const Scoring = preload("res://scripts/core/scoring.gd")
const FishScript = preload("res://scenes/ocean/fish.gd")
const DiverScript = preload("res://scenes/ocean/diver.gd")
const HudScript = preload("res://scenes/ui/dive_hud.gd")

const ZONE_ID := "shallow_reef"
const BOAT_POS := Vector3(0, 0, 0)
const BOAT_SPAWN := Vector3(0, -0.5, 2.0)
const BOAT_RADIUS := 3.0
const SURFACE_COLOR := Color("1b7f99")
const DEEP_COLOR := Color("0d3f5c")


class School:
	var center := Vector3.ZERO
	var target := Vector3.ZERO
	var speed := 1.0


var cfg: Dictionary
var zone_half := 35.0
var floor_y := -15.0
var env: Environment
var diver
var hud
var fishes: Array = []
var schools: Array = []          # [{ "school": School, "ai": Dictionary }]
var rng := RandomNumberGenerator.new()

var oxygen := 100.0
var oxygen_max := 100.0
var bag: Array = []              # [{ "fish": id, "size": int }]
var bag_cap := 8
var today_banked: Array = []     # 오늘 보트에 보관한 물고기 id
var elapsed := 0.0
var morning_over := false

# 뜰채 미니게임
var net_target = null
var net_t := 0.0
var net_zone_center := 0.5
var net_zone_width := 0.3


func _ready() -> void:
	rng.randomize()
	cfg = DataDB.dive
	var zone: Dictionary = cfg["zones"][ZONE_ID]
	zone_half = float(zone["size"]) / 2.0
	floor_y = -float(zone["floor_depth"])

	var ox: Dictionary = cfg["oxygen"]
	oxygen_max = DiveRules.max_oxygen(float(ox["max"]), _level("oxygen_tank"),
		float(DataDB.upgrades["oxygen_tank"]["effect"]["max_oxygen_pct_per_level"]))
	oxygen = oxygen_max
	bag_cap = DiveRules.bag_capacity(int(cfg["bag_slots_base"]), _level("bag"),
		int(DataDB.upgrades["bag"]["effect"]["slots_per_level"]))

	_build_world()
	diver = DiverScript.new()
	diver.setup(cfg["movement"])
	diver.position = BOAT_SPAWN
	add_child(diver)
	_spawn_fish()

	hud = HudScript.new()
	add_child(hud)
	hud.setup(bag_cap)
	hud.restart_requested.connect(_on_results_primary)
	hud.menu_requested.connect(func(): DayCycle.quit_to_menu())
	hud.show_message("Day %d · 06:00 — 잠수 시작! 보트로 돌아오면 산소가 차고 잡은 물고기가 보관돼요." % GameState.day, 5.0)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if morning_over:
		return
	elapsed += delta
	var progress := elapsed / float(cfg["morning_real_sec"])

	_update_schools(delta)
	var ppos: Vector3 = diver.global_position
	var speed_ratio: float = diver.velocity.length() / float(cfg["movement"]["dash_speed"])
	for f in fishes:
		f.update(delta, ppos, speed_ratio)

	var depth := maxf(0.0, -ppos.y)
	var at_boat := _is_at_boat()
	var ox: Dictionary = cfg["oxygen"]
	if at_boat:
		oxygen = minf(oxygen_max, oxygen + float(ox["refill_per_sec"]) * delta)
		if not bag.is_empty():
			_bank_bag()
	else:
		oxygen -= DiveRules.oxygen_drain(float(ox["base_drain_per_sec"]), depth,
			float(ox["depth_factor"]), diver.is_dashing(), float(ox["dash_mult"])) * delta
		if oxygen <= 0.0:
			_forced_return()

	var net_cfg: Dictionary = cfg["net"]
	if net_target != null:
		net_t += delta
		hud.update_net(_needle(), net_zone_center, net_zone_width, float(net_cfg["perfect_ratio"]))
		if net_t * float(net_cfg["needle_speed"]) > float(net_cfg["timeout_sweeps"]):
			_resolve_net("bad")

	# 깊어질수록 어둡고 안개가 짙어진다
	var tint := clampf(depth / -floor_y, 0.0, 1.0)
	var water := SURFACE_COLOR.lerp(DEEP_COLOR, tint)
	env.background_color = water
	env.fog_light_color = water
	env.fog_density = lerpf(0.025, 0.05, tint)

	hud.update_status(oxygen, oxygen_max, depth,
		DiveRules.clock_text(progress, int(cfg["clock_start_min"]), int(cfg["clock_end_min"])), at_boat)
	hud.set_prompt(_prompt_text(at_boat))

	if progress >= 1.0:
		_end_morning()


func _unhandled_input(event: InputEvent) -> void:
	if morning_over:
		return
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			_on_interact()
		return
	if event.is_action_pressed("interact"):
		_on_interact()
	elif event.is_action_pressed("drop_item"):
		_drop_last()


# --- 뜰채 ---------------------------------------------------------------

func _on_interact() -> void:
	var net_cfg: Dictionary = cfg["net"]
	if net_target != null:
		_resolve_net(DiveRules.judge_timing(_needle(), net_zone_center, net_zone_width, float(net_cfg["perfect_ratio"])))
		return
	var f = _find_net_target()
	if f == null:
		hud.show_message("뜰채가 닿는 곳에 물고기가 없어요", 1.5)
		return
	var size := int(DataDB.get_fish(f.fish_id)["size"])
	if not DiveRules.can_fit(bag, size, bag_cap):
		hud.show_message("가방이 가득 찼어요 — Q로 마지막 물고기를 놓아줄 수 있어요")
		return
	net_target = f
	f.held = true
	net_t = 0.0
	net_zone_width = DiveRules.net_zone_width(f.startle, float(net_cfg["zone_width_calm"]), float(net_cfg["zone_width_startled"]))
	var margin := net_zone_width / 2.0 + 0.05
	net_zone_center = rng.randf_range(margin, 1.0 - margin)
	diver.frozen = true
	hud.show_net(true)


func _needle() -> float:
	return pingpong(net_t * float(cfg["net"]["needle_speed"]), 1.0)


func _resolve_net(judgment: String) -> void:
	var f = net_target
	net_target = null
	diver.frozen = false
	hud.show_net(false)
	if f == null or not is_instance_valid(f):
		return
	var fd: Dictionary = DataDB.get_fish(f.fish_id)
	if DiveRules.is_caught(judgment):
		bag.append({ "fish": f.fish_id, "size": int(fd["size"]) })
		var first: bool = GameState.register_dex(f.fish_id)
		fishes.erase(f)
		f.queue_free()
		hud.update_bag(bag, bag_cap)
		hud.show_message("%s! %s 포획%s" % [judgment.capitalize(), fd["name"], "  (도감 등록!)" if first else ""])
	else:
		f.held = false
		f.start_flee(diver.global_position, true)
		hud.show_message("Bad… %s를 놓쳤어요!" % fd["name"])


func _cancel_net() -> void:
	if net_target != null and is_instance_valid(net_target):
		net_target.held = false
	net_target = null
	diver.frozen = false
	hud.show_net(false)


func _find_net_target():
	var reach := float(cfg["net"]["range"])
	var cam_fwd: Vector3 = -diver.camera.global_transform.basis.z
	var best = null
	var best_d := reach
	for f in fishes:
		if f.held or f.is_fleeing():
			continue
		if DataDB.get_fish(f.fish_id).get("tool", "") != "net":
			continue
		var to: Vector3 = f.global_position - diver.global_position
		var d := to.length()
		if d > best_d:
			continue
		if d > 0.5 and cam_fwd.dot(to / d) < 0.2:
			continue
		best = f
		best_d = d
	return best


func _prompt_text(at_boat: bool) -> String:
	if net_target != null:
		return ""
	if at_boat:
		return "보트 — 산소 충전 중"
	var f = _find_net_target()
	if f != null:
		return "[E] 뜰채로 잡기 — %s" % DataDB.get_fish(f.fish_id)["name"]
	return ""


# --- 가방·보트·귀환 -------------------------------------------------------

func _drop_last() -> void:
	if bag.is_empty() or net_target != null:
		return
	var it: Dictionary = bag.pop_back()
	hud.update_bag(bag, bag_cap)
	hud.show_message("%s를 놓아줬어요" % DataDB.get_fish(it["fish"])["name"], 1.5)


func _is_at_boat() -> bool:
	var p: Vector3 = diver.global_position
	return Vector2(p.x - BOAT_POS.x, p.z - BOAT_POS.z).length() < BOAT_RADIUS and p.y > -1.5


func _bank_bag() -> void:
	for it in bag:
		GameState.add_fish(it["fish"])
		today_banked.append(it["fish"])
		GameState.today["caught"].append(it["fish"])
	var n := bag.size()
	bag.clear()
	hud.update_bag(bag, bag_cap)
	hud.show_message("보트에 %d마리 보관했어요" % n, 2.0)


func _forced_return() -> void:
	_cancel_net()
	var keep := Scoring.forced_return_keep_count(bag.size())
	var lost := bag.size() - keep
	bag = bag.slice(0, keep)
	diver.teleport(BOAT_SPAWN)
	oxygen = oxygen_max
	hud.update_bag(bag, bag_cap)
	hud.show_message("산소 부족! 강제 귀환 — 물고기 %d마리를 잃었어요" % lost, 4.0)


func _end_morning() -> void:
	morning_over = true
	_cancel_net()
	if not bag.is_empty():
		_bank_bag()
	diver.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var counts := {}
	for id in today_banked:
		counts[id] = int(counts.get(id, 0)) + 1
	var lines := PackedStringArray()
	var total := 0
	for id in counts:
		var fd: Dictionary = DataDB.get_fish(id)
		var value := int(fd["base_price"]) * int(counts[id])
		total += value
		lines.append("%s × %d   (%dG 상당)" % [fd["name"], counts[id], value])
	if lines.is_empty():
		lines.append("오늘은 빈손이에요…")
	lines.append("")
	lines.append("합계 %d마리 · 기본가 %dG" % [today_banked.size(), total])
	lines.append("도감 %d / %d종" % [GameState.dex.size(), DataDB.fish.size()])
	if DayCycle.active:
		hud.show_results("12:00 — 아침 잠수 끝", lines, "저녁 준비하러 가기", "처음 화면 (오늘 진행 취소)")
	else:
		hud.show_results("12:00 — 아침 잠수 끝", lines)


func _on_results_primary() -> void:
	if DayCycle.active:
		DayCycle.go("prep")
	else:
		get_tree().reload_current_scene()


# --- 물고기 ---------------------------------------------------------------

func _spawn_fish() -> void:
	var fish_ai: Dictionary = cfg["fish_ai"]
	for fid in fish_ai:
		var fd: Dictionary = DataDB.get_fish(fid)
		if fd.is_empty() or fd["zone"] != ZONE_ID:
			continue
		var ai: Dictionary = fish_ai[fid]
		var size := int(ai["school_size"])
		for s in int(ai["schools"]):
			var school := School.new()
			school.center = _random_point(ai)
			school.target = _random_point(ai)
			school.speed = float(ai["speed"]) * 0.5
			schools.append({ "school": school, "ai": ai })
			for k in size:
				var off := Vector3.ZERO
				if size > 1:
					off = Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-0.6, 0.6), rng.randf_range(-1.5, 1.5))
				var f = FishScript.new()
				f.setup(fid, ai, cfg["startle"], school, off, zone_half - 1.0, floor_y)
				f.position = school.center + off
				add_child(f)
				f.fled.connect(_on_fish_fled)
				fishes.append(f)


func _update_schools(delta: float) -> void:
	for entry in schools:
		var s: School = entry["school"]
		var to := s.target - s.center
		if to.length() < 1.0:
			s.target = _random_point(entry["ai"])
		else:
			s.center += to.normalized() * s.speed * delta


## 전갱이처럼 scatter_radius가 있는 종은 한 마리가 놀라면 주변 같은 종도 흩어진다.
func _on_fish_fled(src) -> void:
	var r := float(src.ai.get("scatter_radius", 0))
	if r <= 0.0:
		return
	for f in fishes:
		if f == src or f.fish_id != src.fish_id or f.held or f.is_fleeing():
			continue
		if f.global_position.distance_to(src.global_position) < r:
			f.start_flee(diver.global_position, false)


func _random_point(ai: Dictionary) -> Vector3:
	var lim := zone_half - 4.0
	var x := rng.randf_range(-lim, lim)
	var z := rng.randf_range(-lim, lim)
	var y: float
	if String(ai.get("depth", "mid")) == "bottom":
		y = floor_y + rng.randf_range(0.3, 1.0)
	else:
		y = rng.randf_range(floor_y + 2.0, -2.0)
	return Vector3(x, y, z)


# --- 월드 -----------------------------------------------------------------

func _build_world() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = SURFACE_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7fc8d8")
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = SURFACE_COLOR
	env.fog_density = 0.025
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-65, 30, 0)
	sun.light_color = Color("d8f3ff")
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)

	# 수면 (아래에서도 보이게 양면)
	var surf_mesh := PlaneMesh.new()
	surf_mesh.size = Vector2(240, 240)
	var surf := MeshInstance3D.new()
	surf.mesh = surf_mesh
	var surf_mat := StandardMaterial3D.new()
	surf_mat.albedo_color = Color(0.55, 0.85, 0.95, 0.45)
	surf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	surf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surf.material_override = surf_mat
	add_child(surf)

	# 모래 바닥 + 보이지 않는 경계벽
	var span := zone_half * 2.0
	_add_box(Vector3(0, floor_y - 0.5, 0), Vector3(span + 60, 1, span + 60), Color("d9c38f"), true)
	for wall in [
		[Vector3(zone_half + 0.5, floor_y / 2.0, 0), Vector3(1, -floor_y + 4, span)],
		[Vector3(-zone_half - 0.5, floor_y / 2.0, 0), Vector3(1, -floor_y + 4, span)],
		[Vector3(0, floor_y / 2.0, zone_half + 0.5), Vector3(span, -floor_y + 4, 1)],
		[Vector3(0, floor_y / 2.0, -zone_half - 0.5), Vector3(span, -floor_y + 4, 1)],
	]:
		var body := StaticBody3D.new()
		body.position = wall[0]
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = wall[1]
		cs.shape = sh
		body.add_child(cs)
		add_child(body)

	# 보트와 닻줄 (돌아올 곳 표시)
	_add_box(BOAT_POS + Vector3(0, 0.25, 0), Vector3(3.0, 0.6, 1.6), Color("8b5a2b"), false)
	_add_box(BOAT_POS + Vector3(0, 0.75, 0.3), Vector3(0.08, 1.0, 0.08), Color("f2efe6"), false)
	_add_box(BOAT_POS + Vector3(1.6, floor_y / 2.0, 0), Vector3(0.05, -floor_y, 0.05), Color("f2c14e"), false)

	# 산호와 바위
	var coral_colors := [Color("ff7b89"), Color("ffb86b"), Color("c38fff"), Color("5ee0c2"), Color("ffe66d")]
	for i in 60:
		var lim := zone_half - 3.0
		var pos := Vector3(rng.randf_range(-lim, lim), 0, rng.randf_range(-lim, lim))
		if Vector2(pos.x, pos.z).length() < 6.0:
			continue
		if rng.randf() < 0.35:
			var s := Vector3(rng.randf_range(1.0, 3.5), rng.randf_range(0.8, 2.5), rng.randf_range(1.0, 3.5))
			var rock: Node3D = _add_box(Vector3(pos.x, floor_y + s.y / 2.0, pos.z), s, Color("6b7b83"), true)
			rock.rotation.y = rng.randf_range(0.0, TAU)
		else:
			var h := rng.randf_range(0.6, 2.4)
			var cyl := CylinderMesh.new()
			cyl.top_radius = rng.randf_range(0.15, 0.5)
			cyl.bottom_radius = cyl.top_radius * 0.6
			cyl.height = h
			var coral := MeshInstance3D.new()
			coral.mesh = cyl
			coral.material_override = _mat(coral_colors[rng.randi() % coral_colors.size()])
			coral.position = Vector3(pos.x, floor_y + h / 2.0, pos.z)
			add_child(coral)


func _add_box(pos: Vector3, size: Vector3, color: Color, collide: bool) -> Node3D:
	var m := BoxMesh.new()
	m.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(color)
	if not collide:
		mi.position = pos
		add_child(mi)
		return mi
	var body := StaticBody3D.new()
	body.position = pos
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	add_child(body)
	return body


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	return m


func _level(upgrade_id: String) -> int:
	return int(GameState.upgrade_levels.get(upgrade_id, 0))
