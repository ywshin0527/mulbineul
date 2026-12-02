extends Node3D
## 아침 잠수 씬 (M4): 보트에서 -z 방향으로 갈수록 깊어지는 4개 구역.
## 얕은 산호초 → 해초 숲 → 암초 절벽 → 심해 협곡.
## 산소·가방·도구 4종(뜰채/작살총/덫/맨손)·위험 요소·덫 회수·보트 귀환·아침 타이머.
## 월드와 생물은 코드로 만든다. 수치는 data/dive.json.

const DiveRules = preload("res://scripts/core/dive_rules.gd")
const Scoring = preload("res://scripts/core/scoring.gd")
const EconomyRules = preload("res://scripts/core/economy_rules.gd")
const FishScript = preload("res://scenes/ocean/fish.gd")
const DiverScript = preload("res://scenes/ocean/diver.gd")
const JellyScript = preload("res://scenes/ocean/jellyfish.gd")
const PredatorScript = preload("res://scenes/ocean/predator.gd")
const HudScript = preload("res://scenes/ui/dive_hud.gd")

const BOAT_POS := Vector3(0, 0, 20)
const BOAT_SPAWN := Vector3(0, -0.5, 22)
const BOAT_RADIUS := 3.0
const TOOL_ORDER := ["net", "harpoon", "trap", "hand"]


class School:
	var center := Vector3.ZERO
	var target := Vector3.ZERO
	var speed := 1.0
	var bmin := Vector3.ZERO
	var bmax := Vector3.ZERO


var cfg: Dictionary
var world: Dictionary
var strips: Array = []
var zone_order: Array = []
var half_width := 35.0
var env: Environment
var diver
var hud
var fishes: Array = []
var schools: Array = []          # [{ "school": School, "ai": Dictionary }]
var jellies: Array = []
var predators: Array = []
var currents: Array = []         # [{ "aabb": AABB, "push": Vector3 }]
var pickups: Array = []          # [{ "node": Node3D, "fish": id }]
var trap_nodes: Array = []       # GameState.traps 와 같은 순서의 표시 노드
var rng := RandomNumberGenerator.new()

var oxygen := 100.0
var oxygen_max := 100.0
var bag: Array = []              # [{ "fish": id, "size": int }]
var bag_cap := 8
var today_banked: Array = []     # 오늘 보트에 보관한 물고기 id
var elapsed := 0.0
var morning_over := false
var allowed_depth := 15.0
var tool := "net"
var ammo := 0
var _jelly_cd := 0.0
var _depth_warn_cd := 0.0
var _water_color := Color("1b7f99")

# 뜰채 미니게임
var net_target = null
var net_t := 0.0
var net_zone_center := 0.5
var net_zone_width := 0.3


