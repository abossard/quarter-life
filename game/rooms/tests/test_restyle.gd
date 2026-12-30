extends Node
## Rooms that change while people live in them.

func _session(n: int, more := {}) -> Dictionary:
	var windows: Array = []
	for i in n:
		windows.append({"id": "w%d" % i, "session": "s", "title": "pane %d" % i, "workspace": 1 + i % 2, "kind": "agent", "agent": {"name": "A%d" % i, "state": "working", "avatar": "", "state_since": 1}})
	return {"id": "s", "name": "test", "label": "Test", "accent": "#4FC3F7", "dir": "~/x", "workspaces": [{"n": 1, "name": "build"}, {"n": 2, "name": "ship"}], "windows": windows}.merged(more, true)

func _build(theme: String, n: int) -> Room:
	var r := RoomFactory.create(_session(n), theme)
	add_child(r)
	await r.build()
	return r

func _seat(r: Room, count: int) -> Array[Character]:
	var home := Node3D.new()
	home.name = "People"
	r.add_child(home)
	var out: Array[Character] = []
	for i in count:
		var c := CharacterFactory.create(r.session["windows"][i])
		home.add_child(c)
		c.assign(r.station("w%d" % i))
		out.append(c)
	return out

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

## What is wrong with the way things stand, or "".
func _fault(r: Room, stations: Array, people: Array[Character]) -> String:
	if r.stations() != stations:
		return "the desks are not the same as before"
	for slot in r.layout.slots:
		var ws := r.station(slot["window"])
		if slot["window"] != "" and (ws == null or ws.position.distance_to(slot["pos"]) > 0.001):
			return "%s is not in its place" % slot["window"]
	for c in people:
		if c.posture == Character.Posture.SEATED and c.global_position.distance_to(c.station.seat.global_position) > 0.05:
			return "%s sits %.2f m beside the chair" % [c.window_id, c.global_position.distance_to(c.station.seat.global_position)]
	for list: Array in [r.find_children("OldShell*", "", false, false), r.find_children("OldTheme*", "", false, false), r.find_children("Change*", "", false, false)]:
		if list.any(func(n: Node) -> bool: return not n.is_queued_for_deletion()):
			return "the old room is still there"
	if r.idle_spots().is_empty():
		return "nowhere to stand"
	for g: GeometryInstance3D in r.find_children("*", "GeometryInstance3D", true, false):
		if g.material_overlay != null:
			return "%s is still under the void" % r.get_path_to(g)
	return ""

func test_every_theme_and_back() -> String:
	var r := await _build("great_hall", 5)
	var stations := r.stations()
	var people := _seat(r, 2)
	var watch := {"falls": 0, "on": true}
	var look_down := func() -> void:
		while watch["on"]:
			await get_tree().physics_frame
			for at: Vector3 in [Vector3(0, 1, -2), Vector3(-3, 1, -5), Vector3(3, 1, -9)]:
				var ray := PhysicsRayQueryParameters3D.create(r.to_global(at + Vector3(0, 8, 0)), r.to_global(at + Vector3(0, -3, 0)), 1)
				ray.from = r.to_global(at * Vector3(1, 0, 1) + Vector3(0, 0.04, 0))
				if r.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					watch["falls"] += 1
	look_down.call()
	for theme: String in Palette.THEMES + ["great_hall"] as Array[String]:
		await r.restyle({"theme": theme})
		var wrong := _fault(r, stations, people)
		if wrong != "" or r.theme != theme or r.dressing.get_parent() != r:
			return "%s: %s" % [theme, wrong if wrong != "" else "has the theme " + r.theme]
	await r.restyle({"theme": "archive"})
	await r.restyle({})
	watch["on"] = false
	await get_tree().physics_frame
	if r.theme != "great_hall":
		return "an empty look left the %s" % r.theme
	if watch["falls"] > 0:
		return "the floor was away for %d looks" % watch["falls"]
	r.free()
	return ""

func test_a_door_away_nothing_waits() -> String:
	var r := await _build("archive", 3)
	r.set_visible_for_player(false)
	var before := Time.get_ticks_msec()
	await r.restyle({"theme": "glasshouse", "accent": "#7BE0A0"})
	if r.theme != "glasshouse" or r.accent != Color("#7BE0A0") or r.dressing.is_processing():
		return "not changed, or awake although nobody sees it"
	r.set_visible_for_player(true)
	r.free()
	return "" if Time.get_ticks_msec() - before < 60000 else "took too long"

