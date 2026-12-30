extends RefCounted
## Plays one call with real people: lift, ring, answer, speak, listen, nod, hang up. Or, when both are in one room, the
## caller walks over and they talk face to face.
##
## Anything can go away while it runs: a person, a desk, a room, the person's patience. So nothing here waits for another
## module without a limit, everybody is looked up again after each wait, and at the end every phone is quiet again.

const Plan := preload("res://director/call_plan.gd")
const Desk := preload("res://director/voice_desk.gd")

const RING := 1.7               ## shortest ring; the voice is fetched meanwhile
const RING_LONGEST := 7.0
const NOBODY := 4.5             ## how long it rings where nobody sits
const GAP := 0.35
const WALK_LIMIT := 14.0
const NOTED: Array[String] = ["Got it.", "Understood.", "Noted.", "Right.", "Yes, heard you.", "All right.", "Will keep it in mind."]
const NOTED_BY := {
	"needs_input": ["Noted. I am waiting for a signature here.", "Heard you. I am stuck until somebody says yes."],
	"errored": ["Noted. Things are on fire here.", "Heard you. It is a bad moment, but noted."],
	"limit_reached": ["Put it in the tray, please.", "Noted. I am off duty until the limit resets."],
}

var call: Plan.Call
var over := false
var cut := false               ## end as soon as it looks natural
var _d: Director
var _ordered := 0              ## lines of the call for which a voice is on its way
var _taken := ""               ## the window whose person somebody else needs now

func _init(director: Director, plan_call: Plan.Call) -> void:
	_d = director
	call = plan_call

## The person turned to `window`, or its agent has left. The others say goodbye and hang up.
func stop(window: String) -> void:
	cut = true
	call.open = false
	_taken = window

func play() -> void:
	match call.kind:
		Plan.PHONE:
			var a := _who(call.from)
			var b := _who(call.to)
			if a and b and _d.should_walk_over(call, a, b):
				await _visit()
			else:
				await _phone()
		Plan.INBOUND:
			await _phone()
		Plan.NOTICE:
			await _notice()
	call.open = false
	over = true

# --- on the phone --------------------------------------------------------------------------------------------------------------

func _phone() -> void:
	var caller := _who(call.from)
	var bell := _phone_of(call.to)
	var first := _order(0)
	if caller:
		_label(call.from, _name(call.to))
		if not await _do(caller, caller.pick_up_phone, 9.0):
			caller = null
	_label(call.to, _name(call.from))
	if bell:
		bell.ring(true)
	var rung := _d.clock
	var callee := _who(call.to)
	if callee:
		await _bring_to_desk(callee)
		while not cut and (_d.clock - rung < RING or (not first[0].done and _d.clock - rung < RING_LONGEST)):
			await _frame()
	else:
		await _pause(NOBODY)
	if is_instance_valid(bell):
		bell.ring(false)
	callee = _who(call.to)
	if callee and not cut:
		if await _do(callee, callee.pick_up_phone, 7.0):
			callee.listen(true)
			await _pause(0.4)
	if caller or _who(call.from) or call.kind == Plan.INBOUND:
		await _talk(first, "phone")
	await _hang_up()

## Whoever is at the coffee machine goes back to the desk while it rings; from further away they answer where they are.
func _bring_to_desk(who: Character) -> void:
	var ws := _station(call.to)
	if ws == null or not who.has_method("take_seat"):
		return
	var far := who.global_position.distance_to(ws.seat.global_position)
	if far > 0.8 and far < 6.5:
		await _do(who, who.take_seat, 6.5)

func _hang_up() -> void:
	for party: Dictionary in [call.from, call.to]:
		var c := _who(party)
		_label(party, "")
		if c == null:
			continue
		c.stop_speaking()
		if c.window_id != _taken:
			c.listen(false)
			c.look_at_node(null)
		c.hang_up_phone()
	await _pause(1.0, true)

# --- face to face ---------------------------------------------------------------------------------------------------------------

func _visit() -> void:
	var caller := _who(call.from)
	var callee := _who(call.to)
	var first := _order(0)
	if await _walk_up_to(caller, callee):
		caller.look_at_node(callee)
		callee.look_at_node(caller)
		callee.listen(true)
		await _pause(0.5)
		await _talk(first, "face")
	for party: Dictionary in [call.from, call.to]:
		var c := _who(party)
		if c and c.window_id != _taken:
			c.stop_speaking()
			c.look_at_node(null)
			c.listen(false)
			if party == call.from:
				c.return_to_station()