func _ready() -> void:
	rng.randomize()
	cfg = DataDB.dive
	world = cfg["world"]
	strips = world["strips"]
	for s in strips:
		zone_order.append(s["zone"])
	half_width = float(world["half_width"])

	var ox: Dictionary = cfg["oxygen"]
	oxygen_max = DiveRules.max_oxygen(float(ox["max"]), _level("oxygen_tank"),
		float(DataDB.upgrades["oxygen_tank"]["effect"]["max_oxygen_pct_per_level"]))
	oxygen = oxygen_max
	bag_cap = DiveRules.bag_capacity(int(cfg["bag_slots_base"]), _level("bag"),
		int(DataDB.upgrades["bag"]["effect"]["slots_per_level"]))
	allowed_depth = DiveRules.max_allowed_depth(DataDB.zones, zone_order, GameState.upgrade_levels)
	ammo = int(cfg["tools"]["harpoon"]["ammo"])

	_build_world()
	diver = DiverScript.new()
	diver.setup(cfg["movement"])
	diver.position = BOAT_SPAWN
	add_child(diver)
	if _level("lantern") > 0:
		var lan: Dictionary = cfg["lantern"]
		diver.add_lantern(float(lan["range"]), float(lan["energy"]))
	_add_marine_snow()
	_spawn_fish()
	_spawn_pickups()
	_spawn_hazards()
	_resolve_traps()

	hud = HudScript.new()
	add_child(hud)
	hud.setup(bag_cap)
	hud.restart_requested.connect(_on_results_primary)
	hud.menu_requested.connect(func(): DayCycle.quit_to_menu())
	hud.set_tool(_tool_text())

	var intro := "Day %d · 06:00 — 잠수 시작! (보트에서 멀어질수록 깊어져요)" % GameState.day
	var dleft := GameState.days_to_contest()
	if dleft == 0:
		intro += "  ·  오늘 밤은 바다 축제 요리 대회! 대표 요리 재료를 잡아요"
	elif dleft > 0 and dleft <= 7:
		intro += "  ·  요리 대회까지 D-%d" % dleft
	var ready_traps := 0
	for tr in GameState.traps:
		if tr.get("resolved", false):
			ready_traps += 1
	if ready_traps > 0:
		intro += "  ·  회수할 덫 %d개" % ready_traps
	hud.show_message(intro, 5.0)
	_cat_hint()

	Sfx.loop("bgm", "bgm_day", -18.0)
	Sfx.loop("amb", "ocean", -10.0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Overlay.paused_allowed = true
	Overlay.resumed.connect(_on_resumed)
	if DayCycle.active and Settings.first_time("tut_dive"):
		Overlay.call_deferred("show_card", "첫 잠수", "물고기를 잡아 오늘 밤 메뉴를 정해요!\n\nWASD·마우스로 헤엄치고, Space/Ctrl로 위아래.\n물고기 가까이 천천히 다가가서 E(또는 클릭) → 바늘이 초록일 때 한 번 더!\n산소가 줄어들면 노란 줄이 있는 보트로 돌아와요. 잡은 물고기도 보트에 보관돼요.\n\nEsc: 일시정지·설정·조작법")


func _on_resumed() -> void:
	if not morning_over and is_inside_tree():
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
	var strip := DiveRules.strip_at(strips, ppos.z)
	var zone_id := String(strip.get("zone", "shallow_reef"))

	# 장비로 내려갈 수 있는 수심 제한
	_depth_warn_cd = maxf(0.0, _depth_warn_cd - delta)
	if depth > allowed_depth:
		diver.global_position.y = -allowed_depth
		diver.velocity.y = maxf(diver.velocity.y, 0.0)
		depth = allowed_depth
		if _depth_warn_cd <= 0.0:
			hud.show_message("수압이 너무 세요 — 더 깊이 가려면 잠수 장비 업그레이드가 필요해요 (정산 화면 상점)", 3.0)
			_depth_warn_cd = 4.0

	_update_hazards(delta, ppos)

	var at_boat := _is_at_boat()
	var ox: Dictionary = cfg["oxygen"]
	if at_boat:
		oxygen = minf(oxygen_max, oxygen + float(ox["refill_per_sec"]) * delta)
		ammo = int(cfg["tools"]["harpoon"]["ammo"])
		if not bag.is_empty():
			_bank_bag()
	else:
		oxygen -= DiveRules.oxygen_drain(float(ox["base_drain_per_sec"]), depth,
			float(ox["depth_factor"]), diver.is_dashing(), float(ox["dash_mult"])) * delta
		if oxygen <= 0.0:
			_forced_return()

	if not at_boat and oxygen < oxygen_max * 0.25:
		Sfx.loop("heart", "heartbeat", -4.0)
	else:
		Sfx.stop("heart")

	var net_cfg: Dictionary = cfg["net"]
	if net_target != null:
		net_t += delta
		hud.update_net(_needle(), net_zone_center, net_zone_width, float(net_cfg["perfect_ratio"]))
		if net_t * float(net_cfg["needle_speed"]) > float(net_cfg["timeout_sweeps"]):
			_resolve_net("bad")

	# 구역 색 + 깊이에 따라 어둡게
	var zone_color := Color(String(world["colors"].get(zone_id, "#1b7f99")))
	var target_color := zone_color.darkened(clampf(depth / 120.0, 0.0, 0.6))
	_water_color = _water_color.lerp(target_color, minf(1.0, 2.0 * delta))
	if diver.camera.global_position.y > 0.05:
		# 카메라가 물 밖이면 하늘
		env.background_color = Color("9fd8f0")
		env.fog_light_color = Color("cdeefa")
		env.fog_density = 0.004
	else:
		env.background_color = _water_color
		env.fog_light_color = _water_color
		env.fog_density = lerpf(0.02, 0.07, clampf(depth / 110.0, 0.0, 1.0))
	if diver.lantern != null:
		diver.lantern.visible = depth > float(cfg["lantern"]["min_depth"])

	hud.update_status(oxygen, oxygen_max, depth,
		DiveRules.clock_text(progress, int(cfg["clock_start_min"]), int(cfg["clock_end_min"])), at_boat,
		String(DataDB.zones.get(zone_id, {}).get("name", "")))
	hud.set_tool(_tool_text())
	hud.set_prompt(_prompt_text(at_boat))

	if progress >= 1.0:
		_end_morning()


func _unhandled_input(event: InputEvent) -> void:
	if morning_over:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				_on_interact()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle_tool(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle_tool(1)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_select_tool("net")
			KEY_2:
				_select_tool("harpoon")
			KEY_3:
				_select_tool("trap")
			KEY_4:
				_select_tool("hand")
			KEY_TAB:
				_cycle_tool(1)
	if event.is_action_pressed("interact"):
		_on_interact()
	elif event.is_action_pressed("drop_item"):
		_drop_last()


# --- 도구 -----------------------------------------------------------------

func _select_tool(id: String) -> void:
	if net_target != null:
		return
	if not DiveRules.tool_available(cfg["tools"][id], GameState.upgrade_levels):
		hud.show_message("%s은(는) 아직 없어요 — 정산 화면 상점에서 살 수 있어요" % cfg["tools"][id]["name"], 2.0)
		return
	tool = id
	hud.set_tool(_tool_text())


func _cycle_tool(step: int) -> void:
	if net_target != null:
		return
	var i := TOOL_ORDER.find(tool)
	for n in TOOL_ORDER.size():
		i = (i + step + TOOL_ORDER.size()) % TOOL_ORDER.size()
		if DiveRules.tool_available(cfg["tools"][TOOL_ORDER[i]], GameState.upgrade_levels):
			tool = TOOL_ORDER[i]
			break
	hud.set_tool(_tool_text())


func _tool_text() -> String:
	var parts := PackedStringArray()
	for i in TOOL_ORDER.size():
		var id: String = TOOL_ORDER[i]
		if not DiveRules.tool_available(cfg["tools"][id], GameState.upgrade_levels):
			continue
		var label := "%d %s" % [i + 1, cfg["tools"][id]["name"]]
		if id == "harpoon":
			label += "(%d)" % ammo
		if id == "trap":
			label += "(%d/%d)" % [GameState.traps.size(), int(cfg["tools"]["trap"]["max_traps"])]
		parts.append("[%s]" % label if id == tool else label)
	return "  ".join(parts)


func _on_interact() -> void:
	if net_target != null:
		_resolve_net(DiveRules.judge_timing(_needle(), net_zone_center, net_zone_width, float(cfg["net"]["perfect_ratio"])))
		return
	match tool:
		"net":
			_start_net()
		"harpoon":
			_fire_harpoon()
		"trap":
			_use_trap()
		"hand":
			_pick_up()


func _try_add_to_bag(fish_id: String) -> bool:
	var size := int(DataDB.get_fish(fish_id)["size"])
	if not DiveRules.can_fit(bag, size, bag_cap):
		hud.show_message("가방이 가득 찼어요 — Q로 마지막 물고기를 놓아줄 수 있어요")
		return false
	bag.append({ "fish": fish_id, "size": size })
	hud.update_bag(bag, bag_cap)
	return true


func _caught_message(judgment: String, fish_id: String) -> String:
	Sfx.play(judgment if judgment in ["perfect", "good"] else "pickup")
	var fd: Dictionary = DataDB.get_fish(fish_id)
	var col := Color("ffe08a") if fd.get("rarity", "common") in ["rare", "legendary"] else Color("bff6ff")
	Overlay.popup_center("+ %s" % fd.get("name", ""), col, 34)
	var first: bool = GameState.register_dex(fish_id)
	return "%s! %s 포획%s" % [judgment.capitalize(), DataDB.get_fish(fish_id)["name"], "  (도감 등록!)" if first else ""]


# 뜰채 ----------------------------------------------------------------------

func _start_net() -> void:
	var net_cfg: Dictionary = cfg["net"]
	var f = _find_target("net", float(net_cfg["range"]))
	if f == null:
		hud.show_message("뜰채가 닿는 곳에 뜰채로 잡을 물고기가 없어요", 1.5)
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
	if DiveRules.is_caught(judgment) and _try_add_to_bag(f.fish_id):
		hud.show_message(_caught_message(judgment, f.fish_id))
		_remove_fish(f)
	else:
		f.held = false
		f.start_flee(diver.global_position, true)
		if not DiveRules.is_caught(judgment):
			Sfx.play("bad")
			hud.show_message("Bad… %s를 놓쳤어요!" % DataDB.get_fish(f.fish_id)["name"])


func _cancel_net() -> void:
	if net_target != null and is_instance_valid(net_target):
		net_target.held = false
	net_target = null
	diver.frozen = false
	hud.show_net(false)


## 해당 도구로 잡는 물고기 중 가깝고 화면 앞쪽에 있는 것
func _find_target(tool_id: String, reach: float) -> Variant:
	var cam_fwd: Vector3 = -diver.camera.global_transform.basis.z
	var best = null
	var best_d := reach
	for f in fishes:
		if f.held or f.is_fleeing():
			continue
		if DataDB.get_fish(f.fish_id).get("tool", "") != tool_id:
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


# 작살총 --------------------------------------------------------------------

func _fire_harpoon() -> void:
	var h: Dictionary = cfg["tools"]["harpoon"]
	if ammo <= 0:
		hud.show_message("작살이 떨어졌어요 — 보트에서 다시 채워요", 2.0)
		return
	ammo -= 1
	Sfx.play("bubble", -8.0, 0.7)
	var cam: Camera3D = diver.camera
	var origin := cam.global_position
	var dir := -cam.global_transform.basis.z
	var tolerance := float(h["aim_tolerance"])
	var best = null
	var best_offset := INF
	for f in fishes:
		if f.held or DataDB.get_fish(f.fish_id).get("tool", "") != "harpoon":
			continue
		# 카메라가 잠수부 뒤 4.5m에 있으므로 사거리에 그만큼 더한다
		var aim := DiveRules.harpoon_aim(origin, dir, f.global_position, float(h["range"]) + 4.5, tolerance)
		if aim["hit"] and float(aim["offset"]) < best_offset:
			best = f
			best_offset = float(aim["offset"])
	var end_point: Vector3 = diver.global_position + dir * float(h["range"])
	if best != null:
		end_point = best.global_position
	_spawn_bolt(diver.global_position, end_point)
	if best == null:
		hud.show_message("빗나갔어요 (남은 작살 %d)" % ammo, 1.5)
		for f in fishes:
			if f.global_position.distance_to(end_point) < 5.0:
				f.startle = 1.0
		return
	var judgment := DiveRules.harpoon_judgment(best_offset, tolerance, float(h["perfect_ratio"]))
	if _try_add_to_bag(best.fish_id):
		hud.show_message(_caught_message(judgment, best.fish_id))
		_remove_fish(best)
	else:
		best.start_flee(diver.global_position, true)


func _spawn_bolt(from: Vector3, to: Vector3) -> void:
	var m := BoxMesh.new()
	m.size = Vector3(0.04, 0.04, 0.8)
	var bolt := MeshInstance3D.new()
	bolt.mesh = m
	bolt.material_override = _mat(Color("d9d9d9"))
	add_child(bolt)
	bolt.global_position = from
	if from.distance_to(to) > 0.1 and absf((to - from).normalized().dot(Vector3.UP)) < 0.98:
		bolt.look_at(to, Vector3.UP)
	var tw := create_tween()
	tw.tween_property(bolt, "global_position", to, 0.15)
	tw.tween_callback(bolt.queue_free)


# 덫 ------------------------------------------------------------------------

func _use_trap() -> void:
	var t: Dictionary = cfg["tools"]["trap"]
	var p: Vector3 = diver.global_position
	# 가까운 덫이 있으면 회수
	for i in GameState.traps.size():
		var tr: Dictionary = GameState.traps[i]
		if _arr_to_vec(tr["pos"]).distance_to(p) <= float(t["collect_range"]) + 1.0:
			_collect_trap(i)
			return
	if GameState.traps.size() >= int(t["max_traps"]):
		hud.show_message("덫은 %d개까지 설치할 수 있어요" % int(t["max_traps"]), 2.0)
		return
	var strip := DiveRules.strip_at(strips, p.z)
	var floor_y := -float(strip["floor"])
	if p.y - floor_y > float(t["floor_distance"]):
		hud.show_message("덫은 바닥 가까이에 놓아야 해요", 1.5)
		return
	var zone_id := String(strip["zone"])
	var pos := Vector3(p.x, floor_y + 0.25, p.z)
	GameState.traps.append({ "pos": [pos.x, pos.y, pos.z], "zone": zone_id, "day": GameState.day, "catch": "", "resolved": false })
	trap_nodes.append(_make_trap_node(pos))
	var yields: Array = cfg["trap_yields"].get(zone_id, [])
	if yields.is_empty():
		hud.show_message("덫을 놓았어요 — 그런데 이 구역엔 덫에 걸릴 생물이 없어요", 3.0)
	else:
		hud.show_message("덫을 놓았어요 — 내일 아침에 회수해요", 2.5)


func _collect_trap(i: int) -> void:
	var tr: Dictionary = GameState.traps[i]
	if not tr.get("resolved", false):
		hud.show_message("오늘 놓은 덫이에요 — 내일 회수할 수 있어요", 2.0)
		return
	var fid := String(tr.get("catch", ""))
	if fid != "":
		if not _try_add_to_bag(fid):
			return
		hud.show_message(_caught_message("good", fid) + " (덫)")
	else:
		hud.show_message("덫이 비어 있어요", 1.5)
	GameState.traps.remove_at(i)
	var node = trap_nodes[i]
	trap_nodes.remove_at(i)
	if is_instance_valid(node):
		node.queue_free()


## 전날까지 놓은 덫의 결과를 정한다 (하루에 한 번)
func _resolve_traps() -> void:
	var t: Dictionary = cfg["tools"]["trap"]
	for tr in GameState.traps:
		if not tr.get("resolved", false) and int(tr.get("day", 0)) < GameState.day:
			var yields: Array = cfg["trap_yields"].get(String(tr.get("zone", "")), [])
			tr["catch"] = DiveRules.trap_result(yields, float(t["catch_chance"]), rng.randf(), rng.randf())
			tr["resolved"] = true
		trap_nodes.append(_make_trap_node(_arr_to_vec(tr["pos"])))


func _make_trap_node(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	var cage := BoxMesh.new()
	cage.size = Vector3(0.8, 0.5, 0.8)
	var box := MeshInstance3D.new()
	box.mesh = cage
	box.material_override = _mat(Color("8a6d3b"))
	root.add_child(box)
	# 위치 표시용 노란 줄
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(0.04, 3.0, 0.04)
	var line := MeshInstance3D.new()
	line.mesh = line_mesh
	var mat := _mat(Color("ffd23f"))
	mat.emission_enabled = true
	mat.emission = Color("ffd23f")
	line.material_override = mat
	line.position.y = 1.7
	root.add_child(line)
	add_child(root)
	return root


# 맨손 ----------------------------------------------------------------------

func _pick_up() -> void:
	var pk = _nearest_pickup()
	if pk == null:
		hud.show_message("손이 닿는 곳에 주울 게 없어요 (바위·모래 근처에서)", 1.5)
		return
	if _try_add_to_bag(pk["fish"]):
		hud.show_message(_caught_message("good", pk["fish"]))
		pk["node"].queue_free()
		pickups.erase(pk)


func _nearest_pickup() -> Variant:
	var reach := float(cfg["tools"]["hand"]["range"])
	for pk in pickups:
		if pk["node"].global_position.distance_to(diver.global_position) <= reach:
			return pk
	return null


func _prompt_text(at_boat: bool) -> String:
	if net_target != null:
		return ""
	if at_boat:
		return "보트 — 산소·작살 충전 중"
	match tool:
		"net":
			var f = _find_target("net", float(cfg["net"]["range"]))
			if f != null:
				return "[E] 뜰채로 잡기 — %s" % DataDB.get_fish(f.fish_id)["name"]
		"harpoon":
			return "[E] 조준점(+)에 맞춰 발사 — 남은 작살 %d" % ammo
		"trap":
			return "[E] 바닥 근처에 덫 놓기 / 덫 옆에서 회수"
		"hand":
			var pk = _nearest_pickup()
			if pk != null:
				return "[E] 줍기 — %s" % DataDB.get_fish(pk["fish"])["name"]
	return ""


# --- 위험 요소 -------------------------------------------------------------

func _update_hazards(delta: float, ppos: Vector3) -> void:
	var hz: Dictionary = cfg["hazards"]
	# 해파리
	_jelly_cd = maxf(0.0, _jelly_cd - delta)
	var jcfg: Dictionary = hz["jellyfish"]
	if _jelly_cd <= 0.0:
		for j in jellies:
			if j.global_position.distance_to(ppos) < float(jcfg["radius"]):
				oxygen -= float(jcfg["oxygen_loss"])
				diver.slow(float(jcfg["slow_sec"]), float(jcfg["slow_mult"]))
				_jelly_cd = float(jcfg["cooldown_sec"])
				Sfx.play("hurt")
				Overlay.flash(Color(1.0, 0.4, 0.8), 0.3)
				diver.shake(0.15)
				hud.show_message("해파리에 쏘였어요! 산소 -%d, 잠시 느려져요" % int(jcfg["oxygen_loss"]), 2.0)
				break
	# 곰치·상어
	for pr in predators:
		if pr.update(delta, ppos) == "hit":
			Sfx.play("hurt", -2.0)
			Overlay.flash(Color(1, 0.1, 0.1), 0.45)
			diver.shake(0.35)
			if bag.is_empty():
				hud.show_message("%s에게 물릴 뻔했어요!" % pr.cfg["name"], 2.0)
			else:
				var lost: Dictionary = bag.pop_back()
				hud.update_bag(bag, bag_cap)
				hud.show_message("%s에게 물려서 %s를 잃었어요!" % [pr.cfg["name"], DataDB.get_fish(lost["fish"])["name"]], 3.0)
	# 해류
	var push := Vector3.ZERO
	for c in currents:
		if c["aabb"].has_point(ppos):
			push += c["push"]
	diver.external_push = push


func _spawn_hazards() -> void:
	var hz: Dictionary = cfg["hazards"]
	var jcfg: Dictionary = hz["jellyfish"]
	var jzones: Array = jcfg["zones"]
	for n in int(jcfg["count"]):
		var jb := _zone_box(String(jzones[n % jzones.size()]))
		var j = JellyScript.new()
		j.setup(jb[0], jb[1], float(jcfg["drift_speed"]))
		j.position = _rand_in(jb[0], jb[1])
		add_child(j)
		jellies.append(j)
	for pc in hz["predators"]:
		var pb := _zone_box(String(pc["zone"]))
		for n in int(pc["count"]):
			var home := _rand_in(pb[0], pb[1])
			home.y = pb[0].y + rng.randf_range(1.0, 4.0)
			var pr = PredatorScript.new()
			pr.setup(pc, home)
			add_child(pr)
			predators.append(pr)
	for cc in hz["currents"]:
		var cb := _zone_box(String(cc["zone"]))
		var size_arr: Array = cc["size"]
		var size := Vector3(float(size_arr[0]), float(size_arr[1]), float(size_arr[2]))
		var push_arr: Array = cc["push"]
		var push := Vector3(float(push_arr[0]), float(push_arr[1]), float(push_arr[2]))
		for n in int(cc["count"]):
			var lo: Vector3 = cb[0] + size / 2.0
			var hi: Vector3 = cb[1] - size / 2.0
			var center := _rand_in(lo, hi)
			currents.append({ "aabb": AABB(center - size / 2.0, size), "push": push })
			var m := BoxMesh.new()
			m.size = size
			var vis := MeshInstance3D.new()
			vis.mesh = m
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.7, 0.9, 1.0, 0.06)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			vis.material_override = mat
			vis.position = center
			add_child(vis)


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
	Sfx.play("coin")
	Overlay.popup_center("보트에 %d마리 보관!" % n, Color("ffe08a"), 30)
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
	Sfx.play("splash", 0.0)
	hud.update_bag(bag, bag_cap)
	hud.show_message("산소 부족! 강제 귀환 — 물고기 %d마리를 잃었어요" % lost, 4.0)


func _end_morning() -> void:
	morning_over = true
	_cancel_net()
	if not bag.is_empty():
		_bank_bag()
	diver.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Overlay.paused_allowed = false
	Sfx.stop("heart")
	Sfx.stop("amb")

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
	lines.append("도감 %d / %d종 · 설치한 덫 %d개" % [GameState.dex.size(), DataDB.fish.size(), GameState.traps.size()])
	if DayCycle.active:
		hud.show_results("12:00 — 아침 잠수 끝", lines, "저녁 준비하러 가기", "처음 화면 (오늘 진행 취소)")
	else:
		hud.show_results("12:00 — 아침 잠수 끝", lines)


func _on_results_primary() -> void:
	if DayCycle.active:
		DayCycle.go("prep")
	else:
		get_tree().reload_current_scene()


## 단골 길고양이가 희귀 물고기 위치를 알려준다
func _cat_hint() -> void:
	var cat: Dictionary = cfg["cat"]
	if GameState.cat_fed < int(cat["feed_to_befriend"]) or rng.randf() >= float(cat["hint_chance"]):
		return
	var min_rank := EconomyRules.rarity_rank(String(cat["hint_min_rarity"]))
	var candidates: Array = []
	for f in fishes:
		var fd: Dictionary = DataDB.get_fish(f.fish_id)
		var zmin := float(DataDB.zones[fd["zone"]]["depth_min"])
		if EconomyRules.rarity_rank(String(fd["rarity"])) >= min_rank and zmin < allowed_depth:
			candidates.append(f)
	if candidates.is_empty():
		return
	var target = candidates[rng.randi() % candidates.size()]
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3(0.15, 12.0, 0.15)
	var beam := MeshInstance3D.new()
	beam.mesh = beam_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.3, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color("ffd23f")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.material_override = mat
	beam.position.y = 6.0
	target.add_child(beam)
	hud.show_message("길고양이가 알려줬어요: 오늘은 %s가 있대요! (노란 빛기둥)" % DataDB.get_fish(target.fish_id)["name"], 6.0)


# --- 물고기 ---------------------------------------------------------------

func _spawn_fish() -> void:
	var fish_ai: Dictionary = cfg["fish_ai"]
	for fid in fish_ai:
		var fd: Dictionary = DataDB.get_fish(fid)
		var ai: Dictionary = fish_ai[fid]
		if fd.is_empty() or not DiveRules.spawns_today(ai, GameState.day):
			continue
		var b := _zone_box(String(fd["zone"]))
		var size := int(ai["school_size"])
		for s in int(ai["schools"]):
			var school := School.new()
			school.bmin = b[0]
			school.bmax = b[1]
			school.center = _random_point(ai, b)
			school.target = _random_point(ai, b)
			school.speed = float(ai["speed"]) * 0.5
			schools.append({ "school": school, "ai": ai })
			for k in size:
				var off := Vector3.ZERO
				if size > 1:
					off = Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-0.6, 0.6), rng.randf_range(-1.5, 1.5))
				var f = FishScript.new()
				f.setup(fid, ai, cfg["startle"], school, off, b[0], b[1], String(fd["rarity"]))
				f.position = (school.center + off).clamp(b[0], b[1])
				add_child(f)
				f.fled.connect(_on_fish_fled)
				fishes.append(f)


