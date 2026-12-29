extends Node3D
## Shows rooms alone, one after the other. After the usual arguments of tools/shot.sh:
##   --theme=great_hall,archive --n=9 --ws=2 (workspaces) --level=0.5 --accent=#4FC3F7 --name=castle-api --desks=0
##   --views=door,focal picks views for every theme; the pictures are called THEME_VIEW
##   --draft=1 leaves out fog, SSAO and the reflection probe, which are most of the time on a CPU
## Views: door, back, eye, eye2, focal, plan, and what EXTRA has for the theme.

const NAMES := ["build", "ship", "ops", "lab"]
## Measured from the middle of the back wall, so that they fit every size: [from, look, fov].
const EXTRA := {
	"great_hall": {"detail": [Vector3(-1.4, 1.5, 4.6), Vector3(0.5, 1.4, 0.6), 60.0], "up": [Vector3(1.6, 1.4, 8.0), Vector3(-0.6, 4.2, 3.0), 75.0]},
	"archive": {"detail": [Vector3(-1.9, 1.5, 4.6), Vector3(-4.6, 0.7, 2.6), 60.0], "up": [Vector3(-2.2, 1.5, 7.5), Vector3(3.0, 3.0, 2.0), 75.0]},
	"observatory": {"detail": [Vector3(1.9, 1.7, 4.9), Vector3(-0.3, 2.3, 2.3), 65.0], "up": [Vector3(-1.0, 1.5, 8.5), Vector3(0.6, 4.3, 3.0), 85.0]},
	"alchemy_lab": {"detail": [Vector3(0.9, 1.6, 4.0), Vector3(-0.5, 1.75, 1.2), 62.0], "up": [Vector3(1.5, 1.5, 8.5), Vector3(-1.2, 3.6, 2.0), 80.0], "still": [Vector3(-1.9, 1.6, 4.8), Vector3(-5.2, 0.9, 2.6), 65.0]},
}

var room: Room
var _args := {"theme": "great_hall", "n": "5", "ws": "2", "level": "0.5", "accent": "", "name": "castle-api", "desks": "1", "draft": "0", "views": ""}
var _env: Environment
var _world := WorldEnvironment.new()

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	if _args["draft"] == "1":
		Settings.quality = 0
	add_child(_world)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var views: PackedStringArray = (_args["views"] as String).split(",", false)
	for theme: String in (_args["theme"] as String).split(","):
		for n: String in (_args["n"] as String).split(","):
			# The size of a room follows from the number of windows, so the views can be made before it is built.
			var spec := RoomFactory.make_theme(theme)
			var shell: Dictionary = Room.DEFAULTS.merged(spec.shell(), true)
			spec.free()
			var layout := RoomLayout.plan(make_session(int(n), int(_args["ws"]), theme)["windows"], shell["layout"], shell["height"])
			for v in _views(theme, layout):
				if views.is_empty() or views.has(v["name"]):
					v["do"] = _show.bind(theme, int(n), v["name"] == "plan")
					v["name"] = "%s_%s_%s" % [theme, n, v["name"]]
					out.append(v)
			if views.has("arrive"):
				var free: int = layout.capacity() - int(n)
				if free > 0:
					var slot: Dictionary = layout.slots[layout.free_slot(1)]
					var at: Vector3 = slot["pos"]
					out.append({"name": "%s_%s_arrive" % [theme, n], "do": _arrive.bind(theme, int(n)), "from": Vector3(-signf(at.x) * 0.9, 1.65, at.z + 2.6), "look": at + Vector3(0, 0.8, 0), "fov": 72.0})
	return out

## A desk that is being delivered.
func _arrive(theme: String, n: int) -> void:
	await _show(theme, n, false)
	var ws := room.add_window({"id": "new", "title": "new", "workspace": 1, "kind": "agent"})
	stand_in(ws)
	for i in 10:
		await get_tree().process_frame

