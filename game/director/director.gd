class_name Director
extends Node
## Turns Bus events into what people in the castle do. Owner: director module.
##
## It owns the characters: makes one for each agent, seats them, lets them walk in and out. Its children do the rest:
## calls between people, talks with the person, the announcer, the list of screens to watch, the pulse of the rooms.
## Events only say that something has changed; _reconcile() then compares the world with the people in the keep. So it
## does not matter in which order things happen, or that a room is built again while somebody walks through it.

signal person_added(window: String, character: Character)
signal person_left(window: String)

const Ears := preload("res://director/ears.gd")
const VoiceDesk := preload("res://director/voice_desk.gd")
const Calls := preload("res://director/calls.gd")
const Plan := preload("res://director/call_plan.gd")
const Conversation := preload("res://director/conversation.gd")
const Announcer := preload("res://director/announcer.gd")
const WatchList := preload("res://director/watch_list.gd")
const Pulse := preload("res://director/pulse.gd")

const LOOK := 0.5               ## seconds between two comparisons when nothing seems to change
const IN_VIEW := 26.0           ## closer than this people use the door instead of just being there
const WALK_LIMIT := 25.0        ## seconds for a way in or out

var level: Level
var player: Player
var characters := {}   ## window id -> Character
var walk_over := {"idle": 0.75, "done": 0.75, "working": 0.3, "unknown": 0.3}   ## how often they go instead of calling

var ears := Ears.new()
var voices := VoiceDesk.new()
var calls := Calls.new()
var talk := Conversation.new()
var announcer := Announcer.new()
var watch_list := WatchList.new()
var pulse := Pulse.new()
var dice := RandomNumberGenerator.new()
var make_character: Callable = CharacterFactory.create   ## (window) -> Character; tests have their own
var clock := 0.0                ## game seconds; stands still in a pause
var started := false
var heard_until := 0.0          ## until then somebody near the person speaks

var _wait := 0.0
var _agents := {}               ## window id -> agent that the character was made for
var _busy := {}                 ## window id -> true while somebody walks in or is being made
var _looks := {}                ## session id -> true while its room changes

func _init() -> void:
	name = "Director"
	for n: Node in [voices, calls, talk, announcer, watch_list, pulse]:
		add_child(n)

## Puts everybody at their station and begins to listen. Call it when the level stands and level and player are set.
## With `calmly` it takes some frames for it, and is awaited.
func start(calmly := false) -> void:
	ears.level = level
	ears.player = player
	dice.seed = Palette.hash_of(str(Store.world.get("sessions", []).size())) if Net.mode == "fixture" else randi()
	for n: Node in [calls, talk, announcer, watch_list, pulse]:
		n.call("setup", self)
	Bus.agent_changed.connect(_on_agent_changed)
	Bus.look_changed.connect(func(session: String, _look: Dictionary, _by: String) -> void: _restyle(session))
	for w in Store.agents():
		# As it is now: somebody may have gone while the others sat down.
		var now := Store.window(w["id"])
		if now.get("agent") is Dictionary:
			_seat(now)
		if calmly:
			await Breath.take()
	for id: String in Store.looks:
		_restyle(id)
	started = true

func _process(delta: float) -> void:
	clock += delta
	if not started:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK
		_reconcile()

# --- what the others ask ------------------------------------------------------------------------------------------------------

## The person of a window, or null when nobody is there (any more).
func person(window: String) -> Character:
	var c: Variant = characters.get(window)
	return c if is_instance_valid(c) and (c as Node).is_inside_tree() and not (c as Node).is_queued_for_deletion() else null

func station(window: String) -> Workstation:
	var ws: Variant = level.station(window) if level and Store.windows.has(window) else null
	return ws if is_instance_valid(ws) and (ws as Node).is_inside_tree() and not (ws as Node).is_queued_for_deletion() else null

