extends Node3D
## The keep follows a daemon that never holds still: whatever TUIOS says and whenever it says it, in the end there is a room for
## every session and a desk for every window, nobody else has one, and the person has not fallen out of the world.

const STATES: Array[String] = ["working", "needs_input", "idle", "done", "errored"]

## What TUIOS has, and how the bridge tells it: a whole world when rooms or windows come, go or move, else one window.
class Daemon:
	var dice := RandomNumberGenerator.new()
	var sessions := []
	var count := 0

	func open_session(windows := 1, space := "") -> Dictionary:
		count += 1
		var s := {"id": "s%d" % count, "name": "castle-%d" % count, "label": "Castle %d" % count, "space": space, "host": "", "accent": "#ffaa55", "rank": count, "windows": []}
		sessions.append(s)
		for i in windows:
			open_window(s)
		return s

	func open_window(s: Dictionary, kind := "") -> Dictionary:
		count += 1
		var w := {"id": "w%d" % count, "session": s["id"], "title": "pane %d" % count, "workspace": 1 + count % 3}
		(s["windows"] as Array).append(w)
		set_kind(w, kind if kind != "" else ["agent", "shell", "process"][dice.randi() % 3])
		return w

	func set_kind(w: Dictionary, kind: String) -> void:
		w["kind"] = kind
		w["agent"] = {"name": "ada-%s" % w["id"], "state": STATES[dice.randi() % 5], "state_since": 1} if kind == "agent" else null

	func tell_world() -> void:
		Store.apply_world({"type": "world", "rev": count, "sessions": sessions.duplicate(true)})

	func tell_window(w: Dictionary) -> void:
		var now := w.duplicate(true)
		if now["agent"] != null and Store.window(w["id"]).get("kind") == "agent":
			Store.apply_agent(w["id"], now["agent"])
		else:
			Store.apply_window(now)

	func any(list: Array) -> Variant:
		return list[dice.randi() % list.size()] if list else null

## Hears what goes wrong in a script while nobody waits for it.
class Ear extends Logger:
	var errors := PackedStringArray()
	func _log_error(function: String, file: String, line: int, _code: String, why: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			errors.append("%s in %s (%s:%d)" % [why, function, file, line])

var d: Daemon
var level: Level
var p: Player
var _lowest := 0.0
var _rebuilt := 0
var _ear := Ear.new()

## The clock runs four times as fast, with steps of the same length.
func _init() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.max_physics_steps_per_frame = 32
	Engine.time_scale = 4.0
	OS.add_logger(_ear)

func _exit_tree() -> void:
	OS.remove_logger(_ear)
	Input.action_release("move_forward")
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	Engine.time_scale = 1.0

func _physics_process(_delta: float) -> void:
	if p:
		_lowest = minf(_lowest, p.global_position.y)

func _start(dice := 1) -> void:
	d = Daemon.new()
	d.dice.seed = dice
	Store.apply_world({"type": "world", "rev": 0, "sessions": []})

func _build() -> void:
	_rebuilt = 0
	level = Level.new()
	level.room_rebuilt.connect(func(_id: String) -> void: _rebuilt += 1)
	add_child(level)
	await level.build()

func _enter() -> void:
	p = Player.new()
	add_child(p)
	p.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 12.0)))
	_lowest = 0.0

func _end() -> void:
	Input.action_release("move_forward")
	if p:
		p.queue_free()
		p = null
	level.queue_free()
	await _pass(0.3)

