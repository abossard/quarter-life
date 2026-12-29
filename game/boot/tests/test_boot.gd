extends Node
## The whole start, with the modules that are there: from a fixture, and with nobody on the line.

const Main := preload("res://boot/main.tscn")

var _speed := 1.0

func _start() -> Node:
	_speed = Engine.time_scale
	Engine.time_scale = 6.0
	var main := Main.instantiate()
	add_child(main)
	return main

func _until(check: Callable, limit := 60.0) -> bool:
	var end := Time.get_ticks_msec() + limit * 1000.0
	while Time.get_ticks_msec() < end:
		if check.call():
			return true
		await get_tree().process_frame
	return check.call()

func _stop(main: Node) -> void:
	Engine.time_scale = _speed
	main.director.started = false
	main.queue_free()
	Net.stop()
	Net.hold_tape(false)
	Store.apply_world({"rev": 0, "sessions": []})
	await get_tree().process_frame

func test_from_a_fixture_to_play() -> String:
	Net.start_fixture("res://dev/fixtures/keep.json")
	var main := _start()
	var wrong := ""
	if not await _until(func() -> bool: return main.playing):
		wrong = "it never starts"
	elif main.director.characters.keys().filter(func(w: String) -> bool: return w != "manager").size() != Store.agents().size() or main.director.characters.is_empty():
		wrong = "%d people for %d agents" % [main.director.characters.size(), Store.agents().size()]
	elif not main.player.global_position.is_equal_approx(main.level.spawn_transform().origin) and main.player.global_position.distance_to(main.level.spawn_transform().origin) > 1.0:
		wrong = "the person stands at %s" % main.player.global_position
	elif get_viewport().disable_3d:
		wrong = "the picture is still off"
	await _stop(main)
	return wrong

func test_the_tour_visits_people() -> String:
	Net.start_fixture("res://dev/fixtures/keep.json")
	var main := _start()
	await _until(func() -> bool: return main.playing)
	Engine.time_scale = 20.0
	main._start_tour()
	var cam: Camera3D = main.tour._cam
	var close := func() -> bool: return Store.agents().any(func(w: Dictionary) -> bool:
		var c: Character = main.director.person(w["id"])
		return c != null and c.global_position.distance_to(cam.global_position) < 3.2)
	var wrong := "" if await _until(close, 40.0) else "the camera is at %s and sees nobody" % cam.global_position
	if wrong == "" and main.player.global_position.distance_to(cam.global_position) > 2.5:
		wrong = "the body does not follow the camera"
	await _stop(main)
	return wrong

func test_an_empty_keep_fills_later() -> String:
	Store.apply_world({"rev": 0, "sessions": []})
	var notices: Array[String] = []
	var hear := func(_level: String, text: String, _p: float) -> void: notices.append(text)
	Bus.notice.connect(hear)
	var main := _start()
	var wrong := ""
	if not await _until(func() -> bool: return main.playing):
		wrong = "it never starts"
	elif notices.is_empty() or not "Nobody is on the line" in notices[0]:
		wrong = "no word about the missing line: %s" % [notices]
	elif main.director.characters.keys().any(func(w: String) -> bool: return w != "manager"):
		wrong = "people without sessions: %s" % [main.director.characters.keys()]
	Bus.notice.disconnect(hear)
	# Somebody starts TUIOS. The level may open rooms or not; the start must not break.
	Net.start_fixture("res://dev/fixtures/keep.json")
	for i in 30:
		await get_tree().process_frame
	if wrong == "" and Store.sessions.is_empty():
		wrong = "the world does not arrive"
	await _stop(main)
	return wrong
