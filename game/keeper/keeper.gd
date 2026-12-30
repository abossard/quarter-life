class_name Keeper
extends Node
## The manager in person: who they are, what they do when nobody asks anything of them, and what they have to say on the
## first evening. What they answer to you is played by the director (Conversation), like the words of everybody else.

const SPEAKS := {
	"hello": "Good evening. I run this place, as far as it lets itself be run. Walk about, talk to anybody, sit down where you like. If you need me, call me on the radio. I hear you everywhere.",
	"hello_on_tape": "Good evening. I run this place, as far as it lets itself be run. Walk about, and sit down where you like. Tonight is a recording, so nobody can hear you. But write to us. We can all read.",
	"invite": "One small question, when you have a minute. My office is the first door on the left behind the gate.",
	"ask": "There you are. A question that I ask only once: shall I do this alone, or do we hire one of your agents to help me think? They would work on your account, and that may cost money. I cost nothing. Take your time. If you close this, everything stays as it is.",
	"hired": "Thank you. The new one starts at once, at my desk and under my name.",
}
const ROUNDS := {"switchboard": 3.0, "names": 2.0, "window": 1.6, "monitors": 1.6, "model": 1.0, "kettle": 0.8, "keys": 0.7}
const SEAT_TIME := Vector2(16.0, 38.0)
const PATIENCE := 45.0          ## seconds between the welcome and the invitation to the office

signal went(id: String)         ## they set off to one of ManagerOffice.SPOTS, or "desk"

var level: Level
var director: Director
var hud: Hud
var office: ManagerOffice
var character: Character
var guide := Guide.new()
var speech := true               ## false: never says anything unasked (a camera walks through the keep)

var _busy := false               ## on an errand of their own
var _me := 0
var _seen := false               ## the person is in the office
var _asked := false
var _invite := -1.0
var _page := PackedStringArray()
var _said := 0

func setup(for_level: Level, for_director: Director, for_hud: Hud) -> void:
	level = for_level
	director = for_director
	hud = for_hud
	office = level.office
	name = "Keeper"
	guide.level = level
	guide.director = director
	add_child(guide)

func _ready() -> void:
	Bus.manager_changed.connect(_on_manager)
	Bus.agent_changed.connect(_on_agent)
	Bus.request_done.connect(_on_done)
	Bus.mail_received.connect(func(m: Dictionary) -> void: _note("%s  MAIL  %s > %s" % [_clock(), _party(m.get("from")), _party(m.get("to"))]))
	Bus.session_added.connect(func(s: Dictionary) -> void: _note("%s  ROOM  %s opened" % [_clock(), KeepRoll.label_of(s)]))
	Bus.session_removed.connect(func(_id: String) -> void: _note("%s  ROOM  a room was closed" % _clock()))
	_on_manager(Store.manager)
	_note("%s  The book of the keep is open." % _clock())

# --- who sits there -------------------------------------------------------------------------------------------------------

func _on_manager(m: Dictionary) -> void:
	if office == null:
		return
	if not ManagerOffice.is_manned():
		_dismiss()
		return
	var agent := _working(m)
	if character and is_instance_valid(character) and str(character.agent.get("avatar", "")) == str(agent["avatar"]):
		character.apply(agent)
	else:
		_seat(agent)
	_write_page()

## They are at work whenever they are there. What their pane does shows on the lamp of the desk, not in how they behave.
static func _working(m: Dictionary) -> Dictionary:
	var a := ManagerOffice.person(m)
	a["state"] = "working"
	return a

func _dismiss() -> void:
	_me += 1
	_busy = false
	if character and is_instance_valid(character):
		character.queue_free()
	character = null
	if director:
		director.characters.erase("manager")
	office.desk.set_occupied(false)

func _seat(agent: Dictionary) -> void:
	_dismiss()
	var window := ManagerOffice.desk_window()
	window["agent"] = agent
	var me := _me
	await CharacterFactory.preload_for([window])
	if me != _me or not is_inside_tree():
		return
	character = CharacterFactory.create(window)
	office.add_child(character)
	character.assign(office.desk)
	if director:
		director.characters["manager"] = character
	_round(me)

# --- their day --------------------------------------------------------------------------------------------------------------

func _round(me: int) -> void:
	while me == _me and is_inside_tree():
		if not await _wait(randf_range(SEAT_TIME.x, SEAT_TIME.y), me):
			return
		if _person_near() and not is_led():
			await go(_choose())

## Somebody else decides what they do now: a talk, or the call of the person.
func is_led() -> bool:
	return character == null or character.is_busy() or _busy or (director != null and director.talk.has("manager"))

func _person_near() -> bool:
	return director == null or ManagerOffice.holds(director.ears.position(), 9.0)

func _choose() -> String:
	if Store.agents().any(func(w: Dictionary) -> bool: return w["agent"].get("state", "") == "needs_input"):
		return "switchboard"
	var all := 0.0
	for v: float in ROUNDS.values():
		all += v
	var dice := randf() * all
	for id: String in ROUNDS:
		dice -= ROUNDS[id]
		if dice <= 0.0:
			return id
	return "window"

## Goes to a place in the office, does what one does there, and comes back. Await it.
func go(id: String) -> void:
	if character == null or _busy:
		return
	_busy = true
	var me := _me
	var c := character
	var there := office.spot(id)
	went.emit(id)
	c.walk_to(there)
	if await _until_there(c, there.origin, me):
		await _do(id, c, me)
	_busy = false
	if me == _me and is_instance_valid(c) and not _is_spoken_to():
		went.emit("desk")
		c.return_to_station()

func _is_spoken_to() -> bool:
	return director != null and director.talk.has("manager")

