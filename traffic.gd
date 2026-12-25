extends Node3D
# правостороннее движение и пешеходы

const Humanoid = preload("res://characters/humanoid.gd")
var cars: Array = []
var peds: Array = []

func _ready() -> void:
	_car(1.0, -30.0, Color(0.5, 0.08, 0.07))
	_car(1.0, 20.0, Color(0.75, 0.76, 0.78))
	_car(-1.0, 35.0, Color(0.08, 0.15, 0.3))
	for i in 4:
		var side := 5.5 if i % 2 == 0 else -5.5
		_ped(Vector3(side, 0.17, -35.0 + i * 6.0 - (8.0 if side < 0 else 0.0)), false)
	_ped(Vector3(-5.5, 0.17, -10.0), true)
	_ped(Vector3(5.5, 0.17, -11.0), true)

func _body(shape: Shape3D, y: float, group: String) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position.y = y
	b.add_child(c)
	b.add_to_group(group)
	add_child(b)
	return b

func _solid(parent: Node3D, mesh: Mesh, color: Color, pos := Vector3.ZERO) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.35
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _car(dir: float, z: float, color: Color) -> void:
	var box := BoxShape3D.new() # невидимый коллайдер
	box.size = Vector3(1.75, 0.9, 4.1)
	var b := _body(box, 0.75, "traffic")
	b.position = Vector3(-2.0 * dir, 0.04, z) # dir +1 едет к +Z
	b.rotation.y = 0.0 if dir > 0 else PI
	var parts := [[PackedVector2Array([Vector2(-2.1, 0.35), Vector2(-2.05, 0.9), Vector2(0.8, 0.95), Vector2(2.0, 0.75), Vector2(2.1, 0.35)]), 1.75, color],
		[PackedVector2Array([Vector2(-1.5, 0.93), Vector2(-0.9, 1.45), Vector2(0.2, 1.45), Vector2(0.9, 0.93)]), 1.58, Color(0.05, 0.08, 0.12)]]
	for part in parts:
		var p := CSGPolygon3D.new()
		p.polygon = part[0]
		p.depth = part[1]
		p.rotation.y = -PI / 2
		p.position.x = -part[1] * 0.5
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		mat.roughness = 0.3
		p.material = mat
		b.add_child(p)
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.33
	wheel.bottom_radius = 0.33
	wheel.height = 0.22
	for x in [-0.82, 0.82]:
		for wz in [-1.35, 1.35]:
			_solid(b, wheel, Color(0.03, 0.03, 0.03), Vector3(x, 0.33, wz)).rotation.z = PI / 2
	cars.append({"body": b, "dir": dir, "speed": 0.0})

func _ped(pos: Vector3, crosses: bool) -> void:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	var b := _body(cap, 0.85, "ped")
	b.position = pos
	var h = Humanoid.new()
	b.add_child(h)
	h.build(Color.from_hsv(randf(), 0.35, 0.45), Color(0.12, 0.12, 0.14), Color(0.72, 0.52, 0.4), Color(0.15, 0.1, 0.07))
	peds.append({"body": b, "model": h, "dir": -signf(pos.x) if crosses else 1.0, "crosses": crosses, "wait": 0.0, "home_x": pos.x})

func _physics_process(delta: float) -> void:
	var wet: float = get_parent().street.wet
	var obstacles := get_tree().get_nodes_in_group("ped") + get_tree().get_nodes_in_group("vehicle") + get_tree().get_nodes_in_group("traffic")
	for c in cars:
		var b: Node3D = c["body"]
		var goal := lerpf(7.0, 5.0, wet)
		for o in obstacles:
			if o == b or not o.is_visible_in_tree():
				continue
			var ahead: float = (o.global_position.z - b.position.z) * c["dir"]
			if ahead > 0.0 and ahead < 7.5 and absf(o.global_position.x - b.position.x) < 1.8:
				goal = 0.0
		c["speed"] = move_toward(c["speed"], goal, (9.0 if goal == 0.0 else 2.5) * delta)
		b.position.z += c["speed"] * c["dir"] * delta
		if b.position.z * c["dir"] > 48.0:
			b.position.z = -48.0 * c["dir"]
	for p in peds:
		_step(p, delta)

func _step(p: Dictionary, delta: float) -> void:
	var b: Node3D = p["body"]
	var danger := false
	for v in get_tree().get_nodes_in_group("vehicle"):
		if v.speed_kmh() > 7.0 and v.global_position.distance_to(b.global_position) < 6.0:
			danger = true
	var move := Vector3.ZERO
	if p["crosses"]:
		p["wait"] -= delta
		var on_road := absf(b.position.x) < 4.2
		if p["wait"] <= 0.0 and (on_road or not danger):
			move.x = p["dir"] * 1.3
			if b.position.x * p["dir"] >= 5.5:
				p["dir"] = -p["dir"]
				p["wait"] = 6.0
				move = Vector3.ZERO
	else:
		var x: float = signf(p["home_x"]) * 6.4 if danger else p["home_x"]
		move.x = clampf(x - b.position.x, -1.0, 1.0) * 2.0 # отскок от дороги
		if not danger:
			move.z = p["dir"] * 1.1
		var player: Node3D = get_parent().player
		var rel := player.global_position - b.position
		if rel.length() < 1.6 and rel.z * p["dir"] > 0.0:
			move.x = signf(p["home_x"]) * 1.0 # обход
		if absf(b.position.z) > 40.0 and b.position.z * p["dir"] > 0.0:
			p["dir"] = -p["dir"]
	b.position += move * delta
	b.position.y = 0.17 if absf(b.position.x) > 4.1 else 0.03
	if move.length() > 0.05:
		b.rotation.y = atan2(-move.x, -move.z)
	p["model"].walk(move.length(), delta)
