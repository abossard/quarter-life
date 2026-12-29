extends Node3D
## Close looks at single things of this module in a dark room: beacons, telephone, machine, drones, horn, screens,
## name plates in every state, candles.

const Samples := preload("res://station/dev/samples.gd")
var _phones: Array[DeskPhone] = []
var _hand := Node3D.new()
var _screens: Array[TerminalScreen] = []

func _ready() -> void:
	var we := WorldEnvironment.new()
	we.environment = Moods.make()
	add_child(we)
	_slab(Vector3(60, 0.2, 14), Vector3(20, -0.1, 0), Mats.get_mat("monastery_stone_floor", 2.4, Color(0.7, 0.7, 0.72)))
	_slab(Vector3(60, 5.5, 0.3), Vector3(20, 2.75, -1.9), Mats.get_mat("castle_brick_01", 2.6, Color(0.62, 0.62, 0.66)))
	# beacons, x 0..9
	var i := 0
	for state: String in ["working", "needs_input", "idle", "done", "errored", "limit_reached", "unknown"]:
		var pole := StationKit.make("pole")
		pole.position = Vector3(i * 1.5, 0.78, -0.9)
		add_child(pole)
		var b := StationBeacon.new()
		b.position = Vector3(0, 0.978, -0.022)
		pole.add_child(b)
		b.set_state(state)
		i += 1
	# telephones on a table, x 14..16
	_slab(Vector3(4.4, 0.06, 1.0), Vector3(15.4, 0.75, -0.5), Mats.get_mat("old_wooden_floor_02", 1.1, Color(0.78, 0.68, 0.6)))
	for k in 5:
		var p := DeskPhone.new()
		p.build([0, 1, 2, 4, 3][k])
		p.position = Vector3(14.0 + k * 0.7, 0.78, -0.4)
		p.desk_edge = 0.4
		add_child(p)
		_phones.append(p)
	_lamp(Vector3(14.6, 1.7, 0.5), Color("#FFC98A"), 1.6)
	_lamp(Vector3(16.4, 1.7, 0.4), Color("#8FB4E8"), 1.0)
	add_child(_hand)
	_hand.position = Vector3(14.05, 1.28, 0.12)
	_hand.rotation = Vector3(0.2, 0.5, -0.35)
	# machine and drones, x 20..23
	_slab(Vector3(3.4, 0.06, 0.9), Vector3(21.2, 0.75, -0.45), Mats.get_mat("old_wooden_floor_02", 1.1, Color(0.78, 0.68, 0.6)))
	for k in 2:
		var m := ProcessMachine.new()
		m.build(3 + k)
		m.set_program(["vite", "go test"][k])
		m.position = Vector3(20.4 + k * 0.65, 0.78, -0.5)
		add_child(m)
		m.run(true)
	var flock := {}
	for k in 3:
		var d := StationDrone.new()
		d.flock = flock
		flock[k] = d
		d.build({"id": str(k), "name": ["explorer", "test runner", "reviewer"][k], "state": ["working", "working", "idle"][k]}, k)
		var holder := Node3D.new()
		holder.position = Vector3(22.2, -0.25, -0.75)
		add_child(holder)
		holder.add_child(d)
		d.perch = Vector3(0.3, 1.13, 0.4)
		d.position = Vector3(-0.2 + k * 0.25, 1.4, 0.5)
	_lamp(Vector3(21.2, 1.9, 0.8), Color("#FFC98A"), 1.4)
	# horn, x 25
	var horn := PaSpeaker.new()
	horn.position = Vector3(25, 2.2, -1.75)
	horn.rotation.y = PI
	add_child(horn)
	horn.set_live(true)
	_lamp(Vector3(24.2, 2.6, 0.4), Color("#FFC98A"), 1.3)
	# screens, x 28..
	var shown: Array = [Samples.dense(), Samples.wide(250, 80), Samples.wide(20, 5), Samples.wide(60, 60), {}, {}, {}]
	for k in shown.size():
		var s := TerminalScreen.new()
		s.build(k % 3, null, Color(DeskSet.PHOSPHOR[k % 6]), k * 0.77)
		s.position = Vector3(28.0 + k * 0.85, 1.2, -0.4)
		add_child(s)
		_screens.append(s)
		if not (shown[k] as Dictionary).is_empty():
			s.show_screen(shown[k])
	_screens[5].set_kind("agent", true)
	# name plates in every state, x 38..
	for k in NamePlate.SHAPES.size():
		var plate := NamePlate.new()
		plate.position = Vector3(38.0 + k % 3 * 0.68, 1.75 - k / 3 * 0.20, -0.4)
		plate.write(["Ada Rebound", "Dr. Wilhelmina Featherstonehaugh-Nullpointer", "vite", "Otis Nullwell"][k % 4], "builder  \u00b7  2  BUILD", ["\ue0a0 feat/retry-with-exponential-backoff-and-full-jitter", "\ue0a0 main *", "", "\uf1bb fan/retry-2"][k % 4])
		plate.set_state(NamePlate.SHAPES.keys()[k], true)
		add_child(plate)
	_lamp(Vector3(38.7, 2.4, 1.2), Color("#FFC98A"), 0.7)
	# the candle from new to stub, and one snuffed, x 44..
	_slab(Vector3(2.4, 0.06, 0.8), Vector3(44.6, 0.75, -0.4), Mats.get_mat("old_wooden_floor_02", 1.1, Color(0.78, 0.68, 0.6)))
	for k in 6:
		var candle := ContextCandle.new()
		candle.position = Vector3(44.0 + k * 0.23, 0.78, -0.4)
		add_child(candle)
		candle.set_percent([0.0, 25.0, 50.0, 75.0, 96.0, 40.0][k])
		candle.set_burning(k < 5)
	_lamp(Vector3(44.3, 1.75, 0.5), Color("#FFC98A"), 2.2)
	_screens[6].set_kind("shell")
	_screens[6].show_screen({"rev": 1, "cols": 100, "rows": 30, "cursor": [16, 0], "content": Samples.c("#8AE234", "me@keep", "1;") + ":" + Samples.c("#729FCF", "~/src", "1;") + "$ "})
	_lamp(Vector3(30, 2.6, 1.5), Color("#FFC98A"), 0.8)

