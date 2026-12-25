extends Node

const Kid = preload("res://ai/kid.gd")
const Bike = preload("res://vehicles/bike.gd")
const EXIT := Vector3(-7.8, 0.3, 20)
const NAMES := {"guard": "Охранник", "kid": "Школьник", "kid1": "Школьник 1", "kid2": "Школьник 2", "kid3": "Школьник 3"}

var main
var street
var kids: Array = []
var next_theft := 4.0
var chase_t := 0.0
var car_chase_said := false
var away := {} # байк -> секунд брошен
var stall_t := 0.0
var best_left := INF
var queue: Array = []
var q_time := 0.0
var q_prio := 0
var recent: Array = []
var captive = null
var phase := ""
var phase_t := 0.0
var key := MeshInstance3D.new()

func _ready() -> void:
	main = get_parent()
	street = main.street
	var types := ["ringleader", "taunter", "scared", "fast_rider", "cocky"]
	for i in types.size():
		var k = Kid.new()
		k.d = self
		k.archetype = types[i]
		k.home_pos = Vector3(5.6, 0.3, -6.0 + i * 3.0)
		k.position = k.home_pos
		add_child(k)
		kids.append(k)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.012
	ring.outer_radius = 0.022
	key.mesh = ring
	key.position = Vector3(0.22, -0.24, -0.6)
	key.visible = false
	main.player.hands.add_child(key)

func guard_pos() -> Vector3:
	return main.ride.global_position if main.ride else main.player.global_position

func say(turns: Array, prio: int) -> bool:
	if not ((queue.is_empty() and q_time <= 0.0) or prio > q_prio):
		return false
	queue = turns.duplicate()
	q_prio = prio
	q_time = 0.0
	return true

func node(id: String) -> void:
	for n in main.data["dialogue_graph"]["nodes"]:
		if n["id"] == id:
			say(n["turns"], int(n["priority"]))

func _pick(lines: Array) -> String:
	var options := lines.filter(func(l): return not l in recent)
	var line: String = (options if options else lines).pick_random()
	recent.append(line)
	if recent.size() > 3:
		recent.pop_front()
	return line

func pool(id: String, force := 0) -> bool:
	var p: Dictionary = main.data["dialogue_graph"]["pools"][id]
	return say([[p["speaker"], _pick(p["lines"])]], max(int(p["priority"]), force))

func taunt() -> void:
	say([["kid", _pick(main.data["wheelie_fsm"]["taunts"])]], 4)

func try_grab() -> void:
	if phase == "take_keys":
		var turns: Array = []
		for p in main.data["capture"]["phases"]:
			if p["id"] == "exchange":
				turns = p["turns"]
		key.visible = true
		phase = "exchange"
		phase_t = turns.size() * 2.4 + 0.5
		q_prio = 0
		say(turns, 8)
	elif phase == "" and main.ride == null:
		for k in kids:
			if k.can_be_grabbed() and k.global_position.distance_to(main.player.global_position) < 2.3:
				captive = k
				k.caught()
				phase = "grab_and_lock"
				phase_t = 4.9
				q_prio = 0
				node("grab")
				return

