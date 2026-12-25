extends CharacterBody3D

const Humanoid = preload("res://characters/humanoid.gd")
const LOOP := [Vector3(-2, 0, 40), Vector3(0, 0, 45), Vector3(2, 0, 40),
	Vector3(2, 0, -40), Vector3(0, 0, -45), Vector3(-2, 0, -40)]
const HIDE := [Vector3(-22.5, 0.3, 14), Vector3(5.8, 0.3, 30), Vector3(5.8, 0.3, -30)]

var d # director
var archetype := "cocky"
var home_pos: Vector3
var body = Humanoid.new()
var shape := CollisionShape3D.new()
var state := "Idle"
var bike = null
var mounted := false
var timer := 0.0
var stuck := 0.0
var route: Array = []
var wp := 0
var target: Vector3
var escort_speed := 0.0
var state_t := 0.0
var last_key := ""
var stole := false

func _ready() -> void:
	floor_max_angle = deg_to_rad(60)
	var c := CapsuleShape3D.new()
	c.radius = 0.28
	c.height = 1.6
	shape.shape = c
	shape.position.y = 0.8
	add_child(shape)
	add_child(body)
	body.build(Color.from_hsv(randf(), 0.6, 0.55), Color(0.08, 0.1, 0.16),
		Color(0.75, 0.53, 0.4).darkened(randf() * 0.25), Color(0.1, 0.06, 0.03), randf_range(0.86, 0.94))
	add_to_group("ped")
	target = home_pos

func take(b) -> void:
	bike = b
	stole = false
	state = "Observing"
	target = b.global_position + Vector3(2.5, 0, 2.0 if b.global_position.z < 12.0 else -2.0)

func mount() -> void:
	if not is_instance_valid(bike) or bike.model == null:
		leave()
		return
	mounted = true
	bike.set_meta("rider", self)
	shape.disabled = true
	body.reparent(bike.model, false)
	body.position = Vector3(0, bike.radius + 0.45 - 0.88 * body.scale.y, 0.15)
	body.rotation = Vector3.ZERO
	body.sit()

func dismount() -> void:
	if not mounted:
		return
	mounted = false
	shape.disabled = false
	if is_instance_valid(body):
		body.reparent(self, false)
		body.position = Vector3.ZERO
		body.rotation = Vector3.ZERO
	if not is_instance_valid(bike):
		return
	bike.driven = false
	if bike.has_meta("rider"):
		bike.remove_meta("rider")
	global_position = bike.global_position + bike.global_basis.x * 0.8 + Vector3.UP * 0.2

func can_be_grabbed() -> bool:
	if state in ["Idle", "Observing", "Caught"]:
		return false
	return not mounted or bike.speed < 4.0

func caught() -> void:
	dismount()
	state = "Caught"
	escort_speed = 0.0
	body.walk(0.0, 0.0)

func leave() -> void:
	bike = null
	stole = false
	state = "Idle"
	target = home_pos

func flee() -> void:
	dismount()
	state = "Escaping"
	target = HIDE[randi() % HIDE.size()]

func _walk(to: Vector3, speed: float, delta: float) -> bool:
	var dir := to - global_position
	dir.y = 0.0
	var arrived := dir.length() < 0.8
	var v := Vector3.ZERO
	if not arrived and speed > 0.0:
		dir = dir.normalized()
		if is_on_wall():
			dir = (dir + get_wall_normal().cross(Vector3.UP)).normalized()
		v = dir * speed
		rotation.y = atan2(-dir.x, -dir.z)
	velocity = Vector3(v.x, velocity.y - 9.8 * delta, v.z)
	move_and_slide()
	body.walk(v.length(), delta)
	return arrived

func _start_ride() -> void:
	var lot := [Vector3(-17, 0, 7), Vector3(-12, 0, 10), Vector3(-7, 0, 10.3), Vector3(-2, 0, 14)]
	if bike.enduro:
		lot = [Vector3(-18, 0, 17), Vector3(-12, 0, 15.2), Vector3(-7, 0, 14.8), Vector3(-2, 0, 18)]
	route = lot + LOOP
	wp = 0
	timer = 0.0
	stuck = 0.0
	stole = true
	bike.driven = true
	state = "Riding"
	d.node("launch")

