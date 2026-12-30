extends "res://ui/tests/rig.gd"
## The manager in person: they come to work, get up when somebody needs you, ask their one question, and go home when
## nobody is wanted in the office.

class FakeEars extends "res://director/ears.gd":
	var body := Node3D.new()
	func node() -> Node3D: return body

class FakeDirector extends Director:
	func _init() -> void:
		ears = FakeEars.new()

var _keeper: Keeper
var _keep: Level
var _director: FakeDirector
var _heard: Array[String] = []

func _open(mode := "builtin") -> void:
	set_up()
	Store.manager["mode"] = mode
	_keep = Level.new()
	add_child(_keep)
	await _keep.build()
	_director = FakeDirector.new()
	_director.ears.level = _keep
	add_child(_director.ears.body)
	_stand(Vector3(0, 0, 5))
	_heard.clear()
	Bus.manager_said.connect(_hear)
	Character.always_animate = true
	_keeper = Keeper.new()
	_keeper.setup(_keep, _director, hud)
	add_child(_keeper)
	await _until(func() -> bool: return _keeper.character != null or mode == "off", 20.0)

func _hear(line: Dictionary) -> void:
	_heard.append(str(line["text"]))

func _close() -> void:
	Bus.manager_said.disconnect(_hear)
	Character.always_animate = false
	Engine.time_scale = 1.0
	Settings.welcomed = false
	Settings.consent_asked = false
	_keeper.free()
	_director.ears.body.free()
	_director.free()
	_keep.free()
	tear_down()
	await get_tree().process_frame

func _stand(at: Vector3) -> void:
	_director.ears.body.global_position = at + Vector3(0, 1.65, 0)

## Waits by the real clock. The time is only a limit: a busy machine needs a multiple of what a walk takes.
func _until(check: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		if check.call():
			return true
		await get_tree().process_frame
	return check.call()

func test_they_work_there_and_get_up_when_somebody_needs_you() -> String:
	await _open()
	var out := ""
	var c := _keeper.character
	if c == null:
		await _close()
		return "nobody comes to work"
	if _director.person("manager") != c: out = "the director does not know them"
	if not ManagerOffice.holds(c.global_position): out = "they sit at %s" % c.global_position
	if not "BOOK" in str(Store.screens.get("manager", {}).get("content", "")): out = "their screen is empty"
	_stand(_keep.office.global_transform * Vector3(0.5, 0, -1.2))
	Engine.time_scale = 4.0
	for i in 5:
		await get_tree().process_frame
	await _until(func() -> bool: return not _keeper.is_led(), 5.0)
	var calling := Store.agent("ada").duplicate()
	calling["state"] = "needs_input"
	Store.agent("ada")["state"] = "needs_input"
	Bus.agent_changed.emit("ada", calling, "working")
	var spot := _keep.office.spot("switchboard").origin
	if not await _until(func() -> bool: return c.global_position.distance_to(spot) < 0.6, 75.0): out = "they do not go to the switchboard, but stay at %s" % c.global_position
	elif not await _until(func() -> bool: return c.posture == Character.Posture.SEATED, 120.0): out = "they do not come back to their desk"
	await _close()
	return out

func test_another_face_and_nobody() -> String:
	await _open()
	var first := _keeper.character
	var face := first.get_instance_id()
	var out := ""
	Store.manager = Store.manager.merged({"name": "Tilda Okafor"}, true)
	Bus.manager_changed.emit(Store.manager)
	if _keeper.character != first or str(first.agent.get("display_name", "")) != "Tilda Okafor": out = "a new name is a new person"
	Store.manager = Store.manager.merged({"avatar": "business_male_01"}, true)
	Bus.manager_changed.emit(Store.manager)
	if not await _until(func() -> bool: return _keeper.character != null and _keeper.character.get_instance_id() != face, 20.0): out = "they keep their old face"
	Store.manager = {"mode": "off"}
	Bus.manager_changed.emit(Store.manager)
	await get_tree().process_frame
	if _keeper.character != null or _director.characters.has("manager"): out = "somebody sits in the closed office"
	await _close()
	return out

func test_the_welcome_in_a_recording_promises_no_ears() -> String:
	Settings.welcomed = false
	await _open("ask")
	Store.hello["recorded"] = true
	_keeper.welcome()
	var out := "" if _heard == [Keeper.SPEAKS["hello_on_tape"]] and not "hear you everywhere" in _heard[0] else "they say %s" % [_heard]
	tap(KEY_ESCAPE)
	await _close()
	return out

func test_the_question_is_put_once() -> String:
	Settings.welcomed = false
	Settings.consent_asked = false
	await _open("ask")
	var out := ""
	_keeper.welcome()
	if _heard != [Keeper.SPEAKS["hello"]] or not hud.welcome.is_open(): out = "no welcome: %s" % [_heard]
	tap(KEY_ESCAPE)
	await get_tree().process_frame
	_keeper._process(Keeper.PATIENCE + 1.0)
	if _heard.back() != Keeper.SPEAKS["invite"]: out = "nobody asks you in"
	_keeper._process(500.0)
	if _heard.size() != 2: out = "they nag: %s" % [_heard]
	_stand(_keep.office.global_transform * Vector3(0.5, 0, -1.2))
	Engine.time_scale = 6.0
	if not await _until(func() -> bool: return hud.mode == "hire", 10.0): out = "the question does not come: %s, %s" % [hud.mode, _heard]
	tap(KEY_ESCAPE)
	_stand(Vector3(0, 0, 5))
	await get_tree().process_frame
	_stand(_keep.office.global_transform * Vector3(0.5, 0, -1.2))
	await get_tree().create_timer(6.0).timeout
	if hud.mode != "play" or _heard.size() != 3: out = "they ask again: %s" % [_heard]
	if not net.all("manager_set").is_empty(): out = "something was chosen"
	await _close()
	return out
