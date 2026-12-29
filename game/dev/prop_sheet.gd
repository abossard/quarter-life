extends Node3D
## Contact sheets of all props and materials, for docs/dev.
const COLS := 9
const ROWS := 5
var ids: Array = []

func _ready() -> void:
	ids = Props.catalog().keys()
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#30343a")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	sun.light_energy = 1.6
	add_child(sun)
	for i in ids.size():
		var b := Props.bounds(ids[i])
		var k := 1.5 / maxf(b.size.x, maxf(b.size.y, b.size.z))
		var holder := Node3D.new()
		add_child(holder)
		holder.position = _cell(i)
		var p := Props.make(ids[i])
		holder.add_child(p)
		p.position = -b.get_center()
		holder.scale = Vector3.ONE * k
		holder.rotation_degrees = Vector3(12, -28, 0)
		var l := Label3D.new()
		l.text = "%s\n%.2f x %.2f x %.2f" % [ids[i], b.size.x, b.size.y, b.size.z]
		l.font_size = 26
		l.pixel_size = 0.005
		l.position = _cell(i) + Vector3(0, -1.0, 0.8)
		add_child(l)
	var mats := DirAccess.get_directories_at("res://assets/materials")
	for i in mats.size():
		var m := MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(1.8, 1.8, 0.1)
		m.mesh = q
		m.material_override = Mats.get_mat(mats[i], 1.8)
		m.position = _cell(i) + Vector3(0, 0, 200)
		add_child(m)
		var l := Label3D.new()
		l.text = mats[i]
		l.font_size = 26
		l.pixel_size = 0.005
		l.position = _cell(i) + Vector3(0, -1.05, 200.3)
		add_child(l)

func _cell(i: int) -> Vector3:
	var page := i / (COLS * ROWS)
	var k := i % (COLS * ROWS)
	return Vector3((k % COLS) * 2.1 + page * 40.0, -(k / COLS) * 2.35, 0)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in ceili(ids.size() / float(COLS * ROWS)):
		var c := Vector3(4 * 2.1 + p * 40.0, -2 * 2.35 - 0.2, 0)
		out.append({"name": "props_%d" % (p + 1), "from": c + Vector3(0, 0, 21), "look": c, "fov": 32.0, "wait": 3})
	var c2 := Vector3(4 * 2.1, -2 * 2.35 - 0.2, 200)
	out.append({"name": "materials", "from": c2 + Vector3(0, 0, 21), "look": c2, "fov": 32.0, "wait": 3})
	return out
