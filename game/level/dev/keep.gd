extends Node3D
## The whole keep, from the fixture or from made-up sessions (--sessions=30), with an empty shell for every room
## unless the rooms module is there. Pictures of every place: see shots().

var level := Level.new()
var _done := false

func _ready() -> void:
	# While it builds nothing needs drawing.
	get_viewport().disable_3d = true
	var count := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sessions="):
			count = int(a.get_slice("=", 1))
		if a.begins_with("--quality="):
			Settings.quality = int(a.get_slice("=", 1))
	if count > 0:
		Store.apply_world(made_up(count))
	else:
		Net.start_fixture("res://dev/fixtures/keep.json")
	add_child(level)

	await level.build()

	for r: Room in level.rooms():
		if r.dressing == null and r.get_child_count() <= (r.session["windows"] as Array).size():
			r.add_child(shell(r.accent))
	get_viewport().disable_3d = false
	_done = true

func ready_for_shot() -> bool:
	return _done

static func made_up(count: int) -> Dictionary:
	var list := []
	var names: Array[String] = ["castle-api", "frontend", "docs", "infra", "research", "dotfiles", "billing", "mobile", "search", "ingest", "auth", "notebooks"]
	var states: Array[String] = ["working", "idle", "needs_input", "errored", "done", "working"]
	for i in count:
		var id := "s%d" % i
		var n := names[i % names.size()] + ("" if i < names.size() else "-%d" % int(float(i) / names.size()))
		var windows := []
		for w in 1 + i % 4:
			windows.append({"id": "%s-w%d" % [id, w], "session": id, "title": "shell", "workspace": 1, "kind": "agent", "agent": {"name": "a%d" % w, "state": states[(i + w) % states.size()]}})
		list.append({"id": id, "name": n, "label": n.capitalize(), "space": ["payments", "platform", ""][mini(int(i / 12.0), 2)], "host": "", "accent": "#" + Color.from_hsv(fposmod(i * 0.381, 1.0), 0.6, 1.0).to_html(false), "rank": i, "windows": windows})
	return {"type": "world", "rev": 1, "sessions": list}