func _walk_up_to(caller: Character, callee: Character) -> bool:
	var ws := _station(call.to)
	var at: Transform3D
	if ws and callee.global_position.distance_to(ws.seat.global_position) < 0.8:
		at = ws.visitor.global_transform.orthonormalized()
	else:
		var way := (caller.global_position - callee.global_position) * Vector3(1, 0, 1)
		way = way.normalized() if way.length() > 0.3 else -callee.global_basis.z
		at = Transform3D(Basis.looking_at(-way), callee.global_position + way * 1.25)
	var state := {"there": false}
	var note := func() -> void: state["there"] = true
	caller.arrived.connect(note, CONNECT_ONE_SHOT)
	caller.walk_to(at)
	var until := _d.clock + WALK_LIMIT
	var hailed := false
	while not state["there"] and _d.clock < until and not cut:
		await _frame()
		caller = _who(call.from)
		callee = _who(call.to)
		if caller == null or callee == null:
			return false
		if not hailed and caller.global_position.distance_to(callee.global_position) < 3.0:
			hailed = true          # they look up, and stay where they are
			callee.look_at_node(caller)
			callee.listen(true)
	if is_instance_valid(caller) and caller.arrived.is_connected(note):
		caller.arrived.disconnect(note)
	return not cut and _who(call.from) != null and _who(call.to) != null

# --- to the whole room -----------------------------------------------------------------------------------------------------------

func _notice() -> void:
	var room := _d.level.room(call.session)
	var line: Desk.Line = _order(0)[0]
	var caller := _who(call.from)
	if caller:
		_label(call.from, "ALL")
		await _do(caller, caller.pick_up_phone, 9.0)
	var horn: Node3D = room.pa_speaker() if room else null
	var heard := horn != null and _d.ears.hears(horn.global_position)
	if heard:
		Sfx.play_at("pa_chime", horn)
		await _pause(1.2)
	await _d.voices.ready_for(line)
	if cut or not is_instance_valid(room):
		await _hang_up()
		return
	var crowd := _d.people_in(call.session)
	for c in crowd:
		if c.window_id != call.from.get("window", "") and not _d.is_taken(c.window_id):
			c.look_at_node(horn)
	if horn and horn.has_method("set_live"):
		horn.call("set_live", true)
	caller = _who(call.from)
	var played: Node = Sfx.speak_at(line.stream, horn, "pa") if heard and line.stream else null
	if caller:
		caller.speak(null if played else line.stream, line.visemes, "phone")
	if heard:
		_subtitle(call.from, line, "PA")
	await _pause(line.seconds + 0.3)
	if is_instance_valid(horn) and horn.has_method("set_live"):
		horn.call("set_live", false)
	for c: Variant in crowd:
		if is_instance_valid(c) and not _d.is_taken((c as Character).window_id):
			(c as Character).look_at_node(null)
	await _hang_up()

# --- talking --------------------------------------------------------------------------------------------------------------------

## The voices for what is said from line `first` on.
func _order(first: int) -> Array[Desk.Line]:
	var out: Array[Desk.Line] = []
	var heard := _heard_soon()
	_ordered = call.lines.size()
	for text in call.texts(first):
		out.append(_d.voices.order(str(call.from.get("window", "")), text, "mail", _voice_of(call.from), heard))
	return out

func _talk(lines: Array[Desk.Line], style: String) -> void:
	var said := _ordered       # an answer can be there before the phone is picked up
	for line in lines:
		await _say(call.from, call.to, line, style)
	# More may have come meanwhile, from either side. They stay on the line for it.
	var answered := false
	while not cut and said < call.lines.size():
		var more: Dictionary = call.lines[said]
		said += 1
		var speaker := call.to if more["back"] else call.from
		var other := call.from if more["back"] else call.to
		answered = answered or more["back"]
		var line := _d.voices.order(str(speaker.get("window", "")), Plan.Babble.plain(more["text"], Plan.SHORT), "mail", _voice_of(speaker), _heard_soon())
		await _d.voices.ready_for(line)
		await _say(speaker, other, line, style)
	call.open = false
	if not answered:
		await _acknowledge(style)

