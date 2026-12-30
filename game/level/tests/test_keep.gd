extends Node3D
## The keep as a place: it is built for any number of sessions, one can walk it, ride its lift, and it follows the daemon.
## Rooms are the stubs; a body with the size and the step of the player does the walking.

class Walker extends CharacterBody3D:
	func _init() -> void:
		collision_layer = 2
		collision_mask = 1 | 4
		floor_max_angle = deg_to_rad(47.0)
		floor_snap_length = 0.4
		var c := CollisionShape3D.new()
		var s := CapsuleShape3D.new()
		s.radius = 0.32
		s.height = 1.8
		c.shape = s
		c.position.y = 0.9
		add_child(c)

	## Goes towards a place on the floor for at most `seconds`. True when it got there.
	func go(to: Vector3, seconds := 8.0) -> bool:
		var t := 0.0
		while t < seconds:
			var d := to - global_position
			d.y = 0.0
			if d.length() < 0.35:
				return true
			var v := d.normalized() * 4.5
			velocity = Vector3(v.x, velocity.y - 18.0 / 60.0 if not is_on_floor() else -0.5, v.z)
			move_and_slide()
			await get_tree().physics_frame
			t += 1.0 / 60.0
		return false

	func stand(frames: int) -> void:
		for i in frames:
			velocity = Vector3(0, velocity.y - 18.0 / 60.0 if not is_on_floor() else -0.5, 0)
			move_and_slide()
			await get_tree().physics_frame

var _keep: Level

## The clock runs four times as fast, with steps of the same length.
func _init() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.max_physics_steps_per_frame = 32
	Engine.time_scale = 4.0

func _exit_tree() -> void:
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	Engine.time_scale = 1.0

func _world(count: int, spaces := 1) -> Dictionary:
	var list := []
	for i in count:
		list.append(_session(i, "space%d" % (i % spaces)))
	return {"type": "world", "rev": 1, "sessions": list}

func _session(i: int, space := "space0") -> Dictionary:
	var id := "t%d" % i
	return {"id": id, "name": "name-%d" % i, "label": "Name %d" % i, "space": space, "host": "", "accent": "#ffaa55", "rank": i, "windows": [{"id": id + "-w0", "session": id, "title": "sh", "kind": "agent", "agent": {"name": "a", "state": "working"}}]}

func _build(count: int, spaces := 1) -> Level:
	Store.apply_world(_world(count, spaces))
	var level := Level.new()
	add_child(level)
	await level.build()
	for i in 3:
		await get_tree().physics_frame
	return level

## One keep of twelve sessions for all tests that only walk about in it.
func _common() -> Level:
	if _keep == null:
		_keep = await _build(12)
	return _keep

## Only one level at a time: they share the store.
func _alone(count: int, spaces := 1) -> Level:
	if _keep:
		await _drop(_keep)
		_keep = null
	return await _build(count, spaces)

func _drop(level: Level) -> void:
	level.queue_free()
	await get_tree().process_frame
	await get_tree().physics_frame

func _walker(at: Vector3) -> Walker:
	var w := Walker.new()
	add_child(w)
	w.global_position = at
	return w

