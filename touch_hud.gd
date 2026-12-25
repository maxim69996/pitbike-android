extends CanvasLayer

signal action(id: String)
const FONT := preload("res://ui/fonts/PitbikeCondensed-Bold.ttf")
const GLASS := preload("res://ui/glass.gdshader")
const KEYS := {"left": KEY_A, "right": KEY_D, "gas": KEY_W, "brake": KEY_S, "run": KEY_SHIFT,
	"use": KEY_E, "exit": KEY_E, "shout": KEY_F, "sgu": KEY_F, "grab": KEY_G, "bar": KEY_L,
	"siren": KEY_K, "wipers": KEY_V, "lights": KEY_H, "wheelie": KEY_SPACE, "play": KEY_ENTER, "weather": KEY_P}
# id, подпись, привязка (доли экрана), смещение центра, размер
const LAYOUT := {
	"menu": [["play", "Играть", Vector2(0.5, 0.5), Vector2(0, -60), Vector2(300, 96)],
		["weather", "Погода", Vector2(0.5, 0.5), Vector2(0, 60), Vector2(300, 96)]],
	"foot": [["use", "Сесть", Vector2(1, 1), Vector2(-120, -120), Vector2(140, 140)],
		["grab", "Захват", Vector2(1, 1), Vector2(-280, -110), Vector2(130, 130)],
		["run", "Бег", Vector2(1, 1), Vector2(-110, -280), Vector2(130, 130)],
		["shout", "Крик", Vector2(1, 1), Vector2(-260, -260), Vector2(120, 120)]],
	"car": [["bar", "Мигалка", Vector2(1, 0), Vector2(-560, 60), Vector2(130, 80)],
		["siren", "Сирена", Vector2(1, 0), Vector2(-420, 60), Vector2(130, 80)],
		["sgu", "СГУ", Vector2(1, 0), Vector2(-280, 60), Vector2(130, 80)],
		["wipers", "Дворники", Vector2(1, 0), Vector2(-140, 60), Vector2(130, 80)],
		["lights", "Фары", Vector2(1, 0), Vector2(-140, 150), Vector2(130, 80)],
		["exit", "Выйти", Vector2(0, 0), Vector2(90, 60), Vector2(130, 80)]],
	"bike": [["wheelie", "Вилли", Vector2(1, 1), Vector2(-130, -380), Vector2(150, 110)],
		["exit", "Выйти", Vector2(0, 0), Vector2(90, 60), Vector2(130, 80)]],
	"drive": [["left", "<", Vector2(0, 1), Vector2(110, -130), Vector2(160, 160)],
		["right", ">", Vector2(0, 1), Vector2(290, -130), Vector2(160, 160)],
		["gas", "Газ", Vector2(1, 1), Vector2(-110, -170), Vector2(150, 260)],
		["brake", "Тормоз", Vector2(1, 1), Vector2(-290, -110), Vector2(170, 150)]]}

var root := Control.new()
var buttons := {}
var touches := {}
var mode := ""
var stick_index := -1
var stick_origin := Vector2.ZERO
var stick := Vector2.ZERO
var look := Vector2.ZERO
var base: ColorRect
var knob: ColorRect
var note := Label.new()
var note_time := 0.0

func _ready() -> void:
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

func _glass(size: Vector2, radius: float, text := "") -> ColorRect:
	var r := ColorRect.new()
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = GLASS
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("radius", radius)
	r.material = m
	if text != "":
		var l := Label.new()
		l.text = text
		l.size = size
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", FONT)
		l.add_theme_font_size_override("font_size", 34)
		r.add_child(l)
	return r

func set_mode(m: String) -> void:
	mode = m
	for c in root.get_children():
		root.remove_child(c)
		c.queue_free()
	buttons.clear()
	touches.clear()
	stick_index = -1
	stick = Vector2.ZERO
	var list: Array = LAYOUT[m].duplicate()
	if m == "car" or m == "bike":
		list += LAYOUT["drive"]
	var screen := root.get_viewport_rect().size
	for b in list:
		var r := _glass(b[4], 28.0, b[1])
		r.position = screen * b[2] + b[3] - b[4] * 0.5
		root.add_child(r)
		buttons[b[0]] = r
	base = _glass(Vector2(220, 220), 110.0)
	knob = _glass(Vector2(100, 100), 50.0)
	for r in [base, knob]:
		r.visible = false
		root.add_child(r)
	note = Label.new()
	note.add_theme_font_override("font", FONT)
	note.add_theme_font_size_override("font_size", 36)
	note.position = Vector2(screen.x * 0.25, screen.y * 0.2)
	note.size = Vector2(screen.x * 0.5, 50)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(note)

func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index, e.position)
		else:
			_release(e.index)
	elif e is InputEventScreenDrag:
		if e.index == stick_index:
			stick = ((e.position - stick_origin) / 90.0).limit_length(1.0)
			knob.position = stick_origin + stick * 90.0 - knob.size * 0.5
		elif touches.get(e.index, "") == "look":
			look += e.relative
	elif e is InputEventKey and e.pressed and not e.echo:
		for id in buttons:
			if KEYS.get(id) == e.physical_keycode:
				action.emit(id)
				return

func _press(i: int, p: Vector2) -> void:
	for id in buttons:
		if buttons[id].get_global_rect().has_point(p):
			touches[i] = id
			buttons[id].material.set_shader_parameter("pressed", 1.0)
			Input.vibrate_handheld(15)
			action.emit(id)
			return
	if mode != "foot":
		return
	if p.x < root.size.x * 0.45:
		stick_index = i
		stick_origin = p
		base.position = p - base.size * 0.5
		knob.position = p - knob.size * 0.5
		base.visible = true
		knob.visible = true
	else:
		touches[i] = "look"

func _release(i: int) -> void:
	if i == stick_index:
		stick_index = -1
		stick = Vector2.ZERO
		base.visible = false
		knob.visible = false
	var id: String = touches.get(i, "")
	if buttons.has(id):
		buttons[id].material.set_shader_parameter("pressed", 0.0)
	touches.erase(i)

func held(id: String) -> bool:
	return id in touches.values() or Input.is_physical_key_pressed(KEYS.get(id, KEY_NONE))

func move_vector() -> Vector2:
	var k := Vector2(float(held("right")) - float(held("left")), float(held("brake")) - float(held("gas")))
	return k.limit_length(1.0) if k != Vector2.ZERO else stick

func take_look() -> Vector2:
	var d := look
	look = Vector2.ZERO
	return d

func toast(text: String) -> void:
	note.text = text
	note_time = 2.5

func _process(delta: float) -> void:
	note_time -= delta
	if note_time <= 0.0:
		note.text = ""
