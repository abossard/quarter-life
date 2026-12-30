extends Node
## Calls with people of cardboard, and everything that can go wrong in the middle of one.

const Stage := preload("res://director/tests/stage.gd")
const ONE_ROOM := {"a": {"ann": "working", "bob": "idle", "cy": "working", "shell": ""}}
const TWO_ROOMS := {"a": {"ann": "working", "bob": "idle"}, "b": {"dee": "working", "eve": "needs_input"}}

func _stage(rooms: Dictionary) -> Stage:
	var s := Stage.new()
	add_child(s)
	s.open(rooms)
	s.you.global_position = Vector3(0, 1.6, -4)
	s.director.dice.seed = 1
	return s

func _on_the_phone(s: Stage) -> void:
	# Nobody walks over in these tests.
	for w in Store.agents():
		s.person(w["id"]).state = "needs_input" if w["agent"]["state"] == "needs_input" else "limit_reached"

func _order(s: Stage, steps: Array) -> String:
	var last := -1
	for step: Array in steps:
		var at := s.when(step[0], step[1])
		if at <= last:
			return "%s %s is missing or too early in %s" % [step[0], step[1], s.log]
		last = at
	return ""

func test_a_call() -> String:
	var s := _stage(ONE_ROOM)
	_on_the_phone(s)
	s.mail("ann", "bob", "Is the bridge up?")
	var done: bool = await s.until(s.ended)
	var wrong := _order(s, [["ann", "lifts"], ["bob", "ring"], ["bob", "quiet"], ["bob", "lifts"], ["ann", "speaks phone"], ["bob", "speaks phone"], ["ann", "hangs up"], ["bob", "hangs up"]])
	if not done:
		wrong = "it never ends: %s" % [s.log]
	elif wrong == "" and (s.subtitles.size() != 2 or s.subtitles[0] != ["ANN", "Is the bridge up?"] or s.subtitles[1][0] != "BOB"):
		wrong = "subtitles %s" % [s.subtitles]
	elif wrong == "" and (s.person("bob").hears or s.person("ann").hears):
		wrong = "they still listen"
	s.close()
	return wrong

func test_blocked_people_can_be_called() -> String:
	var s := _stage({"a": {"ann": "limit_reached", "eve": "needs_input"}})
	s.mail("ann", "eve")
	await s.until(s.ended)
	var wrong := "" if s.subtitles.size() == 2 and ("stuck" in s.subtitles[1][1] or "signature" in s.subtitles[1][1]) else "%s" % [s.subtitles]
	s.close()
	return wrong

func test_nobody_answers() -> String:
	var s := _stage(ONE_ROOM)
	_on_the_phone(s)
	s.mail("ann", "shell")
	await s.until(s.ended)
	var wrong := _order(s, [["shell", "ring"], ["shell", "quiet"], ["ann", "speaks phone"], ["ann", "hangs up"]])
	s.close()
	return wrong

func test_the_callee_vanishes() -> String:
	var s := _stage(ONE_ROOM)
	_on_the_phone(s)
	s.mail("ann", "bob", "A long story. ".repeat(12))
	await s.until(func() -> bool: return s.did("ann", "speaks phone"))
	Store.apply_agent("bob", null)
	var at := s.director.clock
	var done: bool = await s.until(s.ended, 20.0)
	var wrong := ""
	if not done or s.director.clock - at > 6.0:
		wrong = "it goes on for %.1f s" % (s.director.clock - at)
	elif not s.did("ann", "hangs up") or s.phone("bob").is_ringing or s.director.characters.has("bob"):
		wrong = "something is left: %s" % [s.log]
	s.close()
	return wrong

func test_the_caller_vanishes_while_it_rings() -> String:
	var s := _stage(ONE_ROOM)
	_on_the_phone(s)
	s.mail("ann", "bob")
	await s.until(func() -> bool: return s.phone("bob").is_ringing)
	s.person("ann").free()        # its room was built again, say
	var done: bool = await s.until(s.ended, 25.0)
	var wrong := "" if done and not s.phone("bob").is_ringing else "ringing on: %s" % [s.log]
	s.close()
	return wrong

