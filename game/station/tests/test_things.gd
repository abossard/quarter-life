extends Node
## What TUIOS says about a pane or a session, and what then stands on the desk or hangs in the room.

const Samples := preload("res://station/dev/samples.gd")
const Cost := preload("res://station/dev/cost.gd")

var _desks: Array[Workstation] = []

## Puts a session with these windows into the Store and a desk for each of them into the world.
func _open(windows: Array, session := {}) -> Array[Workstation]:
	var s := {"id": "ts", "name": "ts", "windows": windows}.merged(session, true)
	for w: Dictionary in windows:
		w["session"] = "ts"
	Store.apply_world({"type": "world", "sessions": [s]})
	for w: Dictionary in windows:
		var ws := Workstation.new()
		add_child(ws)
		ws.position.x = _desks.size() * 2.4
		ws.setup(w, Color.ORANGE)
		_desks.append(ws)
	return _desks

func _close() -> void:
	for ws in _desks:
		ws.free()
	_desks.clear()
	Store.apply_world({"type": "world", "sessions": []})

## The same window with other values, sent the way the bridge does it.
func _tell(id: String, window := {}, agent := {}) -> void:
	var w := Store.window(id).duplicate(true)
	w.merge(window, true)
	if w["agent"] is Dictionary:
		(w["agent"] as Dictionary).merge(agent, true)
	Store.apply_window(w)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _is_there(ws: Workstation, id: String) -> bool:
	var n := ws._things.thing(id)
	return n in ws._things.present()

func test_messages_become_values() -> String:
	_open([Samples.window("w1"), Samples.window("w2")], {"branch": "main", "dirty": true, "worktree": true, "ports": [{"port": 5432, "window": "w1"}, {"port": 80, "window": "w1"}, {"port": 80, "window": "w1"}, {"port": 99, "window": "w2"}]})
	_tell("w1", {"checkpoints": 3, "recording": true, "hold": {"by": "w2", "reason": "later"}, "command": {"line": "make", "exit": 2}},
		{"queued": 2, "unread": 1, "context_percent": 41, "parent": "w2"})
	var f := DeskThings.read(Store.window("w1"))
	var out := ""
	var wanted := {"agent": true, "queued": 2, "unread": 1, "context": 41.0, "branch": "main", "dirty": true, "worktree": true, "checkpoints": 3, "recording": true, "ports": [80, 5432] as Array[int],
		"hold": {"by": "Ada Rebound", "reason": "later"}, "command": {"line": "make", "exit": 2}, "parent": "w2", "parent_name": "Ada Rebound", "children": 0}
	for k: String in wanted:
		if f[k] != wanted[k]: out = "%s is %s and not %s" % [k, f[k], wanted[k]]
	if DeskThings.read(Store.window("w2"))["children"] != 1: out = "the parent does not know its child"
	_tell("w1", {"branch": "fix/a"}, {"parent": "nobody-here"})
	f = DeskThings.read(Store.window("w1"))
	if f["branch"] != "fix/a" or f["dirty"]: out = "the branch of the window comes first"
	if f["parent"] != "" or f["parent_name"] != "nobody-here": out = "a parent that is not here has a name only"
	_close()
	return out

func test_nonsense_is_nothing() -> String:
	var out := ""
	for w: Dictionary in [{}, {"id": 4, "agent": [], "hold": "x", "command": 3, "checkpoints": "many", "recording": 1, "branch": 7},
			{"id": "z", "agent": {"queued": -4, "unread": "2", "context_percent": null, "parent": 5, "held_by": {}}, "hold": {}, "command": {"line": null}, "checkpoints": -1}]:
		var f := DeskThings.read(w)
		var nothing := DeskThings.NOTHING.duplicate(true)
		nothing["agent"] = f["agent"]
		if f != nothing: out = "%s gives %s" % [w, f]
	if DeskThings.read({"id": "z", "agent": {"context_percent": 4000}})["context"] != 100.0: out = "more than all of its memory"
	return out

