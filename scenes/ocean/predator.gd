extends Node3D
## 곰치·상어: 영역(territory)에 오래 머물면 쫓아온다. 맞으면 가방의 물고기 1마리 손실.
## update()가 "hit"을 돌려주면 ocean.gd가 손실 처리.

var cfg: Dictionary = {}
var home := Vector3.ZERO
var state := "idle"            # idle / chase / retreat
var _time_in := 0.0
var _cooldown := 0.0
var _t := 0.0


func setup(pred_cfg: Dictionary, home_pos: Vector3) -> void:
	cfg = pred_cfg
	home = home_pos


func _ready() -> void:
	_t = randf() * 10.0
	position = home
	var sc: Array = cfg.get("scale", [0.3, 0.3, 1.5])
	var mesh := BoxMesh.new()
	mesh.size = Vector3(float(sc[0]), float(sc[1]), float(sc[2]))
	var body := MeshInstance3D.new()
	body.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(String(cfg.get("color", "#555555")))
	body.material_override = mat
	add_child(body)
	# 지느러미
	var fin_mesh := BoxMesh.new()
	fin_mesh.size = Vector3(0.05, float(sc[1]) * 0.8, float(sc[2]) * 0.25)
	var fin := MeshInstance3D.new()
	fin.mesh = fin_mesh
	fin.material_override = mat
	fin.position = Vector3(0, float(sc[1]) * 0.6, 0)
	add_child(fin)


func update(delta: float, diver_pos: Vector3) -> String:
	_t += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	var territory := float(cfg.get("territory", 6.0))
	var in_territory := diver_pos.distance_to(home) < territory
	_time_in = _time_in + delta if in_territory else maxf(0.0, _time_in - delta)

	var target := home + Vector3(cos(_t * 0.5) * 2.5, sin(_t * 0.7) * 0.5, sin(_t * 0.5) * 2.5)
	var speed := 1.5
	match state:
		"idle":
			if _cooldown <= 0.0 and _time_in >= float(cfg.get("trigger_sec", 2.5)):
				state = "chase"
		"chase":
			target = diver_pos
			speed = float(cfg.get("speed", 5.0))
			if diver_pos.distance_to(home) > territory * 1.8:
				state = "retreat"
			elif global_position.distance_to(diver_pos) < 1.3:
				state = "retreat"
				_cooldown = float(cfg.get("cooldown_sec", 6.0))
				_time_in = 0.0
				return "hit"
		"retreat":
			target = home
			speed = 4.0
			if global_position.distance_to(home) < 1.0:
				state = "idle"
	var to := target - global_position
	if to.length() > 0.05:
		global_position += to.normalized() * minf(speed * delta, to.length())
		var fwd := to.normalized()
		if absf(fwd.dot(Vector3.UP)) < 0.98:
			basis = basis.orthonormalized().slerp(Basis.looking_at(fwd, Vector3.UP), minf(1.0, 5.0 * delta))
	return ""


func is_chasing() -> bool:
	return state == "chase"