func people_in(session_id: String) -> Array[Character]:
	var out: Array[Character] = []
	for w: Dictionary in Store.session(session_id).get("windows", []):
		var c := person(w["id"])
		if c:
			out.append(c)
	return out

## True while somebody has other things to do than to look up.
func is_taken(window: String) -> bool:
	return calls.is_on_line(window) or talk.has(window) or _busy.has(window)

func is_walking_in(window: String) -> bool:
	return _busy.has(window)

## Two people in one room, not far apart, and the caller has a moment: they go and talk.
func should_walk_over(call: Plan.Call, a: Character, b: Character) -> bool:
	var there := level.room_at(b.global_position)
	if there == null or there != level.room_at(a.global_position) or a.global_position.distance_to(b.global_position) > 11.0:
		return false
	return dice.randf() < (0.9 if call.report else float(walk_over.get(a.state, 0.0)))

func subtitle(speaker: String, line: VoiceDesk.Line, session_id: String, color := Color.TRANSPARENT) -> void:
	if color == Color.TRANSPARENT:
		color = Palette.accent_of(Store.session(session_id))
	heard_until = maxf(heard_until, clock + line.seconds)
	Bus.subtitle.emit(speaker, line.spoken, line.seconds, color)

## Waits in game time. Await it.
func pause(seconds: float) -> void:
	var until := clock + seconds
	while clock < until:
		await get_tree().process_frame

# --- who is there ---------------------------------------------------------------------------------------------------------------

func _on_agent_changed(window: String, agent: Dictionary, previous: String) -> void:
	var c := person(window)
	var ws := station(window)
	if ws:
		ws.apply(Store.window(window))
	if c and not agent.is_empty() and not _is_someone_new(_agents.get(window, {}), agent):
		_agents[window] = agent
		c.apply(agent)
		if agent.get("state", "") == "done" and previous == "working":
			_report(window, agent)
	_wait = 0.0

## A child that is done tells its parent.
func _report(window: String, agent: Dictionary) -> void:
	var parent := str(agent.get("parent", ""))
	if parent == "" or str(agent.get("message", "")) == "":
		return
	if not Store.windows.has(parent):
		for w: Dictionary in Store.session(Store.window(window).get("session", "")).get("windows", []):
			if Store.agent(w["id"]).get("name", "") == parent:
				parent = w["id"]
	if parent != window and not Store.agent(parent).is_empty():
		calls.report(window, parent, agent["message"])

static func _is_someone_new(old: Dictionary, new: Dictionary) -> bool:
	if old.is_empty():
		return false
	var a := float(old.get("since", 0))
	var b := float(new.get("since", 0))
	return (a > 0.0 and b > 0.0 and absf(a - b) > 5000.0) or str(old.get("avatar", "")) != str(new.get("avatar", ""))

func _reconcile() -> void:
	for id: String in characters.keys():
		if id == "manager":
			continue           # not one of the windows; who made them looks after them
		var c := person(id)
		var agent := Store.agent(id)
		if c == null:
			_forget(id)        # went away together with the room
		elif agent.is_empty() or _is_someone_new(_agents[id], agent):
			_send_home(id, c)
		elif c.station == null or not is_instance_valid(c.station) or c.station != station(id):
			# The desk was built again.
			_forget(id)
			c.queue_free()
	for w in Store.agents():
		if not characters.has(w["id"]) and not _busy.has(w["id"]) and station(w["id"]):
			if _is_in_view(w["session"]):
				_walk_in(w)
			else:
				_seat(w)

func _forget(id: String) -> void:
	characters.erase(id)
	_agents.erase(id)
	calls.release(id)

## The door or the room of a session is somewhere the person can see.
func _is_in_view(session_id: String) -> bool:
	var room := level.room(session_id)
	if room == null or absf(room.global_position.y - ears.position().y) > 4.5:
		return false
	return ears.room() == room or ears.distance(room.global_position) < IN_VIEW