func _pass(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _until(what: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await get_tree().physics_frame
	return false

func _is_quiet() -> bool:
	return level._busy.is_empty() and level._rooms.size() == Store.sessions.size() and level._rooms.values().all(func(r: Room) -> bool: return not r.is_restyling())

## What is different between the keep and the store, or "".
func _fault() -> String:
	for id: String in Store.sessions:
		if level.room(id) == null: return "%s has no room" % id
	var rooms := level.get_children().filter(func(n: Node) -> bool: return n is Room and not n.is_queued_for_deletion())
	if rooms.size() != Store.sessions.size(): return "%d rooms for %d sessions" % [rooms.size(), Store.sessions.size()]
	if level.plan._where.size() != Store.sessions.size(): return "the plan has %s" % [level.plan._where.keys()]
	for r: Room in rooms:
		var s := Store.session(r.session["id"])
		var id: String = s["id"]
		var wrong := _fault_of_room(r, s["windows"])
		if wrong != "": return "%s: %s" % [id, wrong]
		var door := level.portal(id)
		if door == null or door.session_id != id or door.mode != RoomPortal.Mode.LIVE: return "the door of %s is not live" % id
		if r.global_position.distance_to(door.global_position) > 1.5: return "the room of %s is not behind its door" % id
		if not _words(door).contains(str(s["label"]).to_lower()): return "the door of %s says %s" % [id, _words(door)]
		if r.session.get("label") != s["label"]: return "the room of %s is called %s" % [id, r.session.get("label")]
	return ""

func _fault_of_room(r: Room, windows: Array) -> String:
	var seated := 0
	var waiting := r.layout.left_over.map(func(w: Dictionary) -> String: return w["id"])
	for w: Dictionary in windows:
		var ws := r.station(w["id"])
		if ws == null:
			if not w["id"] in waiting: return "%s has no desk and does not wait" % w["id"]
			if w["kind"] == "agent" and r.stations().any(func(x: Workstation) -> bool: return x.kind != "agent"): return "%s waits although others with nobody at them have a desk" % w["id"]
			continue
		seated += 1
		if w["id"] in waiting: return "%s has a desk and waits" % w["id"]
		if ws.kind != w["kind"]: return "%s is a %s, not a %s" % [w["id"], ws.kind, w["kind"]]
		var name: String = w["agent"]["name"] if w["agent"] else w["title"]
		if ws._plate._written.is_empty() or ws._plate._written[0] != name: return "the plate of %s says %s" % [name, ws._plate._written]
	if seated != mini(windows.size(), RoomLayout.MOST): return "%d desks for %d windows" % [seated, windows.size()]
	if waiting.size() != windows.size() - seated: return "%s wait" % [waiting]
	var desks := r.get_children().filter(func(n: Node) -> bool: return n is Workstation and not n.is_queued_for_deletion())
	return "" if desks.size() == seated else "%d desks stand there, %d are in use" % [desks.size(), seated]

func _words(door: RoomPortal) -> String:
	var out := PackedStringArray()
	for m: MeshInstance3D in door.find_children("*", "MeshInstance3D", true, false):
		if m.mesh is TextMesh and not m.is_queued_for_deletion():
			out.append((m.mesh as TextMesh).text.to_lower())
		out.append_array(m.get_meta(&"words", PackedStringArray()))   # letters that were welded into one mesh
	return " ".join(out).to_lower()

## Waits until nothing moves any more, looks, and looks once more after a while in which nothing may happen.
func _verdict(seconds := 90.0) -> String:
	var came := await _until(_is_quiet, seconds)
	if not _ear.errors.is_empty():
		return _ear.errors[0]
	if not came:
		return "it never comes to rest: busy %s, %d rooms for %d sessions" % [level._busy.keys(), level._rooms.size(), Store.sessions.size()]
	await _pass(3.0)
	var built := _rebuilt
	var wrong := _fault()
	await _pass(4.0)
	if wrong == "" and _rebuilt != built: wrong = "a room is built again although nothing happened"
	return wrong if wrong != "" else _fault()

func test_whatever_the_daemon_does() -> String:
	for dice: int in [1, 2, 3]:
		_start(dice)
		for i in 5: d.open_session(d.dice.randi_range(1, 7), ["", "north", "south"][i % 3])
		d.open_session(19)
		d.tell_world()
		# It does not wait until the keep stands.
		var building := {"on": true}
		(func() -> void:
			while building["on"]:
				await _pass(d.dice.randf_range(0.05, 0.6))
				if building["on"]: _something_happens()).call()
		await _build()
		building["on"] = false
		_enter()
		for i in 70:
			_something_happens()
			_wander()
			await _pass([0.0, 0.05, 0.4, 1.5][d.dice.randi() % 4])
		Input.action_release("move_forward")
		p.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 12.0)))
		var wrong := await _verdict()
		if _lowest < -0.6: wrong = "the person was at height %.1f" % _lowest
		await _end()
		if wrong != "": return "dice %d: %s" % [dice, wrong]
	return ""

