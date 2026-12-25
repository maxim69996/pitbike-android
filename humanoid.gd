extends Node3D
# процедурная фигура: корпус, голова, конечности на шарнирах

var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var t := 0.0

func build(shirt: Color, pants: Color, skin: Color, hair: Color, size := 1.0) -> void:
	_part(self, _capsule(0.19, 0.62), Vector3(0, 1.15, 0), shirt)
	_part(self, _ball(0.13), Vector3(0, 1.6, 0), skin)
	_part(self, _ball(0.135), Vector3(0, 1.65, 0.035), hair)
	for s in [-1.0, 1.0]:
		_part(self, _ball(0.017), Vector3(s * 0.045, 1.61, -0.125), Color(0.08, 0.05, 0.04))
		var hip := Node3D.new()
		hip.position = Vector3(s * 0.1, 0.88, 0)
		add_child(hip)
		_part(hip, _capsule(0.085, 0.9), Vector3(0, -0.43, 0), pants)
		legs.append(hip)
		var shoulder := Node3D.new()
		shoulder.position = Vector3(s * 0.25, 1.38, 0)
		add_child(shoulder)
		_part(shoulder, _capsule(0.06, 0.62), Vector3(0, -0.28, 0), shirt)
		_part(shoulder, _ball(0.052), Vector3(0, -0.61, 0), skin)
		arms.append(shoulder)
	scale = Vector3.ONE * size

func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	return m

func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m

func _part(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

func walk(speed: float, delta: float) -> void:
	t += delta * speed * 3.5
	var a := sin(t) * clampf(speed * 0.25, 0.0, 0.8)
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		legs[i].rotation.x = a * side
		arms[i].rotation = Vector3(-a * side, 0, 0)

func sit() -> void:
	for i in 2:
		legs[i].rotation.x = 1.3
		arms[i].rotation = Vector3(1.1, 0, 0)

func hands_up() -> void:
	for i in 2:
		legs[i].rotation.x = 0.0
		arms[i].rotation = Vector3(0, 0, -2.8 if i == 0 else 2.8)
