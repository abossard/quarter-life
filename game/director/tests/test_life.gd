extends Node
## Talks with the person, people who come and go, the announcer, the pulse and the watch list.

const Stage := preload("res://director/tests/stage.gd")
const Announcer := preload("res://director/announcer.gd")
const Pulse := preload("res://director/pulse.gd")
const ROOMS := {"a": {"ann": "working", "bob": "idle"}, "b": {"dee": "working"}}

func _stage(rooms := ROOMS) -> Stage:
	var s := Stage.new()
	add_child(s)
	s.open(rooms)
	s.you.global_position = Vector3(-3, 1.6, -5)
	return s

func test_talk_and_answer_nearby() -> String:
	var s := _stage()
	Bus.talk_started.emit("ann")
	await s.pause(1.0)
	var wrong := "" if s.person("ann").hears else "ann does not listen"
	Net.said.emit("r1", "ann", "Run the tests")
	Bus.talk_ended.emit("ann")
	await s.until(func() -> bool: return s.did("ann", "returns"), 15.0)
	if wrong == "" and (s.subtitles.size() != 1 or s.subtitles[0][0] != "ANN" or not s.did("ann", "speaks face")):
		wrong = "no word from ann: %s" % [s.subtitles]
	s.log.clear()
	Bus.answer_ready.emit("ann", {"req_id": "r1", "text": "**All** pass.", "spoken": "All pass."})
	await s.until(func() -> bool: return s.did("ann", "returns"), 15.0)
	if wrong == "" and (s.subtitles[-1] != ["ANN", "All pass."] or not s.did("ann", "speaks face") or s.person("ann").hears):
		wrong = "answer: %s %s" % [s.subtitles, s.log]
	s.close()
	return wrong

func test_answer_from_afar_comes_by_radio() -> String:
	var s := _stage()
	Bus.answer_ready.emit("dee", {"text": "It is done.", "spoken": ""})
	await s.until(func() -> bool: return s.did("dee", "hangs up"), 20.0)
	var wrong := "" if s.subtitles == [["DEE (radio)", "It is done."]] and s.did("dee", "speaks phone") else "%s %s" % [s.subtitles, s.log]
	s.close()
	return wrong

func test_news_wait_until_you_are_free() -> String:
	var s := _stage()
	Bus.talk_started.emit("ann")
	Bus.answer_ready.emit("dee", {"spoken": "It is done."})
	Bus.manager_said.emit({"id": "m", "text": "Two rooms are asleep.", "spoken": "", "reply_to": "", "urgency": "normal"})
	await s.pause(6.0)
	var early := s.subtitles.size()
	Bus.talk_ended.emit("ann")
	await s.until(func() -> bool: return s.subtitles.size() == 2, 30.0)
	var wrong := "" if early == 0 and s.subtitles.size() == 2 and s.subtitles[1][1] == "Two rooms are asleep." else "%d, then %s" % [early, s.subtitles]
	s.close()
	return wrong

func test_talk_with_somebody_who_leaves() -> String:
	var s := _stage()
	Bus.talk_started.emit("ann")
	Store.apply_agent("ann", null)
	Net.said.emit("r1", "ann", "Hello?")
	Bus.talk_ended.emit("ann")
	Bus.answer_ready.emit("ann", {"spoken": "I am gone."})
	var ok: bool = await s.until(func() -> bool: return s.subtitles.size() == 1 and s.director.talk._telling == "", 30.0)
	s.close()
	return "" if ok else "stuck with %s" % [s.subtitles]

func test_people_come_and_go() -> String:
	var s := _stage()
	var wrong := ""
	if s.director.characters.size() != 3 or s.person("ann").station != s.director.station("ann"):
		wrong = "not everybody is seated"
	Store.apply_agent("bob", null)
	await s.pause(1.0)
	if s.director.person("bob"):
		wrong = "bob is still there"
	Store.apply_agent("bob", Stage.agent("bob", "working"))
	if not await s.until(func() -> bool: return s.did("bob", "returns"), 20.0) or s.person("bob") == null:
		wrong = "bob did not walk in: %s" % [s.log]
	# The same pane, but another session: that is another person.
	var before := s.person("ann")
	Store.apply_agent("ann", Stage.agent("ann", "working", {"since": 9000000.0}))
	await s.until(func() -> bool: return s.person("ann") != null and s.person("ann") != before, 20.0)
	if wrong == "" and (s.person("ann") == null or s.person("ann") == before):
		wrong = "ann is the same"
	# Far away nobody walks.
	Store.apply_agent("dee", null)
	Store.apply_agent("dee", Stage.agent("dee", "idle"))
	await s.pause(1.5)
	if wrong == "" and (s.person("dee") == null or s.did("dee", "walks")):
		wrong = "dee: %s" % [s.log]
	s.close()
	return wrong

func test_a_room_is_built_again() -> String:
	var s := _stage()
	var old: Stage.FakeRoom = s.level.made["a"]
	s.level.made.erase("a")
	Store.apply_world(Stage.world({"a": {"ann": "working", "bob": "idle", "cy": "idle"}, "b": {"dee": "working"}}))
	await s.pause(1.0)
	s.build_room("a")
	old.queue_free()
	var ok: bool = await s.until(func() -> bool: return s.person("ann") != null and s.person("cy") != null and s.person("bob") != null, 40.0)
	var wrong := "" if ok and s.person("ann").station == s.director.station("ann") else "%s" % [s.director.characters]
	# And a room that closes takes its people along.
	Store.apply_world(Stage.world({"b": {"dee": "working"}}))
	s.level.made["a"].queue_free()
	s.level.made.erase("a")
	await s.pause(30.0)
	if wrong == "" and s.director.characters.keys() != ["dee"]:
		wrong = "left behind: %s" % [s.director.characters]
	s.close()
	return wrong