func _something_happens() -> void:
	var s: Variant = d.any(d.sessions)
	var w: Variant = d.any(s["windows"]) if s else null
	var what := d.dice.randf()
	if s == null or what < 0.06:
		if d.sessions.size() < 9: d.open_session(d.dice.randi_range(0, 6), ["", "north", "south"][d.dice.randi() % 3])
	elif what < 0.11:
		d.sessions.erase(s)
	elif what < 0.33:
		for i in d.dice.randi_range(1, 4): d.open_window(s)
	elif what < 0.36 or w == null:
		while (s["windows"] as Array).size() < 23: d.open_window(s)
	elif what < 0.55:
		for i in d.dice.randi_range(1, 5): (s["windows"] as Array).erase(d.any(s["windows"]))
	elif what < 0.66:
		var to: Dictionary = d.any(d.sessions)
		(s["windows"] as Array).erase(w)
		(to["windows"] as Array).append(w)
		w["session"] = to["id"]
	elif what < 0.72:
		d.count += 1
		s["label"] = "Renamed %d" % d.count
	elif what < 0.75:
		s["space"] = d.any(["", "north", "south"])
	elif what < 0.80:
		Store.apply_look(s["id"], {"theme": d.any(["foundry", "archive", ""]), "accent": d.any(["#46E3B7", ""])}, "person")
		return
	elif what < 0.82:
		# The daemon starts again, and has some of what it had, with the same names or none at all.
		d.sessions = d.sessions.filter(func(_s: Dictionary) -> bool: return d.dice.randf() < 0.6)
		for x: Dictionary in d.sessions:
			if d.dice.randf() < 0.5:
				d.count += 1
				x["id"] = "s%d" % d.count
				for y: Dictionary in x["windows"]:
					d.count += 1
					y["id"] = "w%d" % d.count
					y["session"] = x["id"]
	else:
		if d.dice.randf() < 0.5: w["title"] = "pane %d" % d.dice.randi_range(1000, 9999)
		else: d.set_kind(w, d.any(["agent", "shell", "process"]))
		if Store.windows.has(w["id"]): d.tell_window(w)
		return
	d.tell_world()

## The person walks about, mostly where something is about to change.
func _wander() -> void:
	var how := d.dice.randf()
	if how < 0.35 and not level.rooms().is_empty():
		var r: Room = d.any(level.rooms())
		var at := level.door_transform(r.session["id"])
		p.place(at.translated_local(Vector3(0, 0, d.dice.randf_range(-1.6, 0.0))))
		Input.action_press("move_forward")
	elif how < 0.5:
		Input.action_release("move_forward")
	elif how < 0.6:
		p.place(p.global_transform.rotated_local(Vector3.UP, PI))

func _tell_and_look() -> String:
	d.tell_world()
	return await _verdict()

## Twenty desks and more windows: people sit, empty shells wait, and whoever closes a window makes room for the next.
func test_people_before_empty_shells() -> String:
	_start()
	var s := d.open_session(0)
	d.tell_world()
	await _build()
	for i in 22: d.open_window(s, "shell" if i % 4 else "process")
	var wrong := await _tell_and_look()
	var rebuilt := _rebuilt
	if wrong == "" and rebuilt == 0: wrong = "the room did not grow"
	var r := level.room(s["id"])
	# Somebody reads one of the shells, and it stays.
	var reading: String = r.stations().filter(func(x: Workstation) -> bool: return x.kind == "shell")[0].window_id
	Bus.terminal_opened.emit(reading)
	var ada := d.open_window(s, "agent")
	if wrong == "": wrong = await _tell_and_look()
	if wrong == "" and r.station(ada["id"]) == null: wrong = "a new agent has no desk"
	# Somebody starts to work in a shell without a desk.
	var waits: Dictionary = r.layout.left_over[-1]
	for w: Dictionary in s["windows"]:
		if w["id"] == waits["id"]:
			d.set_kind(w, "agent")
			d.tell_window(w)
	if wrong == "": wrong = await _verdict()
	if wrong == "" and r.station(waits["id"]) == null: wrong = "who began to work has no desk"
	if wrong == "" and r.station(reading) == null: wrong = "the desk of the shell that somebody reads is gone"
	Bus.terminal_closed.emit(reading)
	# All others become people, too: then everybody else waits, the programs last.
	for w: Dictionary in s["windows"].slice(0, 18):
		d.set_kind(w, "agent")
		d.tell_window(w)
	if wrong == "": wrong = await _verdict()
	while wrong == "" and (s["windows"] as Array).size() > 17:
		(s["windows"] as Array).pop_front()
		wrong = await _tell_and_look()
	if wrong == "" and _rebuilt != rebuilt: wrong = "built %d times" % _rebuilt
	await _end()
	return wrong

