extends RefCounted
## Ages, sleep, names and looks in the shared store.

func test_age() -> String:
	for c: Array in [[0.0, 22.0], [0.5, 28.6], [4.0, 42.9], [24.0, 59.0], [168.0, 77.3], [1.0e6, 84.0], [-3.0, 22.0]]:
		if absf(People.age_for_hours(c[0]) - c[1]) > 0.1:
			return "age for %s h is %.1f, want %s" % [c[0], People.age_for_hours(c[0]), c[1]]
	return ""

func test_sleep() -> String:
	var long_ago := Store.now_ms() - 3600000.0
	for c: Array in [["idle", false, 0, true], ["idle", false, 1, false], ["done", true, 0, false], ["done", false, 0, true],
			["working", false, 0, false], ["needs_input", false, 0, false], ["errored", false, 0, false]]:
		if People.is_asleep({"state": c[0], "finished_unread": c[1], "queued": c[2], "state_since": long_ago}) != c[3]:
			return "wrong sleep for %s" % [c]
	if People.is_asleep({"state": "idle", "state_since": Store.now_ms() - 5000.0}):
		return "asleep after five seconds"
	return ""

func test_fixture_world() -> String:
	var looks: Array = []
	var note := func(id: String, look: Dictionary, by: String) -> void: looks.append([id, look.get("theme", ""), by])
	Bus.look_changed.connect(note)
	Net.start_fixture("res://dev/fixtures/keep.json")
	for i in 30:
		Net._process(1.0)
	Bus.look_changed.disconnect(note)
	Net.mode = "none"
	if Store.name_of("w-builder") != "Ada Rebound" or Store.real_name_of("w-builder") != "builder":
		return "names: %s, %s" % [Store.name_of("w-builder"), Store.real_name_of("w-builder")]
	if absf(People.age_of(Store.agent("w-builder")) - 45.6) > 0.5:
		return "the builder is %.1f" % People.age_of(Store.agent("w-builder"))
	if not People.is_asleep(Store.agent("w-reviewer")) or People.is_asleep(Store.agent("w-builder")):
		return "the reviewer should sleep and the builder not"
	if looks != [["s-front", "glasshouse", "manager"]] or Store.look("s-front").get("name") != "The Orangery":
		return "looks: %s" % [looks]
	if Store.name_of("manager") != "Marisol Quarterly":
		return "the manager is called " + Store.name_of("manager")
	return ""
