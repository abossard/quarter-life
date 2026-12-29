class_name DeskThings
extends Node3D
## What TUIOS knows about a pane, as things on its desk. read() turns the messages into plain values, and each value has one thing,
## built when it is first needed. The desk may clear the places in `taken` of its clutter.

## A thing moved, came or went.
signal stirred()

const NOTHING := {"agent": false, "queued": 0, "unread": 0, "context": -1.0, "branch": "", "worktree": false, "dirty": false, "checkpoints": 0, "recording": false, "hold": {}, "command": {}, "ports": [],
	"parent": "", "parent_name": "", "children": 0}
const Y := DeskSet.TOP + 0.001
## Where each thing stands: position, turn, and what has to go from there.
const PLACES := {
	"tray": [Vector3(-0.735, Y, -0.285), 0.10, ["left"]],
	"candle": [Vector3(-0.462, Y, -0.235), 0.30, ["pencils"]],
	"mail": [Vector3(0.632, Y, -0.066), 0.10, []],
	"rope": [Vector3(0.0, Y, -0.052), 0.0, ["memo"]],
	"register": [Vector3(0.448, Y, -0.112), -0.16, ["memo"]],
	"recorder": [Vector3(0.530, Y, -0.640), -0.14, ["back_right"]],
	"rack": [Vector3(-0.505, Y, -0.560), 0.12, ["back_left"]],
	"ports": [Vector3(0.480, DeskSet.TOP, -DeskSet.DEPTH), 0.0, []],
	"team": [Vector3(0.90, DeskSet.TOP, -DeskSet.DEPTH), 0.0, []],
}

var window_id := ""
var facts := NOTHING.duplicate(true)
var taken := {}                      ## name of a place on the desk -> true
var still := true

var _things := {}

## A thing, or null when it was never needed.
func thing(id: String) -> Node3D:
	return _things.get(id)

## Those that are there now.
func present() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n: Node3D in _things.values():
		if not n is DeskThing or (n as DeskThing).shown:
			out.append(n)
	return out

func apply(window: Dictionary) -> void:
	show_facts(read(window))

func show_facts(new_facts: Dictionary) -> void:
	facts = new_facts
	var agent: bool = facts["agent"]
	if agent or _things.has("tray"):
		var tray := _get_thing("tray") as QueueTray
		tray.set_count(facts["queued"])
		tray.reveal(agent)
	if facts["unread"] > 0 or _things.has("mail"):
		(_get_thing("mail") as MailPile).set_count(facts["unread"])
	if facts["context"] >= 0.0 or _things.has("candle"):
		(_get_thing("candle") as ContextCandle).set_percent(facts["context"])
	var hold: Dictionary = facts["hold"]
	if not hold.is_empty() or _things.has("rope"):
		(_get_thing("rope") as HoldRope).set_hold(not hold.is_empty(), hold.get("by", ""), hold.get("reason", ""))
	var command: Dictionary = facts["command"]
	if not command.is_empty():
		(_get_thing("register") as CommandRegister).show_command(command["line"], command["exit"])
	if facts["recording"] or _things.has("recorder"):
		(_get_thing("recorder") as PaneRecorder).set_recording(facts["recording"])
	if facts["checkpoints"] > 0 or _things.has("rack"):
		(_get_thing("rack") as CheckpointRack).set_count(facts["checkpoints"])
	if not (facts["ports"] as Array).is_empty() or _things.has("ports"):
		(_get_thing("ports") as PortTubes).set_ports(facts["ports"])
	_show_team()
	_take_places()

func _show_team() -> void:
	var parent: String = facts["parent"]
	var leads: bool = facts["children"] > 0
	if parent == "" and facts["parent_name"] == "" and not leads and not _things.has("team"):
		return
	var team := _get_thing("team") as TeamPennant
	team.window_id = window_id
	# Who has both leads the smaller team; the tag still says who it answers to.
	team.fly(window_id if leads else parent, leads)
	if facts["parent_name"] != "":
		team.tag("REPORTS TO\n" + StationKit.clean(facts["parent_name"], 20))
	else:
		team.tag("LEADS %d" % facts["children"] if leads else "")

## The command that just finished in this pane.
func ring(line: String, exit: int) -> void:
	(_get_thing("register") as CommandRegister).ring(line, exit)
	_take_places()

func set_asleep(on: bool) -> void:
	if _things.has("candle"):
		(_things["candle"] as ContextCandle).set_burning(not on)

