extends Node3D
## Contact sheet of every model of this module.

const IDS := ["crt_office", "crt_terminal", "crt_iron", "phone_rotary", "phone_buttons", "beacon", "horn", "drone", "machine", "keyboard", "tray", "mug",
	"binders", "bankers_lamp", "plate", "pole", "cables", "desk_oak", "desk_bench", "desk_planks", "desk_steel", "chair_office", "chair_oak",
	"queue_tray", "candle_holder", "hold_rope", "hold_sign", "register", "recorder", "speaking_tube", "disk_rack", "disk", "mast", "tag", "board_frame", "card_pin", "banner_rod", "slate"]
const COLS := 5

func _ready() -> void:
	var we := WorldEnvironment.new()
	we.environment = Moods.make({"ambient": Color("#8090A8"), "ambient_energy": 0.8, "fog_density": 0.0})
	add_child(we)
	for a: Array in [[Vector3(-35, 40, 0), 2.2, Color("#FFE2BE")], [Vector3(-20, -60, 0), 0.8, Color("#9FBCFF")]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = a[0]
		sun.light_energy = a[1]
		sun.light_color = a[2]
		sun.shadow_enabled = a[1] > 1.0
		add_child(sun)
	for i in IDS.size():
		var holder := Node3D.new()
		add_child(holder)
		var m := StationKit.make(IDS[i])
		holder.add_child(m)
		if m.has_node("Handset"):
			(m.get_node("Handset") as Node3D).transform = DeskPhone.CRADLE
		var box := AABB()
		for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			var b := mi.transform * mi.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
		var k := 1.7 / box.get_longest_axis_size()
		m.position = -box.get_center()
		holder.scale = Vector3.ONE * k
		holder.rotation_degrees = Vector3(16, -30, 0)
		holder.position = Vector3(i % COLS * 2.2, -(i / COLS) * 2.1, 0)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in ceili(IDS.size() / float(COLS)):
		out.append({"name": "models_%d" % r, "from": Vector3(4.4, -r * 2.1, 9), "look": Vector3(4.4, -r * 2.1, 0), "fov": 17.0, "wait": 4})
	return out
