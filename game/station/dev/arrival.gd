extends Node3D
## A station that arrives, breaks down, and leaves.

var _station := Workstation.new()

func _ready() -> void:
	var we := WorldEnvironment.new()
	we.environment = Moods.make()
	add_child(we)
	_slab(Vector3(14, 0.2, 10), Vector3(0, -0.1, 0), Mats.get_mat("monastery_stone_floor", 2.4, Color(0.7, 0.7, 0.72)))
	_slab(Vector3(14, 5.5, 0.3), Vector3(0, 2.75, -1.75), Mats.get_mat("castle_brick_01", 2.6, Color(0.62, 0.62, 0.66)))
	Net.start_fixture("res://dev/fixtures/keep.json")
	for i in 2:
		var l := OmniLight3D.new()
		l.position = Vector3(-2.2 + 4.6 * i, 3.0, 1.4)
		l.light_color = Palette.TORCH if i else Palette.MOON
		l.light_energy = 1.8
		l.omni_range = 6.0
		l.shadow_enabled = true
		add_child(l)

func _slab(size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = at
	mi.material_override = m
	add_child(mi)

func shots() -> Array[Dictionary]:
	var from := Vector3(0.9, 1.7, 2.7)
	var look := Vector3(0, 0.95, -0.4)
	var out: Array[Dictionary] = []
	for step: Array in [["deploy_0", 9], ["deploy_1", 14], ["deploy_2", 11], ["deploy_3", 16], ["deploy_4", 24]]:
		out.append({"name": step[0], "from": from, "look": look, "fov": 60.0, "wait": step[1]})
	out[0]["do"] = func() -> void:
		add_child(_station)
		_station.setup(Store.window("w-gemini"), Color("#4FC3F7"))
		_station.set_subagents([{"id": "a", "name": "explorer", "state": "working"}, {"id": "b", "name": "tests", "state": "working"}])
		_station.deploy()
	out.append({"name": "errored", "from": Vector3(0.75, 1.7, 1.7), "look": Vector3(0.1, 1.35, -0.5), "fov": 60.0, "wait": 24})
	out.append({"name": "errored_2", "from": Vector3(-1.5, 1.6, 0.9), "look": Vector3(0.1, 1.3, -0.5), "fov": 60.0, "wait": 14})
	out.append({"name": "perched", "from": Vector3(0.5, 1.75, 1.0), "look": Vector3(0, 1.4, -0.4), "fov": 50.0, "wait": 75,
		"do": func() -> void: _station.set_subagents([{"id": "a", "name": "explorer", "state": "idle"}, {"id": "b", "name": "tests", "state": "done"}])})
	for step: Array in [["fold_0", 20], ["fold_1", 12], ["fold_2", 12]]:
		out.append({"name": step[0], "from": from, "look": look, "fov": 60.0, "wait": step[1]})
	out[8]["do"] = func() -> void: _station.fold()
	return out