func test_many_quick_changes() -> String:
	var r := await _build("archive", 4)
	var stations := r.stations()
	var back := {"n": 0}
	var ask := func(look: Dictionary) -> void:
		await r.restyle(look)
		back["n"] += 1
	for i in 12:
		ask.call({"theme": Palette.THEMES[i % 8], "accent": "#10%02X40" % (i * 20), "brightness": 0.4 + i * 0.1, "name": "Try %d" % i})
	ask.call({"theme": "foundry", "accent": "#FFCC00", "motto": "Last one"})
	for i in 2000:
		await get_tree().process_frame
		if back["n"] == 13:
			break
	if back["n"] != 13:
		return "%d of 13 calls came back" % back["n"]
	var wrong := _fault(r, stations, [] as Array[Character])
	if wrong != "" or r.theme != "foundry" or r.look["motto"] != "Last one" or r.look["name"] != "" or r.air.brightness != 1.0:
		return "ended as %s %s %s" % [r.theme, r.look, wrong]
	r.free()
	return ""

func test_bad_values_break_nothing() -> String:
	var bad := {"theme": "ballroom", "accent": "red", "brightness": "NaN", "warmth": 900, "fog": -3, "name": 7, "motto": null,
		"props": [null, 4, {}, {"key": "a", "id": "no_such", "pos": [0, 0, 0]}, {"key": "b", "id": "barrel_01", "pos": [0, 0]}, {"key": "c", "id": "barrel_01", "pos": [3, 0, "x"]},
			{"key": "d", "id": "barrel_01", "pos": [99, -5, -99], "yaw": 1e9, "scale": 99}]}
	var r := await _build("archive", 3)
	await r.restyle(bad)
	if r.theme != "archive" or r.accent != Color("#4FC3F7") or r.air.brightness != 1.0 or r.air.warmth != 1.0 or r.air.fog != 0.0:
		return "a bad value came through: %s" % r.look
	if r.props.keys() != ["d"]:
		return "props %s" % [r.props.keys()]
	var foot: PackedVector2Array = RoomGround.outline("barrel_01", r.props.node_of("d").position, 0, r.look["props"][0]["scale"])
	for p in foot:
		if absf(p.x) > r.layout.inner_x + 0.05 or p.y < RoomLayout.WALL - r.size.z - 0.05:
			return "the barrel is in the wall at %s" % p
	for nonsense: Variant in [null, 4, [], "x"]:
		if Looks.tidy(nonsense) != Looks.PLAIN:
			return "nonsense is no empty look"
	r.free()
	return ""

func test_props_come_move_and_go() -> String:
	var r := await _build("great_hall", 4)
	var p := {"key": "p1", "id": "treasure_chest", "pos": [2.2, 0, -4.2], "yaw": 30, "scale": 1.0}
	await r.restyle({"props": [p]})
	var node := r.props.node_of("p1")
	if node == null or r.ground.things.size() != 1:
		return "the chest is not there"
	if r.ground.is_free(Vector3(2.2, 0, -4.2)):
		return "people would walk through the chest"
	var moved := p.merged({"pos": [-2.2, 0, -4.2]}, true)
	await r.restyle({"props": [moved, {"key": "p2", "id": "wall_clock", "pos": [-3.0, 2.0, -0.3], "yaw": 180}]})
	await _wait(0.6)
	if r.props.node_of("p1") != node or node.position.distance_to(Vector3(-2.2, 0, -4.2)) > 0.01:
		return "the chest did not move but was made again, or stopped at %s" % node.position
	if r.ground.things.size() != 1:
		return "a clock on the wall stands in the way"
	await r.restyle({"theme": "archive", "props": [moved]})
	if r.props.node_of("p1") != node or r.props.node_of("p2") != null:
		return "the theme took the props with it"
	await r.restyle({"theme": "archive"})
	if not r.props.keys().is_empty() or not r.ground.things.is_empty():
		return "it is still there"
	r.free()
	return ""

