extends Node3D
## Eight desks that differ.

const PEOPLE := ["builder", "reviewer", "vite", "contrast", "terraform", "journal", "paper", "me@keep: ~/src"]
var _stations: Array[Workstation] = []

func _ready() -> void:
	var we := WorldEnvironment.new()
	we.environment = Moods.make()
	add_child(we)
	_slab(Vector3(34, 0.2, 14), Vector3(10, -0.1, 1), Mats.get_mat("monastery_stone_floor", 2.4, Color(0.7, 0.7, 0.72)))
	_slab(Vector3(34, 5.5, 0.3), Vector3(10, 2.75, -1.85), Mats.get_mat("castle_brick_01", 2.6, Color(0.62, 0.62, 0.66)))
	Net.start_fixture("res://dev/fixtures/keep.json")
	var source: Array = Store.windows.values()
	var styles := {}
	var n := 0
	for i in 8:
		var w: Dictionary = (source[i] as Dictionary).duplicate(true)
		# Names that give every kind of desk at least once.
		while true:
			w["id"] = "row-%d" % n
			n += 1
			var style := DeskSet.new(Palette.hash_of(w["id"])).style
			if not styles.has(style) or styles.size() >= 7:
				styles[style] = true
				break
		w["title"] = PEOPLE[i]
		var ws := Workstation.new()
		add_child(ws)
		ws.position = Vector3(i * 2.45, 0, 0)
		ws.setup(w, Color("#4FC3F7"))
		var from := str(source[i]["id"])
		Bus.screen_updated.connect(func(id: String, content: Dictionary) -> void:
			if id == from: ws.screen.show_screen(content))
		_stations.append(ws)
	for i in 12:
		var l := OmniLight3D.new()
		l.position = Vector3(i * 2.4 - 1.0, 3.2, 1.5)
		l.light_color = Palette.TORCH if i % 2 else Palette.MOON
		l.light_energy = 2.0
		l.omni_range = 5.0
		l.shadow_enabled = i % 3 == 0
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
	var out: Array[Dictionary] = []
	out.append({"name": "row", "from": Vector3(-1.9, 2.0, 3.3), "look": Vector3(6.0, 0.7, -0.6), "fov": 62.0, "wait": 14})
	out.append({"name": "row_right", "from": Vector3(19.4, 1.9, 3.1), "look": Vector3(12.0, 0.8, -0.6), "fov": 62.0, "wait": 4})
	for i in 4:
		out.append({"name": "pair_%d" % i, "from": Vector3(i * 4.9 + 1.2, 1.7, 2.35), "look": Vector3(i * 4.9 + 1.2, 0.85, -0.5), "fov": 62.0, "wait": 4})
	return out
