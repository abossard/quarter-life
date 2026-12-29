extends Node
## A small keep of cardboard for the tests: two rooms, people who write down what they do, and no pictures.

const Ears := preload("res://director/ears.gd")

class FakePhone extends DeskPhone:
	var log: Array
	var owner_window := ""
	var is_ringing := false
	func ring(on: bool) -> void:
		if on != is_ringing:
			log.append([owner_window, "ring" if on else "quiet"])
		is_ringing = on
	func lift() -> Node3D: return null
	func hang_up() -> void: pass

class FakeStation extends Workstation:
	func apply(_window: Dictionary) -> void: pass
	func set_state(_state: String) -> void: pass
	func set_subagents(_list: Array) -> void: pass

class FakeRoom extends Room:
	var desks := {}
	var level_now := -1.0
	var looks: Array = []
	func station(window_id: String) -> Workstation: return desks.get(window_id)
	func stations() -> Array: return desks.values()
	func pa_speaker() -> Node3D: return self
	func set_activity(level: float) -> void: level_now = level
	func restyle(look: Dictionary) -> void:
		await get_tree().process_frame
		looks.append(look)

class FakeLevel extends Level:
	var made := {}
	func room(session_id: String) -> Room: return made.get(session_id)
	func rooms() -> Array: return made.values()
	func station(window_id: String) -> Workstation:
		var r: Room = made.get(Store.window(window_id).get("session", ""))
		return r.station(window_id) if r else null
	func room_at(pos: Vector3) -> Room:
		for r: Room in made.values():
			if absf(pos.x - r.position.x) < 7.0 and pos.z < 0.0 and pos.z > -20.0:
				return r
		return null
	func floor_index_at(pos: Vector3) -> int: return int(round(pos.y / 7.0))
	func door_transform(session_id: String) -> Transform3D:
		return Transform3D(Basis.IDENTITY, made[session_id].position + Vector3(0, 0, 2.7))
	func _process(_delta: float) -> void: pass

class FakePerson extends Character:
	var log: Array
	var on_call := false
	var hears := false
	var stuck := false          ## never gets the handset off the hook
	func setup(window: Dictionary) -> void: window_id = window["id"]
	func apply(agent: Dictionary) -> void:
		state = agent.get("state", "")
		log.append([window_id, "is " + state])
	func assign(ws: Workstation) -> void:
		station = ws
		global_transform = ws.seat.global_transform
	func speak(stream: AudioStream, _visemes: Array, style := "face") -> void:
		log.append([window_id, "speaks " + style + (" loud" if stream else "")])
	func stop_speaking() -> void: pass
	func pick_up_phone() -> void:
		if on_call: return
		on_call = true
		log.append([window_id, "lifts"])
		while stuck: await get_tree().process_frame
		await get_tree().create_timer(0.5).timeout
	func hang_up_phone() -> void:
		if not on_call: return
		on_call = false
		log.append([window_id, "hangs up"])
	func listen(on: bool, _mood := "neutral") -> void: hears = on
	func look_at_node(_node: Node3D) -> void: pass
	func turn_to(_point: Vector3) -> void: pass
	func walk_to(target: Transform3D) -> void:
		log.append([window_id, "walks"])
		await get_tree().create_timer(1.0).timeout
		global_transform = target
		arrived.emit()
	func return_to_station() -> void: log.append([window_id, "returns"])
	func gesture(_id: String) -> void: pass
	func head_position() -> Vector3: return global_position + Vector3(0, 1.6, 0)
	func _process(_delta: float) -> void: pass

## Where the person stands is a plain node here.
class FakeEars extends Ears:
	var at: Node3D
	func node() -> Node3D: return at

var director: Director
var level := FakeLevel.new()
var you := Node3D.new()
var log: Array = []          ## [window, what] in the order of things
var subtitles: Array = []
var calls: Array = []
var _before_settings := {}