func _say(speaker: Dictionary, listener: Dictionary, line: Desk.Line, style: String) -> void:
	await _d.voices.ready_for(line)
	if cut:
		return
	var mouth := _who(speaker)
	var ear := _who(listener)
	if ear:
		if mouth:
			mouth.listen(false)
		ear.listen(true)
	var by_mouth := mouth != null and _d.ears.hears(mouth.head_position())
	var by_wire := style == "phone" and ear != null and _d.ears.hears(ear.head_position())
	if by_mouth and by_wire and _d.level.room_at(mouth.global_position) != _d.level.room_at(ear.global_position):
		by_mouth = _d.ears.distance(mouth.global_position) <= _d.ears.distance(ear.global_position)
	if mouth:
		mouth.speak(line.stream if by_mouth else null, line.visemes, style)
	if by_wire and not by_mouth and line.stream:
		Sfx.speak_at(line.stream, _handset_of(listener, ear), "phone_far")
	if by_mouth or by_wire:
		_subtitle(speaker, line)
	var until := _d.clock + line.seconds + GAP
	var nod := _d.clock + line.seconds * _d.dice.randf_range(0.35, 0.7)
	while _d.clock < until and not cut:
		await _frame()
		if _who(speaker) == null and mouth != null:
			break
		if _d.clock > nod:
			nod = INF
			ear = _who(listener)
			if ear and line.seconds > 1.6:
				ear.gesture("nod")
	if cut:
		mouth = _who(speaker)
		if mouth:
			mouth.stop_speaking()

## A word from the one who was called. Only when somebody can hear it; else a nod does.
func _acknowledge(style: String) -> void:
	var ear := _who(call.to)
	if cut or ear == null:
		return
	ear.listen(true, "accept")
	if not _d.ears.hears(ear.head_position()):
		await _pause(0.7)
		return
	var pool: Array = NOTED_BY.get(ear.state, NOTED)
	var line := _d.voices.order(ear.window_id, pool[_d.dice.randi() % pool.size()], "status")
	await _d.voices.ready_for(line, 3.0)
	await _pause(0.15)
	await _say(call.to, call.from, line, style)

func _subtitle(party: Dictionary, line: Desk.Line, by := "") -> void:
	_d.subtitle(_name(party) + (" (%s)" % by if by != "" else ""), line, str(Store.window(str(party.get("window", ""))).get("session", call.session)))

# --- who and where ----------------------------------------------------------------------------------------------------------------

func _who(party: Dictionary) -> Character:
	return _d.person(str(party.get("window", "")))

func _station(party: Dictionary) -> Workstation:
	return _d.station(str(party.get("window", "")))

func _phone_of(party: Dictionary) -> DeskPhone:
	var ws := _station(party)
	return ws.phone if ws and is_instance_valid(ws.phone) else null

func _handset_of(party: Dictionary, holder: Character) -> Node3D:
	var phone := _phone_of(party)
	return phone if phone else holder

func _name(party: Dictionary) -> String:
	var window := str(party.get("window", ""))
	if Store.windows.has(window):
		return Store.name_of(window)
	return str(party.get("name", "someone"))

## The little window on the phone shows who is at the other end.
func _label(party: Dictionary, who: String) -> void:
	var phone := _phone_of(party)
	if phone and phone.has_method("set_far_end"):
		phone.call("set_far_end", who)

## Agents have their own voice; TUIOS has the announcer's; everybody else gets one that stays the same.
static func _voice_of(party: Dictionary) -> int:
	match str(party.get("kind", "")):
		"agent": return -1
		"system": return -2
	return Palette.hash_of(str(party.get("name", ""))) % 900

func _heard_soon() -> bool:
	for party: Dictionary in [call.from, call.to]:
		var ws := _station(party)
		if ws and _d.ears.hears(ws.global_position + Vector3.UP):
			return true
	var room := _d.level.room(call.session) if call.kind == Plan.NOTICE else null
	return room != null and _d.ears.hears(room.pa_speaker().global_position)

# --- waiting ------------------------------------------------------------------------------------------------------------------------

func _frame() -> void:
	await _d.get_tree().process_frame

func _pause(seconds: float, to_the_end := false) -> void:
	var until := _d.clock + seconds
	while _d.clock < until and (to_the_end or not cut):
		await _frame()

## Runs something that a person does and waits for its end, but not longer than `limit`, and not for somebody who left.
## True when it came to its end.
func _do(who: Character, act: Callable, limit: float) -> bool:
	var state := {"done": false}
	_run(act, state)
	var until := _d.clock + limit
	while not state["done"]:
		if not is_instance_valid(who) or _d.clock > until or cut:
			return false
		await _frame()
	return is_instance_valid(who) and not cut

static func _run(act: Callable, state: Dictionary) -> void:
	await act.call()
	state["done"] = true
