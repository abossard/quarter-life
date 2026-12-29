class_name KeepRoll
extends RefCounted
## The rooms and the people of the keep, always in the same order: that of the floors.

static func sessions() -> Array:
	var out := Store.sessions.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(a.get("rank", 0))
		var rb := int(b.get("rank", 0))
		return ra < rb if ra != rb else str(a.get("name", "")) < str(b.get("name", "")))
	return out

## Windows of all agents.
static func people() -> Array[String]:
	var out: Array[String] = []
	for s: Dictionary in sessions():
		for w: Dictionary in s.get("windows", []):
			if w.get("agent") is Dictionary and w["agent"].get("name", "") != "":
				out.append(str(w["id"]))
	return out

static func label_of(session: Dictionary) -> String:
	var l := str(session.get("label", ""))
	return KeepSigns.clean(l if l != "" else str(session.get("name", "")))

## What goes on in a room, the most urgent first: needs_input, errored, working, done, idle, "" for nobody.
static func state_of(session: Dictionary) -> String:
	var found := {}
	for w: Dictionary in session.get("windows", []):
		if w.get("agent") is Dictionary:
			found["asleep" if People.is_asleep(w["agent"]) else str(w["agent"].get("state", "idle"))] = true
		elif w.get("kind", "") == "process":
			found["process"] = true
	for s: String in ["needs_input", "errored", "working", "process", "done", "limit_reached", "idle", "asleep"]:
		if found.has(s):
			return s
	return ""

