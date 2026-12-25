extends Node3D

const CHUNK := 25.0
const PRESETS := { # rain, wetness, sun
	"sunny_clear": [0.0, 0.0, 1.2], "partly_cloudy": [0.0, 0.0, 0.8],
	"overcast": [0.0, 0.0, 0.35], "light_rain": [0.35, 0.6, 0.3],
	"heavy_rain": [1.0, 1.0, 0.15], "post_rain_wet": [0.0, 0.8, 0.7]}

var road: ShaderMaterial
var walk: ShaderMaterial
var metal := StandardMaterial3D.new()
var glow := StandardMaterial3D.new()
var paint := StandardMaterial3D.new()
var sun := DirectionalLight3D.new()
var rain := GPUParticles3D.new()
var wet := 0.0
var wet_target := 0.0

func _ready() -> void:
	var tex := NoiseTexture2D.new()
	tex.seamless = true
	tex.noise = FastNoiseLite.new()
	road = _asphalt(tex, 0.09, 1.0)
	walk = _asphalt(tex, 0.28, 0.0)
	metal.albedo_color = Color(0.12, 0.13, 0.14)
	metal.metallic = 0.8
	metal.roughness = 0.45
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.78, 0.5)
	paint.albedo_color = Color(0.7, 0.7, 0.68)
	_sky()
	for i in 4:
		_chunk(i, -50.0 + i * CHUNK)
	_make_rain()
	set_weather("light_rain")