func _create(window: Dictionary) -> Character:
	var id: String = window["id"]
	var c: Character = make_character.call(window)
	_home_of(window["session"]).add_child(c)
	characters[id] = c
	_agents[id] = window["agent"]
	person_added.emit(id, c)
	return c

## People belong to their room, so that they are drawn, and go, together with it.
func _home_of(session_id: String) -> Node3D:
	var room := level.room(session_id)
	var home := room.get_node_or_null(^"People") as Node3D
	if home == null:
		home = Node3D.new()
		home.name = "People"
		room.add_child(home)
	return home

func _seat(window: Dictionary) -> void:
	var ws := station(window["id"])
	if ws == null or person(window["id"]):
		return
	var c := _create(window)
	c.assign(ws)
	_attach_drones(ws, c)

## The helpers of an agent circle around their person, or around the chair for null.
func _attach_drones(ws: Workstation, c: Character) -> void:
	if ws and ws.has_method("set_drone_anchor"):
		ws.call("set_drone_anchor", c)

## Nothing buzzes between two faces: while somebody talks with the person, their drones stay at the desk.
func keep_drones_off(window: String, off: bool) -> void:
	_attach_drones(station(window), null if off else person(window))

func _walk_in(window: Dictionary) -> void:
	var id: String = window["id"]
	_busy[id] = true
	await CharacterFactory.preload_for([window])
	window = Store.window(id)
	var ws := station(id)
	if ws == null or not window.get("agent") is Dictionary:
		_busy.erase(id)
		return
	var c := _create(window)
	c.station = ws
	var at := level.door_transform(window["session"]).orthonormalized()
	at.origin += at.basis * Vector3(dice.randf_range(-0.7, 0.7), 0, 0)
	c.global_transform = at
	_attach_drones(ws, c)
	await _walk(c, ws.stand.global_transform.orthonormalized())
	_busy.erase(id)
	c = person(id)
	if c:
		c.return_to_station()

func _send_home(id: String, c: Character) -> void:
	_forget(id)
	person_left.emit(id)
	_attach_drones(station(id), null)
	var room := c.get_parent().get_parent() as Room if c.get_parent() else null
	var session: String = room.session.get("id", "") if room else ""
	if not Store.sessions.has(session) or not _is_in_view(session):
		c.queue_free()
		return
	c.stop_speaking()
	c.hang_up_phone()
	c.listen(false)
	c.look_at_node(null)
	c.window_id = ""
	await pause(0.5)
	# First out of the chair, then a wave to the room, then the door.
	if is_instance_valid(c) and is_instance_valid(c.station) and c.station.is_inside_tree():
		await _walk(c, c.station.stand.global_transform.orthonormalized())
	if is_instance_valid(c):
		c.station = null
		c.gesture("wave")
		await pause(1.8)
	if is_instance_valid(c) and Store.sessions.has(session):
		await _walk(c, level.door_transform(session).orthonormalized())
	if is_instance_valid(c):
		c.queue_free()

## Walks somebody to a place, within reason. Await it.
func _walk(c: Character, to: Transform3D) -> void:
	var state := {"there": false}
	var note := func() -> void: state["there"] = true
	c.arrived.connect(note, CONNECT_ONE_SHOT)
	c.walk_to(to)
	var until := clock + WALK_LIMIT
	while not state["there"] and clock < until:
		await get_tree().process_frame
		if not is_instance_valid(c) or c.is_queued_for_deletion():
			return
	if c.arrived.is_connected(note):
		c.arrived.disconnect(note)

# --- rooms -----------------------------------------------------------------------------------------------------------------------

## One change at a time; what came meanwhile is done afterwards.
func _restyle(session_id: String) -> void:
	if _looks.has(session_id):
		return
	_looks[session_id] = true
	var shown := {}
	while Store.look(session_id) != shown:
		shown = Store.look(session_id).duplicate(true)
		var room := level.room(session_id)
		if room == null:
			break
		await room.restyle(shown)
		if is_instance_valid(room):
			pulse.forget(room)
	_looks.erase(session_id)
