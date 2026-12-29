extends Node
## The voice of the keep. Dry, rare, and discreet: it names a person and a room, never what anybody wrote.

const Desk := preload("res://director/voice_desk.gd")

const REST := 11.0          ## seconds of quiet between two announcements
const SAME := 75.0          ## the same person is not announced again for so long
const GATHER := 1.6         ## what happens together is said together
const POLITE := 12.0         ## how long it waits for others to finish
const IN_SIGHT := 6.0       ## you can see that yourself
const LINES := {
	"needs_input": ["%s, in %s, requires a decision.", "%s, in %s, is waiting for a signature.", "Attention. %s in %s would like a word."],
	"errored": ["There is a fault at the desk of %s, in %s.", "%s in %s reports a problem. The smoke is normal.", "Something has gone wrong for %s, in %s."],
	"room": ["A new room has opened. %s.", "Please note a new room: %s. The paint is still wet.", "%s is now open."],
	"closed": ["%s is closed. Thank you for not leaving anything behind."],
}
const MANY := {"needs_input": "%s people require a decision.", "errored": "%s desks report a fault. Please remain curious.", "room": "%s new rooms have opened.", "closed": "%s rooms are closed."}
const WELCOME: Array[String] = ["Welcome to the Multiplex. Nobody needs you. Please act natural.", "Good evening. The keep is running, and so is everybody in it."]
const WELCOME_NEEDED := ["Welcome back. %s could use your help, in %s.", "Welcome back. %s people could use your help."]
const NUMBERS: Array[String] = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]

var _d: Director
var _open: Array[Dictionary] = []     ## {kind, window, session, at}
var _last := {}                       ## window + kind -> clock
var _rooms_seen := {}                 ## a room that is gone still has a name to announce
var _quiet_until := 0.0
var _speaking := false

func setup(director: Director) -> void:
	_d = director
	_rooms_seen.merge(Store.sessions)
	Bus.agent_changed.connect(_on_agent)
	Bus.session_added.connect(func(s: Dictionary) -> void: _note("room", "", s["id"], _room_name(s)))
	Bus.session_removed.connect(func(id: String) -> void: _note("closed", "", id, _room_name(_rooms_seen.get(id, {}))))
	Bus.world_changed.connect(func(_w: Dictionary) -> void: _rooms_seen.merge(Store.sessions, true))

func _on_agent(window: String, agent: Dictionary, previous: String) -> void:
	var state: String = agent.get("state", "")
	if state == previous or not state in ["needs_input", "errored"]:
		_open = _open.filter(func(n: Dictionary) -> bool: return n["window"] != window or n["kind"] == state)
		return
	var session: String = Store.window(window).get("session", "")
	_note(state, window, session, _room_name(Store.session(session)))

static func _room_name(s: Dictionary) -> String:
	var look: Dictionary = Store.look(str(s.get("id", "")))
	for name: Variant in [look.get("name"), s.get("label"), s.get("name")]:
		if name is String and name != "":
			return name
	return "a room without a name"

func _note(kind: String, window: String, session: String, room: String) -> void:
	if not _d.started or not Settings.announcer:
		return
	var key := kind + window + (session if window == "" else "")
	if _d.clock - float(_last.get(key, -INF)) < SAME:
		return
	_open.append({"kind": kind, "window": window, "session": session, "room": room, "key": key, "at": _d.clock})

## Said once, when you come in.
func welcome() -> void:
	if not Settings.announcer:
		return
	var needed := Store.agents().filter(func(w: Dictionary) -> bool: return w["agent"].get("state", "") in ["needs_input", "errored"])
	var text := WELCOME[_d.dice.randi() % WELCOME.size()]
	if needed.size() == 1:
		text = WELCOME_NEEDED[0] % [Store.name_of(needed[0]["id"]), _room_name(Store.session(needed[0]["session"]))]
	elif needed.size() > 1:
		text = WELCOME_NEEDED[1] % count(needed.size())
	for w: Dictionary in needed:
		_last[str(w["agent"]["state"]) + str(w["id"])] = _d.clock
	_say(text)

func _process(_delta: float) -> void:
	if _d == null or _open.is_empty() or _speaking or _d.clock < _quiet_until:
		return
	var waited := _d.clock - float(_open[0]["at"])
	if waited < GATHER or _d.talk.partner != "" or (_d.clock < _d.heard_until and waited < POLITE):
		return
	var kind: String = _open[0]["kind"]
	var same := _open.filter(func(n: Dictionary) -> bool: return n["kind"] == kind)
	_open = _open.filter(func(n: Dictionary) -> bool: return n["kind"] != kind)
	same = same.filter(_still_news)
	for n: Dictionary in same:
		_last[n["key"]] = _d.clock
	if not same.is_empty() and Settings.announcer:
		_say(text_for(kind, same, _d.dice.randi()))

func _still_news(n: Dictionary) -> bool:
	if n["window"] == "":
		return Store.sessions.has(n["session"]) == (n["kind"] == "room")
	if Store.agent(n["window"]).get("state", "") != n["kind"]:
		return false
	var c := _d.person(n["window"])
	return c == null or not (_d.ears.distance(c.global_position) < IN_SIGHT and _d.ears.hears(c.head_position()))

static func text_for(kind: String, news: Array, roll := 0) -> String:
	if news.size() > 1:
		return MANY[kind] % count(news.size())
	var line: String = LINES[kind][roll % LINES[kind].size()]
	return line % news[0]["room"] if news[0]["window"] == "" else line % [Store.name_of(news[0]["window"]), news[0]["room"]]

static func count(n: int) -> String:
	return NUMBERS[n] if n < NUMBERS.size() else str(n)

func _say(text: String) -> void:
	_speaking = true
	var line := _d.voices.order("", text, "announce", -2)
	await _d.voices.ready_for(line, 8.0)
	if Settings.announcer and line.stream:
		# A chime comes first, and she speaks slower than the line is long.
		Sfx.announcement_started.connect(func(seconds: float) -> void:
			line.seconds = seconds
			_d.subtitle("ANNOUNCER", line, "", Palette.ORANGE), CONNECT_ONE_SHOT)
		await Sfx.announce(line.stream, line.spoken)
	elif Settings.announcer:
		_d.subtitle("ANNOUNCER", line, "", Palette.ORANGE)
		await _d.pause(line.seconds)
	_quiet_until = _d.clock + REST
	_speaking = false