## worlds: {session: {window: state}}
func open(rooms: Dictionary) -> void:
	_before_settings = {"announcer": Settings.announcer, "scale": Engine.time_scale}
	Settings.announcer = false
	Engine.time_scale = 12.0
	Net.mode = "none"
	Net.online = false
	Store.screens.clear()
	Store.prompts.clear()
	Store.looks.clear()
	Store.manager = {"mode": "off"}
	Store.apply_world(world(rooms))
	add_child(level)
	add_child(you)
	for id: String in Store.sessions:
		build_room(id)
	director = Director.new()
	director.level = level
	director.make_character = func(w: Dictionary) -> Character:
		var p := FakePerson.new()
		p.log = log
		p.setup(w)
		p.state = w["agent"]["state"]
		return p
	var ears := FakeEars.new()
	ears.at = you
	director.ears = ears
	add_child(director)
	director.start()
	director.calls.call_started.connect(func(a: Dictionary, b: Dictionary, _s: String) -> void: calls.append(["start", a.get("window"), b.get("window")]))
	director.calls.call_ended.connect(func(a: Dictionary, b: Dictionary, _s: String) -> void: calls.append(["end", a.get("window"), b.get("window")]))
	Bus.subtitle.connect(_on_subtitle)
	log.clear()

func _on_subtitle(speaker: String, text: String, _seconds: float, _color: Color) -> void:
	subtitles.append([speaker, text])

func close() -> void:
	Bus.subtitle.disconnect(_on_subtitle)
	Engine.time_scale = _before_settings["scale"]
	Settings.announcer = _before_settings["announcer"]
	director.started = false
	queue_free()
	Store.apply_world({"rev": 0, "sessions": []})

func build_room(id: String) -> FakeRoom:
	var r := FakeRoom.new()
	r.session = Store.session(id)
	level.add_child(r)
	r.position = Vector3(level.made.size() * 40.0, 0, 0)
	level.made[id] = r
	for w: Dictionary in Store.session(id)["windows"]:
		add_desk(r, w["id"])
	return r

func add_desk(r: FakeRoom, window: String) -> void:
	var ws := FakeStation.new()
	ws.window_id = window
	var phone := FakePhone.new()
	phone.log = log
	phone.owner_window = window
	ws.phone = phone
	r.add_child(ws)
	ws.add_child(phone)
	ws.position = Vector3(-4.0 + 4.0 * r.desks.size(), 0, -8)
	r.desks[window] = ws

static func agent(window: String, state: String, more := {}) -> Dictionary:
	return {"name": window, "display_name": window.to_upper(), "state": state, "message": "secret of " + window, "avatar": "a", "voice": 1, "since": 1000000.0, "state_since": Store.now_ms()}.merged(more, true)

static func world(rooms: Dictionary) -> Dictionary:
	var sessions: Array = []
	for s: String in rooms:
		var windows: Array = []
		for w: String in rooms[s]:
			var state: String = rooms[s][w]
			windows.append({"id": w, "session": s, "title": w, "workspace": 1, "kind": "agent" if state != "" else "shell", "agent": agent(w, state) if state != "" else null})
		sessions.append({"id": s, "name": s, "label": s.capitalize(), "accent": "#4FC3F7", "windows": windows})
	return {"type": "world", "rev": 1, "sessions": sessions}

## Mail from one window to another; "" for everybody.
func mail(from: String, to: String, text := "Is the bridge up?", kind := "message") -> void:
	Bus.mail_received.emit({"type": "mail", "kind": kind, "session": Store.window(from).get("session", "a"), "from": {"kind": "agent", "window": from, "name": from},
		"to": {"kind": "agent", "window": to, "name": to} if to != "" else null, "text": text, "subject": ""})

func person(window: String) -> FakePerson:
	return director.person(window) as FakePerson

func phone(window: String) -> FakePhone:
	return director.station(window).phone as FakePhone

func did(window: String, what: String) -> bool:
	return log.any(func(e: Array) -> bool: return e[0] == window and e[1] == what)

func when(window: String, what: String) -> int:
	for i in log.size():
		if log[i][0] == window and log[i][1] == what:
			return i
	return -1

## Lets game time pass until check is true. False after `limit` seconds.
## People are loaded in real time while the clock of the tests runs far ahead, so there are at least ten real seconds.
func until(check: Callable, limit := 60.0) -> bool:
	var end := director.clock + limit
	var patience := Time.get_ticks_msec() + 10000
	while director.clock < end or Time.get_ticks_msec() < patience:
		if check.call():
			return true
		await get_tree().process_frame
	return check.call()

func pause(seconds: float) -> void:
	var end := director.clock + seconds
	while director.clock < end:
		await get_tree().process_frame

func ended(n := 1) -> bool:
	return calls.filter(func(c: Array) -> bool: return c[0] == "end").size() >= n