## In the nave the middle is free. In rows there are desks, and a prop in one of them steps aside.
func test_props_make_way_for_desks() -> String:
	var r := await _build("great_hall", 8)
	var rows := RoomLayout.plan(r.session["windows"], "rows", 5.0)
	var at: Vector3 = rows.slots[0]["pos"]
	await r.restyle({"props": [{"key": "p1", "id": "barrel_01", "pos": [at.x, 0, at.z - 0.4]}]})
	await r.restyle({"theme": "archive", "props": [{"key": "p1", "id": "barrel_01", "pos": [at.x, 0, at.z - 0.4]}]})
	var node := r.props.node_of("p1")
	if node.visible and RoomGround._meets(r.ground.things["p1"], r.ground.desks[0]):
		return "the barrel stands in a desk"
	await r.restyle({"props": [{"key": "p1", "id": "barrel_01", "pos": [at.x, 0, at.z - 0.4]}]})
	if not node.visible or node.position.distance_to(Vector3(at.x, 0, at.z - 0.4)) > 0.01:
		return "it did not go back to its place: %s" % node.position
	r.free()
	return ""

func test_what_fits() -> String:
	var r := await _build("archive", 6)
	var cases := [
		["barrel_01", Vector3(0, 0, -1.5), 1.0, "The way in"],
		["barrel_01", Vector3(r.layout.inner_x, 0, -3.4), 1.0, "inside the wall"],
		["barrel_01", (r.layout.slots[0]["pos"] as Vector3) + Vector3(0, 0, -0.5), 1.0, "desk"],
		["barrel_01", (r.layout.slots[0]["pos"] as Vector3) + Vector3(0, 0, 0.5), 1.0, "sits"],
		["barrel_01", Vector3(1.9, 0, -2.6), 1.0, ""],
		["chandelier_01", Vector3(0, r.shell.height, -6.0), 1.0, ""],
		["chandelier_01", Vector3(0, r.shell.height + 1.0, -6.0), 1.0, "ceiling"],
	]
	for c: Array in cases:
		var p := {"id": c[0], "pos": c[1], "yaw": 0.0, "scale": c[2]}
		var y := RoomProps.reach(p)
		var said := r.ground.fault_of(RoomGround.outline(c[0], c[1], 0.0, c[2]), y.x, y.y)
		if said != "" if c[3] == "" else not said.contains(c[3]):
			return "%s at %s: \"%s\", not \"%s\"" % [c[0], c[1], said, c[3]]
	# A wall right across the room, behind the way in, that leaves no gap of the width of a wheelchair.
	for gap: float in [0.3, 0.7, 5.0]:
		var x := r.layout.inner_x - gap
		var across := PackedVector2Array([Vector2(-x, -3.3), Vector2(x, -3.3), Vector2(x, -3.1), Vector2(-x, -3.1)])
		if r.ground._leaves_ways(across, "") != (gap > 1.0):
			return "a wall with gaps of %.1f m: %s" % [gap, r.ground._leaves_ways(across, "")]
	r.free()
	return ""

func test_name_and_motto() -> String:
	for theme: String in ["archive", "great_hall", "foundry", "signals_room"]:
		var r := await _build(theme, 3)
		await r.restyle({"name": "The Orangery", "motto": "Water the tests"})
		var words := PackedStringArray()
		for l in r.find_children("*", "Label3D", true, false):
			words.append((l as Label3D).text)
		for m: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
			if m.mesh is TextMesh:
				words.append((m.mesh as TextMesh).text)
		var all := "\n".join(words)
		# The great hall has it on painted cloth.
		if not all.contains("Test") or (theme != "great_hall" and (not all.contains("THE ORANGERY") or not all.contains("Water the tests"))):
			return "%s says %s" % [theme, words]
		r.free()
	return ""

func test_session_is_renamed() -> String:
	for theme: String in ["archive", "great_hall", "foundry", "signals_room"]:
		var r := await _build(theme, 3)
		await r.restyle({"brightness": 1.2})
		await r.apply_session(_session(3, {"label": "Second Life", "accent": "#FF0000", "workspaces": [{"n": 1, "name": "forge"}]}))
		await _wait(0.8)
		if r.accent != Color("#FF0000"):
			return "%s: the colour is %s" % [theme, r.accent]
		if r._bay_signs.size() != r.layout.bays.filter(func(b: Dictionary) -> bool: return b["n"] == 1).size():
			return "%s: %d bay signs" % [theme, r._bay_signs.size()]
		if r.find_children("NameSign*", "", false, false).filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).size() > 1:
			return "%s: two names" % theme
		if theme != "great_hall":
			var found := false
			for n in r.find_children("*", "Node3D", true, false):
				var text: String = (n as Label3D).text if n is Label3D else ((n as MeshInstance3D).mesh as TextMesh).text if n is MeshInstance3D and (n as MeshInstance3D).mesh is TextMesh else ""
				found = found or text == "SECOND LIFE"
			if not found:
				return theme + " does not show the new name"
		r.free()
	return ""

