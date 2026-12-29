extends Node3D
## Build mode in a real room of the fixture, for pictures.
##   --session=s-api --theme=archive --scale=1.0 (text) --calm=1 --people=0 --draft=1 --lean=1 (the tool and the panel alone)
## Shots: room, light, name, things, undo, lamps (another shelf), refused, fits, not, wall, desk, ceiling, before, after, placed

var room: Room
var player := Player.new()
var hud := Hud.new()
var studio := Studio.new()
var _env: Environment
var _args := {"session": "s-api", "theme": "archive", "scale": "1.0", "calm": "0", "people": "1", "draft": "0", "lean": "0"}
var _ready_now := false

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	Settings.quality = 0 if _args["draft"] == "1" else 1
	Settings.text_scale = float(_args["scale"])
	Settings.calm = _args["calm"] == "1"
	Character.always_animate = true
	get_viewport().disable_3d = true
	Net.start_fixture("res://dev/fixtures/keep.json")
	room = RoomFactory.create(Store.session(_args["session"]), _args["theme"])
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
	add_child(player)
	hud.player = player
	add_child(hud)
	studio.player = player
	studio.hud = hud
	add_child(studio)
	if _args["lean"] == "1":
		for n in room.get_children():
			if n is Node3D:
				(n as Node3D).hide()
	_stand(Vector3(0.9, 0, -2.2), Vector3(-1.2, 1.4, -9.0))
	await _skip(2.5)
	_ready_now = true

func ready_for_shot() -> bool: return _ready_now

func _stand(at: Vector3, look: Vector3) -> void:
	player.place(Transform3D(Basis.IDENTITY, at))
	player.look_toward(look)

func _skip(seconds: float) -> void:
	get_viewport().disable_3d = true
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
	get_viewport().disable_3d = false

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in 5:
		out.append({"name": ["room", "light", "name", "things", "undo"][i], "do": _page.bind(i)})
	out.append({"name": "lamps", "do": _shelf.bind(1)})
	out.append({"name": "refused", "do": _refused})
	out.append({"name": "fits", "do": _place.bind("treasure_chest", Vector3(2.9, 0.2, -2.5), Vector3(1.0, 0, -0.9))})
	out.append({"name": "not", "do": _place.bind("wooden_bookshelf_worn", Vector3(-1.9, 0.6, -4.6), Vector3(1.0, 0, -1.6))})
	out.append({"name": "wall", "do": _place.bind("wall_clock", Vector3(-4.9, 2.2, -2.2), Vector3(-1.4, 0, -2.3))})
	out.append({"name": "desk", "do": _on_desk})
	out.append({"name": "ceiling", "do": _place.bind("chandelier_01", Vector3(-0.4, 5.0, -4.6), Vector3(0.6, 0, -1.4))})
	out.append({"name": "before", "do": _scene.bind(false)})
	out.append({"name": "after", "do": _scene.bind(true)})
	out.append({"name": "placed", "do": _shelf.bind(9)})
	return out

func _page(i: int) -> void:
	_stand(Vector3(0.9, 0, -2.2), Vector3(-1.2, 1.4, -9.0))
	studio.open(room)
	studio.show_page(i)
	await _stocked()

## Models come from the disk, and no clock says when.
func _stocked() -> void:
	await _skip(1.2)
	while studio.page == 3 and not studio.panel.page._shelf._coming.is_empty():
		await _skip(0.1)
	await _skip(1.0)

func _shelf(i: int) -> void:
	await _page(3)
	studio.panel.page._open(i)
	studio.panel.page.first().grab_focus()
	await _stocked()

func _refused() -> void:
	await _page(1)
	studio.said.emit("There is no colour called \"ultra\". Try one like #4FC3F7.", true)
	await _skip(0.5)

func _place(id: String, look: Vector3, from: Vector3) -> void:
	await _page(3)
	_stand(from, look)
	studio.start_placing({"id": id})
	await _skip(1.2)

func _on_desk() -> void:
	var ws: Workstation = room.stations()[0]
	await _place("rubber_duck_toy", room.to_local(ws.global_transform * Vector3(-0.55, 0.8, -0.3)), room.to_local(ws.global_transform * Vector3(-1.3, 0, 1.0)))

const DECOR := [["chandelier_01", Vector3(-1.9, 9.0, -5.2), 0.0, 1.7], ["chandelier_01", Vector3(1.9, 9.0, -5.2), 0.0, 1.7], ["sofa_01", Vector3(2.7, 0, -2.5), 250.0, 1.2],
	["potted_plant_01", Vector3(-1.2, 0, -5.4), 40.0, 1.25], ["potted_plant_01", Vector3(1.2, 0, -5.4), 200.0, 1.25], ["treasure_chest", Vector3(1.9, 0, -3.8), 20.0, 1.0],
	["garden_gnome", Vector3(-1.1, 0, -4.4), 30.0, 1.3], ["gothic_statue", Vector3(-1.3, 0, -8.8), 20.0, 1.0], ["barrel_01", Vector3(-2.9, 0, -2.0), 0.0, 1.0], ["concrete_cat_statue", Vector3(-2.9, 0.9, -2.0), 150.0, 1.0]]

## The wishes above, each on the nearest place that build mode would allow.
func _decor() -> Array:
	var out := []
	for d: Array in DECOR:
		var p := {"key": "p%d" % (out.size() + 1), "id": d[0], "pos": d[1], "yaw": d[2], "scale": d[3]}
		var at: Vector3 = room.props._free_place(p, "", room.ground)
		if at != Vector3.INF:
			p["pos"] = [at.x, at.y, at.z]
			out.append(p)
			await room.restyle({"props": out})
	return out

func _scene(decorated: bool) -> void:
	if studio.is_open():
		studio.close()
	if decorated:
		get_viewport().disable_3d = true
		Net.look_set(_args["session"], {"props": await _decor(), "accent": "#FF7043", "name": "The Snug", "motto": "Slow builds, warm feet", "warmth": 0.5, "brightness": 1.35})
	await _skip(0.5)
	room.restyle(Store.look(_args["session"]))
	_stand(Vector3(-0.6, 0, -0.7), Vector3(0.6, 1.2, -8.0))
	await _skip(2.0)