func test_somebody_who_never_gets_the_phone() -> String:
	var s := _stage(ONE_ROOM)
	_on_the_phone(s)
	s.person("bob").stuck = true
	s.mail("ann", "bob")
	var done: bool = await s.until(s.ended, 40.0)
	var wrong := "" if done and s.subtitles.size() > 0 else "the call hangs: %s" % [s.log]
	s.person("bob").stuck = false
	s.close()
	return wrong

func test_the_window_closes_in_a_call() -> String:
	var s := _stage(ONE_ROOM)
	_on_the_phone(s)
	s.mail("ann", "bob", "A long story. ".repeat(12))
	s.mail("cy", "bob", "Me too")
	await s.until(func() -> bool: return s.did("ann", "speaks phone"))
	var r: Stage.FakeRoom = s.level.made["a"]
	r.desks["bob"].free()
	r.desks.erase("bob")
	Store.apply_world(Stage.world({"a": {"ann": "working", "cy": "working"}}))
	var done: bool = await s.until(s.ended, 20.0)
	await s.pause(5.0)
	var wrong := "" if done and s.calls.size() == 2 and s.director.calls.plan.waiting.is_empty() else "%s" % [s.calls]
	s.close()
	return wrong

## Who moves to another room can be called there. The call that they are in ends.
func test_somebody_moves_while_others_wait_to_call() -> String:
	var s := _stage(TWO_ROOMS)
	_on_the_phone(s)
	s.mail("ann", "bob", "A long story. ".repeat(12))
	s.mail("dee", "bob", "Me too")
	await s.until(func() -> bool: return s.did("ann", "speaks phone"))
	var r: Stage.FakeRoom = s.level.made["a"]
	r.desks["bob"].free()
	r.desks.erase("bob")
	Store.apply_world(Stage.world({"a": {"ann": "working"}, "b": {"dee": "working", "eve": "needs_input", "bob": "idle"}}))
	var kept := s.director.calls.plan.waiting.size()
	s.add_desk(s.level.made["b"], "bob")
	var done: bool = await s.until(func() -> bool: return s.calls.size() == 4, 40.0)
	var wrong := "" if kept == 1 and done else "%d wait, calls %s, %s" % [kept, s.calls, s.log.slice(-8)]
	s.close()
	return wrong

func test_you_come_first() -> String:
	var s := _stage(ONE_ROOM)
	_on_the_phone(s)
	s.mail("ann", "bob", "A long story. ".repeat(12))
	await s.until(func() -> bool: return s.did("ann", "speaks phone"))
	Bus.talk_started.emit("ann")
	var at := s.director.clock
	await s.until(s.ended, 20.0)
	var wrong := ""
	if s.director.clock - at > 4.0:
		wrong = "the call went on for %.1f s" % (s.director.clock - at)
	elif not s.person("ann").hears or s.person("ann").on_call or s.person("bob").on_call:
		wrong = "ann should listen to you, and both have hung up"
	s.mail("bob", "ann", "Still there?")
	await s.pause(8.0)
	if wrong == "" and s.calls.size() != 2:
		wrong = "somebody called ann while she talked with you"
	Bus.talk_ended.emit("ann")
	if wrong == "" and not await s.until(s.ended.bind(2), 40.0):
		wrong = "the call that waited never came"
	s.close()
	return wrong

func test_rooms_do_not_wait_for_each_other() -> String:
	var s := _stage(TWO_ROOMS)
	_on_the_phone(s)
	s.mail("ann", "bob")
	s.mail("dee", "eve")
	var both: bool = await s.until(func() -> bool: return s.director.calls.plan.running.size() == 2, 5.0)
	await s.until(s.ended.bind(2))
	# You stand in the first room; the second is 40 m away and stays silent.
	var wrong := "" if both else "they waited"
	if wrong == "" and s.subtitles.any(func(l: Array) -> bool: return l[0] in ["DEE", "EVE"]):
		wrong = "you heard a call through two walls"
	if wrong == "" and not (s.did("dee", "speaks phone") and s.did("eve", "hangs up")):
		wrong = "the other room did not act: %s" % [s.log]
	s.close()
	return wrong