## A bare room of the right size, for tests of the door.
static func shell(accent: Color) -> Node3D:
	var k := MeshKit.new()
	var wall := LevelMats.wall()
	KeepParts.floor_rect(k, LevelMats.paving(), Rect2(-6.4, -19.8, 12.8, 19.8))
	k.block(wall, Vector3(-6.5, 0, -20), Vector3(6.5, 5.4, -19.7), 0.0)
	for s: float in [-1.0, 1.0]:
		k.block(wall, Vector3(s * 6.2, 0, -20), Vector3(s * 6.5, 5.4, 0), 0.0)
		k.block(wall, Vector3(s * 1.2, 0, -0.3), Vector3(s * 6.5, 5.4, 0), 0.0)
	k.block(wall, Vector3(-1.2, 3.0, -0.3), Vector3(1.2, 5.4, 0), 0.0)
	k.block(LevelMats.planks(), Vector3(-6.5, 5.4, -20), Vector3(6.5, 5.6, 0), 0.0)
	var n := k.instance("Shell")
	for z: float in [-5.0, -13.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(0, 3.6, z)
		l.light_color = accent.lerp(Color("#FFC080"), 0.5)
		l.light_energy = 3.0
		l.omni_range = 9.0
		n.add_child(l)
	return n

func _gate(amount: float) -> Callable:
	return func() -> void:
		gatehouse_still(amount)

func gatehouse_still(amount: float) -> void:
	level.gatehouse.set_open(amount)

func _first(storey: int) -> RoomPortal:
	for p: RoomPortal in level.floors[storey].portals.values():
		if p.session_id != "":
			return p
	return null

func shots() -> Array[Dictionary]:
	var ceremony := {"name": "ceremony", "fov": 80.0, "wait": 1}
	ceremony["do"] = _ceremony.bind(ceremony)
	var top := level.floors.size() - 1
	var ty := top * 7.0
	return [ceremony,
		{"name": "spawn", "from": Vector3(0, 1.7, 68), "look": Vector3(0, 6.5, 34), "fov": 78.0, "do": _gate(0.0)},
		{"name": "facade", "from": Vector3(-1.6, 1.7, 49), "look": Vector3(0.8, 9.0, 34), "fov": 88.0},
		{"name": "square", "from": Vector3(-6, 1.8, 61), "look": Vector3(7, 1.6, 70), "fov": 78.0},
		{"name": "gate", "from": Vector3(0.6, 1.7, 39.5), "look": Vector3(0, 3.0, 14), "fov": 78.0, "do": _gate(1.0)},
		{"name": "hall", "from": Vector3(0.8, 1.7, 29.0), "look": Vector3(-0.4, 2.7, 0), "fov": 78.0},
		{"name": "wow", "from": Vector3(1.2, 1.7, 13.2), "look": Vector3(-0.2, 5.2, 0), "fov": 86.0, "do": _gate(0.0)},
		{"name": "core", "from": Vector3(5.6, 1.7, 6.6), "look": Vector3(-0.6, 5.4, -0.6), "fov": 90.0},
		{"name": "up", "from": Vector3(4.2, 1.2, 4.6), "look": Vector3(-0.3, 16.0, -0.2), "fov": 95.0},
		{"name": "down", "from": Vector3(7.7, ty + 1.75, 5.2), "look": Vector3(-1.5, 2.0, -2.0), "fov": 88.0},
		{"name": "gallery", "from": Vector3(-9.8, 8.7, 10.6), "look": Vector3(-11.2, 9.2, -13), "fov": 82.0},
		{"name": "corner", "from": Vector3(3.9, 8.7, -10.6), "look": Vector3(12.5, 9.4, -11.6), "fov": 84.0},
		{"name": "portal", "from": _front(_first(1), 3.9, 1.2), "look": _front(_first(1), 0, 0) + Vector3(0, 0.75, 0), "fov": 74.0, "wait": 40},
		{"name": "portal_shut", "from": _front(_first(0), 4.6, -1.7), "look": _front(_first(0), 0.4, 0) + Vector3(0, 0.75, 0), "fov": 74.0},
		{"name": "free", "from": Vector3(9.2, 8.7, -5.6), "look": Vector3(14, 9.3, -7.2), "fov": 80.0},
		{"name": "free2", "from": Vector3(5.6, 8.7, 9.3), "look": Vector3(7.4, 9.2, 14), "fov": 80.0},
		{"name": "directory", "from": Vector3(-9.6, 8.7, 1.4), "look": Vector3(-13.4, 9.6, -0.5), "fov": 80.0},
		{"name": "lift", "from": Vector3(-7.4, 8.1, 0.9), "look": Vector3(-2.0, 7.4, -1.6), "fov": 90.0, "do": _ride},
		{"name": "stairs", "from": _on_stair(8.0, 1.75), "look": _on_stair(14.5, 1.0), "fov": 96.0},
		{"name": "turret", "from": Vector3(6.6, 1.7, -11.6), "look": Vector3(11.2, 2.5, -10.9), "fov": 84.0},
		{"name": "doorway", "from": _front(_first(0), 3.3, 0.5), "look": _front(_first(0), -8.0, 0.0), "fov": 78.0, "wait": 45},
		{"name": "open_far", "from": _front(_first(0), 21.0, 0.0), "look": _front(_first(0), 0.0, 0.0), "fov": 50.0, "do": _open_all, "wait": 40},
		{"name": "open_near", "from": _front(_first(0), 13.0, 0.0), "look": _front(_first(0), 0.0, 0.0), "fov": 50.0, "do": _open_all, "wait": 40},
		{"name": "back", "from": _front(_first(0), -12.4, 1.0), "look": _front(_first(0), 0.0, 0.0), "fov": 78.0, "do": _open_all, "wait": 40},
		{"name": "room_out", "from": _front(_first(0), -2.4, 0.4), "look": _front(_first(0), 9.0, -1.0), "fov": 82.0, "wait": 10},
	]

func _open_all() -> void:
	for p: RoomPortal in level.floors[0].portals.values():
		p.held_open = p.session_id != ""
		p.set_process(true)

## Above a step of the turret in the north-east, on the ground floor.
func _on_stair(step: float, above: float) -> Vector3:
	var a := StairTurret.angle_of(step) - PI * 0.25
	return Vector3(KeepParts.TURRET + sin(a) * 1.35, step * 0.2 + above, -KeepParts.TURRET + cos(a) * 1.35)

func _front(p: RoomPortal, away: float, side: float) -> Vector3:
	return p.global_transform * Vector3(side, 1.7, away)

## A session that starts while one looks: the arch in the moment when its shutter goes up.
func _ceremony(shot: Dictionary) -> void:
	get_viewport().disable_3d = true
	var world: Dictionary = Store.world.duplicate(true)
	world["sessions"].append(made_up(3)["sessions"][2].merged({"id": "new", "name": "night-shift", "label": "Night Shift", "space": ""}, true))
	Store.apply_world(world)
	var id: String = await level.room_opened
	var p := level.portal(id)
	shot["from"] = _front(p, 4.6, 1.5)
	shot["look"] = _front(p, 0.0, -0.1) + Vector3(0, 0.5, 0)
	for i in 70:
		await get_tree().process_frame
	get_viewport().disable_3d = false

## Halfway between the ground and floor 1.
func _ride() -> void:
	get_viewport().disable_3d = true
	level.lift.jump_to(0)
	level.lift.go_to(1)
	while level.lift.height() < 6.1:
		await get_tree().physics_frame
	level.lift.set_physics_process(false)
	get_viewport().disable_3d = false
