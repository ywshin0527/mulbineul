extends CharacterBody3D
## 잠수부: 물속 이동(관성), 3인칭 카메라.
## WASD 수평 이동, Space 상승, Ctrl 하강, Shift 대시.

const SURFACE_Y := -0.3   # 수면 바로 아래까지만 올라갈 수 있다

var cfg: Dictionary = {}
var frozen := false        # 뜰채 미니게임·결과 화면 중 이동 정지
var camera: Camera3D
var external_push := Vector3.ZERO   # 해류 (ocean.gd가 매 프레임 설정)
var lantern: OmniLight3D

var _shake := 0.0
var _bubbles: CPUParticles3D
var _slow_t := 0.0
var _slow_mult := 1.0

var _pivot: Node3D
var _spring: SpringArm3D
var _model: Node3D
var _yaw := 0.0
var _pitch := -0.25
var _dashing := false


func setup(movement_cfg: Dictionary) -> void:
	cfg = movement_cfg


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.4
	shape.shape = capsule
	add_child(shape)

	_model = Node3D.new()
	add_child(_model)
	# 몸통: 누운 캡슐 (-Z가 앞)
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.3
	body_mesh.height = 1.4
	var body := _mesh(body_mesh, Color("f4a259"))
	body.rotation_degrees.x = 90.0
	_model.add_child(body)
	# 산소통
	var tank_mesh := CylinderMesh.new()
	tank_mesh.top_radius = 0.13
	tank_mesh.bottom_radius = 0.13
	tank_mesh.height = 0.7
	var tank := _mesh(tank_mesh, Color("9aa5ad"))
	tank.rotation_degrees.x = 90.0
	tank.position = Vector3(0, 0.3, 0.1)
	_model.add_child(tank)
	# 마스크
	var mask_mesh := BoxMesh.new()
	mask_mesh.size = Vector3(0.3, 0.15, 0.1)
	var mask := _mesh(mask_mesh, Color("2b3a42"))
	mask.position = Vector3(0, 0.1, -0.68)
	_model.add_child(mask)
	# 오리발
	for side in [-1.0, 1.0]:
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.2, 0.04, 0.4)
		var fin := _mesh(fin_mesh, Color("2e86ab"))
		fin.position = Vector3(0.12 * side, 0, 0.85)
		_model.add_child(fin)

	_pivot = Node3D.new()
	_pivot.top_level = true
	add_child(_pivot)
	_spring = SpringArm3D.new()
	_spring.spring_length = 4.5
	_spring.margin = 0.2
	_spring.add_excluded_object(get_rid())
	_pivot.add_child(_spring)
	camera = Camera3D.new()
	camera.fov = 70.0
	_spring.add_child(camera)
	camera.current = true
	_update_pivot()
	_add_bubbles()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := float(cfg.get("mouse_sens", 0.003)) * Settings.mouse_mult
		_yaw -= event.relative.x * sens
		_pitch = clampf(_pitch - event.relative.y * sens, -1.3, 0.9)


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var vert := Input.get_axis("swim_down", "swim_up")
	var dir := Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y)

	var moving := input != Vector2.ZERO or vert != 0.0
	_dashing = not frozen and moving and Input.is_action_pressed("dash")
	var speed := float(cfg.get("dash_speed", 7.5)) if _dashing else float(cfg.get("swim_speed", 4.0))
	var vspeed := float(cfg.get("vertical_speed", 3.0))
	if _dashing:
		vspeed *= float(cfg.get("dash_speed", 7.5)) / float(cfg.get("swim_speed", 4.0))
	var wish := dir * speed + Vector3.UP * vert * vspeed
	if _slow_t > 0.0:
		_slow_t -= delta
		wish *= _slow_mult
	if frozen:
		wish = Vector3.ZERO

	# 물속 관성: 목표 속도로 천천히 수렴, 손을 떼면 천천히 멈춘다
	var rate := float(cfg.get("accel", 3.0)) if wish != Vector3.ZERO else float(cfg.get("drag", 1.5))
	velocity = velocity.lerp(wish, 1.0 - exp(-rate * delta))
	velocity += external_push * delta * 2.0
	move_and_slide()

	if global_position.y > SURFACE_Y:
		global_position.y = SURFACE_Y
		velocity.y = minf(velocity.y, 0.0)

	# 몸을 진행 방향으로 돌리고, 오르내릴 때 살짝 기울인다
	if Vector2(velocity.x, velocity.z).length() > 0.3:
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(-velocity.x, -velocity.z), minf(1.0, 8.0 * delta))
	_model.rotation.x = lerpf(_model.rotation.x, clampf(velocity.y * 0.15, -0.6, 0.6), minf(1.0, 5.0 * delta))
	_update_pivot()


## 해파리 등에 쏘여 잠시 느려짐
func slow(sec: float, mult: float) -> void:
	_slow_t = sec
	_slow_mult = mult


func is_slowed() -> bool:
	return _slow_t > 0.0


func add_lantern(light_range: float, energy: float) -> void:
	lantern = OmniLight3D.new()
	lantern.light_color = Color("fff1c9")
	lantern.omni_range = light_range
	lantern.light_energy = energy
	lantern.position = Vector3(0, 0.4, -0.8)
	lantern.visible = false
	add_child(lantern)


## 다쳤을 때 카메라 흔들림
func shake(amount: float = 0.25) -> void:
	_shake = maxf(_shake, amount)


func _add_bubbles() -> void:
	_bubbles = CPUParticles3D.new()
	_bubbles.amount = 24
	_bubbles.lifetime = 1.6
	_bubbles.local_coords = false
	_bubbles.emitting = false
	_bubbles.position = Vector3(0, 0.45, -0.5)
	_bubbles.direction = Vector3(0, 1, 0)
	_bubbles.spread = 25.0
	_bubbles.initial_velocity_min = 0.6
	_bubbles.initial_velocity_max = 1.4
	_bubbles.gravity = Vector3(0, 0.8, 0)
	_bubbles.scale_amount_min = 0.5
	_bubbles.scale_amount_max = 1.2
	var m := SphereMesh.new()
	m.radius = 0.04
	m.height = 0.08
	m.radial_segments = 6
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.97, 1.0, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = mat
	_bubbles.mesh = m
	add_child(_bubbles)


func is_dashing() -> bool:
	return _dashing


func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_update_pivot()


func _update_pivot() -> void:
	_pivot.global_position = global_position + Vector3(0, 0.6, 0)
	_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	if camera != null:
		if _shake > 0.0:
			camera.h_offset = randf_range(-_shake, _shake)
			camera.v_offset = randf_range(-_shake, _shake)
			_shake = maxf(0.0, _shake - get_physics_process_delta_time() * 1.2)
		else:
			camera.h_offset = 0.0
			camera.v_offset = 0.0
	if _bubbles != null:
		# 물속에서 움직이면 숨 거품, 대시하면 더 많이
		_bubbles.emitting = global_position.y < -0.6 and (velocity.length() > 1.0 or randf() < 0.02)
		_bubbles.speed_scale = 1.6 if _dashing else 1.0


func _mesh(m: Mesh, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = Look.mat(color)
	return mi
