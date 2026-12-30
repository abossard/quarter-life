extends Node
## The world as the bridge last described it. Read it from anywhere; only `Net` writes to it.

var world := {"rev": 0, "sessions": []}
var hello := {}
var sessions := {}   ## id -> session
var windows := {}    ## id -> window
var screens := {}    ## window id -> last screen
var prompts := {}    ## window id -> open prompt
var manager := {"mode": "off"}   ## last `manager` message
var looks := {}      ## session id -> look
var clock_offset := 0.0   ## a fixture sets this, so that ages do not depend on the day
var film_ms := 0.0        ## the time of day in a film, which runs with the pictures and not with the clock on the wall; 0: no film

var played := 0.0         ## seconds of game time, for what beats and sways: a film is drawn far slower than it runs

func _process(delta: float) -> void:
	played += delta

func now_ms() -> float:
	return film_ms if film_ms > 0.0 else Time.get_unix_time_from_system() * 1000.0 + clock_offset

## The world comes from a recording: no TUIOS, no agents, and nobody who hears.
func is_recorded() -> bool:
	return hello.get("recorded", false)

func session(id: String) -> Dictionary:
	return sessions.get(id, {})

func window(id: String) -> Dictionary:
	return windows.get(id, {})

func agent(window_id: String) -> Dictionary:
	var a: Variant = window(window_id).get("agent")
	return a if a is Dictionary else {}

func agents() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w: Dictionary in windows.values():
		if w.get("agent") is Dictionary:
			out.append(w)
	return out

## The name to say and to show first. The real one is real_name_of; show both when they differ.
func name_of(window_id: String) -> String:
	if window_id == "manager":
		return manager.get("name", "Manager")
	var a := agent(window_id)
	if a.get("display_name", "") != "":
		return a["display_name"]
	return real_name_of(window_id)

func real_name_of(window_id: String) -> String:
	var a := agent(window_id)
	if a.get("name", "") != "":
		return a["name"]
	return window(window_id).get("title", "someone")

func look(session_id: String) -> Dictionary:
	return looks.get(session_id, {})

func apply_look(session_id: String, l: Dictionary, by: String) -> void:
	if looks.get(session_id, {}) == l:
		return
	looks[session_id] = l
	Bus.look_changed.emit(session_id, l, by)

## Takes a `world` message, stores it and tells the difference through Bus.
func apply_world(msg: Dictionary) -> void:
	var old_sessions := sessions
	var old_windows := windows
	world = msg
	sessions = {}
	windows = {}
	for s: Dictionary in msg.get("sessions", []):
		sessions[s["id"]] = s
		for w: Dictionary in s.get("windows", []):
			windows[w["id"]] = w
	for id: String in old_windows:
		if not windows.has(id):
			screens.erase(id)
			prompts.erase(id)
			Bus.window_removed.emit(id, old_windows[id].get("session", ""))
		elif _has_moved(old_windows[id], windows[id]):
			# It left one room and comes into another. What it shows and asks stays.
			Bus.window_removed.emit(id, old_windows[id].get("session", ""))
	for id: String in old_sessions:
		if not sessions.has(id):
			Bus.session_removed.emit(id)
	for id: String in sessions:
		if not old_sessions.has(id):
			Bus.session_added.emit(sessions[id])
		elif _head(old_sessions[id]) != _head(sessions[id]):
			Bus.session_changed.emit(sessions[id])
	for id: String in windows:
		if not old_windows.has(id) or _has_moved(old_windows[id], windows[id]):
			Bus.window_added.emit(windows[id])
			if old_windows.has(id):
				_agent_diff(old_windows[id], windows[id])
		elif old_windows[id] != windows[id]:
			_window_diff(old_windows[id], windows[id])
	for id: String in looks.keys():
		if not sessions.has(id):
			looks.erase(id)
	for id: String in sessions:
		if sessions[id].has("look"):
			apply_look(id, sessions[id]["look"], "default")
	Bus.world_changed.emit(world)

func _has_moved(old: Dictionary, new: Dictionary) -> bool:
	return old.get("session", "") != new.get("session", "")

func apply_window(w: Dictionary) -> void:
	var id: String = w["id"]
	if not windows.has(id):
		return
	var old: Dictionary = windows[id]
	_replace(id, w)
	_window_diff(old, w)

func apply_agent(window_id: String, a: Variant) -> void:
	if not windows.has(window_id):
		return
	var old: Dictionary = windows[window_id]
	var w := old.duplicate()
	w["agent"] = a
	w["kind"] = "agent" if a is Dictionary else ("process" if w.get("kind") == "agent" else w.get("kind"))
	_replace(window_id, w)
	_window_diff(old, w)

func _replace(id: String, w: Dictionary) -> void:
	windows[id] = w
	var s: Dictionary = sessions.get(w.get("session", ""), {})
	var list: Array = s.get("windows", [])
	for i in list.size():
		if list[i]["id"] == id:
			list[i] = w

func _agent_diff(old: Dictionary, new: Dictionary) -> void:
	var a: Variant = old.get("agent")
	var b: Variant = new.get("agent")
	if a != b:
		var previous: String = a["state"] if a is Dictionary else ""
		Bus.agent_changed.emit(new["id"], b if b is Dictionary else {}, previous)

func _window_diff(old: Dictionary, new: Dictionary) -> void:
	_agent_diff(old, new)
	var x := old.duplicate()
	var y := new.duplicate()
	x.erase("agent")
	y.erase("agent")
	if x != y:
		Bus.window_changed.emit(new)

func _head(s: Dictionary) -> Dictionary:
	var h := s.duplicate()
	h.erase("windows")
	h.erase("look")
	return h