func test_each_thing_comes_and_goes() -> String:
	var ws := _open([Samples.window("w1")])[0]
	var out := ""
	for id: String in ["mail", "candle", "rope", "register", "recorder", "rack", "ports", "team"]:
		if ws._things.thing(id) != null: out = "%s on a quiet desk" % id
	if not _is_there(ws, "tray"): out = "an agent has no in-tray"
	_tell("w1", {"checkpoints": 11, "recording": true, "hold": {"by": "x"}, "command": {"line": "ls", "exit": 0}}, {"queued": 3, "unread": 2, "context_percent": 0, "parent": "boss"})
	Store.apply_world({"type": "world", "sessions": [{"id": "ts", "name": "ts", "windows": [Store.window("w1")], "ports": [{"port": 1, "window": "w1"}, {"port": 2, "window": "w1"}, {"port": 3, "window": "w1"}, {"port": 4, "window": "w1"}]}]})
	for id: String in ["mail", "candle", "rope", "register", "recorder", "rack", "tray", "ports"]:
		if not _is_there(ws, id): out = "no %s" % id
	if (ws._things.thing("tray") as QueueTray).count != 3: out = "the pile"
	if ws.phone.waiting != 2: out = "the lamp of the telephone"
	if (ws._things.thing("rack") as CheckpointRack)._disks.multimesh.visible_instance_count > CheckpointRack.MOST: out = "too many disks"
	if (ws._things.thing("ports") as PortTubes).open_count() != 3: out = "pipes"
	if not (ws._things.thing("team") as TeamPennant)._tag.visible or (ws._things.thing("team") as TeamPennant).shown: out = "a parent elsewhere is a tag and no pennant"
	var agent: Dictionary = Store.window("w1")["agent"].merged({"queued": 0, "unread": 0, "context_percent": -1, "parent": ""}, true)
	var quiet := Samples.window("w1")
	quiet["agent"] = agent
	quiet["session"] = "ts"
	Store.apply_world({"type": "world", "sessions": [{"id": "ts", "name": "ts", "windows": [quiet]}]})
	for id: String in ["candle", "rope", "rack"]:
		if _is_there(ws, id): out = "%s stays" % id
	if (ws._things.thing("recorder") as PaneRecorder).recording: out = "it still records"
	if ws.phone.waiting != 0 or (ws._things.thing("tray") as QueueTray).count != 0 or (ws._things.thing("ports") as PortTubes).open_count() != 0: out = "something still waits"
	if (ws._things.thing("team") as TeamPennant)._tag.visible: out = "the tag stays"
	_close()
	return out

func test_the_candle_burns_down() -> String:
	var last := 1.0
	for p in range(0, 101, 5):
		var h := ContextCandle.height_of(p)
		if h > last or h <= 0.0: return "%d%% is %.3f m" % [p, h]
		last = h
	return "" if ContextCandle.height_of(95.0) < 0.02 and ContextCandle.height_of(0.0) > 0.18 else "neither tall nor a stub"