func _capture(delta: float) -> void:
	if phase == "":
		return
	if captive == null or not is_instance_valid(captive):
		_end_capture()
		return
	var p = main.player
	phase_t -= delta
	if phase != "escort_and_patrol":
		var front: Vector3 = p.global_position - p.global_basis.z * 1.1
		captive.global_position = front
		captive.rotation.y = p.rotation.y + PI
		captive.velocity = Vector3.ZERO
		captive.target = front
		p.hands.position.z = -0.18
	match phase:
		"grab_and_lock":
			captive.body.position.x = sin(phase_t * 22.0) * 0.05 # вырывается
			if phase_t <= 0.0:
				captive.body.position.x = 0.0
				phase = "take_keys"
				main.hud.toast("Нажмите «Захват», чтобы забрать ключ")
		"exchange":
			if phase_t <= 0.0:
				phase = "escort_and_patrol"
				stall_t = 0.0
				best_left = INF
				p.hands.position.z = 0.0
				main.hud.toast("Проводите школьника к выходу")
		"escort_and_patrol":
			var near: bool = captive.global_position.distance_to(p.global_position) < 4.0
			captive.target = EXIT
			captive.escort_speed = 1.6 if near else 0.0
			var remain: float = captive.global_position.distance_to(EXIT)
			if remain < best_left - 0.5:
				best_left = remain
				stall_t = 0.0
			elif near:
				stall_t += delta
			if (near and remain < 1.5) or stall_t > 12.0: # 12 с без продвижения
				var b = captive.bike
				if b != null and is_instance_valid(b) and not b.driven and not b.has_meta("rider") and guard_pos().distance_to(b.home.origin) > 5.0:
					b.global_transform = b.home
					b.speed = 0.0
				captive.leave()
				_end_capture()
				next_theft = 15.0
				main.hud.toast("Задержание оформлено. Продолжайте патруль")

func _end_capture() -> void:
	captive = null
	phase = ""
	key.visible = false
	main.player.hands.position.z = 0.0

func is_taken(v) -> bool:
	return kids.any(func(k): return k.bike == v and (k.mounted or k.state == "Stealing"))

func _process(delta: float) -> void:
	if main.menu:
		return
	q_time -= delta
	if q_time <= 0.0 and not queue.is_empty():
		var turn: Array = queue.pop_front()
		main.hud.toast("%s: %s" % [NAMES.get(turn[0], turn[0]), turn[1]])
		q_time = 2.4
	_capture(delta)
	_return_bikes(delta)
	chase_t -= delta
	var in_car: bool = main.ride != null and main.ride.is_in_group("patrol")
	if not in_car or not kids.any(func(k): return k.mounted):
		car_chase_said = false
	elif not car_chase_said and phase == "" and main.ride.speed_kmh() > 10.0 and q_time <= 0.0 and queue.is_empty() and kids.any(func(k): return k.mounted and k.state == "Escaping"):
		node("car_chase")
		car_chase_said = true
		chase_t = 6.0
	if chase_t <= 0.0 and phase == "" and kids.any(func(k): return k.stole and k.state == "Escaping"):
		chase_t = 6.0
		var ok := false
		if main.ride:
			ok = pool("guard_car")
		else:
			ok = pool("guard_escape")
		if ok and randf() < 0.5:
			queue.append(["kid", _pick(main.data["dialogue_graph"]["pools"]["kids_taunt"]["lines"])])
	next_theft -= delta
	if next_theft <= 0.0:
		next_theft = 30.0
		_plan_theft()

func _unseen(pos: Vector3) -> bool:
	var dist := guard_pos().distance_to(pos)
	var cam := get_viewport().get_camera_3d()
	return dist > 25.0 or (dist > 8.0 and cam != null and not cam.is_position_in_frustum(pos))

func _return_bikes(delta: float) -> void:
	for v in main.vehicles:
		if not v is Bike:
			continue
		var busy: bool = v.driven or v.has_meta("rider") or kids.any(func(k): return k.bike == v and (k.state == "Surrendering" or k.state == "Caught"))
		if busy or v.global_position.distance_to(v.home.origin) < 2.0:
			away[v] = 0.0
			continue
		away[v] = away.get(v, 0.0) + delta
		if away[v] > 45.0 and _unseen(v.global_position) and _unseen(v.home.origin):
			v.global_transform = v.home
			v.velocity = Vector3.ZERO
			v.speed = 0.0
			v.pitch = 0.0
			v.state = "cruise"
			away[v] = 0.0

func _plan_theft() -> void:
	var idle := kids.filter(func(k): return k.state == "Idle")
	var taken := kids.map(func(k): return k.bike)
	var spare: Array = main.vehicles.filter(func(v): return v is Bike and not v.driven and not v in taken and v.global_position.distance_to(v.home.origin) < 2.0)
	idle.shuffle()
	spare.shuffle()
	for i in mini(randi_range(1, 3), mini(idle.size(), spare.size())):
		idle[i].take(spare[i])