func _ahead(dist: float):
	var from: Vector3 = bike.global_position + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, from - bike.global_basis.z * dist)
	q.exclude = [bike.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.get("collider")

func _drive(delta: float, gd: float) -> void:
	var to: Vector3 = route[wp] - bike.global_position
	to.y = 0.0
	if to.length() < 2.5:
		wp = wp + 1 if wp + 1 < route.size() else 4
	var fwd: Vector3 = -bike.global_basis.z
	var a := fwd.signed_angle_to(to, Vector3.UP)
	var cruise := 13.0 if archetype == "fast_rider" else 10.0
	cruise *= lerpf(1.0, 0.65, d.street.wet)
	if absf(a) > 0.5 or wp < 4:
		cruise = 3.5
	var steer := clampf(a * 2.0, -1.0, 1.0)
	var hit = _ahead(3.0 + bike.speed * 0.7)
	if hit:
		if hit.is_in_group("patrol") and d.main.ride == hit:
			cruise = 0.0 # блокировка патрульным авто
		elif hit.is_in_group("traffic") or hit.is_in_group("ped") or hit.is_in_group("patrol"):
			cruise = minf(cruise, 3.0)
			steer = clampf(steer + 0.8, -1.0, 1.0)
	bike.throttle = 1.0 if bike.speed < cruise else 0.0
	bike.brake_in = 1.0 if bike.speed > cruise + 1.5 else 0.0
	bike.steer_in = steer
	bike.wet = d.street.wet
	if bike.state == "balance":
		bike.throttle = 1.0 if bike.pitch < 35.0 else 0.0
		bike.brake_in = 1.0 if bike.pitch > 45.0 else 0.0
	elif bike.state == "cruise" and state == "Escaping" and archetype in ["fast_rider", "cocky", "taunter"]:
		if d.street.wet < 0.7 and absf(a) < 0.1 and bike.speed > 4.5 and bike.speed < 12.0 and randf() < delta * 0.5:
			bike.request_wheelie()
			if bike.state == "lift":
				d.taunt()
	stuck = stuck + delta if bike.speed < 0.4 else 0.0
	if stuck > 3.0 and cruise > 0.0:
		bike.rotate_y(clampf(a, -1.0, 1.0) * delta * 2.0)
	if bike.speed < 1.2 and gd < 7.0 and (cruise == 0.0 or stuck > 2.0):
		dismount()
		state = "Surrendering"
		timer = 0.0

func _physics_process(delta: float) -> void:
	if not is_instance_valid(bike) and (mounted or state in ["Observing", "Planning", "Stealing"]):
		dismount()
		leave()
	var gd := global_position.distance_to(d.guard_pos())
	if state in ["Observing", "Planning", "Stealing"]:
		if gd < (7.0 if archetype == "scared" else 4.5):
			d.node("warn")
			flee()
		elif bike.driven and not mounted: # технику занял охранник
			flee()
	var key := state + ("+" if mounted else "")
	if key != last_key:
		last_key = key
		state_t = 0.0
	state_t += delta
	if not mounted:
		if (state == "Observing" and state_t > 30.0) or (state == "Stealing" and state_t > 12.0):
			leave() # не дошёл до байка
		elif state == "Escaping" and state_t > 30.0:
			state = "Hiding" # не добежал: прячется на месте
			timer = 8.0
	match state:
		"Idle":
			_walk(target, 1.0, delta)
		"Observing":
			if _walk(target, 1.7, delta):
				state = "Planning"
				timer = 3.0
				d.node("spot")
		"Planning":
			_walk(global_position, 0.0, delta)
			timer -= delta
			if timer <= 0.0:
				state = "Stealing"
				timer = 2.5
		"Stealing":
			if not mounted:
				if _walk(bike.global_position, 1.8, delta) or global_position.distance_to(bike.global_position) < 1.2:
					mount()
			else:
				global_position = bike.global_position
				timer -= delta
				if timer <= 0.0:
					if randf() < 0.2:
						timer = 1.5 # не завелась с первого раза
					else:
						_start_ride()
		"Riding", "Escaping", "Taunting":
			if mounted:
				global_position = bike.global_position
				state = "Taunting" if bike.state != "cruise" else ("Escaping" if gd < 30.0 else "Riding")
				_drive(delta, gd)
				timer = timer + delta if state == "Riding" else 0.0
				if timer > 60.0:
					flee() # бросил технику
			elif _walk(target, 3.8 if archetype == "fast_rider" else 3.4, delta):
				state = "Hiding"
				timer = 8.0
		"Hiding":
			_walk(global_position, 0.0, delta)
			timer -= delta
			if timer <= 0.0:
				leave()
		"Surrendering":
			_walk(global_position, 0.0, delta)
			body.hands_up()
			timer = timer + delta if gd > 12.0 else 0.0
			if timer > 6.0:
				flee()
		"Caught":
			_walk(target, escort_speed, delta)
	if global_position.y < -5.0:
		global_position = home_pos
