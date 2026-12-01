extends Node3D
## 손님: 입구 → 자리까지 걸어와 주문, 인내심이 줄며 기다리고, 먹고, 계산 후 퇴장.
## 상태: walking_in → waiting → eating → leaving (화나면 waiting → leaving)

signal arrived(customer)
signal angry(customer)
signal finished_eating(customer)
signal left(customer)

var type_id := ""
var data: Dictionary = {}        # customers.json 항목
var recipe_id := ""
var table_index := -1
var state := "walking_in"
var patience := 60.0
var patience_max := 60.0
var cooked := false              # 이 손님 몫 요리가 이미 만들어졌는지
var served_stars := 0
var served_quality := 0.0
var served_patience_ratio := 0.0
var npc_id := ""                 # 단골 NPC면 id
var price_mult := 1.0            # 살린 탄 요리 등 가격 보정
var sat_penalty := 0.0           # 메뉴를 바꿔 권한 경우 만족도 감소

var _color := Color.WHITE
var _path: Array = []
var _exit_path: Array = []
var _speed := 2.2
var _eat_time := 5.0
var _eat_left := 0.0
var _label: Label3D
var _dish_name := ""


func setup(type: String, cdata: Dictionary, color: Color, path: Array, exit_path: Array,
		patience_sec: float, walk_speed: float, eat_sec: float) -> void:
	type_id = type
	data = cdata
	_color = color
	_path = path.duplicate()
	_exit_path = exit_path.duplicate()
	patience = patience_sec
	patience_max = patience_sec
	_speed = walk_speed
	_eat_time = eat_sec


func _ready() -> void:
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.28
	body_mesh.height = 1.1
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	body.material_override = _mat(_color)
	body.position.y = 0.55
	add_child(body)
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.2
	head_mesh.height = 0.4
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.material_override = _mat(Color("f1c27d"))
	head.position.y = 1.3
	add_child(head)

	# 단골은 모자를 써서 구분
	if npc_id != "":
		var hat_mesh := CylinderMesh.new()
		hat_mesh.top_radius = 0.16
		hat_mesh.bottom_radius = 0.26
		hat_mesh.height = 0.18
		hat_mesh.radial_segments = 8
		var hat := MeshInstance3D.new()
		hat.mesh = hat_mesh
		hat.material_override = _mat(_color.darkened(0.35))
		hat.position.y = 1.52
		add_child(hat)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 40
	_label.outline_size = 10
	_label.pixel_size = 0.006
	_label.position.y = 2.0
	_label.text = String(data.get("name", ""))
	add_child(_label)


func _process(delta: float) -> void:
	match state:
		"walking_in":
			if _walk(_path, delta):
				state = "waiting"
				arrived.emit(self)
		"waiting":
			patience -= delta
			_update_label()
			if patience <= 0.0:
				_leave(true)
		"eating":
			_eat_left -= delta
			if _eat_left <= 0.0:
				finished_eating.emit(self)
				_leave(false)
		"leaving":
			if _walk(_exit_path, delta):
				left.emit(self)
				queue_free()


func start_waiting(dish_name: String) -> void:
	_dish_name = dish_name
	_update_label()


func patience_ratio() -> float:
	return clampf(patience / patience_max, 0.0, 1.0) if patience_max > 0.0 else 0.0


## 인내심을 최대치 대비 비율만큼 회복 (서비스 반찬, 메뉴 바꿔 권하기)
func add_patience(ratio: float) -> void:
	patience = minf(patience_max, patience + patience_max * ratio)
	_update_label()


func serve(stars: int, quality: float, mult: float = 1.0) -> void:
	price_mult = mult
	served_stars = stars
	served_quality = quality
	served_patience_ratio = patience_ratio()
	state = "eating"
	_eat_left = _eat_time
	_label.modulate = Color.WHITE
	_label.text = "냠냠… %d성" % stars


## 영업 종료 등으로 조용히 떠난다 (평판 영향 없음)
func leave_quietly() -> void:
	if state != "leaving":
		state = "leaving"
		_label.text = ""


func _leave(is_angry: bool) -> void:
	state = "leaving"
	if is_angry:
		_label.modulate = Color("e4572e")
		_label.text = "너무 오래 걸려요!"
		angry.emit(self)
	else:
		_label.text = "잘 먹었어요!"


func _update_label() -> void:
	var r := patience_ratio()
	var filled := int(ceil(r * 8.0))
	_label.text = "%s\n%s%s" % [_dish_name, "■".repeat(filled), "□".repeat(8 - filled)]
	if r > 0.5:
		_label.modulate = Color("8ee58e")
	elif r > 0.25:
		_label.modulate = Color("f2c14e")
	else:
		_label.modulate = Color("ff6b5b")


## 경로를 따라 걷는다. 끝에 닿으면 true.
func _walk(path: Array, delta: float) -> bool:
	if path.is_empty():
		return true
	var target: Vector3 = path[0]
	var to := target - position
	to.y = 0.0
	var step := _speed * delta
	if to.length() <= step:
		position = Vector3(target.x, position.y, target.z)
		path.pop_front()
		return path.is_empty()
	position += to.normalized() * step
	rotation.y = atan2(-to.x, -to.z)
	return false


func _mat(c: Color) -> StandardMaterial3D:
	return Look.mat(c)
