extends Node
## The world as the bridge last described it. Read it from anywhere; only `Net` writes to it.

var world := {"rev": 0, "sessions": []}
var hello := {}
var sessions := {}   ## id -> session
var windows := {}    ## id -> window
var screens := {}    ## window id -> last screen
var prompts := {}    ## window id -> open prompt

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

func name_of(window_id: String) -> String:
	var a := agent(window_id)
	if a.get("name", "") != "":
		return a["name"]
	return window(window_id).get("title", "someone")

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
	for id: String in old_sessions:
		if not sessions.has(id):
			Bus.session_removed.emit(id)
	for id: String in sessions:
		if not old_sessions.has(id):
			Bus.session_added.emit(sessions[id])
		elif _head(old_sessions[id]) != _head(sessions[id]):
			Bus.session_changed.emit(sessions[id])
	for id: String in windows:
		if not old_windows.has(id):
			Bus.window_added.emit(windows[id])
		elif old_windows[id] != windows[id]:
			_window_diff(old_windows[id], windows[id])
	Bus.world_changed.emit(world)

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

func _window_diff(old: Dictionary, new: Dictionary) -> void:
	var a: Variant = old.get("agent")
	var b: Variant = new.get("agent")
	if a != b:
		var previous: String = a["state"] if a is Dictionary else ""
		Bus.agent_changed.emit(new["id"], b if b is Dictionary else {}, previous)
	var x := old.duplicate()
	var y := new.duplicate()
	x.erase("agent")
	y.erase("agent")
	if x != y:
		Bus.window_changed.emit(new)

func _head(s: Dictionary) -> Dictionary:
	var h := s.duplicate()
	h.erase("windows")
	return h