func test_many_quick_changes_end_right() -> String:
	var ws := _open([Samples.window("w1"), Samples.window("w2")])[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 240:
		_tell("w1", {"checkpoints": rng.randi_range(0, 12), "recording": rng.randf() < 0.5, "branch": "b/%d" % rng.randi_range(0, 3), "hold": {"by": "x%d" % (i % 3)} if rng.randf() < 0.5 else {}},
			{"queued": rng.randi_range(0, 9), "unread": rng.randi_range(0, 9), "context_percent": rng.randi_range(-1, 100), "parent": "w2" if rng.randf() < 0.5 else "",
			"state": Palette.STATES.keys()[rng.randi_range(0, 6)]})
		if i % 3 == 0:
			Bus.command_finished.emit("w1", i % 2, "step %d" % i)
		if i % 8 == 0:
			await get_tree().process_frame
	_tell("w1", {"checkpoints": 2, "recording": false, "hold": {}}, {"queued": 1, "unread": 4, "context_percent": 90, "parent": "w2", "state": "done"})
	await _wait(4.4)
	var out := ""
	var tray := ws._things.thing("tray") as QueueTray
	if tray._pile.multimesh.visible_instance_count != 1 or tray._loose.visible: out = "the in-tray"
	if (ws._things.thing("mail") as MailPile)._pile.multimesh.visible_instance_count != 4: out = "the letters"
	if absf((ws._things.thing("candle") as ContextCandle)._now - 90.0) > 0.01: out = "the candle"
	if (ws._things.thing("rack") as CheckpointRack)._disks.multimesh.visible_instance_count != 2: out = "the disks"
	for id: String in ["rope", "recorder"]:
		if (ws._things.thing(id) as DeskThing).body.visible: out = "%s stays" % id
	if ws._plate._shown != "done" or ws._plate._flap.rotation.x != 0.0: out = "the flap shows %s" % ws._plate._shown
	if ws.beacon.state != "done": out = "the beacon"
	if not (ws._things.thing("team") as TeamPennant).has_thread(): out = "no thread to the parent"
	if (ws._things.thing("register") as CommandRegister).rings != 80: out = "%d rings" % (ws._things.thing("register") as CommandRegister).rings
	if ws._whole.is_empty(): out = "the desk does not come to rest"
	_close()
	return out

func test_the_bell_rings_for_its_own_pane() -> String:
	var all := _open([Samples.window("w1"), Samples.window("w2", "shell")])
	Bus.command_finished.emit("w2", 0, "go build ./...")
	var out := ""
	if all[0]._things.thing("register") != null: out = "the neighbour rings"
	var r := all[1]._things.thing("register") as CommandRegister
	if r == null or r.rings != 1 or r.code != 0 or r.line != "go build ./...": out = "it did not ring"
	_tell("w2", {"command": {"line": "go build ./...", "exit": 0}})
	if r and r.rings != 1: out = "the same command rang twice"
	Bus.command_finished.emit("w2", 2, "go\nvet \u001b[31mx")
	if r and (r.rings != 2 or r.code != 2 or r._words.text.contains("\n") or r._words.text.contains("\u001b")): out = "the slip says %s" % r._words.text
	_close()
	return out

func test_sleep_and_waking() -> String:
	var long_ago := Store.now_ms() - Settings.sleep_after * 1000.0 - 5000.0
	var ws := _open([Samples.window("w1", "agent", "idle")])[0]
	ws.screen.show_screen(Samples.dense())
	_tell("w1", {}, {"context_percent": 30, "state_since": Store.now_ms() - Settings.sleep_after * 1000.0 + 700.0})
	var out := ""
	if ws.is_asleep(): out = "too early"
	# Nobody sends a message when somebody falls asleep. That goes by the real clock, and the clock of the tests runs ahead of it.
	var end := Time.get_ticks_msec() + 20000
	while not ws.is_asleep() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	if not ws.is_asleep(): out = "it never sleeps"
	if ws.beacon.state != "off" or ws._plate.state != "asleep" or ws.screen.showing() != TerminalScreen.SAVER: out = "the beacon or the screen"
	if (ws._things.thing("candle") as ContextCandle).burning: out = "the candle burns"
	Bus.terminal_opened.emit("w1")
	if ws.screen.showing() != TerminalScreen.PANE: out = "who reads the pane sees the screen saver"
	Bus.terminal_closed.emit("w1")
	if ws.screen.showing() != TerminalScreen.SAVER: out = "no screen saver after reading"
	await _wait(2.6)
	if absf(ws._light - Workstation.NIGHT) > 0.01: out = "the lamp is at %.2f" % ws._light
	_tell("w1", {}, {"state": "working", "state_since": Store.now_ms()})
	if ws.is_asleep() or ws.beacon.state != "working" or ws.screen.showing() != TerminalScreen.PANE or not (ws._things.thing("candle") as ContextCandle).burning: out = "it does not wake: %s %s %d" % [ws.is_asleep(), ws.beacon.state, ws.screen.showing()]
	await _wait(0.8)
	if absf(ws._light - 1.0) > 0.01: out = "the lamp stays low"
	_tell("w1", {}, {"state": "done", "state_since": long_ago, "finished_unread": true})
	if ws.is_asleep(): out = "nobody saw the result yet"
	_close()
	return out

func test_calm_holds_still() -> String:
	Settings.calm = true
	Settings.changed.emit("calm")
	var ws := _open([Samples.window("w1", "agent", "needs_input")])[0]
	var out := ""
	for state: String in Palette.STATES:
		ws.set_state(state)
		if ws.beacon.is_processing(): out = "the beacon moves for %s" % state
		if ws.beacon._beam != null: out = "a beam turns"
	ws.set_state("errored")
	for i in 40:
		ws._fx._process(0.1)
	if ws._fx._flash and ws._fx._flash.visible and ws._fx._flash.light_energy > 3.0: out = "sparks"
	if ws.screen._mat.get_shader_parameter("calm") != 1.0: out = "the screen flickers"
	Settings.calm = false
	Settings.changed.emit("calm")
	ws.set_state("needs_input")
	if ws.beacon._beam == null or not ws.beacon.is_processing(): out = "it stays calm"
	_close()
	return out

func test_the_plate_of_a_pane_without_an_agent() -> String:
	var ws := _open([Samples.window("w1", "process")])[0]
	var out := ""
	if ws._plate.state != "running" or ws.beacon.state != "off": out = "%s, %s" % [ws._plate.state, ws.beacon.state]
	_tell("w1", {"exited": true})
	if ws._plate.state != "ended": out = "it still runs"
	_tell("w1", {"exited": false, "kind": "shell"})
	if ws._plate.state != "shell": out = "no shell"
	_close()
	return out

func test_states_differ_without_colour() -> String:
	var shapes := {}
	var words := {}
	for state: String in Palette.STATES:
		shapes[NamePlate.SHAPES.get(state, 0)] = true
		words[Palette.state_label(state)] = true
	return "" if shapes.size() == Palette.STATES.size() and words.size() == Palette.STATES.size() and not shapes.has(0) else "%d shapes, %d words" % [shapes.size(), words.size()]

func test_long_names_keep_both_ends() -> String:
	var long := "feat/retry-with-exponential-backoff-and-full-jitter-1234"
	var short := NamePlate.shorten(long, StationKit.SIGN, 64, 700.0)
	if StationKit.SIGN.get_string_size(short, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x > 700.0: return "too wide"
	if not short.begins_with("feat/retry") or not short.ends_with("1234") or not short.contains("\u2026"): return short
	return "" if NamePlate.shorten("main", StationKit.SIGN, 64, 700.0) == "main" else "main was cut"

func test_a_desk_at_rest_is_cheap_and_whole() -> String:
	var ws := _open([Samples.everything(Samples.window("w1")), Samples.window("w2")])[0]
	var before := Cost.of(ws)
	await _wait(1.9)
	var after := Cost.of(ws)
	var out := ""
	if after.x > 52 or after.y > 2: out = "%d surfaces, %d lights" % [after.x, after.y]
	if after.x > before.x - 12: out = "only %d fewer" % (before.x - after.x)
	var whole := AABB()
	for mi in ws._whole:
		whole = whole.merge(mi.mesh.get_aabb())
	if whole.size.x < 1.8 or whole.end.y > 3.0: out = "the whole is %s" % whole
	_tell("w1", {}, {"unread": 9})
	_tell("w1", {"recording": false})
	await _wait(3.2)
	if not ws._whole.is_empty(): out = "a thing left and the old mesh is still drawn"
	for mi in ws._hidden:
		if not mi.visible: out = "a part is lost"
	_close()
	return out

func test_clutter_makes_room_and_returns() -> String:
	var ws := _open([Samples.window("w1")])[0]
	var out := ""
	var pencils: Array = ws._set.spots.get("pencils", [])
	if pencils.is_empty() or not pencils[0].visible: out = "no pencils"
	await _wait(1.6)
	_tell("w1", {}, {"context_percent": 20})
	if pencils[0].visible: out = "the candle stands in the pencils"
	await _wait(1.6)
	_tell("w1", {}, {"context_percent": 21})
	if pencils[0].visible: out = "they came back while the candle burns"
	_tell("w1", {}, {"context_percent": -1})
	if not pencils[0].visible: out = "they did not come back"
	_close()
	return out

func test_a_team_in_one_room() -> String:
	var a := Samples.window("w1")
	var b := Samples.window("w2")
	var c := Samples.window("w3")
	a["agent"]["name"] = "planner"
	b["agent"]["parent"] = "planner"
	c["agent"]["parent"] = "w1"
	var all := _open([a, b, c])
	await get_tree().process_frame
	await get_tree().process_frame
	var out := ""
	var lead := all[0]._things.thing("team") as TeamPennant
	if lead == null or not lead.leads or lead.has_thread(): out = "the parent"
	for i: int in [1, 2]:
		var t := all[i]._things.thing("team") as TeamPennant
		if t == null or not t.shown or not t.has_thread() or t._colour != lead._colour: out = "child %d" % i
	Store.apply_world({"type": "world", "sessions": [{"id": "ts", "name": "ts", "windows": [Store.window("w2"), Store.window("w3")]}]})
	all[0].free()
	_desks.remove_at(0)
	await get_tree().process_frame
	await get_tree().process_frame
	if (_desks[0]._things.thing("team") as TeamPennant).has_thread(): out = "a thread to nobody"
	_close()
	return out

func test_desks_that_fold_with_everything_on() -> String:
	var ws := _open([Samples.everything(Samples.window("w1"))])[0]
	ws.deploy()
	await _wait(0.4)
	_tell("w1", {"recording": false, "checkpoints": 0}, {"queued": 1})
	ws.fold()
	await _wait(0.2)
	ws._stop_moving()
	_close()
	return ""

## The shared table has an end. What comes after it must keep its own colours and leave those of the others alone.
func test_more_materials_than_the_table_holds() -> String:
	var brass := StationKit.surface("brass")
	var rows := StationKit._rows
	StationKit._rows = StationKit.ROWS
	var last := StationKit._table.get_pixel(0, StationKit.ROWS - 1)
	var late := StationKit.aged("brass", Color(0.9, 0.1, 0.8))
	var out := ""
	if late.has_meta("row") or StationKit.is_shared(late): out = "it says that it is in the table"
	if StationKit._table.get_pixel(0, StationKit.ROWS - 1) != last: out = "it wrote over the last row"
	var pack := StationPack.new()
	var box := BoxMesh.new()
	pack.add(box, 0, brass)
	pack.add(box, 0, late)
	pack.add(box, 0, late)
	var whole := pack.commit()
	if whole.get_surface_count() != 2 or whole.surface_get_material(1) != late: out = "the pack lost it"
	StationKit._rows = rows
	StationKit._materials.erase(StationKit._materials.find_key(late))
	return out

## A surface that the engine refuses is simply not there, as once with an instrument whose points carry more than usual.
func test_no_prop_is_lost_in_the_pack() -> String:
	var lost := ""
	for id: String in Props.catalog():
		var one := StationKit.prop(id) as MeshInstance3D
		if one.mesh == null or one.mesh.get_surface_count() == 0:
			lost += id + " "
		one.free()
	return "" if lost == "" else "nothing is left of " + lost

## The graphics card finishes everything before it says what a mesh is made of. So nobody asks it twice, and not for what a pack has made.
func test_a_mesh_is_read_back_once() -> String:
	var brass := StationKit.surface("brass")
	var box := BoxMesh.new()
	var pack := StationPack.new()
	StationPack.asked = 0
	for i in 3:
		pack.add(box, 0, brass, Transform3D(Basis.IDENTITY, Vector3(i * 2.0, 0, 0)))
	var three := pack.commit()
	var more := StationPack.new()
	more.add(three, 0, three.surface_get_material(0), Transform3D(Basis.IDENTITY, Vector3(0, 5, 0)))
	if StationPack.asked != 1:
		return "asked %d times" % StationPack.asked
	var got := more.commit(false).get_aabb()
	if not got.is_equal_approx(AABB(Vector3(-0.5, 4.5, -0.5), Vector3(5, 1, 1))):
		return "the pack is at %s" % got
	box.size = Vector3(4, 1, 1)
	var wide := StationPack.new()
	wide.add(box, 0, brass)
	if not is_equal_approx(wide.commit().get_aabb().size.x, 4.0):
		return "a box that has changed is taken as it was"
	return ""