func _until_there(c: Character, at: Vector3, me: int) -> bool:
	var left := 14.0
	while left > 0.0:
		if not await _wait(0.2, me) or _is_spoken_to():
			return false
		left -= 0.2
		if c.posture == Character.Posture.STANDING and c.global_position.distance_to(at) < 0.4:
			return await _wait(0.4, me)
	return false

func _do(id: String, c: Character, me: int) -> void:
	c.turn_to(office.sight(id))
	match id:
		"switchboard":
			for i in 3:
				c.play_once(&"present")
				Sfx.play_at("relay", office.switchboard, -6.0)
				if not await _stay(randf_range(2.4, 4.0), me): return
		"names":
			c.hold("papers")
			c.play_once(&"read")
			if not await _stay(5.0, me): return
			c.let_go("papers")
			c.play_once(&"think")
			await _stay(4.0, me)
		"kettle":
			office.boil(true)
			await _stay(3.0, me)
			c.hold("mug")
			c.play_once(&"drink")
			if await _stay(6.0, me):
				c.let_go("mug")
		"monitors", "model":
			c.play_once(&"think")
			if await _stay(4.5, me):
				c.play_once(&"look_a")
				await _stay(4.0, me)
		_:
			c.play_once(&"look_b")
			await _stay(7.0, me)

func _stay(seconds: float, me: int) -> bool:
	while seconds > 0.0:
		if not await _wait(minf(seconds, 0.4), me) or _is_spoken_to():
			return false
		seconds -= 0.4
	return true

func _wait(seconds: float, me: int) -> bool:
	if not is_inside_tree():
		return false
	await get_tree().create_timer(seconds, false).timeout
	return me == _me and is_inside_tree()

func _on_agent(window: String, agent: Dictionary, previous: String) -> void:
	var state := str(agent.get("state", ""))
	if state == previous:
		return
	if state in ["needs_input", "done", "errored"]:
		_note("%s  %s  %s" % [_clock(), {"needs_input": "CALL", "done": "DONE", "errored": "FAIL"}[state], Store.name_of(window)])
	if state == "needs_input" and _seen and not is_led():
		go("switchboard")

# --- the first evening --------------------------------------------------------------------------------------------------------

## The person has just walked in for the first time. Four things to try, and a voice on the radio.
func welcome() -> void:
	if not speech or not ManagerOffice.is_manned() or Settings.welcomed:
		_expect_question()
		return
	hud.welcome.open()
	say("hello_on_tape" if Store.is_recorded() else "hello")
	await hud.welcome.finished
	_expect_question()

func _expect_question() -> void:
	if is_asking():
		_invite = PATIENCE

## There is a question that nobody has answered, and that was not put yet.
static func is_asking() -> bool:
	return Store.manager.get("mode", "") == "ask" and not Settings.consent_asked

## Their words, played like an answer: in person when you stand before them, by radio otherwise.
func say(id: String) -> void:
	_said += 1
	Bus.manager_said.emit({"type": "manager_says", "id": "keeper%d" % _said, "text": SPEAKS[id], "spoken": SPEAKS[id], "reply_to": "", "urgency": "normal", "at": Store.now_ms()})

func _process(delta: float) -> void:
	if director == null or office == null:
		return
	var inside := ManagerOffice.holds(director.ears.position())
	if inside != _seen:
		_seen = inside
		if inside:
			_look_up()
	if _invite > 0.0 and is_asking() and not inside and _is_free():
		_invite -= delta
		if _invite <= 0.0:
			say("invite")
	if inside and speech and is_asking() and not _asked and _is_free() and character:
		_asked = true
		_ask()

func _is_free() -> bool:
	return hud != null and hud.mode == "play" and hud.welcome.is_over() and not director.talk.has("manager")

## Whoever comes in is seen: eyes and shoulders first, and a nod.
func _look_up() -> void:
	Sfx.set_room("office", 9.0)
	if character == null or character.is_busy():
		return
	var c := character
	c.look_at_node(director.ears.node())
	c.listen(true)
	c.gesture("nod")
	await _wait(2.6, _me)
	if is_instance_valid(c) and not _is_spoken_to():
		c.look_at_node(null)
		c.listen(false)
		if _busy:
			return
		c.return_to_station()

func _ask() -> void:
	say("ask")
	await _wait(2.0, _me)
	if hud.mode == "play" and is_asking():
		hud.open_hire()

func _on_done(req: String, ok: bool, _error: Dictionary, _data: Dictionary) -> void:
	if ok and speech and hud and hud.hire.owns(req) and hud.hire.chosen != "builtin":
		say("hired")

# --- their screen -----------------------------------------------------------------------------------------------------------

static func _clock() -> String:
	return Time.get_time_string_from_system().left(5)

## A hired agent has a pane of their own, and TUIOS sends it. The built-in manager keeps a book instead.
func _note(line: String) -> void:
	_page.append(KeepSigns.clean(line, 60))
	if _page.size() > 17:
		_page.remove_at(0)
	_write_page()

static func _party(end: Variant) -> String:
	return str(end.get("name", "somebody")) if end is Dictionary else "everybody"

func _write_page() -> void:
	if str(Store.manager.get("mode", "off")) in ["agent", "off"]:
		return
	var head := "\u001b[1mTHE BOOK OF THE KEEP\u001b[0m   %s" % Time.get_date_string_from_system()
	var body := "\n".join(PackedStringArray([head, "-".repeat(64)]) + _page + PackedStringArray(["_"]))
	Net.receive({"type": "screen", "window": "manager", "content": body, "cols": 64, "rows": 22, "rev": Time.get_ticks_usec(), "cursor": [2, _page.size() + 2]})
