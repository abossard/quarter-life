extends Node
## Build mode as the person uses it, with keys alone, against the recorded bridge.

const Kinds := preload("res://studio/kinds.gd")
const Keys := preload("res://studio/keys.gd")

var _room: Room
var _player: Player
var _studio: Studio
var _hud: Hud
var _said: Array = []

func _set_up(theme := "archive") -> void:
	Net.start_fixture("res://dev/fixtures/keep.json")
	_room = RoomFactory.create(Store.session("s-docs"), theme)
	add_child(_room)
	await _room.build()
	_player = Player.new()
	add_child(_player)
	_player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0, -2.0)))
	_hud = Hud.new()
	_hud.player = _player
	add_child(_hud)
	_studio = Studio.new()
	_studio.player = _player
	_studio.hud = _hud
	add_child(_studio)
	_said.clear()
	_studio.said.connect(func(text: String, bad: bool) -> void: _said.append([text, bad]))
	Bus.toast.connect(_toast)
	await _wait(0.2)

func _toast(text: String, kind: String) -> void:
	_said.append(["toast " + text, kind == "error"])

func _tear_down(result := "") -> String:
	Bus.toast.disconnect(_toast)
	# Not in the middle of a signal of one of them.
	await get_tree().process_frame
	_studio.free()
	_hud.free()
	_player.free()
	_room.free()
	Store.apply_world({"sessions": []})
	Settings.text_scale = 1.0
	Settings.calm = false
	return result

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _key(code: Key, down := true, ctrl := false, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	e.ctrl_pressed = ctrl and not Settings.mac
	e.meta_pressed = ctrl and Settings.mac
	e.shift_pressed = shift
	if down and code < KEY_SPECIAL and not ctrl:
		e.unicode = code if shift or code < KEY_A or code > KEY_Z else code + 32
	get_viewport().push_input(e, true)

func _tap(code: Key, times := 1, ctrl := false, shift := false) -> void:
	for i in times:
		_key(code, true, ctrl, shift)
		_key(code, false, ctrl, shift)
	await get_tree().process_frame
	await get_tree().process_frame

func _type(words: String) -> void:
	for c in words.to_upper():
		_key(c.unicode_at(0) as Key, true)
		_key(c.unicode_at(0) as Key, false)
	await get_tree().process_frame

func _look() -> Dictionary:
	return Store.look("s-docs")

func test_a_room_by_keyboard_only() -> String:
	await _set_up()
	var said_modes: Array = []
	var note := func(on: bool, id: String) -> void: said_modes.append([on, id])
	Bus.build_mode_changed.connect(note)
	_studio._here = "s-docs"
	_studio.level = null
	_studio.open(_room)
	await _wait(0.3)
	if _hud.mode != "studio" or not _player.is_held():
		return await _tear_down("the visor or the person did not notice: " + _hud.mode)
	# Page 1: two themes further, and build.
	var goal: String = Palette.THEMES[(Palette.THEMES.find("archive") + 2) % 8]
	await _tap(KEY_RIGHT, 2)
	await _tap(KEY_ENTER)
	await _wait(0.4)
	if _look().get("theme") != goal:
		return await _tear_down("the theme is %s, focus on %s" % [_look(), get_viewport().gui_get_focus_owner()])
	for i in 600:
		if not _room.is_restyling():
			break
		await _wait(0.05)
	if _room.theme != goal:
		return await _tear_down("the room stayed " + _room.theme)
	# Page 2: the next colour, then brighter.
	await _tap(KEY_2)
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	await _wait(0.3)
	if not _look().has("accent"):
		return await _tear_down("no colour: %s" % _look())
	for i in 6:
		await _tap(KEY_DOWN)
		if get_viewport().gui_get_focus_owner().get("title") == "Brightness":
			break
	await _tap(KEY_RIGHT, 4)
	await _wait(1.0)
	if float(_look().get("brightness", 1.0)) <= 1.0:
		return await _tear_down("no brighter: %s, focus on %s" % [_look(), get_viewport().gui_get_focus_owner().get("title")])
	await _tap(KEY_BACKSPACE)
	await _wait(0.3)
	if _look().has("brightness"):
		return await _tear_down("its own value does not come back: %s" % _look())
	# Page 3: a name with letters that are keys elsewhere, and a motto.
	await _tap(KEY_3)
	await _type("bach 12")
	if not _studio.is_open() or _studio.page != 2:
		return await _tear_down("typing did something else")
	await _tap(KEY_ENTER)
	await _wait(0.3)
	if _look().get("name") != "bach 12":
		return await _tear_down("the name is %s" % _look())
	await _tap(KEY_ESCAPE)
	if not _studio.is_open():
		return await _tear_down("Escape left the field and the mode")
	# Page 4: the first thing on the shelf, put down in front of the person, by hand to the left.
	await _tap(KEY_4)
	await _wait(0.2)
	await _tap(KEY_ENTER)
	await _wait(0.2)
	if not _studio.is_placing() or _player.is_held():
		return await _tear_down("nothing in the hand, focus on %s" % get_viewport().gui_get_focus_owner())
	var tries := 0
	while _studio.ghost.fault != "" and tries < 60:
		await _tap(KEY_LEFT if tries % 9 < 6 else KEY_DOWN)
		tries += 1
	if _studio.ghost.fault != "":
		return await _tear_down("no place in 60 steps: %s at %s" % [_studio.ghost.fault, _studio.ghost.at])
	await _tap(KEY_Q)
	var place := _studio.ghost.at
	await _tap(KEY_ENTER)
	await _wait(0.4)
	var things: Array = _look().get("props", [])
	if things.size() != 1 or _studio.is_placing() or Vector3(things[0]["pos"][0], things[0]["pos"][1], things[0]["pos"][2]).distance_to(place) > 0.01:
		return await _tear_down("it is not there: %s" % [things])
	if _room.props.node_of(things[0]["key"]) == null:
		return await _tear_down("it does not stand in the room")
	# Undo, whatever has the focus.
	await _tap(KEY_Z, 1, true)
	await _wait(0.4)
	if not (_look().get("props", []) as Array).is_empty():
		return await _tear_down("it was not taken back")
	# Page 5 and out.
	await _tap(KEY_5)
	await _tap(KEY_ESCAPE)
	await _wait(0.2)
	Bus.build_mode_changed.disconnect(note)
	if _studio.is_open() or _hud.mode != "play" or _player.is_held():
		return await _tear_down("it does not close")
	if said_modes != [[true, "s-docs"], [false, "s-docs"]]:
		return await _tear_down("told %s" % [said_modes])
	return await _tear_down()

func test_a_refusal_is_told_once_and_goes_back() -> String:
	await _set_up()
	_studio.open(_room)
	await _wait(0.2)
	var before := _room.accent
	_said.clear()
	# A room that the bridge does not have.
	Store.sessions.erase("s-docs")
	_studio.preview("accent", "#112233")
	await _wait(1.8)
	Store.sessions["s-docs"] = _room.session
	var bad := _said.filter(func(s: Array) -> bool: return s[1])
	if bad.is_empty() or bad.any(func(s: Array) -> bool: return (s[0] as String).begins_with("toast")):
		return await _tear_down("said %s" % [_said])
	if not _room.accent.is_equal_approx(before) or not _studio._draft.is_empty():
		return await _tear_down("the preview stayed: %s, not %s" % [_room.accent, before])
	return await _tear_down()

func test_sliders_run_ahead_and_are_saved_once() -> String:
	await _set_up()
	_studio.open(_room)
	var saved := {"n": 0}
	var count := func(_id: String, _l: Dictionary, _by: String) -> void: saved["n"] += 1
	Bus.look_changed.connect(count)
	for i in 12:
		_studio.preview("warmth", i * 0.05)
		await _wait(0.03)
	if saved["n"] != 0 or _look().has("warmth"):
		Bus.look_changed.disconnect(count)
		return await _tear_down("saved while the hand still moves")
	if _room.air.warmth <= 0.0:
		Bus.look_changed.disconnect(count)
		return await _tear_down("the room does not follow the slider")
	await _wait(0.8)
	Bus.look_changed.disconnect(count)
	if saved["n"] != 1 or not is_equal_approx(_look().get("warmth", 0.0), 0.55):
		return await _tear_down("%d times saved: %s" % [saved["n"], _look()])
	return await _tear_down()

func test_things_that_do_not_fit_stay_in_the_hand() -> String:
	await _set_up()
	_studio.open(_room)
	_studio.start_placing({"id": "barrel_01"})
	_studio._by_hand = true
	_studio.ghost.at = Vector3(0, 0, -1.4)
	_studio.ghost.step(Vector3.ZERO)
	if _studio.ghost.fault == "":
		return await _tear_down("a barrel in the doorway is fine?")
	_studio.put_down()
	await _wait(0.2)
	if not _studio.is_placing() or _look().has("props"):
		return await _tear_down("it was put down in the doorway")
	# On a wall: a clock over a desk fits, one in the doorway does not.
	_studio.stop_placing()
	_studio.start_placing({"id": "wall_clock"})
	_studio._by_hand = true
	_studio.ghost.aim(_room.to_global(Vector3(-3.0, 1.6, -3.0)), Vector3.LEFT)
	if _studio.ghost.fault != "" or absf(_studio.ghost.yaw - 90.0) > 0.1 or _studio.ghost.at.x > -_room.layout.inner_x + 1.2:
		return await _tear_down("the clock: \"%s\" at %s, %.0f degrees" % [_studio.ghost.fault, _studio.ghost.at, _studio.ghost.yaw])
	_studio.ghost.aim(_room.to_global(Vector3(0, 1.6, -4.0)), Vector3.BACK)
	if _studio.ghost.fault == "":
		return await _tear_down("a clock in the open door: \"%s\"" % _studio.ghost.fault)
	# A small thing on a desk stands on its top.
	_studio.stop_placing()
	_studio.start_placing({"id": "rubber_duck_toy"})
	_studio._by_hand = true
	var desk: Workstation = _room.stations()[0]
	var over := desk.global_transform * Vector3(-0.55, 1.7, 0.2)
	_studio.ghost.aim(over, (desk.global_transform * Vector3(-0.55, 0.78, -0.3)) - over)
	if _studio.ghost.at.y < 0.6 or _studio.ghost.fault != "":
		return await _tear_down("the duck: \"%s\" at %s" % [_studio.ghost.fault, _studio.ghost.at])
	over = desk.global_transform * Vector3(0.67, 1.7, 0.2)
	_studio.ghost.aim(over, (desk.global_transform * Vector3(0.67, 0.78, -0.27)) - over)
	if _studio.ghost.fault != "The telephone stands there.":
		return await _tear_down("a duck on the telephone: \"%s\"" % _studio.ghost.fault)
	return await _tear_down()

## In front of the bookcase and not in it, wherever the arrows take it.
func test_what_hangs_on_a_wall_is_seen() -> String:
	for theme: String in Palette.THEMES:
		await _set_up(theme)
		await get_tree().physics_frame
		_studio.open(_room)
		_studio.start_placing({"id": "wall_clock"})
		_studio._by_hand = true
		_studio.ghost.aim(_room.to_global(Vector3(-2.0, 2.3, -2.2)), Vector3.LEFT)
		for i in 12:
			var middle := _room.to_global(_studio.ghost.at + Vector3(0, Props.bounds("wall_clock").get_center().y, 0))
			var out := Basis(Vector3.UP, deg_to_rad(_studio.ghost.yaw)).z
			var hit := _room.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(middle + out * 0.9, middle - out * 1.2, 1))
			if hit.is_empty() or absf((middle - (hit["position"] as Vector3)).dot(out)) > 0.08:
				return await _tear_down("%s, step %d: the clock at %s, the wall at %s" % [theme, i, middle, hit.get("position")])
			_studio.ghost.step(Vector3(0, 0, -0.6))
		await _tear_down()
	return ""

