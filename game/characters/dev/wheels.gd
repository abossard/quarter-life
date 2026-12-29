extends "dev_stage.gd"
## The wheelchair: on its own, resting, on its way, at the desk, on the phone, waving, with a mug.

var someone: Character
var other: Character
var desk: Workstation
var _eye := Marker3D.new()
var _way := {}                   ## Character -> where someone on the way really is, while posing for a picture

func build() -> void:
	add_child(_eye)
	spot(Vector3(2.6, 3.4, -3.6), Vector3(0, 0.7, 0), Color("#FFD9A8"), 15.0, 50.0)
	spot(Vector3(-3.6, 2.8, -2.0), Vector3(0, 0.7, 0), Palette.MOON, 10.0, 50.0, false)
	spot(Vector3(0.5, 3.6, 3.4), Vector3(0, 0.8, 0), Palette.MOON, 11.0, 55.0, false)
	var empty := Wheelchair.new("a")
	add_child(empty)
	empty.position = Vector3(-6, 0, 0)
	spot(Vector3(-4.4, 3.0, -2.4), Vector3(-6, 0.4, 0), Color("#FFE4C4"), 15.0, 40.0)
	spot(Vector3(-7.8, 2.4, 1.6), Vector3(-6, 0.4, 0), Palette.MOON, 14.0, 45.0, false)
	someone = _user("medical_male_03", "idle", 0, "pi")
	other = _user("business_female_03", "idle", 1, "copilot")
	other.position = Vector3(1.6, 0, 0)
	_eye.position = Vector3(1.0, 1.4, -3.0)
	for c: Character in [someone, other]:
		c.behaviour.interrupt()      # no small talk now
		c.look_at_node(_eye)
	await frames(50)

## A person whose window happens to be one of those one in ten.
func _user(avatar: String, state: String, which: int, harness: String) -> Character:
	var n := 0
	while not Cast.uses_wheelchair("chair%d" % n) or which > 0:
		if Cast.uses_wheelchair("chair%d" % n):
			which -= 1
		n += 1
	var c := CharacterFactory.create({"id": "chair%d" % n, "agent": {"name": avatar.get_slice("_", 0), "state": state, "avatar": avatar, "harness": harness}})
	add_child(c)
	return c

## The pictures of people on their way are taken with time standing still.
func frames(n: int) -> void:
	_go_on()
	await super(n)

func _go_on() -> void:
	get_tree().paused = false
	for c: Character in _way:
		if is_instance_valid(c):
			c.position.z = _way[c]
	_way.clear()

func _ride(way: float, seconds: float) -> void:
	for c: Character in [someone, other]:
		c.behaviour.interrupt()
		c.global_transform = at(c.position.x, way * 0.5 + 0.6, 0.0)
		c.walk_to(at(c.position.x, -way * 0.5))
	await frames(int(seconds * 30.0))

