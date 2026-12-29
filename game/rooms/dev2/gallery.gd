extends Node3D
## The four technical rooms for tools/shot.sh. Shot names: <theme>_<view>, e.g. foundry_door.
##   tools/shot.sh res://rooms/dev2/gallery.gd OUT --only=foundry_door,foundry_back [--n=6]
## Uses the real Room (with n windows) when its shell is there, otherwise a stand-in with bare walls.

const STAND_IN := preload("res://rooms/dev2/stand_in_shell.gd")
const THEMES: Array[String] = ["reactor_crypt", "signals_room", "foundry", "glasshouse"]
const ACCENTS := {"reactor_crypt": "#4FC3F7", "signals_room": "#FF7A3C", "foundry": "#FFC247", "glasshouse": "#E86BFF"}
const NAMES := {"reactor_crypt": "castle-api", "signals_room": "event-bus", "foundry": "build-farm", "glasshouse": "orchard"}

## [name, from, look, activity, fov]. z > 0 counts from the back wall, z <= 0 from the door. x counts from the middle.
const LOOKS := {
	"reactor_crypt": [
		["pool", Vector3(-1.5, 1.75, 5.6), Vector3(0.15, 0.7, 2.4), 0.7, 74.0],
		["desk", Vector3(3.2, 1.62, -4.4), Vector3(6.3, 1.1, -4.2), 0.7, 74.0],
		["tomb", Vector3(-2.9, 1.62, 3.7), Vector3(-4.4, 1.1, 0.4), 0.5, 74.0],
		["valves", Vector3(3.7, 1.6, -7.2), Vector3(6.4, 1.2, -7.2), 0.5, 74.0],
	],
	"signals_room": [
		["map", Vector3(-0.6, 1.65, 6.2), Vector3(0.1, 2.0, 0.3), 0.8, 74.0],
		["radios", Vector3(2.3, 1.62, 3.2), Vector3(4.9, 1.6, 0.4), 0.6, 74.0],
		["dispatch", Vector3(-3.0, 1.62, 3.3), Vector3(-6.2, 1.7, 2.7), 0.8, 74.0],
		["plan", Vector3(2.9, 1.62, 3.6), Vector3(6.2, 1.8, 2.6), 0.6, 74.0],
		["tapes", Vector3(3.2, 1.6, -4.4), Vector3(6.2, 1.45, -4.3), 0.7, 74.0],
		["printers", Vector3(-3.1, 1.6, -3.0), Vector3(-6.0, 1.0, -4.0), 0.7, 74.0],
	],
	"foundry": [
		["furnace", Vector3(-0.9, 1.65, 6.4), Vector3(0.1, 1.9, 1.5), 0.8, 74.0],
		["bed", Vector3(1.5, 1.75, 6.4), Vector3(0.0, 0.5, 4.0), 0.7, 74.0],
		["hammer", Vector3(-2.1, 1.65, 4.6), Vector3(-4.5, 1.4, 1.4), 0.8, 74.0],
		["bench", Vector3(-3.0, 1.62, -3.6), Vector3(-6.0, 1.2, -3.0), 0.7, 74.0],
		["lathe", Vector3(3.0, 1.62, -3.4), Vector3(6.0, 1.1, -3.2), 0.8, 74.0],
	],
	"glasshouse": [
		["tree", Vector3(-1.0, 1.65, 5.8), Vector3(0.1, 2.0, 1.8), 0.8, 74.0],
		["pond", Vector3(-2.0, 1.65, 5.4), Vector3(-4.3, 0.7, 2.2), 0.5, 74.0],
		["reaper", Vector3(2.3, 1.6, 4.6), Vector3(4.4, 1.5, 1.9), 0.8, 74.0],
		["bench", Vector3(-3.0, 1.62, -5.0), Vector3(-6.0, 1.1, -5.0), 0.7, 74.0],
		["rat", Vector3(3.5, 0.75, 5.2), Vector3(4.75, 0.1, 3.6), 0.6, 60.0],
		["roof", Vector3(0.6, 1.6, -4.0), Vector3(-1.0, 5.0, -9.0), 0.6, 80.0],
	],
}

var _env := WorldEnvironment.new()
var _shown: Node3D
var _theme: RoomTheme
var _id := ""
var _count := 6
var _depth := STAND_IN.D
var _ready_now := true

func _ready() -> void:
	add_child(_env)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			_count = int(a.trim_prefix("--n="))

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in THEMES:
		out.append(_view(id, "door", Vector3(0.3, 1.65, -0.6), Vector3(0, 1.95, 2.5), 0.6, 78.0))
		out.append(_view(id, "back", Vector3(-2.6, 1.65, 4.4), Vector3(1.0, 1.7, -1.0), 0.6, 78.0))
		out.append(_view(id, "asleep", Vector3(0.3, 1.65, -3.0), Vector3(0, 2.1, 2.5), 0.1, 70.0))
		out.append(_view(id, "frantic", Vector3(0.3, 1.65, -3.0), Vector3(0, 2.1, 2.5), 1.0, 70.0))
		out.append(_view(id, "left", Vector3(1.2, 1.65, -2.6), Vector3(-6.2, 1.5, -5.8), 0.6, 74.0))
		out.append(_view(id, "right", Vector3(-1.2, 1.65, -2.6), Vector3(6.2, 1.5, -5.8), 0.6, 74.0))
		for l: Array in LOOKS[id]:
			out.append(_view(id, l[0], l[1], l[2], l[3], l[4]))
	return out

## The camera is placed after the room is built, because the depth of the room is known only then.
func _view(id: String, view: String, from: Vector3, look: Vector3, act: float, fov: float) -> Dictionary:
	var shot := {"name": id + "_" + view, "from": from, "look": look, "fov": fov}
	shot["do"] = func() -> void:
		await _show(id, act)
		shot["from"] = _place(from)
		shot["look"] = _place(look)
	return shot

func _place(p: Vector3) -> Vector3:
	return Vector3(p.x, p.y, p.z - _depth if p.z > 0.0 else p.z)

func _show(id: String, act: float) -> void:
	if _id != id:
		if _shown:
			_shown.queue_free()
		if ResourceLoader.exists("res://rooms/room_shell.gd"):
			await _real(id)
		else:
			_shown = STAND_IN.new()
			add_child(_shown)
			await _shown.build(id)
			_theme = _shown.theme
			_depth = STAND_IN.D
		_id = id
		_env.environment = Moods.make(_theme.mood())
	_theme.set_activity(act)
	# Long enough for the room to reach the level, without rendering the way there.
	for i in 60:
		_theme._process(0.1)

func _real(id: String) -> void:
	var windows: Array = []
	for i in _count:
		windows.append({"id": "w%d" % i, "title": "pane %d" % i, "workspace": 1 + i * 2 / _count, "kind": "agent"})
	var session := {"id": "s", "name": NAMES[id], "label": "", "accent": ACCENTS[id], "dir": "~/src", "workspaces": [{"n": 1, "name": "build"}, {"n": 2, "name": "ops"}], "windows": windows}
	var room := RoomFactory.create(session, id)
	add_child(room)
	@warning_ignore("redundant_await")
	await room.build()
	for ws: Workstation in room.stations():
		STAND_IN.desk(ws, Vector3.ZERO)
	room.set_process(false)
	_shown = room
	_theme = room.dressing
	_depth = room.size.z