func test_world_changed_while_the_keep_was_built() -> String:
	var s := _stage({"a": {"ann": "working"}})
	# The world knows a window that the level has no desk for yet.
	Store.apply_world(Stage.world({"a": {"ann": "working", "bob": "idle"}}))
	await s.pause(2.0)
	var wrong := "" if s.director.person("bob") == null and s.director.person("ann") else "bob sits on air"
	s.add_desk(s.level.made["a"], "bob")
	if not await s.until(func() -> bool: return s.director.person("bob") != null, 5.0):
		wrong = "bob never came"
	s.close()
	return wrong

func test_looks_reach_the_room() -> String:
	var s := _stage()
	for i in 5:
		Store.apply_look("a", {"warmth": i * 0.1}, "manager")
	await s.pause(1.0)
	var looks: Array = s.level.made["a"].looks
	var wrong := "" if looks.size() <= 3 and looks[-1] == {"warmth": 0.4} else "%s" % [looks]
	s.close()
	return wrong

func test_announcer() -> String:
	var s := _stage({"a": {"ann": "working", "bob": "idle"}, "b": {"dee": "working", "eve": "working", "fay": "working"}})
	Settings.announcer = true
	Store.apply_agent("dee", Stage.agent("dee", "needs_input"))
	Store.apply_agent("dee", Stage.agent("dee", "working"))
	Store.apply_agent("dee", Stage.agent("dee", "needs_input"))
	await s.until(func() -> bool: return s.subtitles.size() == 1, 20.0)
	var wrong := ""
	if s.subtitles.size() != 1 or not "DEE" in s.subtitles[0][1] or "secret" in s.subtitles[0][1]:
		wrong = "%s" % [s.subtitles]
	# Two at once are one line, after a rest.
	Store.apply_agent("eve", Stage.agent("eve", "errored"))
	Store.apply_agent("fay", Stage.agent("fay", "errored"))
	await s.pause(5.0)
	var soon := s.subtitles.size()
	await s.pause(20.0)
	if wrong == "" and (soon != 1 or s.subtitles.size() != 2 or not s.subtitles[1][1].begins_with("Two ")):
		wrong = "%d, then %s" % [soon, s.subtitles]
	# Next to you, and when it is switched off, nothing is said.
	Store.apply_agent("ann", Stage.agent("ann", "needs_input"))
	await s.pause(20.0)
	Settings.announcer = false
	Store.apply_agent("eve", Stage.agent("eve", "needs_input"))
	await s.pause(20.0)
	if wrong == "" and s.subtitles.size() != 2:
		wrong = "too much: %s" % [s.subtitles]
	s.close()
	for kind: String in Announcer.LINES:
		for i in 3:
			if "%" in Announcer.text_for(kind, [{"window": "" if kind in ["room", "closed"] else "x", "room": "R"}], i):
				return "a hole in the lines for " + kind
	return wrong

func test_announcer_says_which_room_closed() -> String:
	var s := _stage()
	Settings.announcer = true
	Store.apply_world(Stage.world({"a": {"ann": "working", "bob": "idle"}}))
	await s.until(func() -> bool: return s.subtitles.size() == 1, 20.0)
	var wrong := "" if s.subtitles.size() == 1 and s.subtitles[0][1].begins_with("B is closed") else "%s" % [s.subtitles]
	s.close()
	return wrong

func test_pulse() -> String:
	var long_ago := Store.now_ms() - 3600000.0
	var asleep := {"kind": "agent", "agent": {"state": "idle", "state_since": long_ago}}
	var works := {"kind": "agent", "agent": {"state": "working", "state_since": long_ago, "subagents": null}}
	var broken := {"kind": "agent", "agent": {"state": "errored"}}
	var levels := [Pulse.activity([]), Pulse.activity([asleep, asleep]), Pulse.activity([asleep, works]), Pulse.activity([works, works]), Pulse.activity([works, works, broken, broken], 1)]
	if levels[0] != 0.0 or levels[1] != 0.0 or not (0.1 < levels[2] and levels[2] < levels[3] and levels[3] < levels[4] and levels[4] <= 1.0):
		return "activity %s" % [levels]
	var calm := Pulse.tension_of([works.merged({"session": "a"})], ["a"])
	var alarm := Pulse.tension_of([broken.merged({"session": "a"})], ["a"])
	var elsewhere := Pulse.tension_of([broken.merged({"session": "b"})], ["a"])
	return "" if calm < elsewhere and elsewhere < alarm and alarm < 1.0 else "tension %.2f %.2f %.2f" % [calm, elsewhere, alarm]

func test_watch_list() -> String:
	var s := _stage()
	var wrong := ""
	if s.director.watch_list.visible_windows() != ["ann", "bob"]:
		wrong = "%s" % [s.director.watch_list.visible_windows()]
	s.you.global_position = Vector3(1.0, 1.6, -5)
	Bus.terminal_opened.emit("ann")
	if wrong == "" and s.director.watch_list.visible_windows().slice(0, 2) != ["ann", "bob"]:
		wrong = "the open terminal is not the first"
	Bus.terminal_closed.emit("ann")
	if wrong == "" and s.director.watch_list.visible_windows()[0] != "bob":
		wrong = "not the nearest first: %s" % [s.director.watch_list.visible_windows()]
	s.level.made["a"].visible = false
	s.you.global_position = Vector3(0, 1.6, 30)
	if wrong == "" and not s.director.watch_list.visible_windows().is_empty():
		wrong = "it watches what nobody sees"
	s.close()
	return wrong