func shots() -> Array[Dictionary]:
	return [
		{"name": "empty_front", "from": Vector3(-5.0, 1.15, -1.5), "look": Vector3(-6, 0.40, -0.05), "fov": 38.0},
		{"name": "empty_back", "from": Vector3(-7.2, 1.10, 1.4), "look": Vector3(-6, 0.42, 0.0), "fov": 38.0},
		{"name": "rest_front", "from": Vector3(1.5, 1.25, -2.9), "look": Vector3(0.8, 0.68, 0), "fov": 44.0},
		{"name": "rest_side", "from": Vector3(3.9, 1.0, -0.5), "look": Vector3(1.6, 0.68, -0.05), "fov": 38.0},
		{"name": "rest_back", "from": Vector3(-1.6, 1.4, 2.4), "look": Vector3(0.6, 0.65, 0), "fov": 44.0},
		{"name": "wave", "from": Vector3(1.0, 1.25, -2.9), "look": Vector3(0.8, 0.75, 0), "fov": 44.0, "do": func() -> void:
			someone.play_once(&"wave_a")
			other.play_once(&"clap")
			await frames(42)},
		{"name": "mug", "from": Vector3(1.0, 1.25, -2.4), "look": Vector3(0.8, 0.85, 0), "fov": 40.0, "do": func() -> void:
			for c: Character in [someone, other]:
				c.behaviour.interrupt()
				c.hold("mug")
			someone.mixer.play(&"hold_cup", 0.3)
			other.mixer.play(&"drink", 0.3)
			await frames(60)},
		{"name": "phone", "from": Vector3(-0.4, 1.3, -2.4), "look": Vector3(0.7, 0.85, 0), "fov": 42.0, "do": func() -> void:
			for c: Character in [someone, other]:
				c.let_go()
				c.pick_up_phone()
			await frames(70)},
		{"name": "roll_1", "from": Vector3(3.4, 0.95, -0.6), "look": Vector3(1.6, 0.66, 0.0), "fov": 44.0, "do": _roll.bind(1.28)},
		{"name": "roll_2", "from": Vector3(3.4, 0.95, -0.6), "look": Vector3(1.6, 0.66, 0.0), "fov": 44.0, "do": func() -> void: await _along(6)},
		{"name": "roll_3", "from": Vector3(3.4, 0.95, -0.6), "look": Vector3(1.6, 0.66, 0.0), "fov": 44.0, "do": func() -> void: await _along(6)},
		{"name": "roll_4", "from": Vector3(3.4, 0.95, -0.6), "look": Vector3(1.6, 0.66, 0.0), "fov": 44.0, "do": func() -> void: await _along(6)},
		{"name": "roll_hand", "from": Vector3(2.55, 0.95, -0.55), "look": Vector3(1.75, 0.58, 0.0), "fov": 36.0, "do": _along.bind(0)},
		{"name": "roll_front", "from": Vector3(1.9, 1.0, -2.6), "look": Vector3(1.0, 0.68, 0.0), "fov": 42.0, "do": func() -> void: await _along(4)},
		{"name": "roll_mug", "from": Vector3(1.3, 1.1, -2.2), "look": Vector3(0.0, 0.66, 0.0), "fov": 40.0, "do": func() -> void:
			_go_on()
			someone.behaviour.interrupt()
			someone.global_transform = at(0.0, 1.2)
			someone.go(at(0.0, -0.6), true)
			await _along(34)},
		{"name": "takes_mug", "from": Vector3(1.4, 1.2, -2.6), "look": Vector3(0.0, 0.70, -0.6), "fov": 40.0, "do": func() -> void:
			while someone.posture == Character.Posture.WALKING: await frames(1)
			await frames(12)
			get_tree().paused = true},
		{"name": "desk_side", "from": Vector3(-1.6, 1.25, 1.75), "look": Vector3(0, 0.75, 0.25), "fov": 46.0, "do": _to_desk},
		{"name": "desk_front", "from": Vector3(1.75, 1.35, -0.1), "look": Vector3(0, 0.8, 0.35), "fov": 48.0, "do": _to_desk},
		{"name": "desk_phone", "from": Vector3(1.55, 1.45, 0.75), "look": Vector3(0, 0.95, 0.2), "fov": 48.0, "do": func() -> void:
			await _to_desk()
			someone.pick_up_phone()
			await frames(50)},
		{"name": "needs_you", "from": Vector3(0.9, 1.55, 3.9), "look": Vector3(0, 0.8, 0.9), "fov": 40.0, "do": func() -> void:
			await _to_desk()
			get_viewport().get_camera_3d().global_position = Vector3(0.9, 1.55, 3.9)
			someone.hang_up_phone()
			await frames(45)
			someone.apply({"name": "builder", "state": "needs_input", "avatar": someone.avatar, "harness": "pi"})
			await frames(120)
			for i in 300:
				await frames(1)
				if String(someone.mixer.base_clip).begins_with("wave"):
					break
			await frames(32)
			get_tree().paused = true},
	]

func _roll(seconds: float) -> void:
	for c: Character in [someone, other]:
		c.hang_up_phone()
	await frames(40)
	await _ride(5.0, seconds)
	await _along(0)

## Runs on, then puts everything where the camera waits.
func _along(n: int) -> void:
	await frames(n)
	for c: Character in [someone, other]:
		_way[c] = c.position.z
		c.position.z = 0.0
		c.look_at_node(null)
	get_tree().paused = true

func _to_desk() -> void:
	if desk:
		return
	other.queue_free()
	desk = Workstation.new()
	add_child(desk)
	desk.setup({"id": "x"}, Palette.ORANGE)
	someone.apply({"name": "builder", "state": "working", "avatar": someone.avatar, "harness": "pi"})
	someone.return_to_station()
	someone.assign(desk)
	await frames(60)