func test_moving_and_removing() -> String:
	await _set_up()
	Net.look_set("s-docs", {"props": [{"key": "p1", "id": "barrel_01", "pos": [1.9, 0, -2.4], "yaw": 0, "scale": 1.0}]})
	await _wait(0.4)
	_studio.open(_room)
	await _room.restyle(_look())
	_studio.start_placing(_studio.thing("p1"))
	if _room.props.node_of("p1").visible:
		return await _tear_down("two barrels")
	await _tap(KEY_RIGHT, 2)
	if _studio.ghost.fault != "":
		return await _tear_down("a barrel is in its own way: " + _studio.ghost.fault)
	await _tap(KEY_ESCAPE)
	if not _room.props.node_of("p1").visible or _studio.is_placing():
		return await _tear_down("Escape does not put it back")
	_studio.start_placing(_studio.thing("p1"))
	await _tap(KEY_DELETE)
	await _wait(0.6)
	if not _studio.things().is_empty() or _room.props.node_of("p1") != null:
		return await _tear_down("it is still there")
	return await _tear_down()

## A browser keeps Escape while it holds the mouse, and that is so as long as a thing is in the hand.
func test_an_escape_that_the_browser_kept_puts_it_back() -> String:
	Settings.web = true
	await _set_up()
	Settings.web = false
	var state := {"has": true}
	_hud.web_mouse.holds = func() -> bool: return state["has"]
	_studio.open(_room)
	_studio.start_placing({"id": "barrel_01"})
	await _wait(0.1)
	state["has"] = false
	await _wait(0.3)
	var back := not _studio.is_placing() and _studio.is_open()
	return await _tear_down("" if back else "placing %s, open %s" % [_studio.is_placing(), _studio.is_open()])

