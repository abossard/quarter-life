extends RefCounted
## The plan alone: who gets which room.

func _session(i: int, space := "", host := "") -> Dictionary:
	return {"id": "s%d" % i, "name": "n%d" % i, "rank": i, "space": space, "host": host}

func test_spaces_become_floors_in_rank_order() -> String:
	var plan := FloorPlan.of([_session(3, "ops"), _session(1, "web"), _session(4), _session(2, "ops"), _session(5, "", "mars")])
	var d := plan.directory()
	if d.size() != 4:
		return "%d floors, want 4" % d.size()
	if d[0]["title"] != "Web" or d[0]["sessions"] != ["s1"]:
		return "ground floor is %s" % d[0]
	if d[1]["title"] != "Ops" or d[1]["sessions"] != ["s2", "s3"]:
		return "floor 1 is %s" % d[1]
	if d[2]["title"] != "Common Halls" or d[3]["title"] != "Mars":
		return "titles are %s, %s" % [d[2]["title"], d[3]["title"]]
	return ""

func test_more_than_a_floor_continues_on_the_next() -> String:
	var list := []
	for i in 30:
		list.append(_session(i, "big"))
	var plan := FloorPlan.of(list)
	var sizes := []
	for f: Dictionary in plan.directory():
		sizes.append((f["sessions"] as Array).size())
	if sizes != [6, 8, 8, 8]:
		return "floors hold %s" % [sizes]
	return "" if plan.storeys[1].title == "Big II" else "second title is " + plan.storeys[1].title

func test_there_is_always_somewhere_to_go() -> String:
	if FloorPlan.of([]).storeys.size() != FloorPlan.MIN_STOREYS:
		return "an empty daemon gives no keep"
	var plan := FloorPlan.of([_session(1)])
	return "" if plan.storeys.size() == 2 and plan.storeys[1].title == "Unallocated" else "one session gives %s" % [plan.directory()]

func test_live_changes_keep_places() -> String:
	var plan := FloorPlan.of([_session(1, "a"), _session(2, "a"), _session(3, "b")])
	var before := plan.place_of("s2")
	plan.remove("s1")
	if plan.place_of("s2") != before:
		return "s2 moved"
	if plan.add(_session(4, "a")) != [0, "N1"]:
		return "s4 did not take the free slot: %s" % [plan.place_of("s4")]
	if plan.add(_session(5, "c"))[0] != 2:
		return "a new space did not raise a floor"
	plan.remove("s3")
	if plan.add(_session(6, "d")) != [1, "N1"]:
		return "an empty floor was not used again"
	if not plan.has_moved(_session(4, "z")) or plan.has_moved(_session(4, "a")):
		return "has_moved is wrong"
	return ""

func test_names_are_safe_for_a_sign() -> String:
	var s := KeepSigns.clean("a\nb\tc\u001b[31m and a very long tail that never ends")
	return "" if s.length() <= 26 and not "\n" in s and not "\u001b" in s else "got " + s
