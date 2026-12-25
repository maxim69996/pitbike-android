extends VehicleBody3D

var cfg: Dictionary
var home: Transform3D
var driven := false
var throttle := 0.0
var brake_in := 0.0
var steer_in := 0.0
var wet := 0.0
var camera := Camera3D.new()
var wheels: Array[VehicleWheel3D] = []
var beacons: Array = []
var beams: Array[SpotLight3D] = []
var wipers: Array[Node3D] = []
var siren := AudioStreamPlayer3D.new()
var air_horn := AudioStreamPlayer3D.new()
var bar_on := false
var wipers_on := false
var clock := 0.0

func _ready() -> void:
	mass = cfg["mass_kg"]
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.18 + cfg["com_y_from_axle_m"], 0)
	var box := BoxShape3D.new() # невидимый коллайдер
	box.size = Vector3(1.75, 0.6, 4.3)
	var col := CollisionShape3D.new()
	col.shape = box
	col.position.y = 0.3
	add_child(col)
	var s: Dictionary = cfg["suspension"]
	for z in [1.4, -1.35]:
		for x in [0.8, -0.8]:
			var w := VehicleWheel3D.new()
			w.position = Vector3(x, 0, z)
			w.wheel_radius = 0.34
			w.wheel_rest_length = s["rest_m"]
			w.suspension_travel = s["travel_clamp_m"]
			w.suspension_stiffness = s["stiffness"]
			w.damping_compression = s["damp_compress"]
			w.damping_relaxation = s["damp_rebound"]
			w.suspension_max_force = 20000.0
			w.wheel_roll_influence = 0.1
			w.use_as_steering = z > 0
			w.use_as_traction = z < 0
			add_child(w)
			wheels.append(w)
			_cyl(w, Vector3.ZERO, 0.34, 0.24, Color(0.03, 0.03, 0.03)).rotation.z = PI / 2
			_cyl(w, Vector3.ZERO, 0.2, 0.26, Color(0.6, 0.62, 0.65)).rotation.z = PI / 2
	var white := Color(0.85, 0.86, 0.88)
	_profile([Vector2(-2.2, -0.05), Vector2(-2.2, 0.5), Vector2(-1.4, 0.58), Vector2(0.85, 0.58),
		Vector2(2.15, 0.42), Vector2(2.2, -0.05)], 1.8, white)
	_profile([Vector2(-1.45, 0.58), Vector2(-0.85, 1.12), Vector2(0.2, 1.12), Vector2(0.9, 0.58)], 1.62, Color(0.05, 0.08, 0.12))
	for x in [-0.91, 0.91]:
		_profile([Vector2(-1.9, 0.2), Vector2(-1.9, 0.34), Vector2(1.9, 0.34), Vector2(1.9, 0.2)], 0.02, Color(0.02, 0.1, 0.5), x)
		var l := Label3D.new()
		l.text = "ДПС"
		l.font = preload("res://ui/fonts/PitbikeCondensed-Bold.ttf")
		l.font_size = 64
		l.position = Vector3(x * 1.02, 0.46, 0)
		l.rotation.y = signf(x) * PI / 2
		l.modulate = Color(0.02, 0.1, 0.5)
		add_child(l)
	for x in [-0.35, 0.35]:
		var color := Color.RED if x > 0 else Color.BLUE
		var lens := _cyl(self, Vector3(x, 1.18, -0.3), 0.07, 0.45, color)
		lens.rotation.z = PI / 2
		var light := OmniLight3D.new()
		light.light_color = color
		light.omni_range = 14.0
		light.position = Vector3(x, 1.35, -0.3)
		light.visible = false
		add_child(light)
		beacons.append([lens.material_override, light])
		var beam := SpotLight3D.new()
		beam.position = Vector3(x * 1.8, 0.35, 2.25)
		beam.rotation.y = PI
		beam.spot_range = 25.0
		beam.light_energy = 4.0
		beam.visible = false
		add_child(beam)
		beams.append(beam)
		var pivot := Node3D.new()
		pivot.position = Vector3(x, 0.62, 0.88)
		add_child(pivot)
		_cyl(pivot, Vector3(0, 0.2, -0.04), 0.012, 0.4, Color.BLACK).rotation.x = -0.2
		pivot.rotation.z = 1.4
		wipers.append(pivot)
	var wheel_mesh := TorusMesh.new()
	wheel_mesh.inner_radius = 0.15
	wheel_mesh.outer_radius = 0.18
	var steering_wheel := MeshInstance3D.new()
	steering_wheel.mesh = wheel_mesh
	steering_wheel.position = Vector3(0.38, 0.62, 0.35)
	steering_wheel.rotation.x = -1.2
	add_child(steering_wheel)
	_cyl(self, Vector3(0, 0.55, 0.62), 0.09, 1.55, Color(0.08, 0.08, 0.09)).rotation.z = PI / 2
	camera.position = Vector3(0.38, 0.95, -0.2)
	camera.rotation = Vector3(-0.08, PI, 0)
	camera.near = 0.05
	add_child(camera)
	siren.stream = _tone(2.0, func(t): return 600.0 + 500.0 * (0.5 - 0.5 * cos(PI * t)), true)
	air_horn.stream = _tone(0.6, func(_t): return 420.0, false)
	add_child(siren)
	add_child(air_horn)

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.35
	m.emission = color
	return m