func _asphalt(tex: Texture2D, base: float, marks: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://world/wet_asphalt.gdshader")
	m.set_shader_parameter("noise_tex", tex)
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("marks", marks)
	return m

func _crown(x: float) -> float:
	return 0.06 * (1.0 - pow(x / 4.0, 2.0))

func _chunk(i: int, z: float) -> void:
	var c := Node3D.new()
	c.name = "Chunk%d" % i
	c.position.z = z
	add_child(c)
	var crown := PackedVector2Array()
	for s in 17:
		var x := -4.0 + s * 0.5
		crown.append(Vector2(x, _crown(x)))
	_extrude(c, crown, road)
	var right := [Vector2(4, 0), Vector2(4, 0.12), Vector2(4.03, 0.15),
		Vector2(4.18, 0.15), Vector2(6.8, 0.19), Vector2(6.8, 0)]
	var left := right.map(func(p): return Vector2(-p.x, p.y))
	left.reverse()
	_extrude(c, PackedVector2Array(right), walk)
	var lp := PackedVector2Array(left)
	if i == 2: # въезд на парковку
		_extrude(c, lp, walk, 0.0, 9.0)
		_extrude(c, PackedVector2Array([Vector2(-6.8, 0.19), Vector2(-4, 0)]), walk, 9.0, 7.0)
		_extrude(c, lp, walk, 16.0, 9.0)
		_cap(c, lp, 9.0)
		_cap(c, lp, 16.0)
		_lot(c)
	else:
		_extrude(c, lp, walk)
	var side := 1.0 if i % 2 == 0 else -1.0
	_lamp(c, side * 4.6, 12.5, -side)
	_drain(c, Vector3(-side * 3.75, _crown(3.75) + 0.012, 7.0))
	_manhole(c, Vector3(side * 1.4, _crown(1.4) + 0.006, 18.0))

func _extrude(parent: Node3D, pts: PackedVector2Array, mat: Material, z0 := 0.0, length := CHUNK) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in pts.size() - 1:
		var a := pts[s]
		var b := pts[s + 1]
		var d := (b - a).normalized()
		st.set_normal(Vector3(-d.y, d.x, 0))
		var q := [Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0),
			Vector3(b.x, b.y, z0 + length), Vector3(a.x, a.y, z0 + length)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
	_add(parent, st.commit(), mat, Vector3.ZERO).create_trimesh_collision()

func _add(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _cyl(bottom: float, top: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = h
	m.radial_segments = 12
	return m

func _lamp(c: Node3D, x: float, z: float, dir: float) -> void:
	var hx := x + dir * 1.3
	_add(c, _cyl(0.17, 0.14, 0.3), metal, Vector3(x, 0.3, z))
	_add(c, _cyl(0.1, 0.06, 5.8), metal, Vector3(x, 3.05, z)).create_convex_collision()
	_add(c, _cyl(0.05, 0.04, 1.3), metal, Vector3(x + dir * 0.65, 5.95, z)).rotation.z = PI / 2
	var head := SphereMesh.new()
	head.radius = 0.2
	head.height = 0.18
	_add(c, head, glow, Vector3(hx, 5.9, z))
	var l := SpotLight3D.new()
	l.position = Vector3(hx, 5.75, z)
	l.rotation.x = -PI / 2
	l.spot_range = 12.0
	l.spot_angle = 60.0
	l.light_color = glow.emission
	l.light_energy = 3.0
	c.add_child(l)

func _drain(c: Node3D, pos: Vector3) -> void:
	var bar := BoxMesh.new()
	bar.size = Vector3(0.35, 0.02, 0.025)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bar
	mm.instance_count = 9
	for k in 9:
		mm.set_instance_transform(k, Transform3D(Basis(), Vector3(0, 0, (k - 4) * 0.06)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = metal
	mi.position = pos
	c.add_child(mi)

func _manhole(c: Node3D, pos: Vector3) -> void:
	_add(c, _cyl(0.33, 0.33, 0.012), metal, pos)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.33
	ring.outer_radius = 0.37
	_add(c, ring, metal, pos)

func _sky() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)

func _make_rain() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(8, 0.5, 8)
	pm.direction = Vector3.DOWN
	pm.spread = 2.0
	pm.initial_velocity_min = 9.0
	pm.initial_velocity_max = 12.0
	pm.gravity = Vector3.ZERO
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.8, 0.9, 0.35)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	var q := QuadMesh.new()
	q.size = Vector2(0.006, 0.35)
	q.material = m
	rain.process_material = pm
	rain.draw_pass_1 = q
	rain.amount = 1200
	rain.lifetime = 0.7
	rain.local_coords = false
	rain.visibility_aabb = AABB(Vector3(-10, -10, -10), Vector3(20, 12, 20))
	add_child(rain)

func set_weather(id: String) -> void:
	var p: Array = PRESETS[id]
	rain.emitting = p[0] > 0.0
	rain.amount_ratio = p[0]
	wet_target = p[1]
	sun.light_energy = p[2]
	road.set_shader_parameter("rain", p[0])
	walk.set_shader_parameter("rain", p[0])

func _process(delta: float) -> void:
	wet = move_toward(wet, wet_target, delta * 0.15)
	road.set_shader_parameter("wetness", wet)
	walk.set_shader_parameter("wetness", wet)
	var cam := get_viewport().get_camera_3d()
	if cam:
		rain.global_position = cam.global_position + Vector3(0, 5.5, 0)

func _cap(c: Node3D, pts: PackedVector2Array, z: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for i in Geometry2D.triangulate_polygon(pts):
		st.add_vertex(Vector3(pts[i].x, pts[i].y, z))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.3, 0.3)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(c, st.commit(), m, Vector3.ZERO)

func _lot(c: Node3D) -> void: # чанк 2 стоит в z = 0, локальные = мировые
	_extrude(c, PackedVector2Array([Vector2(-24, 0.19), Vector2(-6.8, 0.19)]), road)
	_curb(c, Vector3(-24, 0, 0), 0.0, 25.0)
	_curb(c, Vector3(-24, 0, 0.1), PI / 2, 17.2)
	_curb(c, Vector3(-24, 0, 24.9), PI / 2, 17.2)
	_fence(c, Vector3(-24, 0.34, 0.1), Vector3(-24, 0.34, 24.9))
	for z in [0.1, 24.9]:
		_fence(c, Vector3(-24, 0.34, z), Vector3(-6.8, 0.34, z))
	for p in [Vector3(-23.4, 6, 1), Vector3(-23.4, 19, 1), Vector3(-7.4, 4, -1), Vector3(-7.4, 21, -1)]:
		_lamp(c, p.x, p.y, p.z)
	for k in 6:
		_slot(c, "pitbike_slot", Vector3(-20.0 + k * 1.2, 0.19, 2.5), Vector2(1.2, 2.2))
	for k in 4:
		_slot(c, "enduro_slot", Vector3(-20.0 + k * 1.4, 0.19, 22.0), Vector2(1.4, 2.4))
	var car := Marker3D.new()
	car.name = "PatrolSpawn"
	car.position = Vector3(-11, 0.19, 12.5)
	car.rotation.y = -PI / 2 # носом к въезду
	car.add_to_group("patrol_spawn")
	c.add_child(car)
	for dz in [-1.3, 1.3]:
		_line(c, Vector3(-11, 0.19, 12.5 + dz), Vector2(5.0, 0.1))

func _curb(c: Node3D, pos: Vector3, yaw: float, length: float) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	c.add_child(n)
	_extrude(n, PackedVector2Array([Vector2(-0.1, 0.19), Vector2(-0.1, 0.31), Vector2(-0.07, 0.34),
		Vector2(0.07, 0.34), Vector2(0.1, 0.31), Vector2(0.1, 0.19)]), walk, 0.0, length)

func _fence(c: Node3D, a: Vector3, b: Vector3) -> void:
	var dir := a.direction_to(b)
	var length := a.distance_to(b)
	_row(c, _cyl(0.012, 0.012, 1.0), a + Vector3(0, 0.6, 0), dir * 0.16, int(length / 0.16) + 1)
	_row(c, _cyl(0.04, 0.04, 1.3), a + Vector3(0, 0.65, 0), dir * 2.4, int(length / 2.4) + 1)
	for h in [0.25, 1.05]:
		var rail := _add(c, _cyl(0.025, 0.025, length), metal, (a + b) * 0.5 + Vector3(0, h, 0))
		rail.basis = Basis(Quaternion(Vector3.UP, dir))
		rail.create_convex_collision()

func _row(c: Node3D, mesh: Mesh, start: Vector3, step: Vector3, count: int) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for k in count:
		mm.set_instance_transform(k, Transform3D(Basis(), start + step * k))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = metal
	c.add_child(mi)

func _slot(c: Node3D, group: String, pos: Vector3, size: Vector2) -> void:
	var m := Marker3D.new()
	m.position = pos
	m.add_to_group(group)
	c.add_child(m)
	for s in [-0.5, 0.5]:
		_line(c, pos + Vector3(s * size.x, 0, 0), Vector2(0.08, size.y))

func _line(c: Node3D, pos: Vector3, size: Vector2) -> void:
	var p := PlaneMesh.new()
	p.size = size
	_add(c, p, paint, pos + Vector3(0, 0.005, 0))
