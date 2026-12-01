extends Node3D
## 해파리: 구역 안을 천천히 떠다닌다. 닿으면 산소 감소 + 잠시 느려짐 (판정은 ocean.gd).

var bounds_min := Vector3.ZERO
var bounds_max := Vector3.ZERO
var drift_speed := 0.4
var _dir := Vector3.ZERO
var _t := 0.0


func setup(bmin: Vector3, bmax: Vector3, speed: float) -> void:
	bounds_min = bmin
	bounds_max = bmax
	drift_speed = speed


func _ready() -> void:
	_t = randf() * 10.0
	_dir = Vector3(randf() - 0.5, (randf() - 0.5) * 0.3, randf() - 0.5).normalized()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.6, 0.85, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color("ff8fd1")
	mat.emission_energy_multiplier = 0.8
	var bell_mesh := SphereMesh.new()
	bell_mesh.radius = 0.5
	bell_mesh.height = 0.6
	bell_mesh.is_hemisphere = true
	var bell := MeshInstance3D.new()
	bell.mesh = bell_mesh
	bell.material_override = mat
	add_child(bell)
	for i in 5:
		var t_mesh := BoxMesh.new()
		t_mesh.size = Vector3(0.03, 1.0, 0.03)
		var tentacle := MeshInstance3D.new()
		tentacle.mesh = t_mesh
		tentacle.material_override = mat
		var a := TAU * i / 5.0
		tentacle.position = Vector3(cos(a) * 0.25, -0.5, sin(a) * 0.25)
		add_child(tentacle)


func _process(delta: float) -> void:
	_t += delta
	var p := position + _dir * drift_speed * delta + Vector3(0, sin(_t * 1.5) * 0.3 * delta, 0)
	for axis in 3:
		if p[axis] < bounds_min[axis] or p[axis] > bounds_max[axis]:
			_dir[axis] = -_dir[axis]
	position = p.clamp(bounds_min, bounds_max)
	scale.y = 1.0 + sin(_t * 3.0) * 0.08
