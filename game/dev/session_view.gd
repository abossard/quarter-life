extends Node3D
## One session of a fixture, whole: room, desks and people, without the level. For looking at how the modules meet.
##   --session=s-api --theme=archive (empty: its own) --at=6.0 (seconds into the fixture) --views=door,desk,talk --draft=1

var room: Room
var people := {}
var _args := {"session": "s-api", "theme": "", "at": "4", "views": "", "fixture": "res://dev/fixtures/keep.json", "draft": "0"}
var _ready_now := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	if _args["draft"] == "1":
		Settings.quality = 0
	Character.always_animate = true
	Net.start_fixture(_args["fixture"])
	var s := Store.session(_args["session"])
	var theme: String = _args["theme"] if _args["theme"] != "" else Palette.theme_for(s["name"])
	await CharacterFactory.preload_for(s["windows"].filter(func(w: Dictionary) -> bool: return w.get("agent") is Dictionary))
	room = RoomFactory.create(s, theme)
	add_child(room)
	await room.build()
	var we := WorldEnvironment.new()
	we.environment = Moods.make(room.mood())
	add_child(we)
	room.set_activity(0.6)
	for ws: Workstation in room.stations():
		var w := Store.window(ws.window_id)
		if w.get("agent") is Dictionary:
			var c := CharacterFactory.create(w)
			add_child(c)
			c.assign(ws)
			people[ws.window_id] = c
	RenderingServer.render_loop_enabled = false
	var t := 0.0
	while t < float(_args["at"]):
		await get_tree().process_frame
		t += get_process_delta_time()
	RenderingServer.render_loop_enabled = true
	_ready_now = true

func ready_for_shot() -> bool: return _ready_now

func shots() -> Array[Dictionary]:
	var d := 14.0
	var out: Array[Dictionary] = [
		{"name": "door", "from": Vector3(0.25, 1.65, -0.5), "look": Vector3(0, 1.55, -d * 0.6), "fov": 78.0},
		{"name": "aisle", "from": Vector3(0.5, 1.65, -3.2), "look": Vector3(-1.2, 1.2, -9.0), "fov": 70.0},
	]
	for i in 4:
		var shot := {"name": "desk%d" % i, "from": Vector3.ZERO, "look": Vector3.FORWARD, "fov": 60.0}
		shot["do"] = _frame_desk.bind(i, shot)
		out.append(shot)
	var views: PackedStringArray = (_args["views"] as String).split(",", false)
	return out if views.is_empty() else out.filter(func(v: Dictionary) -> bool: return views.has(v["name"]))

## The camera is placed after `do`, from the same dictionary.
func _frame_desk(i: int, shot: Dictionary) -> void:
	var ws: Workstation = room.stations()[i % room.stations().size()]
	shot["from"] = ws.global_transform * Vector3(1.6 * signf(ws.visitor.position.x), 1.5, 0.62)
	shot["look"] = ws.global_transform * Vector3(0, 1.06, -0.08)
