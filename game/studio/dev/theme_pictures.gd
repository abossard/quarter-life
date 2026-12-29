extends Node3D
## Takes the pictures of the eight kinds of rooms for build mode. tools/theme_pictures.sh runs it and packs them.

const EYES := {      ## theme -> [from, look, field of view], measured from the middle of the back wall
	"great_hall": [Vector3(0.9, 1.75, 9.4), Vector3(-0.3, 2.0, 0.0), 74.0], "archive": [Vector3(1.6, 1.7, 9.0), Vector3(-0.5, 1.95, 0.0), 74.0],
	"observatory": [Vector3(1.4, 1.6, 9.0), Vector3(-0.2, 2.35, 0.0), 76.0], "alchemy_lab": [Vector3(1.6, 1.7, 8.2), Vector3(-0.6, 1.8, 0.0), 74.0],
	"reactor_crypt": [Vector3(1.2, 1.7, 8.6), Vector3(-0.2, 1.9, 0.0), 74.0], "signals_room": [Vector3(1.4, 1.7, 8.6), Vector3(-0.3, 1.85, 0.0), 74.0],
	"foundry": [Vector3(1.6, 1.7, 9.0), Vector3(-0.3, 1.95, 0.0), 74.0], "glasshouse": [Vector3(1.4, 1.7, 9.0), Vector3(-0.3, 2.0, 0.0), 74.0],
}
const ACCENTS := {"great_hall": "#C62F5B", "archive": "#FFB347", "observatory": "#B388FF", "alchemy_lab": "#FF6FB5", "reactor_crypt": "#4FC3F7", "signals_room": "#46E3B7", "foundry": "#FF7043", "glasshouse": "#7BE0A0"}

var _room: Room
var _air := WorldEnvironment.new()

func _ready() -> void:
	add_child(_air)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for theme: String in Palette.THEMES:
		var shot := {"name": theme, "from": Vector3.ZERO, "look": Vector3.FORWARD, "fov": 70.0, "wait": 5}
		shot["do"] = _build.bind(theme, shot)
		out.append(shot)
	return out

func _build(theme: String, shot: Dictionary) -> void:
	if _room:
		_room.free()
	get_viewport().disable_3d = true
	var windows: Array = []
	for i in 5:
		windows.append({"id": "w%d" % i, "session": "s", "title": "pane %d" % i, "workspace": 1, "kind": ["agent", "agent", "process", "agent", "shell"][i]})
	_room = RoomFactory.create({"id": "s", "name": "", "label": " ", "accent": ACCENTS[theme], "dir": "~", "workspaces": [], "windows": windows}, theme)
	add_child(_room)
	await _room.build()
	_room.set_activity(0.7)
	if is_instance_valid(_room._name_sign) and theme != "great_hall":
		_room._name_sign.hide()   # there it is a banner, and belongs to the picture
	_air.environment = Moods.make(_room.mood())
	for i in 75:
		await get_tree().process_frame
	get_viewport().disable_3d = false
	var back := Vector3(0, 0, -_room.size.z)
	shot["from"] = back + (EYES[theme][0] as Vector3)
	shot["look"] = back + (EYES[theme][1] as Vector3)
	shot["fov"] = EYES[theme][2]