func _remove_fish(f) -> void:
	fishes.erase(f)
	f.queue_free()


func _update_schools(delta: float) -> void:
	for entry in schools:
		var s: School = entry["school"]
		var to := s.target - s.center
		if to.length() < 1.0:
			s.target = _random_point(entry["ai"], [s.bmin, s.bmax])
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


func _random_point(ai: Dictionary, b: Array) -> Vector3:
	var p := _rand_in(b[0], b[1])
	if String(ai.get("depth", "mid")) == "bottom":
		p.y = b[0].y + rng.randf_range(0.05, 0.8)
	return p


## 구역에 사는 생물이 움직일 수 있는 상자 [min, max]: 띠의 x·z 범위 × 구역 수심 범위
func _zone_box(zone_id: String) -> Array:
	var strip: Dictionary = {}
	for s in strips:
		if s["zone"] == zone_id:
			strip = s
	var zone: Dictionary = DataDB.zones.get(zone_id, {})
	var top := -maxf(float(zone.get("depth_min", 0)), 0.6)
	var bottom := -float(strip.get("floor", 15)) + 0.3
	var bmin := Vector3(-half_width + 2.0, bottom, float(strip.get("z_to", -10)) + 1.5)
	var bmax := Vector3(half_width - 2.0, top - 0.5, float(strip.get("z_from", 30)) - 1.5)
	return [bmin, bmax]