## On a busy machine many steps of the physics fall into one frame, and what is built gets its time by the frame.
func _until(what: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var steps := 0
	while steps < int(seconds * 60.0) or Time.get_ticks_msec() < end:
		if what.call():
			return true
		await get_tree().physics_frame
		steps += 1
	return false

func test_every_place_is_seen_once_while_loading() -> String:
	var level: Level = await _alone(3)
	var stages: Array[float] = []
	var note := func(_s: String, f: float, _d: String) -> void: stages.append(f)
	Bus.build_progress.connect(note)
	await level.warm_up()
	Bus.build_progress.disconnect(note)
	for thing: GeometryInstance3D in level.find_children("*", "GeometryInstance3D", true, false):
		if thing.layers == Level.LATER:
			return "%s was forgotten" % level.get_path_to(thing)
	for i in range(1, stages.size()):
		if stages[i] < stages[i - 1]:
			return "progress goes back: %s" % [stages]
	return "" if stages.size() > 10 and stages[-1] == 1.0 else "progress was %s" % [stages]

## A weak machine draws slowly anyway, and a slow shader compiler makes every new thing dear. Neither may make the other look guilty.
func test_new_things_come_as_fast_as_the_machine_can() -> String:
	for c: Array in [[650.0, 1.0, 0.5, 40, 3000.0], [16.0, 30.0, 0.0, 600, 420.0], [16.0, 0.2, 0.0, 14, 200.0], [200.0, 20.0, 0.3, 400, 1000.0]]:   # ms of a picture, of a new thing, of each that is there; pictures and ms at most
		var pacer := Pacer.new()
		var shown := 0
		var fresh := 0
		var pictures := 0
		var longest := 0.0
		while shown + fresh < 1000 and pictures < 5000:
			var took: float = c[0] + fresh * c[1] + shown * c[2]
			longest = maxf(longest, took)
			shown += fresh
			fresh = mini(pacer.next(took), 1000 - shown)
			pictures += 1
		if pictures > c[3] or longest > c[4]:
			return "%s: %d pictures, the longest took %d ms" % [c, pictures, longest]
	return ""

func test_who_loads_slowly_sees_the_rooms_later() -> String:
	var level: Level = await _alone(3)
	await level.warm_up(0.0)
	if level._cold.size() != 3:
		return "%d of 3 rooms wait" % level._cold.size()
	level._show_rooms(level.room("t2"), "t2", true, false)
	if level._cold.has("t2") or level._cold.size() != 2:
		return "a room that is entered still waits: %s" % [level._cold.keys()]
	var state := {"lit": false}
	var light := func() -> void:
		await level._light(level.room("t1"))
		state["lit"] = true
	light.call()
	return "" if await _until(func() -> bool: return state["lit"], 10.0) else "the lights never came on"

## Tab leads into the middle of a room, and there its walls must not wait until one looks at this middle.
func test_walls_are_in_sight_from_the_middle_of_a_room() -> String:
	var level: Level = await _alone(1)
	var room := level.room("t0")
	var walls := room.find_child("Walls*", true, false) as GeometryInstance3D
	if walls == null:
		return "the room has no walls"
	var middle := walls.global_transform * walls.get_aabb().get_center()
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var wrong := ""
	for way: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		cam.look_at_from_position(middle + way * 0.5, middle + way * 5.0)
		if not Level._in_sight(cam, walls):
			wrong = "no walls when looking to %s" % way
	cam.look_at_from_position(middle + Vector3.UP * 30.0, middle + Vector3.UP * 60.0, Vector3.RIGHT)
	if Level._in_sight(cam, walls):
		wrong = "walls behind the eye are in sight"
	cam.queue_free()
	return wrong

## The bridge says what changes while the pictures are warmed up, too.
func test_a_session_that_comes_while_loading_gets_its_room() -> String:
	var level: Level = await _alone(3)
	var warm := func() -> void: await level.warm_up()
	warm.call()
	await get_tree().process_frame
	Store.apply_world(_world(4))
	var came := await _until(func() -> bool: return level.room("t3") != null, 25.0)
	return "" if came else "no room for the fourth"

## From below one sees the walls of the next storeys over the edge of their floors, but not what stands far behind it.
func test_the_edge_of_a_floor_hides_what_is_behind_it() -> String:
	for c: Array in [[Vector3(4.2, -5.8, 4.6), 0, 14.0, 6.6, true], [Vector3(4.2, -5.8, 4.6), 2, 14.0, 6.6, false], [Vector3(4.2, -5.8, -4.6), 2, 14.0, 6.6, true], [Vector3(0, -5.3, 7.0), 2, 12.4, 3.9, false],
		[Vector3(0, -5.3, 11.0), 2, 14.0, 6.6, false], [Vector3(0, -19.3, 7.0), 0, 14.0, 6.6, false], [Vector3(0, 1.7, 11.0), 0, 14.0, 6.6, true], [Vector3(-11.0, -5.3, 0), 1, 14.0, 6.6, true]]:
		if KeepFloor.over_edge(c[0], c[1], c[2], c[3]) != c[4]:
			return "from %s side %d: %s" % [c[0], c[1], not c[4]]
	return ""

func test_every_session_has_a_room() -> String:
	for c: Array in [[0, 1, 2], [1, 1, 2], [6, 1, 2], [9, 1, 2], [30, 4, 5]]:
		var stages: Array[float] = []
		var note := func(_s: String, f: float, _d: String) -> void: stages.append(f)
		Bus.build_progress.connect(note)
		var level: Level = await _alone(c[0], c[1])
		Bus.build_progress.disconnect(note)
		var wrong := ""
		if level.rooms().size() != c[0]:
			wrong = "%d rooms for %d sessions" % [level.rooms().size(), c[0]]
		elif level.floors.size() < c[2]:
			wrong = "%d floors for %d sessions" % [level.floors.size(), c[0]]
		elif stages[-1] != Level.PART_BUILT or stages.size() < 8:
			wrong = "progress was %s" % [stages]
		for i in range(1, stages.size()):
			if stages[i] < stages[i - 1]:
				wrong = "progress goes back: %s" % [stages]
		var seen := {}
		for r: Room in level.rooms():
			var key := str((r.global_position * 10.0).round())
			if seen.has(key):
				wrong = "two rooms at " + key
			seen[key] = true
			if level.room_at(r.global_transform * Vector3(0, 1, -10)) != r:
				wrong = "room_at misses " + str(r.session["id"])
			var d := level.door_transform(r.session["id"])
			if absf(d.origin.distance_to(r.global_position) - 2.7) > 0.1:
				wrong = "door of %s is off" % r.session["id"]
		await _drop(level)
		if wrong != "":
			return wrong
	return ""

func test_walk_in_from_the_square() -> String:
	var level: Level = await _common()
	var w := _walker(level.spawn_transform().origin)
	var wrong := ""
	for p: Vector3 in [Vector3(0, 0, 50), Vector3(0, 0, 36), Vector3(0, 0, 24.4), Vector3(0, 0, 12.0), Vector3(5.6, 0, 10.8), Vector3(5.7, 0, 0)]:
		if not await w.go(p, 14.0):
			wrong = "stuck at %s on the way to %s" % [w.global_position, p]
			break
	if wrong == "" and absf(w.global_position.y) > 0.1:
		wrong = "ends at height %.2f" % w.global_position.y
	w.queue_free()
	return wrong

func test_door_opens_for_a_body_and_closes_behind_it() -> String:
	var level: Level = await _common()
	var id := "t0"
	var p := level.portal(id)
	# The stub has no floor of its own.
	var ground := StaticBody3D.new()
	KeepParts.collide_box(ground, Vector3(0, -0.1, -10), Vector3(13, 0.2, 20))
	level.room(id).add_child(ground)
	var entered: Array[String] = []
	var note := func(s: String) -> void: entered.append(s)
	Bus.room_entered.connect(note)
	var w := _walker(level.door_transform(id).origin)
	level.viewer = w
	var wrong := ""
	if not await _until(func() -> bool: return p.open_amount >= 1.0, 6.0):
		wrong = "the door stays shut"
	elif not await w.go(p.global_transform * Vector3(0, 0, -6), 6.0):
		wrong = "cannot walk through the door, at %s" % (p.global_transform.affine_inverse() * w.global_position)
	elif not await _until(func() -> bool: return p.open_amount <= 0.0, 8.0):
		wrong = "the door does not close"
	elif not await _until(func() -> bool: return entered == [id], 3.0):
		wrong = "room_entered gave %s" % [entered]
	elif not level.room(id).is_visible_in_tree():
		wrong = "the room that one stands in is hidden"
	Bus.room_entered.disconnect(note)
	level.viewer = null
	w.queue_free()
	return wrong

## Once the door is shut the hall is not drawn, so the room has to show a door of its own, whichever way one came in. When it
## opens, the hall is there with the first gap.
func test_who_is_in_a_room_sees_its_door() -> String:
	var level: Level = await _alone(2)
	var eye := Node3D.new()
	add_child(eye)
	level.viewer = eye
	var wrong := ""
	for id: String in ["t0", "t1"]:
		var p := level.portal(id)
		var r := level.room(id)
		# Not through the door: the lift, the directory and the cameras of a film put one straight into the room.
		eye.global_position = r.global_transform * Vector3(0, 1.6, -6)
		await _until(func() -> bool: return r.visible and p.open_amount <= 0.0 and not level.floors[0].visible, 6.0)
		if level.floors[0].visible or not _is_shut(r):
			wrong = "a hole in place of the door of %s" % id
		var seen := {"open": 0, "blind": 0}
		var look := func(amount: float) -> void:
			if amount > 0.0:
				seen["open"] += 1
		p.moved.connect(look)
		p.held_open = true
		p._wake()
		for i in 400:
			await get_tree().process_frame
			if p.open_amount > 0.0 and not level.floors[0].is_visible_in_tree():
				seen["blind"] += 1
			if p.open_amount > 0.3 and _is_shut(r):
				wrong = "the door of %s opens only outside" % id
			if p.open_amount >= 1.0:
				break
		p.moved.disconnect(look)
		if seen["open"] == 0 or seen["blind"] > 0:
			wrong = "%s opened in %d steps, and for %d pictures there was no hall behind it" % [id, seen["open"], seen["blind"]]
		# Another theme while one is in it: a new door, as far open as the old one.
		await r.restyle({"theme": "foundry" if r.theme != "foundry" else "archive"})
		if _is_shut(r):
			wrong = "the new door of %s stands in the open doorway" % id
		p.held_open = false
		p._wake()
		if not await _until(func() -> bool: return p.open_amount <= 0.0 and _is_shut(r), 12.0):
			wrong = "the new door of %s does not shut" % id
	level.viewer = null
	eye.queue_free()
	await _drop(level)
	return wrong

func _is_shut(r: Room) -> bool:
	var all := AABB()
	for mi: MeshInstance3D in r.shell.door.find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree() and str(mi.get_parent().name).begins_with("Leaf"):
			var box := r.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			all = box if not all.has_surface() else all.merge(box)
	return all.encloses(AABB(Vector3(-1.2, 0.02, -0.02), Vector3(2.4, 2.98, 0.04))) and absf(all.get_center().x) < 0.1 and all.size.x < 2.6

func test_lift_carries_a_body_up_and_down() -> String:
	var level: Level = await _common()
	var w := _walker(Vector3(-9.6, 0.1, 0))
	var wrong := ""
	await w.stand(40)
	if not await w.go(Vector3(KeepLift.X, 0, 0), 5.0):
		wrong = "cannot step on the platform, at %s" % w.global_position
	for i: int in [1, 0]:
		if wrong != "":
			break
		level.lift.go_to(i)
		for f in 60 * 12:
			await w.stand(1)
			if level.lift.storey == i and not level.lift.moving:
				break
		await w.stand(50)
		if absf(w.global_position.y - i * 7.0) > 0.12 or absf(w.global_position.x - KeepLift.X) > 0.4:
			wrong = "at stop %d the body is at %s" % [i, w.global_position]
	if wrong == "" and not await w.go(Vector3(-10.5, 0, 0), 5.0):
		wrong = "cannot step off, at %s" % w.global_position
	w.queue_free()
	return wrong

func test_stairs_go_up_and_down() -> String:
	var level: Level = await _common()
	var wrong := ""
	for corner: Vector3 in [Vector3(11.45, 0, -11.45), Vector3(-11.45, 0, 11.45)]:
		var out := -corner.normalized()
		var w := _walker(corner + out * 3.4 + Vector3(0, 0.1, 0))
		await w.stand(10)
		if not await w.go(corner + out * 1.35, 5.0):
			wrong = "cannot enter the turret, at %s" % w.global_position
		# Round the newel until the next storey is under the feet.
		var a := 0.0
		var step := 0
		while wrong == "" and w.global_position.y < 6.95 and step < 90:
			step += 1
			a += TAU / 24.0
			var d := out.rotated(Vector3.UP, a) * 1.2
			if not await w.go(corner + d, 2.0):
				wrong = "stuck on the stairs at %s" % w.global_position
		if wrong == "" and w.global_position.y < 6.9:
			wrong = "the stairs end at %s" % w.global_position
		if wrong == "" and not await w.go(corner + out * 3.6, 6.0):
			wrong = "cannot leave the turret upstairs, at %s" % w.global_position
		if wrong == "" and absf(w.global_position.y - 7.0) > 0.15:
			wrong = "leaves the turret at height %.2f" % w.global_position.y
		w.queue_free()
		if wrong != "":
			break
	return wrong

func test_paths_lead_to_every_door_and_up_the_stairs() -> String:
	var level: Level = await _common()
	await get_tree().create_timer(0.5).timeout
	var map := level.get_world_3d().navigation_map
	NavigationServer3D.map_force_update(map)
	var wrong := ""
	for r: Room in level.rooms():
		var id: String = r.session["id"]
		var at := level.floor_of(id)
		var to := level.door_transform(id).origin
		var from := Vector3(0.4, at * 7.0 + 0.1, 11.0)
		var path := NavigationServer3D.map_get_path(map, from, to, true)
		if path.is_empty() or path[-1].distance_to(to) > 0.6:
			wrong = "no path on floor %d to %s: ends at %s, wants %s" % [at, id, path[-1] if path else "nowhere", to]
	# From the castle door to the gallery upstairs, by the stairs.
	var up := NavigationServer3D.map_get_path(map, Vector3(0, 0.1, 29.0), Vector3(0.4, 7.1, 11.0), true)
	if wrong == "" and (up.is_empty() or up[-1].distance_to(Vector3(0.4, 7.0, 11.0)) > 0.6):
		wrong = "no path up the stairs: ends at %s" % (up[-1] if up else "nowhere")
	return wrong

func test_sessions_come_and_go() -> String:
	var level: Level = await _alone(9)
	var sealed: Array[String] = []
	level.room_sealed.connect(func(id: String) -> void: sealed.append(id))
	var wrong := ""
	Store.apply_world(_with(range(1, 10)))
	if not await _until(func() -> bool: return level.room("t9") != null and level.room("t0") == null and sealed == ["t0"], 25.0):
		wrong = "after a change: t9 %s, t0 %s, sealed %s" % [level.room("t9"), level.room("t0"), sealed]
	elif not await _until(func() -> bool: return level.portal("t9").mode == RoomPortal.Mode.LIVE, 15.0):
		wrong = "the new door is not live"
	else:
		# More than the floors hold: the keep grows.
		var storeys := level.floors.size()
		Store.apply_world(_with(range(1, 24)))
		if not await _until(func() -> bool: return level.rooms().size() == 23, 60.0):
			wrong = "%d of 23 rooms" % level.rooms().size()
		elif level.floors.size() <= storeys:
			wrong = "no new floor"
		elif level.floors.size() != level.plan.storeys.size() or level.find_children("*", "KeepFloor", false, false).size() != level.floors.size():
			wrong = "%d floors, %d were needed" % [level.floors.size(), level.plan.storeys.size()]
	await get_tree().create_timer(1.0).timeout
	await _drop(level)
	return wrong

## One window more than the room has desks for: the level builds the room anew, behind the closed door.
func test_a_full_room_is_rebuilt() -> String:
	var level: Level = await _alone(3)
	var place := level.room("t1").global_transform
	var world := _world(3)
	for i in 14:
		world["sessions"][1]["windows"].append({"id": "more%d" % i, "session": "t1", "title": "more", "workspace": 1})
	Store.apply_world(world)
	var wrong := ""
	if not await _until(func() -> bool: return level.station("more13") != null, 25.0):
		wrong = "no desk for the last window"
	elif not await _until(func() -> bool: return level.portal("t1").mode == RoomPortal.Mode.LIVE, 15.0):
		wrong = "the door stayed shut"
	elif level.room("t1").global_transform != place:
		wrong = "the new room stands somewhere else"
	await get_tree().create_timer(1.0).timeout
	await _drop(level)
	return wrong

func _with(ids: Array) -> Dictionary:
	return {"type": "world", "rev": 2, "sessions": ids.map(func(i: int) -> Dictionary: return _session(i))}

## The largest room has twenty desks. What comes after that waits on a board, and the room is left alone.
func test_the_largest_room_is_not_rebuilt_again_and_again() -> String:
	var level: Level = await _alone(2)
	var built := {"n": 0}
	level.room_rebuilt.connect(func(_id: String) -> void: built["n"] += 1)
	var world := _world(2)
	for i in range(1, 23):
		world["sessions"][0]["windows"].append({"id": "t0-w%d" % i, "session": "t0", "title": "sh", "kind": "shell"})
	Store.apply_world(world)
	await _until(func() -> bool: return built["n"] > 0, 60.0)
	await _until(func() -> bool: return built["n"] > 1, 3.0)
	var r := level.room("t0")
	var wrong := ""
	if built["n"] != 1 or r.stations().size() != RoomLayout.MOST or r.layout.left_over.size() != 3:
		wrong = "built %d times, %d desks, %d wait" % [built["n"], r.stations().size(), r.layout.left_over.size()]
	await _drop(level)
	return wrong

## The ¼ in the well turns, and people stand all round it.
func test_nobody_sees_the_numeral_as_mirror_writing() -> String:
	var core: CoreShaft = (await _common()).core
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var out := ""
	for from: Vector3 in [Vector3(0, 2, 12), Vector3(9, 8, 9), Vector3(-11, 1, 0), Vector3(3, 14, -8)]:
		cam.global_position = core.global_position + from
		for i in 24:
			core._turn.rotation.y = TAU * i / 24.0 + 0.01
			core._face_the_eye()
			if core._numeral.global_basis.z.dot(cam.global_position - core._numeral.global_position) < 0.0:
				out = "from %s it is seen from behind" % from
	cam.free()
	return out

## Who gives a room a name, a colour or another theme sees it from the corridor as well.
func test_a_look_shows_outside() -> String:
	var level: Level = await _alone(3)
	var id := "t1"
	var p := level.portal(id)
	var theme := level.room(id).own_theme
	var other := "foundry" if theme != "foundry" else "archive"
	Store.apply_look(id, {"theme": other, "accent": "#46E3B7", "name": "Lab of Last Resort", "motto": "Try turning it off"}, "person")
	var wrong := ""
	if p.accent != Color("#46E3B7") or p.theme != other:
		wrong = "the door has %s and %s" % [p.accent, p.theme]
	var words := PackedStringArray()
	for m: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
		if m.mesh is TextMesh and not m.is_queued_for_deletion():
			words.append((m.mesh as TextMesh).text)
		words.append_array(m.get_meta(&"words", PackedStringArray()))
	for part: String in ["Last Resort", "Name 1", "Try turning it off"]:
		if not "\n".join(words).to_lower().contains(part.to_lower()):
			wrong = "the door says %s" % [words]
	Store.apply_look(id, {}, "person")
	if p.accent != Color("#ffaa55") or p.theme != theme:
		wrong = "an empty look left %s and %s" % [p.accent, p.theme]
	await _drop(level)
	return wrong

func test_nobody_falls_out_of_the_square() -> String:
	var level: Level = await _common()
	var wrong := ""
	var w := _walker(Vector3(0, 0.1, 66))
	for i in 9:
		var a := TAU * i / 9.0 + 0.13
		w.global_position = Vector3(sin(a) * 6.0, 0.1, 66 + cos(a) * 6.0)
		await w.go(Vector3(sin(a) * 30.0, 0, 66 + cos(a) * 30.0), 2.0)
		if w.global_position.y < -0.3 or Vector2(w.global_position.x, w.global_position.z - 66.0).length() > 23.0:
			wrong = "out at %s" % w.global_position
	w.queue_free()
	return wrong
