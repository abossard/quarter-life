extends Node
## What the rest of the game hears when the world changes.

var _heard: Array[String] = []

func _init() -> void:
	Bus.session_added.connect(func(s: Dictionary) -> void: _heard.append("session+ " + s["id"]))
	Bus.session_removed.connect(func(id: String) -> void: _heard.append("session- " + id))
	Bus.window_added.connect(func(w: Dictionary) -> void: _heard.append("%s+ %s" % [w["id"], w["session"]]))
	Bus.window_removed.connect(func(w: String, s: String) -> void: _heard.append("%s- %s" % [w, s]))
	Bus.window_changed.connect(func(w: Dictionary) -> void: _heard.append("%s= %s" % [w["id"], w["session"]]))
	Bus.agent_changed.connect(func(w: String, _a: Dictionary, _p: String) -> void: _heard.append("%s! " % w))

func _world(rooms: Dictionary) -> void:
	var list := []
	for id: String in rooms:
		list.append({"id": id, "name": id, "windows": (rooms[id] as Array).map(func(w: String) -> Dictionary:
			return {"id": w, "session": id, "title": w, "kind": "agent", "agent": {"name": w, "state": "working"}})})
	Store.apply_world({"type": "world", "rev": 1, "sessions": list})

## TUIOS lets a window keep its id when it moves to another session: one world has it here, the next one there.
func test_a_window_that_moves_leaves_and_comes() -> String:
	_world({"a": ["a1", "a2"], "b": ["b1"]})
	Store.screens["a1"] = {"rev": 4}
	Store.prompts["a1"] = {"id": "p"}
	_heard.clear()
	_world({"a": ["a2"], "b": ["b1", "a1"]})
	var out := "" if _heard == (["a1- a", "a1+ b"] as Array[String]) else str(_heard)
	if not Store.screens.has("a1") or not Store.prompts.has("a1"): out = "it lost what it shows"
	# Its old room may be gone as well, and the new one new.
	_heard.clear()
	_world({"a": ["a2"], "c": ["b1", "a1"]})
	if _heard != (["b1- b", "a1- b", "session- b", "session+ c", "b1+ c", "a1+ c"] as Array[String]): out = str(_heard)
	_world({})
	return out

## Nobody would hear that somebody needs them, if they moved at the same moment.
func test_what_changed_on_the_way_is_told() -> String:
	_world({"a": ["a1", "a2"], "b": []})
	var next: Dictionary = Store.world.duplicate(true)
	var w: Dictionary = next["sessions"][0]["windows"].pop_front()
	w["session"] = "b"
	w["agent"]["state"] = "needs_input"
	next["sessions"][1]["windows"].append(w)
	_heard.clear()
	Store.apply_world(next)
	var out := "" if _heard == (["a1- a", "a1+ b", "a1! "] as Array[String]) else str(_heard)
	_world({})
	return out
