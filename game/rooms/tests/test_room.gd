extends Node
## Builds real rooms and walks their navigation meshes.

const MINE := ["great_hall", "archive", "observatory", "alchemy_lab", "no_such_theme"]

func _session(n: int) -> Dictionary:
	var windows: Array = []
	for i in n:
		windows.append({"id": "w%d" % i, "title": "pane %d" % i, "workspace": 1 + i % 2, "kind": "agent"})
	return {"id": "s", "name": "test", "label": "Test", "accent": "#4FC3F7", "dir": "~/x", "workspaces": [{"n": 1, "name": "build"}, {"n": 2, "name": "ship"}], "windows": windows}

func _build(theme: String, n: int) -> Room:
	var r := RoomFactory.create(_session(n), theme)
	add_child(r)
	await r.build()
	return r

## Regions join the map on a worker thread, so a few frames are not enough on a busy machine.
func _settle() -> void:
	var map := get_viewport().find_world_3d().navigation_map
	var before := NavigationServer3D.map_get_iteration_id(map)
	for i in 200:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(map) > before + 1:
			break
	await get_tree().physics_frame

func test_stations_can_be_reached() -> String:
	for theme: String in MINE:
		for n: int in [1, 14]:
			var r := await _build(theme, n)
			await _settle()
			var map := r.get_world_3d().navigation_map
			for ws: Workstation in r.stations():
				var goal := ws.global_position + ws.global_basis * Vector3(0, 0, 1.45)
				var path := NavigationServer3D.map_get_path(map, r.to_global(Vector3(0, 0, -0.4)), goal, true)
				if path.is_empty() or (path[path.size() - 1] * Vector3(1, 0, 1)).distance_to(goal * Vector3(1, 0, 1)) > 0.45:
					return "%s with %d: no way to %s, path ends at %s" % [theme, n, goal, path[path.size() - 1] if path.size() else "nowhere"]
			for spot: Dictionary in r.idle_spots():
				var at := r.to_global((spot["transform"] as Transform3D).origin)
				var end := NavigationServer3D.map_get_closest_point(map, at)
				if (end * Vector3(1, 0, 1)).distance_to(at * Vector3(1, 0, 1)) > (0.9 if spot["anim"] == "sit" else 0.3):
					return "%s with %d: idle spot %s is %.2f m off the floor plan" % [theme, n, spot, end.distance_to(at)]
			r.free()
			await _settle()
	return ""

func test_room_stays_in_its_slot() -> String:
	var limit := AABB(Vector3(-6.51, -0.21, -20.01), Vector3(13.02, 6.02, 20.6))
	for theme: String in MINE:
		var r := await _build(theme, 14)
		for mi: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
			if str(mi.name).contains("Halo"):
				continue
			var box := r.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			if not limit.encloses(box):
				return "%s: %s sticks out: %s" % [theme, r.get_path_to(mi), box]
		r.free()
	return ""

## The room itself; lamps on the desks are counted with the stations.
func test_light_budget() -> String:
	for theme: String in MINE:
		var r := await _build(theme, 14)
		var all := r.dressing.find_children("*", "Light3D", true, false) + r.shell.find_children("*", "Light3D", true, false)
		var shadows := all.filter(func(l: Light3D) -> bool: return l.shadow_enabled).size()
		if all.size() > 11 or shadows > 3:
			return "%s: %d lights, %d with shadows" % [theme, all.size(), shadows]
		r.free()
	return ""

func test_windows_come_and_go() -> String:
	var r := await _build("great_hall", 5)
	var ws := r.add_window({"id": "new", "title": "new", "workspace": 2, "kind": "agent"})
	if ws == null or r.station("new") != ws or r.stations().size() != 6:
		return "sixth window not placed"
	if r.add_window({"id": "more", "workspace": 1}) != null:
		return "a full room took one more"
	r.remove_window("w0")
	if r.station("w0") != null or r.stations().size() != 5:
		return "station not removed"
	if r.add_window({"id": "more", "workspace": 1}) == null:
		return "the free place was not used again"
	r.free()
	return ""

## The eye stands on the gallery, 6 m in front of the door.
func test_what_shows_through_a_door() -> String:
	for c: Array in [[Vector3(0, 1.6, 6), Vector3(0, 1, -10), true], [Vector3(0, 1.6, 6), Vector3(5.5, 1, -4), false], [Vector3(-6, 1.6, 4), Vector3(5.5, 1, -4), true],
			[Vector3(-6, 1.6, 4), Vector3(-5.5, 1, -9), false], [Vector3(0, 1.6, 6), Vector3(5.5, 1, -0.5), true], [Vector3(3, 1.6, -4), Vector3(5.5, 1, -9), true], [Vector3(0, 9.0, 8), Vector3(0, 1, -14), false]]:
		if Room.through_door(c[0], c[1], 1.7) != c[2]:
			return "from %s a desk at %s: %s" % [c[0], c[1], not c[2]]
	return ""

## Behind a veil nothing of the room is drawn, and all of it comes back.
func test_a_veil_hides_and_gives_back() -> String:
	var r := await _build("great_hall", 8)
	var before := _drawn_in(r)
	r.peep(r.global_transform * Vector3(0, 1.6, 22), true)
	var veiled := _drawn_in(r)
	r.peep(r.global_transform * Vector3(-7, 1.6, 6))
	var through := _drawn_in(r)
	r.peep_no_more()
	var after := _drawn_in(r)
	r.queue_free()
	return "" if veiled == 0 and through > 0 and through < before and after == before else "%d, veiled %d, through the door %d, then %d" % [before, veiled, through, after]

func _drawn_in(r: Room) -> int:
	return r.find_children("*", "MeshInstance3D", true, false).filter(func(n: MeshInstance3D) -> bool: return n.is_visible_in_tree()).size()