## A click on what stands in the room picks it up, also when it is too small to have a body.
func test_the_mouse_picks_things_up() -> String:
	await _set_up()
	Net.look_set("s-docs", {"props": [{"key": "p1", "id": "barrel_01", "pos": [-1.2, 0, -5.0], "yaw": 0, "scale": 1.0}, {"key": "p2", "id": "garden_gnome", "pos": [0.4, 0, -5.0], "yaw": 0, "scale": 0.6}]})
	await _wait(0.4)
	await _room.restyle(_look())
	_studio.open(_room)
	for key: String in ["p1", "p2"]:
		var middle := _room.props.node_of(key).global_transform * Props.bounds(_studio.thing(key)["id"]).get_center()
		_player.look_toward(middle)
		await get_tree().physics_frame
		var from := _player.camera.global_position
		if _studio.thing_at(from, from.direction_to(middle)) != key:
			return await _tear_down("the line to %s meets \"%s\"" % [key, _studio.thing_at(from, from.direction_to(middle))])
		var at := _player.camera.unproject_position(middle)
		var m := InputEventMouseMotion.new()
		m.position = at
		_studio._unhandled_input(m)
		if _studio._pointed != key:
			return await _tear_down("%s is not lit up" % key)
		var b := InputEventMouseButton.new()
		b.position = at
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = true
		_studio._unhandled_input(b)
		if not _studio.is_placing() or _studio.ghost.key != key or _studio._pointed != "":
			return await _tear_down("%s is not in the hand" % key)
		_studio.stop_placing()
	return await _tear_down()