func _get_thing(id: String) -> Node3D:
	if not _things.has(id):
		var made: Node3D
		match id:
			"tray": made = QueueTray.new()
			"candle": made = ContextCandle.new()
			"mail": made = MailPile.new()
			"rope": made = HoldRope.new()
			"register": made = CommandRegister.new()
			"recorder": made = PaneRecorder.new()
			"rack": made = CheckpointRack.new()
			"ports": made = PortTubes.new()
			"team": made = TeamPennant.new()
		made.name = id.capitalize()
		made.position = PLACES[id][0]
		made.rotation.y = PLACES[id][1]
		add_child(made)
		StationKit.detail(made, 22.0)
		made.connect("stirred", stirred.emit)
		_things[id] = made
	var n: Node3D = _things[id]
	n.set("still", still)
	return n

func _take_places() -> void:
	taken = {}
	for id: String in _things:
		if not _things[id] is DeskThing or (_things[id] as DeskThing).shown:
			for place: String in PLACES[id][2]:
				taken[place] = true

# --- from messages to values ---

## Everything a desk shows about its pane. Whatever is missing or makes no sense counts as nothing.
static func read(window: Dictionary) -> Dictionary:
	var out := NOTHING.duplicate(true)
	var id := str(window.get("id", ""))
	var agent := _dict(window.get("agent"))
	out["agent"] = not agent.is_empty()
	out["queued"] = _count(agent.get("queued"))
	out["unread"] = _count(agent.get("unread"))
	out["context"] = clampf(_number(agent.get("context_percent"), -1.0), -1.0, 100.0)
	if out["context"] < 0.0:
		out["context"] = -1.0
	var session := Store.session(str(window.get("session", "")))
	var branch := _text(window.get("branch"))
	if branch == "":
		# What the session says of its branch holds for a pane that is on the same one.
		branch = _text(session.get("branch"))
		out["worktree"] = branch != "" and session.get("worktree") is bool and session["worktree"]
		out["dirty"] = branch != "" and session.get("dirty") is bool and session["dirty"]
	out["branch"] = StationKit.clean(branch, 120)
	out["checkpoints"] = _count(window.get("checkpoints"))
	out["recording"] = window.get("recording") is bool and window["recording"]
	var hold := _dict(window.get("hold"))
	if not hold.is_empty():
		out["hold"] = {"by": who(_text(hold.get("by"))), "reason": _text(hold.get("reason"))}
	elif _text(agent.get("held_by")) != "":
		out["hold"] = {"by": who(_text(agent["held_by"])), "reason": ""}
	var command := _dict(window.get("command"))
	if _text(command.get("line")) != "":
		out["command"] = {"line": _text(command["line"]), "exit": int(_number(command.get("exit"), 0.0))}
	var ports: Array[int] = []
	for p: Variant in session.get("ports", []) if session.get("ports") is Array else []:
		var number := _count(_dict(p).get("port"))
		if number > 0 and str(_dict(p).get("window", "")) == id and not ports.has(number):
			ports.append(number)
	ports.sort()
	out["ports"] = ports
	var parent := _text(agent.get("parent"))
	if parent != "":
		var found := find_agent(parent, str(window.get("session", "")))
		out["parent_name"] = Store.name_of(found) if found != "" else parent
		if found != "" and found != id and Store.window(found).get("session") == window.get("session"):
			out["parent"] = found
	out["children"] = _children(id, str(window.get("session", "")))
	return out

## The window of an agent that is named by its window or by its name; one in the same session first. "" when nobody is there.
static func find_agent(who_is_it: String, session: String) -> String:
	if Store.windows.has(who_is_it):
		return who_is_it
	var found := ""
	for w: Dictionary in Store.agents():
		if (w["agent"] as Dictionary).get("name", "") == who_is_it:
			if w.get("session") == session:
				return w["id"]
			if found == "":
				found = w["id"]
	return found

## The name to show for a window id or a name.
static func who(id_or_name: String) -> String:
	return Store.name_of(id_or_name) if Store.windows.has(id_or_name) else id_or_name

static func _children(id: String, session: String) -> int:
	var n := 0
	for w: Variant in Store.session(session).get("windows", []):
		var a := _dict(_dict(w).get("agent"))
		var parent := _text(a.get("parent"))
		if parent != "" and _dict(w).get("id") != id and find_agent(parent, session) == id:
			n += 1
	return n

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

static func _text(v: Variant) -> String:
	return v if v is String else ""

static func _number(v: Variant, otherwise: float) -> float:
	return float(v) if v is int or v is float else otherwise

static func _count(v: Variant) -> int:
	return maxi(int(_number(v, 0.0)), 0)