## Loading takes a while, and so does a new room. TUIOS does not wait for it.
func test_what_happens_during_the_building() -> String:
	_start()
	var a := d.open_session(2)
	var b := d.open_session(1)
	var c := d.open_session(3)
	var gone := d.open_session(1)
	d.tell_world()
	var step := {"n": 0}
	var news := func(stage: String, _f: float, _d: String) -> void:
		if not stage.begins_with("Furnishing"): return
		step["n"] += 1
		if step["n"] != 3: return
		(a["windows"] as Array).remove_at(0)
		d.open_window(a, "agent")
		b["label"] = "Another name"
		c["windows"][0]["title"] = "another title"
		d.sessions.erase(gone)
		d.open_session(2)
		d.tell_world()
	Bus.build_progress.connect(news)
	await _build()
	Bus.build_progress.disconnect(news)
	var wrong := await _verdict()
	if wrong != "": wrong = "after loading, " + wrong
	# The same while a room is built for a session that came later.
	var late := d.open_session(4)
	d.tell_world()
	await _until(func() -> bool: return level.get_children().any(func(n: Node) -> bool: return n is Room and (n as Room).session["id"] == late["id"]), 20.0)
	(late["windows"] as Array).remove_at(1)
	late["label"] = "Late name"
	if wrong == "":
		wrong = await _tell_and_look()
		if wrong != "": wrong = "in a new room, " + wrong
	await _end()
	return wrong

func test_a_window_moves_to_another_room() -> String:
	_start()
	var a := d.open_session(2)
	var b := d.open_session(1)
	d.tell_world()
	await _build()
	var w: Dictionary = a["windows"].pop_front()
	w["session"] = b["id"]
	(b["windows"] as Array).append(w)
	var wrong := await _tell_and_look()
	if wrong == "" and (level.station(w["id"]) == null or level.station(w["id"]) != level.room(b["id"]).station(w["id"])): wrong = "its desk is not in the new room"
	await _end()
	return wrong

## A room gets a new look and too many windows at once, and while it waits for the look the session ends.
func test_a_session_ends_while_its_room_changes() -> String:
	_start()
	var s := d.open_session(1)
	d.open_session(1)
	d.tell_world()
	await _build()
	level.room(s["id"]).restyle({"theme": "foundry" if level.room(s["id"]).theme != "foundry" else "glasshouse"})
	for i in 14:
		d.open_window(s, "agent")
	d.tell_world()
	var waits := await _until(func() -> bool: return level._busy.has(s["id"]) and level.room(s["id"]).is_restyling(), 5.0)
	await _pass(0.1)
	d.sessions.erase(s)
	var wrong := await _tell_and_look() if waits else "the room does not wait for its new look"
	await _end()
	return wrong

## The session ends while the person stands at the open door, and they walk on.
func test_nobody_is_walled_in() -> String:
	var wrong := ""
	for wait: float in [0.0, 0.3, 0.6, 0.9]:
		_start()
		var s := d.open_session(2)
		d.tell_world()
		await _build()
		_enter()
		var at := level.door_transform(s["id"])
		p.place(at.translated_local(Vector3(0, 0, -1.6)))
		await _until(func() -> bool: return level.portal(s["id"]).open_amount >= 1.0, 8.0)
		d.sessions.clear()
		d.tell_world()
		await _pass(wait)
		Input.action_press("move_forward")
		await _pass(0.7)
		Input.action_release("move_forward")
		await _pass(3.0)
		var inside := level.room_at(p.global_position) != null
		if inside:
			# The door is open for them, and they walk out again.
			p.place(p.global_transform.rotated_local(Vector3.UP, PI))
			Input.action_press("move_forward")
			await _until(func() -> bool: return level.room_at(p.global_position) == null, 8.0)
			Input.action_release("move_forward")
		if not await _until(func() -> bool: return level.rooms().is_empty(), 30.0): wrong = "the room never closes"
		await _pass(2.0)
		if _lowest < -0.6: wrong = "the person was at height %.1f" % _lowest
		if absf(p.global_position.x) > 25.0 or absf(p.global_position.z) > 25.0 or level.room_at(p.global_position): wrong = "the person is at %s" % p.global_position
		await _end()
		if wrong != "": return "%.1f s after the end: %s" % [wait, wrong]
	return ""
