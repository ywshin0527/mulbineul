extends RefCounted
## 물고기·포식자 로우폴리 모델을 기본 도형으로 조립한다. 실루엣만으로 종이 구분되게 형태를 과장.
## build(shape, size, color, glow) -> { "root": Node3D, "tail": Node3D(없으면 null) }   (-Z가 머리)
## shape: fish / deep / flat / shrimp / squid / angler / eel / shark

const LookScript = preload("res://scripts/autoload/look.gd")


static func build(shape: String, size: Vector3, color: Color, glow: float = 0.0) -> Dictionary:
	var root := Node3D.new()
	var body_mat := LookScript.mat(color, glow)
	var dark := LookScript.mat(color.darkened(0.3), glow * 0.5)
	var tail: Node3D = null
	match shape:
		"flat":
			_add_ellipsoid(root, Vector3(size.x, size.y, size.z), body_mat)
			tail = _add(root, _box(Vector3(size.x * 0.5, size.y * 0.6, size.z * 0.25)), dark, Vector3(0, 0, size.z * 0.55))
			for side in [-1.0, 1.0]:
				_add(root, _sphere(size.z * 0.06), LookScript.mat(Color("1f2a30")), Vector3(size.x * 0.12 * side, size.y * 0.5, -size.z * 0.3))
		"shrimp":
			for i in 4:
				var r := size.x * (0.6 - i * 0.1)
				_add(root, _sphere(r), body_mat, Vector3(0, -i * size.y * 0.15, -size.z * 0.35 + i * size.z * 0.25))
			tail = _add(root, _box(Vector3(size.x * 0.8, size.y * 0.1, size.z * 0.2)), dark, Vector3(0, -size.y * 0.5, size.z * 0.55))
			for side in [-1.0, 1.0]:
				var ant := _add(root, _box(Vector3(0.01, 0.01, size.z * 1.2)), dark, Vector3(size.x * 0.2 * side, size.y * 0.2, -size.z * 0.9))
				ant.rotation.y = 0.25 * side
		"squid":
			var mantle := CylinderMesh.new()
			mantle.top_radius = 0.0
			mantle.bottom_radius = size.x * 0.5
			mantle.height = size.z * 0.7
			mantle.radial_segments = 8
			var m := _add(root, mantle, body_mat, Vector3(0, 0, -size.z * 0.15))
			m.rotation.x = -PI / 2.0
			tail = Node3D.new()
			tail.position = Vector3(0, 0, size.z * 0.25)
			root.add_child(tail)
			for i in 6:
				var a := TAU * i / 6.0
				_add(tail, _box(Vector3(0.025, 0.025, size.z * 0.5)), dark, Vector3(cos(a) * size.x * 0.25, sin(a) * size.x * 0.25, size.z * 0.25))
		"angler":
			_add_ellipsoid(root, size, body_mat)
			_add(root, _box(Vector3(size.x * 0.8, size.y * 0.12, size.z * 0.1)), LookScript.mat(Color("e9e2d0")), Vector3(0, -size.y * 0.1, -size.z * 0.48))
			tail = _add(root, _box(Vector3(0.04, size.y * 0.6, size.z * 0.35)), dark, Vector3(0, 0, size.z * 0.6))
		"eel":
			var cap := CapsuleMesh.new()
			cap.radius = size.x * 0.5
			cap.height = size.z
			cap.radial_segments = 8
			cap.rings = 2
			var e := _add(root, cap, body_mat, Vector3.ZERO)
			e.rotation.x = PI / 2.0
			_add(root, _box(Vector3(0.03, size.y * 0.5, size.z * 0.8)), dark, Vector3(0, size.x * 0.45, 0))
			tail = _add(root, _box(Vector3(0.03, size.y * 0.6, size.z * 0.2)), dark, Vector3(0, 0, size.z * 0.55))
		"shark":
			_add_ellipsoid(root, size, body_mat)
			_add(root, _prism(Vector3(size.z * 0.25, size.y * 0.7, 0.05)), dark, Vector3(0, size.y * 0.6, 0))
			for side in [-1.0, 1.0]:
				var fin := _add(root, _box(Vector3(size.x * 0.9, 0.04, size.z * 0.15)), dark, Vector3(size.x * 0.6 * side, -size.y * 0.2, -size.z * 0.05))
				fin.rotation.z = -0.3 * side
			tail = _add(root, _box(Vector3(0.05, size.y * 1.1, size.z * 0.18)), dark, Vector3(0, size.y * 0.15, size.z * 0.55))
			tail.rotation.x = 0.4
		_:
			# fish / deep(체고가 높은 물고기)
			_add_ellipsoid(root, size, body_mat)
			tail = _add(root, _box(Vector3(0.03, size.y * 0.75, size.y * 0.75)), dark, Vector3(0, 0, size.z * 0.55))
			tail.rotation.x = PI / 4.0
			var fin_h := size.y * (0.5 if shape == "deep" else 0.35)
			var dorsal := _add(root, _prism(Vector3(size.z * 0.35, fin_h, 0.03)), dark, Vector3(0, size.y * 0.5, 0))
			dorsal.rotation.y = PI / 2.0
			for side in [-1.0, 1.0]:
				_add(root, _sphere(maxf(size.y * 0.09, 0.02)), LookScript.mat(Color("1f2a30")), Vector3(size.x * 0.4 * side, size.y * 0.12, -size.z * 0.33))
	return { "root": root, "tail": tail }


static func _add(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


## 늘린 구 (몸통). 이 메시 노드만 스케일하므로 형제 노드(지느러미)는 찌그러지지 않는다.
static func _add_ellipsoid(parent: Node3D, size: Vector3, m: Material) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 8
	s.rings = 4
	var mi := _add(parent, s, m, Vector3.ZERO)
	mi.scale = size
	return mi


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 6
	s.rings = 3
	return s


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _prism(size: Vector3) -> PrismMesh:
	var p := PrismMesh.new()
	p.size = size
	return p
