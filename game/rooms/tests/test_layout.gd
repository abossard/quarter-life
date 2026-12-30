extends RefCounted
## The plan of a room for every size and style.

func _windows(n: int, spaces := 1) -> Array:
	var out: Array = []
	for i in n:
		out.append({"id": "w%d" % i, "workspace": 1 + i % spaces, "kind": ["agent", "process", "shell"][i % 3]})
	return out

func _agents(n: int) -> Array:
	var out := _windows(n)
	for w: Dictionary in out:
		w["kind"] = "agent"
	return out

## Corners of a workstation's footprint on the floor.
func _foot(slot: Dictionary) -> PackedVector2Array:
	var t := Transform3D(Basis(Vector3.UP, slot["yaw"]), slot["pos"])
	var out := PackedVector2Array()
	for p: Vector3 in [Vector3(-0.99, 0, -0.95), Vector3(0.99, 0, -0.95), Vector3(0.99, 0, 1.05), Vector3(-0.99, 0, 1.05)]:
		var q := t * p
		out.append(Vector2(q.x, q.z))
	return out

func test_everything_fits() -> String:
	for style: String in ["nave", "rows"]:
		for n in range(0, 21):
			var l := RoomLayout.plan(_windows(n, 1 + n % 3), style, 5.6)
			var tag := "%s %d: " % [style, n]
			if l.size.x > 13.001 or l.size.y > 5.801 or l.size.z > 20.001:
				return tag + "too big %s" % l.size
			if l.capacity() < n:
				return tag + "only %d places" % l.capacity()
			var strip := l.inner_x - RoomLayout.PILASTER - RoomLayout.STRIP
			for i in l.slots.size():
				var a := _foot(l.slots[i])
				for p in a:
					if absf(p.x) > strip + 0.13:
						return tag + "slot %d reaches into the wall strip: %s" % [i, p]
					if p.y < l.aabb_focal().end.z:
						return tag + "slot %d reaches into the focal zone: %s" % [i, p]
					if absf(p.x) < 0.75:
						return tag + "slot %d blocks the aisle: %s" % [i, p]
				for j in i:
					if not Geometry2D.intersect_polygons(a, _foot(l.slots[j])).is_empty():
						return tag + "slots %d and %d overlap" % [i, j]
	return ""

## One eye stands in the door, the other a step inside. Whoever sits closer than this to the line of sight hides behind
## the own screen, and beyond a right angle one sees hair.
func test_who_comes_in_sees_a_face() -> String:
	for style: String in ["nave", "rows"]:
		for n in range(1, 21):
			for mirrored: bool in [false, true]:
				var l := RoomLayout.plan(_agents(n), style, 5.0, mirrored)
				var faces := 0
				for s in l.slots:
					if s["window"] == "":
						continue
					var desk := Transform3D(Basis(Vector3.UP, s["yaw"]), s["pos"])
					var head := desk * Vector3(0, 0, 0.35)
					var to_door := Vector3(0, 0, -0.4) - head
					var off := rad_to_deg((-desk.basis.z).angle_to(to_door))
					if off > 25.0 and off < 92.0 and absf(rad_to_deg(atan2(to_door.x, to_door.z))) < 50.0:
						faces += 1
				if faces < (1 if n < 3 or style == "nave" and n > 7 else 2) or faces > n / 2 + 1:
					return "%s %d: %d faces" % [style, n, faces]
	return ""

func test_the_open_desks_are_for_people() -> String:
	var windows := _agents(3)
	windows[0]["kind"] = "shell"
	for style: String in ["nave", "rows"]:
		for s in RoomLayout.plan(windows, style).slots:
			if s["open"] and s["window"] == "w0":
				return "%s: an empty chair faces the room" % style
	return ""

func test_small_rooms_are_small() -> String:
	for style: String in ["nave", "rows"]:
		var few := RoomLayout.plan(_windows(2), style)
		var many := RoomLayout.plan(_windows(14), style)
		if few.size.x * few.size.z > 0.65 * many.size.x * many.size.z:
			return "%s: %s is not small next to %s" % [style, few.size, many.size]
	return ""

func test_every_window_has_its_own_place() -> String:
	for n in [1, 5, 9, 14, 20]:
		var l := RoomLayout.plan(_windows(n, 3))
		var seen := {}
		for s in l.slots:
			if s["window"] != "":
				seen[s["window"]] = true
		if seen.size() != n:
			return "%d of %d placed" % [seen.size(), n]
	return ""

func test_workspaces_stay_together() -> String:
	var l := RoomLayout.plan(_windows(8, 2), "rows")
	for bay in l.bays:
		if (bay["slots"] as Array).size() != 4:
			return "bay split: %s" % [l.bays]
	return ""

func test_people_come_first_when_it_is_full() -> String:
	var l := RoomLayout.plan(_windows(30))
	if l.left_over.size() != 10:
		return "%d left over" % l.left_over.size()
	for w: Dictionary in l.left_over:
		if w["kind"] == "agent":
			return "an agent got no desk"
	return ""

func test_free_slot_is_near_its_workspace() -> String:
	var l := RoomLayout.plan(_windows(5, 1), "nave")
	var slot := l.free_slot(1)
	if slot < 0:
		return "no free slot in a room for six"
	l.take(slot, {"id": "new", "workspace": 1})
	if l.free_slot(1) >= 0:
		return "seventh place in a room for six"
	if l.release("new") != slot or l.free_slot(1) != slot:
		return "place not given back"
	return ""
