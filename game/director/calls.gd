extends Node
## The switchboard. Mail goes in, calls come out: several at once, but one for each person and one in each room that
## somebody is listening to.

signal call_started(from: Dictionary, to: Dictionary, session_id: String)
signal call_ended(from: Dictionary, to: Dictionary, session_id: String)

const Plan := preload("res://director/call_plan.gd")
const Scene := preload("res://director/call_scene.gd")

const MOST := 6            ## calls at the same time in the whole keep
const LOOK := 0.2          ## seconds between two looks at the queue

var plan := Plan.new()
var _d: Director
var _scenes: Array[Scene] = []
var _wait := 0.0

func setup(director: Director) -> void:
	_d = director
	Bus.mail_received.connect(receive)
	Bus.window_removed.connect(func(window: String, _session: String) -> void:
		if not Store.windows.has(window):   # else they have a phone in another room now
			plan.forget(window)
		release(window))

func receive(mail: Dictionary) -> void:
	var call := plan.add(mail, _d.clock)
	if call and call.kind == Plan.RADIO:
		# Not a call between people: the person hears it in their visor or from the agent's own mouth.
		plan.waiting.erase(call)
		_d.talk.tell(str(call.from.get("window", "")), call.texts()[0], "mail", call.from)

## The child walks over to its parent, or calls, and says what it has done.
func report(child: String, parent: String, text: String) -> void:
	receive({"kind": "report", "session": Store.window(child).get("session", ""), "text": text,
		"from": {"kind": "agent", "window": child, "name": Store.real_name_of(child)}, "to": {"kind": "agent", "window": parent, "name": Store.real_name_of(parent)}})

func is_on_line(window: String) -> bool:
	return plan.is_on_line(window)

## Somebody else needs the person of this window at once. The call that they are in ends.
func release(window: String) -> void:
	for s in _scenes:
		if s.call.windows().has(window):
			s.stop(window)

## Calls that go on in a session's room.
func count_in(session_id: String) -> int:
	var n := 0
	for s in _scenes:
		if _sessions_of(s.call).has(session_id):
			n += 1
	return n

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _d == null or not _d.started:
		return
	_wait = LOOK
	while _scenes.size() < MOST:
		var c := plan.next(_d.clock, _is_busy, _is_crowded, _rank)
		if c == null:
			return
		_play(c)

func _play(call: Plan.Call) -> void:
	var scene := Scene.new(_d, call)
	_scenes.append(scene)
	call_started.emit(call.from, call.to, call.session)
	await scene.play()
	_scenes.erase(scene)
	plan.finish(call)
	call_ended.emit(call.from, call.to, call.session)

func _is_busy(window: String) -> bool:
	return _d.talk.has(window) or _d.is_walking_in(window) or plan.is_on_line(window)

## Two calls in one room are a babel, if somebody listens.
func _is_crowded(call: Plan.Call) -> bool:
	var rooms := _sessions_of(call)
	for s in _scenes:
		for id in _sessions_of(s.call):
			if rooms.has(id) and _is_audible(id):
				return true
	return false

func _is_audible(session_id: String) -> bool:
	var room := _d.level.room(session_id)
	if room == null:
		return false
	return _d.ears.room() == room or (room.is_visible_in_tree() and _d.ears.distance(room.global_position) < _d.ears.THROUGH_DOOR)

func _sessions_of(call: Plan.Call) -> Array[String]:
	var out: Array[String] = []
	for w in call.windows():
		out.append(Store.window(w).get("session", ""))
	if call.kind == Plan.NOTICE or out.is_empty():
		out.append(call.session)
	return out

## What the person can see and hear comes first.
func _rank(call: Plan.Call) -> float:
	var best := 500.0
	for w in call.windows():
		var ws := _d.station(w)
		if ws:
			best = minf(best, _d.ears.rank(ws.global_position))
	return best - (_d.clock - call.born) * 1.5