func test_night_when_all_sleep() -> String:
	var r := await _build("archive", 3)
	var lamps := func() -> float:
		var sum := 0.0
		for l: Light3D in r.dressing.find_children("*", "Light3D", true, false):
			sum += l.light_energy
		return sum
	var cones := func() -> float:
		var sum := 0.0
		for mi: MeshInstance3D in r.dressing.find_children("*", "MeshInstance3D", true, false):
			var m := mi.material_override as ShaderMaterial
			if m and m.shader.resource_path.ends_with("/cone.gdshader"):
				sum += float(m.get_shader_parameter("strength"))
		return sum
	await get_tree().process_frame
	var day: float = lamps.call()
	var beams: float = cones.call()
	var calm := r.mood()
	var heard := {"n": 0}
	r.mood_changed.connect(func(_s: float) -> void: heard["n"] += 1)
	for w: Dictionary in r.session["windows"]:
		w["agent"]["state"] = "idle"
	await _wait(Room.FALL_ASLEEP + 1.6)
	if r.air.night < 1.0 or lamps.call() > day * 0.3 or float(r.mood()["exposure"]) >= float(calm["exposure"]) or heard["n"] != 1:
		return "no night: %.2f, lamps %.1f of %.1f, told %d times" % [r.air.night, lamps.call(), day, heard["n"]]
	if beams <= 0.0 or cones.call() > beams * 0.3:
		return "the light under the lamps stays: %.2f of %.2f" % [cones.call(), beams]
	r.session["windows"][1]["agent"]["state"] = "needs_input"
	await _wait(Room.WAKE_UP + 1.6)
	if r.air.night > 0.0 or absf(lamps.call() - day) > day * 0.35:
		return "it stays dark: %.2f, lamps %.1f of %.1f" % [r.air.night, lamps.call(), day]
	if not is_equal_approx(cones.call(), beams):
		return "the light under the lamps does not come back: %.2f of %.2f" % [cones.call(), beams]
	r.free()
	return ""

## Lamps that shine for somebody who walks through the largest room. Each has its price on every pixel that it reaches.
func test_the_lamps_of_a_full_room() -> String:
	Settings.quality = 1
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	for theme: String in ["great_hall", "signals_room"]:
		var r := await _build(theme, 20)
		for z in range(1, 15, 2):
			cam.global_position = r.to_global(Vector3(0.4, 1.65, -z))
			for i in 4:
				await get_tree().process_frame
			var lit := 0
			var shadows := 0
			for l: Light3D in r.find_children("*", "Light3D", true, false):
				if l.is_visible_in_tree() and l.light_energy > 0.0 and (not l.distance_fade_enabled or l.global_position.distance_to(cam.global_position) < l.distance_fade_begin + l.distance_fade_length):
					lit += 1
					shadows += 1 if l.shadow_enabled else 0
			if lit > 36 or shadows > 3:
				return "%s, %d m in: %d lamps, %d with shadows" % [theme, z, lit, shadows]
		r.free()
	cam.free()
	return ""

func test_twenty_and_no_more() -> String:
	var r := await _build("archive", 23)
	if r.stations().size() != 20 or r.can_grow() or r.layout.left_over.size() != 3:
		return "%d desks, %d wait, can grow: %s" % [r.stations().size(), r.layout.left_over.size(), r.can_grow()]
	if r.add_window({"id": "late", "title": "late", "workspace": 1, "kind": "agent"}) != null or r.layout.left_over.size() != 4:
		return "there is no 21st desk"
	r.add_window({"id": "late", "title": "late", "workspace": 1, "kind": "agent"})
	if r.layout.left_over.size() != 4:
		return "the same window waits twice"
	r.remove_window(r.stations()[0].window_id)
	if r.stations().size() != 20 or r.layout.left_over.size() != 3:
		return "nobody took the free desk"
	r.free()
	return ""