func _rand_in(bmin: Vector3, bmax: Vector3) -> Vector3:
	return Vector3(rng.randf_range(bmin.x, bmax.x), rng.randf_range(bmin.y, bmax.y), rng.randf_range(bmin.z, bmax.z))


func _spawn_pickups() -> void:
	var pk_cfg: Dictionary = cfg["pickups"]
	for fid in pk_cfg:
		var b := _zone_box(String(pk_cfg[fid]["zone"]))
		for n in int(pk_cfg[fid]["count"]):
			var pos := _rand_in(b[0], b[1])
			pos.y = b[0].y - 0.15
			var shell_mesh := SphereMesh.new()
			shell_mesh.radius = 0.22
			shell_mesh.height = 0.18
			var shell := MeshInstance3D.new()
			shell.mesh = shell_mesh
			var mat := _mat(Color("7a6a58"))
			mat.emission_enabled = true
			mat.emission = Color("4ecdc4")
			mat.emission_energy_multiplier = 0.25
			shell.material_override = mat
			shell.position = pos
			add_child(shell)
			pickups.append({ "node": shell, "fish": fid })


# --- 월드 -----------------------------------------------------------------

func _build_world() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = _water_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7fc8d8")
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = _water_color
	env.fog_density = 0.02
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

	var z_front := float(strips[0]["z_from"])
	var z_back := float(strips[strips.size() - 1]["z_to"])
	var span_z := z_front - z_back
	var mid_z := (z_front + z_back) / 2.0
	var bottom := float(world["bottom"])

	# 수면 (아래에서도 보이게 양면)
	var surf_mesh := PlaneMesh.new()
	surf_mesh.size = Vector2(half_width * 2.0 + 120.0, span_z + 120.0)
	var surf := MeshInstance3D.new()
	surf.mesh = surf_mesh
	surf_mesh.subdivide_width = 60
	surf_mesh.subdivide_depth = 60
	surf.material_override = Look.water()
	surf.position.z = mid_z
	add_child(surf)

	# 수면에서 내려오는 빛줄기 (얕은 곳일수록 잘 보인다)
	for i in 14:
		var ray_mesh := QuadMesh.new()
		ray_mesh.size = Vector2(rng.randf_range(2.0, 5.0), rng.randf_range(14.0, 26.0))
		var ray := MeshInstance3D.new()
		ray.mesh = ray_mesh
		ray.material_override = Look.light_ray()
		ray.position = Vector3(rng.randf_range(-half_width + 4, half_width - 4), -ray_mesh.size.y / 2.0, rng.randf_range(z_back + 20.0, z_front - 2.0))
		ray.rotation = Vector3(0.18, rng.randf_range(0.0, TAU), 0)
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ray)

	# 구역별 바닥 덩어리 (계단식이라 경계가 절벽이 된다)
	var floor_colors := { "shallow_reef": Color("d9c38f"), "kelp_forest": Color("8f8a6a"), "reef_cliff": Color("4f5659"), "deep_canyon": Color("1f2328") }
	for s in strips:
		var floor_d := float(s["floor"])
		var zf := float(s["z_from"])
		var zt := float(s["z_to"])
		var h := bottom - floor_d
		var slab := _add_box(Vector3(0, -(floor_d + h / 2.0), (zf + zt) / 2.0), Vector3(half_width * 2.0 + 20.0, h, zf - zt),
			floor_colors.get(s["zone"], Color.GRAY), true)
		var slab_mesh := slab.get_child(0) as MeshInstance3D
		if slab_mesh != null:
			slab_mesh.material_override = Look.caustics(floor_colors.get(s["zone"], Color.GRAY))
		_decorate_strip(s)

	# 보이지 않는 경계벽
	for wall in [
		[Vector3(half_width + 0.5, -bottom / 2.0, mid_z), Vector3(1, bottom + 4, span_z)],
		[Vector3(-half_width - 0.5, -bottom / 2.0, mid_z), Vector3(1, bottom + 4, span_z)],
		[Vector3(0, -bottom / 2.0, z_front + 0.5), Vector3(half_width * 2.0, bottom + 4, 1)],
		[Vector3(0, -bottom / 2.0, z_back - 0.5), Vector3(half_width * 2.0, bottom + 4, 1)],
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
	var first_floor := float(strips[0]["floor"])
	_add_box(BOAT_POS + Vector3(1.6, -first_floor / 2.0, 0), Vector3(0.05, first_floor, 0.05), Color("f2c14e"), false)


func _decorate_strip(s: Dictionary) -> void:
	var floor_y := -float(s["floor"])
	var zf := float(s["z_from"]) - 2.0
	var zt := float(s["z_to"]) + 2.0
	var lim := half_width - 3.0
	match String(s["zone"]):
		"shallow_reef":
			var coral_colors := [Color("ff7b89"), Color("ffb86b"), Color("c38fff"), Color("5ee0c2"), Color("ffe66d")]
			for i in 50:
				var pos := Vector3(rng.randf_range(-lim, lim), 0, rng.randf_range(zt, zf))
				if Vector2(pos.x - BOAT_POS.x, pos.z - BOAT_POS.z).length() < 6.0:
					continue
				if rng.randf() < 0.35:
					var sz := Vector3(rng.randf_range(1.0, 3.5), rng.randf_range(0.8, 2.5), rng.randf_range(1.0, 3.5))
					var rock: Node3D = _add_box(Vector3(pos.x, floor_y + sz.y / 2.0, pos.z), sz, Color("6b7b83"), true)
					rock.rotation.y = rng.randf_range(0.0, TAU)
				else:
					_add_coral(Vector3(pos.x, floor_y, pos.z), rng.randf_range(0.6, 2.4), coral_colors[rng.randi() % coral_colors.size()])
		"kelp_forest":
			for i in 70:
				var h := rng.randf_range(8.0, 22.0)
				var kelp: Node3D = _add_box(Vector3(rng.randf_range(-lim, lim), floor_y + h / 2.0, rng.randf_range(zt, zf)),
					Vector3(0.25, h, 0.08), Color("3f7d3a").lerp(Color("7fb069"), rng.randf()), false)
				kelp.rotation.y = rng.randf_range(0.0, TAU)
		"reef_cliff":
			for i in 30:
				var sz := Vector3(rng.randf_range(2.0, 6.0), rng.randf_range(2.0, 9.0), rng.randf_range(2.0, 6.0))
				var rock: Node3D = _add_box(Vector3(rng.randf_range(-lim, lim), floor_y + sz.y / 2.0, rng.randf_range(zt, zf)), sz, Color("3d4548"), true)
				rock.rotation.y = rng.randf_range(0.0, TAU)
		"deep_canyon":
			for i in 40:
				var glow_mesh := SphereMesh.new()
				glow_mesh.radius = 0.08
				glow_mesh.height = 0.16
				var glow := MeshInstance3D.new()
				glow.mesh = glow_mesh
				var mat := _mat(Color("7df9ff"))
				mat.emission_enabled = true
				mat.emission = Color("7df9ff") if rng.randf() < 0.6 else Color("c77dff")
				mat.emission_energy_multiplier = 2.5
				glow.material_override = mat
				glow.position = Vector3(rng.randf_range(-lim, lim), rng.randf_range(floor_y + 1.0, floor_y + 25.0), rng.randf_range(zt, zf))
				add_child(glow)
			for i in 15:
				var sz := Vector3(rng.randf_range(2.0, 5.0), rng.randf_range(3.0, 12.0), rng.randf_range(2.0, 5.0))
				_add_box(Vector3(rng.randf_range(-lim, lim), floor_y + sz.y / 2.0, rng.randf_range(zt, zf)), sz, Color("161a1f"), true)


## 떠다니는 바다 눈(입자). 잠수부를 따라다닌다.
func _add_marine_snow() -> void:
	var p := CPUParticles3D.new()
	p.amount = 150
	p.lifetime = 8.0
	p.preprocess = 8.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(12, 7, 12)
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.initial_velocity_min = 0.02
	p.initial_velocity_max = 0.15
	p.gravity = Vector3(0, -0.03, 0)
	var dot := SphereMesh.new()
	dot.radius = 0.025
	dot.height = 0.05
	dot.radial_segments = 4
	dot.rings = 2
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.97, 1.0, 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material = m
	p.mesh = dot
	diver.add_child(p)


func _add_coral(base: Vector3, h: float, color: Color) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = rng.randf_range(0.15, 0.5)
	cyl.bottom_radius = cyl.top_radius * 0.6
	cyl.height = h
	var coral := MeshInstance3D.new()
	coral.mesh = cyl
	coral.material_override = _mat(color)
	coral.position = base + Vector3(0, h / 2.0, 0)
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
	return Look.mat(color)


func _arr_to_vec(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _level(upgrade_id: String) -> int:
	return int(GameState.upgrade_levels.get(upgrade_id, 0))
