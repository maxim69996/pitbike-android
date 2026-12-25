extends CharacterBody3D

var enduro := false
var home: Transform3D
var driven := false
var throttle := 0.0
var brake_in := 0.0
var steer_in := 0.0
var wet := 0.0
var message := ""
var camera := Camera3D.new()
var lean := Node3D.new()
var pivot := Node3D.new()
var model := Node3D.new()
var speed := 0.0
var pitch := 0.0
var state := "cruise"
var susp := 0.0
var susp_v := 0.0
var last_y := 0.0
var radius := 0.26

func _ready() -> void:
	radius = 0.33 if enduro else 0.26
	floor_max_angle = deg_to_rad(60)
	floor_snap_length = 0.3
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.5
	var col := CollisionShape3D.new()
	col.shape = shape
	col.rotation.x = PI / 2
	col.position.y = 0.32
	add_child(col)
	add_child(lean)
	lean.add_child(pivot)
	pivot.position = Vector3(0, radius, 0.55) # ось заднего колеса
	pivot.add_child(model)
	model.position = -pivot.position
	var black := Color(0.04, 0.04, 0.04)
	var steel := Color(0.55, 0.57, 0.6)
	var paint := Color(0.1, 0.45, 0.2) if enduro else Color(0.7, 0.08, 0.05)
	for z in [-0.6, 0.55]:
		var tire := TorusMesh.new()
		tire.inner_radius = radius - 0.09
		tire.outer_radius = radius
		_mesh(tire, Vector3(0, radius, z), black).rotation.z = PI / 2
		_tube(Vector3(-0.07, radius, z), Vector3(0.07, radius, z), 0.06, steel)
	var seat_y := radius + 0.45
	var head := Vector3(0, seat_y + 0.2, -0.33)
	var rear := Vector3(0, radius, 0.55)
	var engine := Vector3(0, radius + 0.08, 0)
	_tube(Vector3(0, radius, -0.6), head, 0.035, steel)
	_tube(head, engine, 0.035, paint)
	_tube(engine, rear, 0.035, black)
	_tube(Vector3(0, seat_y, 0.2), rear, 0.025, steel)
	_tube(engine + Vector3(-0.14, 0, 0), engine + Vector3(0.14, 0, 0), 0.13, steel)
	_tube(Vector3(0, seat_y + 0.08, -0.25), Vector3(0, seat_y + 0.03, 0.02), 0.12, paint)
	_tube(Vector3(0, seat_y, 0.05), Vector3(0, seat_y + 0.02, 0.5), 0.07, black)
	_tube(head + Vector3(-0.33, 0.1, 0.03), head + Vector3(0.33, 0.1, 0.03), 0.018, black)
	_tube(Vector3(0.12, radius, 0.1), Vector3(0.12, radius + 0.25, 0.75), 0.035, steel)
	camera.position = Vector3(0, seat_y + 0.62, 0.3)
	camera.rotation.x = -0.22
	camera.near = 0.05
	add_child(camera)

func _mesh(mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.4
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	model.add_child(mi)
	return mi

func _tube(a: Vector3, b: Vector3, r: float, color: Color) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = a.distance_to(b)
	_mesh(c, (a + b) * 0.5, color).basis = Basis(Quaternion(Vector3.UP, a.direction_to(b)))

func speed_kmh() -> float:
	return speed * 3.6

func _clear_ahead() -> float:
	var from := global_position + Vector3.UP * 0.1
	var q := PhysicsRayQueryParameters3D.create(from, from - global_basis.z * 21.0)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return from.distance_to(hit["position"]) if hit else 100.0

func request_wheelie() -> void:
	if state != "cruise":
		return
	if speed_kmh() < 15.0 or speed_kmh() > 45.0:
		message = "Вилли: нужно 15–45 км/ч"
	elif _clear_ahead() < 20.0:
		message = "Впереди препятствие"
	else:
		state = "lift"

func _wheelie(delta: float) -> void:
	if state != "cruise" and state != "drop" and (_clear_ahead() < 8.0 or pitch > 55.0 or speed_kmh() < 8.0):
		state = "drop"
		message = "Срыв вилли"
	match state:
		"lift":
			pitch += 70.0 * delta
			if pitch >= 25.0:
				state = "balance"
		"balance":
			pitch += (throttle * 30.0 - brake_in * 60.0 - 12.0) * delta
			if pitch <= 2.0:
				state = "drop"
		"drop":
			pitch = move_toward(pitch, 0.0, 180.0 * delta)
			if pitch == 0.0:
				state = "cruise"
				susp_v -= 0.8

func _physics_process(delta: float) -> void:
	var gas := throttle if driven else 0.0
	var stop := brake_in if driven else 1.0
	var top := 22.0 if enduro else 16.0
	var grip := lerpf(1.0, 0.6, wet)
	var accel := gas * (6.0 if enduro else 5.0) - stop * 9.0 * grip - 0.6
	speed = clampf(speed + accel * delta, 0.0, top)
	var steer := steer_in if driven else 0.0
	if state != "cruise":
		steer *= 0.25
	var yaw := steer * 1.9 * grip * clampf(speed / 3.0, 0.0, 1.0) * lerpf(1.0, 0.45, speed / top)
	rotate_y(yaw * delta)
	var target := -global_basis.z * speed
	var response := (30.0 * grip) * delta
	velocity.x = move_toward(velocity.x, target.x, response)
	velocity.z = move_toward(velocity.z, target.z, response)
	velocity.y -= 9.8 * delta
	move_and_slide()
	if is_on_wall():
		speed = minf(speed, Vector2(get_real_velocity().x, get_real_velocity().z).length())
	_wheelie(delta)
	pivot.rotation.x = deg_to_rad(pitch)
	lean.rotation.z = lerpf(lean.rotation.z, clampf(atan(speed * yaw / 9.8), -0.6, 0.6), 8.0 * delta)
	susp_v += (-(global_position.y - last_y) * 8.0 - susp * 120.0 - susp_v * 14.0) * delta
	susp = clampf(susp + susp_v * delta, -0.08, 0.08)
	last_y = global_position.y
	lean.position.y = susp
	camera.rotation.x = -0.22 + deg_to_rad(pitch) * 0.4
	if global_position.y < -5.0:
		global_transform = home
		speed = 0.0
