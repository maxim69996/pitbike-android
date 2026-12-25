extends CharacterBody3D

var move_input := Vector2.ZERO
var sprint := false
var camera := Camera3D.new()
var hands := Node3D.new()
var shape := CollisionShape3D.new()
var bob := 0.0

func _ready() -> void:
	floor_max_angle = deg_to_rad(60) # переступать бордюры 15 см
	floor_snap_length = 0.3
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.75
	shape.shape = capsule
	shape.position.y = 0.875
	add_child(shape)
	camera.position.y = 1.65
	camera.fov = 72
	camera.near = 0.05
	add_child(camera)
	camera.add_child(hands)
	for s in [-1.0, 1.0]:
		_hand(s)

func _part(pos: Vector3, rot: Vector3, r: float, h: float, color: Color) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = r
	mesh.height = h
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.75
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	hands.add_child(mi)

func _hand(s: float) -> void:
	var skin := Color(0.72, 0.5, 0.39)
	var jacket := Color(0.05, 0.07, 0.11)
	var fwd := Vector3(PI / 2, 0, 0)
	_part(Vector3(s * 0.27, -0.3, -0.33), fwd, 0.055, 0.34, jacket)
	_part(Vector3(s * 0.25, -0.28, -0.52), fwd, 0.04, 0.12, skin)
	for f in 4:
		_part(Vector3(s * 0.25 + (f - 1.5) * 0.019, -0.28, -0.6), fwd, 0.009, 0.08, skin)
	_part(Vector3(s * 0.2, -0.28, -0.53), Vector3(PI / 2, s * 0.7, 0), 0.012, 0.07, skin)

func look(d: Vector2) -> void:
	rotate_y(-d.x * 0.005)
	camera.rotation.x = clampf(camera.rotation.x - d.y * 0.005, -1.3, 1.3)

func reach() -> void:
	var t := create_tween()
	t.tween_property(hands, "position:z", -0.25, 0.15)
	t.tween_property(hands, "position:z", 0.0, 0.25)

func set_active(on: bool) -> void:
	visible = on
	shape.disabled = not on
	set_physics_process(on)

func _physics_process(delta: float) -> void:
	var fast := sprint or move_input.length() > 0.95
	var dir := basis * Vector3(move_input.x, 0, move_input.y)
	var v := dir * (5.2 if fast else 2.6)
	velocity.x = move_toward(velocity.x, v.x, 18.0 * delta)
	velocity.z = move_toward(velocity.z, v.z, 18.0 * delta)
	velocity.y -= 9.8 * delta
	move_and_slide()
	bob += delta * Vector2(velocity.x, velocity.z).length() * 2.2
	hands.position.y = sin(bob) * 0.012
	if global_position.y < -5.0:
		global_position = Vector3(-16, 0.3, 10)