func _show(theme: String, n: int, open: bool) -> void:
	if room == null or room.theme != theme or room.stations().size() != n:
		if room:
			room.queue_free()
		room = RoomFactory.create(make_session(n, int(_args["ws"]), theme), theme)
		add_child(room)
		await room.build()
		if _args["draft"] == "1":
			room.get_node("Probe").free()
		if _args["desks"] == "1":
			for ws: Workstation in room.stations():
				stand_in(ws)
		var level := float(_args["level"])
		room._level = level
		room._wanted = level
		room.dressing.set_activity(level)
		_env = Moods.make(room.mood())
		_world.environment = _env
	room.shell.ceiling.visible = not open
	if open:
		_env.volumetric_fog_enabled = false
		_env.ambient_light_energy = 3.0

func make_session(n: int, spaces: int, theme: String) -> Dictionary:
	var windows: Array = []
	var list: Array = []
	for i in spaces:
		list.append({"n": i + 1, "name": NAMES[i % NAMES.size()]})
	for i in n:
		windows.append({"id": "w%d" % i, "title": "pane %d" % i, "workspace": 1 + i * spaces / n, "kind": "agent" if i % 3 < 2 else "shell"})
	var accent: String = _args["accent"] if _args["accent"] != "" else {"great_hall": "#4FC3F7", "archive": "#FFB347", "observatory": "#B388FF", "alchemy_lab": "#FF6FB5"}.get(theme, "#80CBC4")
	return {"id": "s", "name": _args["name"], "label": "", "accent": accent, "dir": "~/src/" + str(_args["name"]), "workspaces": list if spaces > 1 else [], "windows": windows}

## A desk, a set and a chair, only to judge how the room is laid out.
static func stand_in(ws: Workstation) -> void:
	RoomKit.put(ws, "metal_office_desk", Vector3(0, 0, -0.48), 180.0)
	RoomKit.put(ws, "television_01", Vector3(0, 0.79, -0.5))
	RoomKit.put(ws, "schoolchair_01", Vector3(0, 0, 0.62), 180.0)
	var glow := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.27)
	glow.mesh = q
	glow.material_override = Mats.glow(Color("#4FE08A"), 1.2)
	ws.add_child(glow)
	glow.position = Vector3(-0.075, 1.02, -0.27)

func _views(theme: String, layout: RoomLayout) -> Array[Dictionary]:
	var d := layout.size.z
	var f := layout.aabb_focal()
	var s0: Vector3 = layout.slots[0]["pos"]
	var out: Array[Dictionary] = [
		{"name": "door", "from": Vector3(0.25, 1.65, -0.5), "look": Vector3(0, 1.75, -d * 0.6), "fov": 78.0},
		{"name": "back", "from": Vector3(-1.4, 1.65, f.end.z - 0.6), "look": Vector3(0.3, 1.8, 0), "fov": 78.0},
		{"name": "eye", "from": Vector3(1.2, 1.55, s0.z - 1.2), "look": Vector3(-3.5, 1.1, s0.z - 2.6), "fov": 72.0},
		{"name": "eye2", "from": Vector3(-1.0, 1.6, f.end.z + 2.0), "look": Vector3(layout.inner_x, 1.5, f.end.z - 0.5), "fov": 75.0},
		{"name": "focal", "from": Vector3(0.8, 1.6, f.end.z + 0.9), "look": Vector3(0, 1.75, f.position.z + 0.8), "fov": 78.0},
	]
	var o := Vector3(0, 0, f.position.z)
	var extra: Dictionary = EXTRA.get(theme, {})
	for v: String in extra:
		out.append({"name": v, "from": o + (extra[v][0] as Vector3), "look": o + (extra[v][1] as Vector3), "fov": extra[v][2]})
	if not layout.left_over.is_empty():
		out.append({"name": "board", "from": Vector3(-0.9, 1.6, -4.0), "look": Vector3(-2.3, 1.1, -1.4), "fov": 60.0})
	out.append({"name": "plan", "from": Vector3(0, 21, -d * 0.5 - 0.001), "look": Vector3(0, 0, -d * 0.5), "fov": 52.0})
	return out
