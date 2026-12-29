extends Node3D
## One room of the fixture with its desks and people, changing its look before the camera.
##   --session=s-api --theme=archive --view=door|focal|front --people=0 --draft=1
## Shots: own, one for every entry of LOOKS, dark and wave (in the middle of a change), night, back (an empty look).

const LOOKS := {
	"warm": {"accent": "#FFB347", "warmth": 0.8, "brightness": 1.15, "fog": 0.6, "name": "The Snug", "motto": "Slow builds, warm feet"},
	"orangery": {"theme": "glasshouse", "accent": "#7BE0A0", "warmth": 0.3, "name": "The Orangery", "motto": "Water the tests",
		"props": [{"key": "p1", "id": "treasure_chest", "pos": [2.4, 0, -4.4], "yaw": 20, "scale": 1.0}, {"key": "p2", "id": "rubber_duck_toy", "pos": [2.4, 0.62, -4.4], "yaw": 160, "scale": 2.4}]},
	"cold": {"theme": "reactor_crypt", "accent": "#66E0FF", "warmth": -0.8, "brightness": 0.8, "fog": 1.8, "name": "Cold Storage", "motto": "Nothing here is hot"},
	"stars": {"theme": "observatory", "accent": "#FFD166", "name": "Night Shift", "motto": "Look up"},
	"forge": {"theme": "foundry", "accent": "#FF7043", "brightness": 1.3, "name": "Deploy Forge", "motto": "Strike while it compiles"},
	"hall": {"theme": "great_hall", "accent": "#C62F5B", "warmth": 0.5, "name": "The Round Table", "motto": "Everybody gets a seat"},
	"signals": {"theme": "signals_room", "accent": "#46E3B7", "name": "Room 40", "motto": "Say again, over"},
	"lab": {"theme": "alchemy_lab", "accent": "#E06CFF", "fog": 1.5, "name": "Lead to Gold", "motto": "Results may vary"},
}

var room: Room
var _args := {"session": "s-api", "theme": "archive", "view": "door", "people": "1", "draft": "0"}
var _env: Environment
var _ready_now := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	if _args["draft"] == "1":
		Settings.quality = 0
	Character.always_animate = true
	Net.start_fixture("res://dev/fixtures/keep.json")
	var s := Store.session(_args["session"]).duplicate(true)
	s["group"] = "platform guild"
	s["tasks"] = [{"id": "1", "title": "Ship the pagination fix", "state": "doing", "by": "w-builder"}, {"id": "2", "title": "Review the retry loop", "state": "todo"}]
	room = RoomFactory.create(s, _args["theme"])
	add_child(room)
	await room.build()
	_env = Moods.make(room.mood())
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	room.mood_changed.connect(func(seconds: float) -> void: Moods.set_mood(_env, room.mood(), seconds, self))
	if _args["people"] == "1":
		var home := Node3D.new()
		home.name = "People"
		room.add_child(home)
		for ws: Workstation in room.stations():
			if Store.window(ws.window_id).get("agent") is Dictionary:
				var c := CharacterFactory.create(Store.window(ws.window_id))
				home.add_child(c)
				c.assign(ws)
	await _skip(4.0)
	_ready_now = true

func ready_for_shot() -> bool: return _ready_now

## Time goes by without a picture. Not with render_loop_enabled: painted cloth waits for a frame.
func _skip(seconds: float) -> void:
	get_viewport().disable_3d = true
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
	get_viewport().disable_3d = false

func shots() -> Array[Dictionary]:
	var d := room.size.z
	var eye: Dictionary = {
		"door": {"from": Vector3(0.6, 1.65, -0.6), "look": Vector3(-0.4, 1.6, -d * 0.6), "fov": 76.0},
		"focal": {"from": Vector3(1.4, 1.65, -d + 6.2), "look": Vector3(-0.2, 2.1, -d), "fov": 74.0},
		"front": {"from": Vector3(0.3, 1.6, -6.6), "look": Vector3(0, 1.75, 0), "fov": 78.0},
		"aisle": {"from": Vector3(0.5, 1.65, -3.2), "look": Vector3(-1.2, 1.2, -9.0), "fov": 70.0},
	}[_args["view"]]
	var out: Array[Dictionary] = [{"name": "own"}]
	for k: String in LOOKS:
		out.append({"name": k, "do": _take.bind(LOOKS[k])})
	out.append({"name": "dark", "do": _catch.bind(0.75)})
	out.append({"name": "wave", "do": _catch_wave.bind(0.62)})
	out.append({"name": "wave2", "do": _catch_wave.bind(0.8)})
	out.append({"name": "night", "do": _sleep})
	out.append({"name": "back", "do": _take.bind({})})
	for s in out:
		s.merge(eye)
		s["name"] = _args["view"] + "_" + s["name"]
	return out

func _take(look: Dictionary) -> void:
	get_viewport().disable_3d = true
	await room.restyle(look)
	await _skip(1.6)

## In the middle of a change to a theme that is not there yet.
func _catch(after: float) -> void:
	room.restyle({"theme": "glasshouse" if room.theme != "glasshouse" else "archive", "accent": "#7BE0A0"})
	await _skip(after)

func _catch_wave(part: float) -> void:
	room.restyle({"theme": "glasshouse" if room.theme != "glasshouse" else "great_hall", "accent": "#7BE0A0"})
	get_viewport().disable_3d = true
	while true:
		await get_tree().process_frame
		var fx := room.get_node_or_null(^"Change") as RoomChange
		if fx and float(fx._void.get_shader_parameter("wave")) > RoomChange.REACH * part * 0.5:
			break
	get_viewport().disable_3d = false

func _sleep() -> void:
	for list: Array in [room.session["windows"], Store.session(room.session["id"]).get("windows", [])]:
		for w: Dictionary in list:
			if w.get("agent") is Dictionary:
				w["agent"].merge({"state": "idle", "state_since": 1, "queued": 0}, true)
	await _skip(Room.FALL_ASLEEP + 3.0)