func test_reset_and_copy() -> String:
	await _set_up("great_hall")
	Net.look_set("s-api", {"theme": "observatory", "accent": "#FFD166", "name": "Night Shift", "props": [{"key": "p1", "id": "garden_gnome", "pos": [2.0, 0, -4.0]}]})
	Net.look_set("s-docs", {"name": "Quiet Please"})
	await _wait(0.3)
	_studio.open(_room)
	_studio.copy_from("s-api")
	await _wait(0.3)
	if _look().get("theme") != "observatory" or _look().get("name") != "Quiet Please" or (_look().get("props", []) as Array).size() != 1:
		return await _tear_down("copied %s" % _look())
	_studio.reset()
	await _wait(0.3)
	if not _look().is_empty():
		return await _tear_down("left: %s" % _look())
	await _room.restyle(_look())
	if _room.theme != "great_hall":
		return await _tear_down("not the first theme")
	return await _tear_down()

func test_every_thing_has_a_shelf_a_name_and_a_mount() -> String:
	var seen := {}
	for shelf: String in Kinds.SHELVES:
		for id: String in Kinds.SHELVES[shelf]:
			if seen.has(id) or not Props.catalog().has(id):
				return "%s: twice or not in the catalogue" % id
			seen[id] = true
			if Kinds.title_of(id).length() < 3 or Kinds.title_of(id).contains("_"):
				return "%s is called \"%s\"" % [id, Kinds.title_of(id)]
			var b := Props.bounds(id)
			if Kinds.mount_of(id) == Kinds.Mount.CEILING and b.end.y > 0.05:
				return "%s does not hang" % id
			if Kinds.mount_of(id) == Kinds.Mount.FLOOR and maxf(b.size.x, b.size.z) > 3.0:
				return "%s is too large for a room" % id
	return "" if seen.size() > 100 else "only %d things" % seen.size()

