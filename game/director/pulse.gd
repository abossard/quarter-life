extends Node
## How busy each room is, and how tense the whole keep: for the machines and lights of the rooms, and for the music.

const EVERY := 0.5
const WEIGHT := {"working": 0.24, "needs_input": 0.3, "errored": 0.5, "done": 0.08, "idle": 0.04, "limit_reached": 0.03, "unknown": 0.03}
const ALARM := {"errored": 0.34, "needs_input": 0.22, "limit_reached": 0.06, "working": 0.035}

var tension := 0.0
var _d: Director
var _wait := 0.0
var _sent := -1.0
var _levels := {}      ## instance of a room -> what it got last; a room that was built again starts from nothing

func setup(director: Director) -> void:
	_d = director

## 0 when everybody sleeps or nobody is there, 1 at worst.
static func activity(windows: Array, calls := 0) -> float:
	var sum := 0.0
	var awake := false
	for w: Dictionary in windows:
		if w.get("agent") is Dictionary:
			if not People.is_asleep(w["agent"]):
				awake = true
				sum += WEIGHT.get(w["agent"].get("state", ""), 0.03)
				sum += 0.04 * mini((w["agent"].get("subagents", []) as Array).size(), 4) if w["agent"].get("subagents") is Array else 0.0
		elif w.get("kind", "") == "process" and not w.get("exited", false):
			awake = true
			sum += 0.12
	if not awake:
		return 0.0
	return clampf(0.12 + (sum + 0.1 * calls) * 0.85, 0.0, 1.0)

## 0 calm, 1 alarm. What is on the person's own floor counts double.
static func tension_of(agents: Array, near: Array) -> float:
	var sum := 0.0
	for w: Dictionary in agents:
		sum += float(ALARM.get(w["agent"].get("state", ""), 0.0)) * (1.0 if near.has(w.get("session")) else 0.5)
	return 1.0 - exp(-1.5 * sum)

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _d == null or not _d.started:
		return
	_wait = EVERY
	var near: Array = []
	var floor_now := _d.level.floor_index_at(_d.ears.position())
	for r: Room in _d.level.rooms():
		var id: String = r.session.get("id", "")
		if _d.level.floor_index_at(r.global_position) == floor_now:
			near.append(id)
		var level := activity(Store.session(id).get("windows", []), _d.calls.count_in(id))
		if absf(level - float(_levels.get(r.get_instance_id(), -1.0))) > 0.01:
			_levels[r.get_instance_id()] = level
			r.set_activity(level)
	tension = lerpf(tension, tension_of(Store.agents(), near), 0.25)
	if absf(tension - _sent) > 0.01:
		_sent = tension
		Sfx.set_mood(tension)

## The room has changed its machines and lights; they get their level again.
func forget(room: Room) -> void:
	_levels.erase(room.get_instance_id())
