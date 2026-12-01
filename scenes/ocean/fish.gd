extends Node3D
## 물고기 한 마리: 무리(school) 중심을 따라 헤엄치고, 놀람 게이지가 차면 도망간다.
## 매 프레임 ocean.gd 가 update()를 호출한다. 모델은 M1 단계라 박스 2개(몸통·꼬리).

signal fled(fish)

const DiveRules = preload("res://scripts/core/dive_rules.gd")

var fish_id := ""
var ai: Dictionary = {}          # dive.json fish_ai 항목
var startle_cfg: Dictionary = {} # dive.json startle
var school                       # ocean.gd 의 School (center, target, speed)
var offset := Vector3.ZERO       # 무리 중심에서의 내 자리
var bounds_min := Vector3(-30, -15, -30)   # 이 물고기가 사는 구역 상자
var bounds_max := Vector3(30, -0.6, 30)
var rarity := "common"

var startle := 0.0               # 놀람 게이지 0~1
var held := false                # 뜰채 미니게임 중이면 멈춤

var _flee_time := 0.0
var _flee_dir := Vector3.ZERO
var _vel := Vector3.ZERO
var _t := 0.0
var _tail: MeshInstance3D


func setup(id: String, ai_cfg: Dictionary, startle_conf: Dictionary, school_ref, off: Vector3,
		bmin: Vector3, bmax: Vector3, fish_rarity: String) -> void:
	fish_id = id
	ai = ai_cfg
	startle_cfg = startle_conf
	school = school_ref
	offset = off
	bounds_min = bmin
	bounds_max = bmax
	rarity = fish_rarity


func _ready() -> void:
	_t = randf() * 10.0
	var color := Color(String(ai.get("color", "#ffffff")))
	var sc: Array = ai.get("scale", [0.2, 0.25, 0.6])
	var size := Vector3(float(sc[0]), float(sc[1]), float(sc[2]))

	var body_mesh := BoxMesh.new()
	body_mesh.size = size
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	var body_mat := _mat(color)
	# 희귀도는 미세한 발광으로 표시
	if rarity == "rare" or rarity == "legendary":
		body_mat.emission_enabled = true
		body_mat.emission = color
		body_mat.emission_energy_multiplier = 0.6 if rarity == "rare" else 1.5
	body.material_override = body_mat
	add_child(body)
	# 아귀: 머리 앞 발광 미끼
	if ai.get("lure", false):
		var lure_mesh := SphereMesh.new()
		lure_mesh.radius = 0.07
		lure_mesh.height = 0.14
		var lure := MeshInstance3D.new()
		lure.mesh = lure_mesh
		var lure_mat := _mat(Color("b8f2e6"))
		lure_mat.emission_enabled = true
		lure_mat.emission = Color("b8f2e6")
		lure_mat.emission_energy_multiplier = 3.0
		lure.material_override = lure_mat
		lure.position = Vector3(0, size.y * 0.7, -size.z * 0.75)
		add_child(lure)
		var glow := OmniLight3D.new()
		glow.light_color = Color("b8f2e6")
		glow.light_energy = 1.2
		glow.omni_range = 4.0
		glow.position = lure.position
		add_child(glow)

	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(size.x * 0.4, size.y * 0.9, size.z * 0.35)
	_tail = MeshInstance3D.new()
	_tail.mesh = tail_mesh
	_tail.material_override = _mat(color.darkened(0.25))
	_tail.position = Vector3(0, 0, size.z * 0.6)
	add_child(_tail)


func is_fleeing() -> bool:
	return _flee_time > 0.0


func start_flee(from: Vector3, notify: bool) -> void:
	var dir := global_position - from
	dir.y *= 0.3
	if dir.length() < 0.01:
		dir = Vector3(randf() - 0.5, 0.0, randf() - 0.5)
	_flee_dir = dir.normalized()
	_flee_time = float(startle_cfg.get("flee_sec", 3.0))
	startle = 1.0
	if notify:
		fled.emit(self)


func update(delta: float, player_pos: Vector3, speed_ratio: float) -> void:
	_t += delta
	if held:
		_wiggle(4.0)
		return

	var dist := global_position.distance_to(player_pos)
	startle = clampf(startle + DiveRules.startle_delta(
		dist,
		float(startle_cfg.get("notice_radius", 6.0)),
		speed_ratio,
		float(ai.get("sensitivity", 1.0)),
		float(startle_cfg.get("base_gain", 0.15)),
		float(startle_cfg.get("speed_gain", 1.2)),
		float(startle_cfg.get("decay_per_sec", 0.35)),
		delta), 0.0, 1.0)

	var desired := Vector3.ZERO
	if _flee_time > 0.0:
		_flee_time -= delta
		desired = _flee_dir * float(ai.get("flee_speed", 6.0))
		if _flee_time <= 0.0:
			startle = float(startle_cfg.get("after_flee", 0.7))
	elif startle >= 1.0:
		start_flee(player_pos, true)
		desired = _flee_dir * float(ai.get("flee_speed", 6.0))
	else:
		var sway := Vector3(sin(_t * 0.7) * 0.4, sin(_t * 1.3) * 0.15, cos(_t * 0.6) * 0.4)
		var target: Vector3 = school.center + offset + sway
		desired = (target - global_position).limit_length(float(ai.get("speed", 2.0)))

	_vel = _vel.lerp(desired, minf(1.0, 3.0 * delta))
	var p := global_position + _vel * delta
	p.x = clampf(p.x, bounds_min.x, bounds_max.x)
	p.y = clampf(p.y, bounds_min.y, bounds_max.y)
	p.z = clampf(p.z, bounds_min.z, bounds_max.z)
	global_position = p

	# 진행 방향 바라보기 (-Z가 머리)
	if _vel.length() > 0.05:
		var fwd := _vel.normalized()
		if absf(fwd.dot(Vector3.UP)) < 0.98:
			var target_basis := Basis.looking_at(fwd, Vector3.UP)
			basis = basis.orthonormalized().slerp(target_basis, minf(1.0, 6.0 * delta))
	_wiggle(2.0 + _vel.length() * 3.0)


func _wiggle(freq: float) -> void:
	if _tail:
		_tail.rotation.y = sin(_t * freq) * 0.5


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	return m