func test_pages_at_every_text_size() -> String:
	await _set_up()
	for s: float in [0.8, 1.0, 2.0]:
		for calm: bool in [false, true]:
			Settings.text_scale = s
			Settings.calm = calm
			_studio.open(_room)
			for i in 5:
				_studio.show_page(i)
				await get_tree().process_frame
				await get_tree().process_frame
				var focus := get_viewport().gui_get_focus_owner()
				if focus == null:
					return await _tear_down("page %d has no focus at %.1f" % [i + 1, s])
				var frame: Control = _studio.panel._frame
				if frame.size.x > 1010.0 or frame.get_combined_minimum_size().x > frame.size.x + 1.0:
					return await _tear_down("page %d is %.0f wide at %.1f" % [i + 1, frame.size.x, s])
			_studio.close()
			await get_tree().process_frame
	return await _tear_down()

func test_undo_goes_by_the_letter() -> String:
	var k := InputEventKey.new()
	k.pressed = true
	k.ctrl_pressed = true
	k.meta_pressed = true
	k.keycode = KEY_Z
	k.physical_keycode = KEY_Y   # a Swiss keyboard
	if not Keys.is_undo(k):
		return "Ctrl+Z on a Swiss keyboard"
	k.keycode = KEY_Y
	k.physical_keycode = KEY_Z
	return "Ctrl+Y undoes" if Keys.is_undo(k) else ""

## The session ends while somebody thinks about its name.
func test_a_name_for_a_room_that_goes_away_is_no_command() -> String:
	await _set_up()
	_studio.open(_room)
	await _tap(KEY_3)
	await _type("east w")
	if not get_viewport().gui_get_focus_owner() is LineEdit:
		return await _tear_down("no box to write in")
	await _wait(1.2)
	_room.free()
	_room = Room.new()
	await get_tree().process_frame
	await get_tree().process_frame
	var left := not _studio.is_open() and _hud.mode == "play"
	await _type("ing with a view")
	var did := "" if _hud.mode == "play" and not _hud.radio.is_open() and not _hud.quiet.is_writing() else "the letters did something: " + _hud.mode
	return await _tear_down(did if left else "build mode goes on without its room")