func _lamp(at: Vector3, colour: Color, energy: float) -> void:
	var o := OmniLight3D.new()
	o.position = at
	o.light_color = colour
	o.light_energy = energy
	o.omni_range = 3.4
	o.shadow_enabled = true
	add_child(o)

func _slab(size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = at
	mi.material_override = m
	add_child(mi)

func ready_for_shot() -> bool:
	return Engine.get_process_frames() > 20

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"name": "beacons", "from": Vector3(4.5, 1.65, 6.6), "look": Vector3(4.5, 1.6, -1), "fov": 40.0})
	for t in 3:
		out.append({"name": "amber_%d" % t, "from": Vector3(1.5, 1.6, 1.0), "look": Vector3(1.5, 1.8, -1), "fov": 62.0, "wait": 13})
	out.append({"name": "phones", "from": Vector3(15.4, 1.45, 1.05), "look": Vector3(15.4, 0.8, -0.4), "fov": 60.0})
	out.append({"name": "phone_near", "from": Vector3(14.18, 1.12, 0.12), "look": Vector3(14.0, 0.84, -0.4), "fov": 50.0})
	out.append({"name": "ringing", "from": Vector3(14.95, 1.12, 0.1), "look": Vector3(14.75, 0.86, -0.4), "fov": 50.0, "wait": 7,
		"do": func() -> void:
			_phones[1].set_far_end("reviewer", Color("#4FC3F7"))
			_phones[1].ring(true)})
	out.append({"name": "lifted", "from": Vector3(14.75, 1.3, 0.75), "look": Vector3(14.05, 1.0, -0.25), "fov": 55.0, "wait": 40,
		"do": func() -> void:
			_phones[0].set_far_end("builder")
			_hand.add_child(_phones[0].lift())})
	out.append({"name": "machine", "from": Vector3(20.75, 1.25, 0.75), "look": Vector3(20.72, 1.04, -0.4), "fov": 50.0, "wait": 20})
	out.append({"name": "drones", "from": Vector3(22.2, 1.5, 1.35), "look": Vector3(22.2, 1.2, -0.3), "fov": 48.0, "wait": 30})
	out.append({"name": "drones_2", "from": Vector3(22.0, 1.45, 1.1), "look": Vector3(22.2, 1.25, -0.3), "fov": 45.0, "wait": 45})
	out.append({"name": "horn", "from": Vector3(25.6, 1.9, -0.6), "look": Vector3(25, 2.18, -1.6), "fov": 50.0})
	out.append({"name": "plates", "from": Vector3(38.68, 1.50, 1.35), "look": Vector3(38.68, 1.50, -0.4), "fov": 40.0})
	out.append({"name": "candles", "from": Vector3(44.58, 1.24, 0.42), "look": Vector3(44.58, 0.87, -0.42), "fov": 58.0})
	for k in _screens.size():
		var v := _screens[k].global_transform * _screens[k].view_from(38.0)
		out.append({"name": "view_%d" % k, "from": v.origin, "look": v.origin - v.basis.z, "fov": 38.0, "wait": 5,
			"do": func() -> void:
				if k == 0: _screens[k].set_reading(true)})
	out.append({"name": "glass", "from": _screens[0].global_position + Vector3(-0.10, -0.08, 0.17), "look": _screens[0].global_position + Vector3(-0.08, -0.1, 0), "fov": 50.0, "wait": 3, "do": func() -> void: _screens[0].set_reading(false)})
	out.append({"name": "screens", "from": Vector3(30.5, 1.35, 2.6), "look": Vector3(30.5, 1.15, -0.4), "fov": 60.0})
	return out
