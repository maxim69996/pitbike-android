extends Node3D

const Car = preload("res://vehicles/patrol_car.gd")
const Bike = preload("res://vehicles/bike.gd")
const Traffic = preload("res://ai/traffic.gd")
const Director = preload("res://ai/director.gd")
const CENTER := Vector3(-14, 0.19, 10)

@onready var street = $Street
@onready var player = $Player
@onready var hud = $Hud

var data: Dictionary
var vehicles: Array = []
var ride: Node3D = null
var menu := true
var orbit := Camera3D.new()
var angle := 0.0
var preset := 3
var director

func _ready() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/gameplay.json"))
	for m in get_tree().get_nodes_in_group("patrol_spawn"):
		var car = Car.new()
		car.cfg = data["patrol_car"]
		_spawn(car, m, 0.65, PI) # у VehicleBody3D перед = +Z
	for m in get_tree().get_nodes_in_group("pitbike_slot"):
		_spawn(Bike.new(), m, 0.05, PI)
	for m in get_tree().get_nodes_in_group("enduro_slot"):
		var b = Bike.new()
		b.enduro = true
		_spawn(b, m, 0.05, 0.0)
	player.global_position = Vector3(-16, 0.25, 10)
	add_child(orbit)
	orbit.current = true
	player.add_to_group("ped")
	for v in vehicles:
		v.add_to_group("vehicle")
		if v is Car:
			v.add_to_group("patrol")
	add_child(Traffic.new())
	director = Director.new()
	add_child(director)
	hud.action.connect(_on_action)
	hud.set_mode("menu")

func _spawn(v: Node3D, m: Node3D, lift: float, yaw: float) -> void:
	add_child(v)
	v.global_transform = m.global_transform.rotated_local(Vector3.UP, yaw)
	v.global_position.y += lift
	v.home = v.global_transform
	vehicles.append(v)

func _process(delta: float) -> void:
	if menu:
		angle += delta * 0.12
		orbit.position = CENTER + Vector3(sin(angle) * 8.0, 4.0, cos(angle) * 8.0)
		orbit.look_at(CENTER)
		return
	if ride:
		ride.throttle = 1.0 if hud.held("gas") else 0.0
		ride.brake_in = 1.0 if hud.held("brake") else 0.0
		ride.steer_in = float(hud.held("left")) - float(hud.held("right"))
		ride.wet = street.wet
		if ride is Bike and ride.message != "":
			hud.toast(ride.message)
			ride.message = ""
	else:
		player.move_input = hud.move_vector()
		player.sprint = hud.held("run")
		player.look(hud.take_look())

func _on_action(id: String) -> void:
	match id:
		"play":
			menu = false
			player.camera.current = true
			hud.set_mode("foot")
		"weather":
			preset = (preset + 1) % street.PRESETS.size()
			street.set_weather(street.PRESETS.keys()[preset])
		"use":
			_enter()
		"exit":
			_exit()
		"shout":
			_say("guard_approach")
		"sgu":
			ride.horn()
			_say("guard_car")
		"grab":
			player.reach()
			director.try_grab()
		"bar", "siren", "wipers", "lights":
			ride.toggle(id)
		"wheelie":
			ride.request_wheelie()

func _say(pool: String) -> void:
	director.pool(pool, 9)
	Input.vibrate_handheld(30)

func _enter() -> void:
	if director.phase != "":
		return
	for v in vehicles:
		if not director.is_taken(v) and v.global_position.distance_to(player.global_position) < 3.2:
			ride = v
			v.driven = true
			player.set_active(false)
			v.camera.current = true
			hud.set_mode("car" if v is Car else "bike")
			return
	hud.toast("Рядом нет техники")

func _exit() -> void:
	if ride == null or ride.speed_kmh() > 5.0:
		hud.toast("Сначала остановитесь")
		return
	var side: Vector3 = ride.global_basis.x.normalized() * 1.6
	if not ride is Car:
		side = -side
	player.global_position = ride.global_position + side + Vector3.UP * 0.4
	ride.driven = false
	ride = null
	player.set_active(true)
	player.camera.current = true
	hud.set_mode("foot")