func test_one_voice_in_a_room() -> String:
	var s := _stage({"a": {"ann": "working", "bob": "idle", "cy": "working", "dan": "idle"}})
	_on_the_phone(s)
	s.mail("ann", "bob")
	s.mail("cy", "dan")
	await s.until(s.ended.bind(2))
	var wrong := "" if s.calls.map(func(c: Array) -> String: return c[0]) == ["start", "end", "start", "end"] else "%s" % [s.calls]
	s.close()
	return wrong

func test_a_reply_stays_on_the_line() -> String:
	var s := _stage(ONE_ROOM)
	_on_the_phone(s)
	s.mail("ann", "bob", "Is the bridge up?")
	await s.until(func() -> bool: return s.did("ann", "speaks phone"))
	s.mail("bob", "ann", "It is up.", "reply")
	await s.until(s.ended)
	await s.pause(3.0)
	var wrong := "" if s.calls.size() == 2 and s.subtitles == [["ANN", "Is the bridge up?"], ["BOB", "It is up."]] else "%s %s" % [s.calls, s.subtitles]
	s.close()
	return wrong

func test_a_reply_that_is_quicker_than_the_phone() -> String:
	var s := _stage(ONE_ROOM)
	_on_the_phone(s)
	s.mail("ann", "bob", "Is the bridge up?")
	await s.until(func() -> bool: return s.phone("bob").is_ringing)
	s.mail("bob", "ann", "It is down.")
	await s.until(s.ended)
	await s.pause(3.0)
	var wrong := "" if s.calls.size() == 2 and s.subtitles == [["ANN", "Is the bridge up?"], ["BOB", "It is down."]] else "%s in %s" % [s.subtitles, s.calls]
	s.close()
	return wrong

func test_notice() -> String:
	var s := _stage(ONE_ROOM)
	s.mail("ann", "", "Merging in five minutes.", "notice")
	await s.until(s.ended)
	var wrong := "" if s.subtitles == [["ANN (PA)", "Merging in five minutes."]] and s.did("ann", "speaks phone") and not s.did("bob", "ring") else "%s %s" % [s.subtitles, s.log]
	s.close()
	return wrong

func test_walking_over() -> String:
	var s := _stage({"a": {"ann": "idle", "bob": "working"}})
	var walked := false
	for i in 12:
		s.mail("ann", "bob", "Message %d" % i)
		await s.until(s.ended.bind(i + 1))
		walked = s.did("ann", "speaks face")
		if walked:
			break
	var wrong := "" if walked and s.did("ann", "walks") and s.did("ann", "returns") and s.did("bob", "speaks face") else "%s" % [s.log]
	s.close()
	return wrong

func test_calls_from_outside() -> String:
	var s := _stage(ONE_ROOM)
	Bus.mail_received.emit({"kind": "message", "session": "a", "from": {"kind": "remote", "window": "", "name": "ada on moon"}, "to": {"kind": "agent", "window": "bob", "name": "bob"}, "text": "Hello from here."})
	await s.until(s.ended)
	var wrong := "" if s.did("bob", "lifts") and s.did("bob", "hangs up") and s.subtitles[0] == ["ada on moon", "Hello from here."] and s.subtitles[1][0] == "BOB" else "%s %s" % [s.subtitles, s.log]
	s.close()
	return wrong

func test_child_reports_to_parent() -> String:
	var s := _stage(ONE_ROOM)
	Store.apply_agent("cy", Stage.agent("cy", "working", {"parent": "ann"}))
	Store.apply_agent("cy", Stage.agent("cy", "done", {"parent": "ann", "message": "all tests pass"}))
	await s.until(s.ended)
	var wrong := "" if s.subtitles.size() > 0 and s.subtitles[0] == ["CY", "all tests pass"] else "%s" % [s.subtitles]
	s.close()
	return wrong