func _cyl(parent: Node3D, pos: Vector3, r: float, h: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi

func _profile(points: Array, width: float, color: Color, x := 0.0) -> void:
	var p := CSGPolygon3D.new()
	p.polygon = PackedVector2Array(points) # (z, y)
	p.depth = width
	p.rotation.y = -PI / 2
	p.position.x = x - width * 0.5
	p.material = _mat(color)
	add_child(p)

func _tone(seconds: float, freq: Callable, loop: bool) -> AudioStreamWAV:
	var rate := 22050
	var n := int(seconds * rate)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phase := 0.0
	for i in n:
		phase += TAU * float(freq.call(float(i) / rate)) / rate
		bytes.encode_s16(i * 2, int(signf(sin(phase)) * 2500 + sin(phase) * 5000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = n
	return w

func toggle(id: String) -> void:
	match id:
		"bar":
			bar_on = not bar_on
		"siren":
			if siren.playing:
				siren.stop()
			else:
				siren.play()
		"wipers":
			wipers_on = not wipers_on
		"lights":
			for b in beams:
				b.visible = not b.visible

func horn() -> void:
	air_horn.play()

func speed_kmh() -> float:
	return linear_velocity.length() * 3.6

func _steer_limit(kmh: float) -> float:
	var table: Array = cfg["steer_deg_by_kmh"]
	for i in range(1, table.size()):
		if kmh <= table[i][0]:
			var t := inverse_lerp(table[i - 1][0], table[i][0], kmh)
			return deg_to_rad(lerpf(table[i - 1][1], table[i][1], t))
	return deg_to_rad(table[-1][1])

func _physics_process(delta: float) -> void:
	var forward := linear_velocity.dot(global_basis.z)
	var reverse := driven and brake_in > 0.0 and forward < 0.5
	engine_force = 0.0
	brake = 45.0 if not driven else 0.0
	if driven:
		engine_force = -1500.0 * brake_in if reverse else 2600.0 * throttle
		brake = 0.0 if reverse else 45.0 * brake_in
		if throttle == 0.0 and brake_in == 0.0:
			brake = 4.0
	var target := steer_in * _steer_limit(speed_kmh()) if driven else 0.0
	steering = move_toward(steering, target, 1.8 * delta)
	for w in wheels:
		w.wheel_friction_slip = lerpf(6.0, 3.0, wet)
	var yaw_max: float = cfg["max_yaw_rate_rad_s"]
	angular_velocity.y = clampf(angular_velocity.y, -yaw_max, yaw_max)
	var roll := global_basis.x.y
	var rate := angular_velocity.dot(global_basis.z)
	apply_torque(global_basis.z * (-roll * float(cfg["anti_roll_n_per_m"]) - rate * 4000.0))
	if global_position.y < -5.0:
		global_transform = home
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO

func _process(delta: float) -> void:
	clock += delta
	for i in beacons.size():
		var on := bar_on and int(clock * 4.0) % 2 == i
		beacons[i][0].emission_enabled = on
		beacons[i][1].visible = on
	for p in wipers:
		var goal := 1.4 - absf(sin(clock * 3.5)) * 2.2 if wipers_on else 1.4
		p.rotation.z = move_toward(p.rotation.z, goal, 6.0 * delta)
