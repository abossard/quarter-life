extends Node
## Everything between the person and the people: they stop and listen while you speak, say that they got it, and bring
## the answer: to your face when you are near, by radio to your visor when you are not.

const Desk := preload("res://director/voice_desk.gd")

const PATIENCE := 90.0        ## seconds that an answer waits until you have time for it
const THINKS := 10.0          ## seconds that the manager stays turned to you while the answer is on its way
const BUSY_LIMIT := 6.0       ## seconds that it waits for the end of the agent's own call
const ACKS := {
	"working": ["Got it. I finish this first.", "Heard you. It is next on my list.", "Right. After this one."],
	"needs_input": ["Noted. I still need that answer from you, though.", "Got it. There is a question open here, too."],
	"limit_reached": ["I have it. But I am off until the limit resets."],
	"errored": ["Got it. If this thing lets me.", "Heard you. One fire at a time."],
	"": ["On it.", "Got it.", "Right away.", "Leave it with me.", "All right, I look into it."],
}
const THANKS := {"approve": ["Thank you.", "Good, I go on.", "Thanks. Here we go."], "deny": ["Fine, I leave it.", "Understood. Not that way."], "": ["Thanks, that helps.", "Got it, thanks."]}

var partner := ""             ## window of the one you talk to

var _d: Director
var _ack: Desk.Line           ## ordered while you still speak, so that they answer at once
var _said := ""               ## req_id of what you said in this talk
var _decided := {}            ## req_id -> {window, action}
var _news: Array[Dictionary] = []   ## {window, text, purpose, from, left}
var _telling := ""            ## window of who tells you something now; "?" for a voice without a window
var _item := {}               ## what they tell
var _told := 0.0              ## 0 to 1
var _radio: AudioStreamPlayer

func setup(director: Director) -> void:
	_d = director
	Bus.talk_started.connect(_on_started)
	Bus.talk_ended.connect(_on_ended)
	Bus.answer_ready.connect(_on_answer)
	Bus.request_done.connect(_on_done)
	Bus.manager_said.connect(_on_manager)
	Net.said.connect(func(req: String, window: String, _text: String) -> void:
		if window == partner:
			_said = req)
	Net.responded.connect(func(req: String, window: String, action: String) -> void: _decided[req] = {"window": window, "action": action})

## True while somebody is with you, or has something to tell you.
func has(window: String) -> bool:
	return window != "" and (window == partner or window == _telling or _news.any(func(n: Dictionary) -> bool: return n["window"] == window))

# --- you talk to them ----------------------------------------------------------------------------------------------------------

func _on_started(window: String) -> void:
	partner = window
	_said = ""
	_ack = null
	_d.calls.release(window)
	# Who interrupts somebody does not want to hear it once more.
	if not _item.is_empty() and _told < 0.5 and _item["window"] != window:
		_news.push_front(_item)   # they start again when you are done
	_item = {}
	_telling = ""
	var c := _d.person(window)
	if c == null:
		return
	c.stop_speaking()
	if window == "manager":
		# They answer in a moment, in words of their own. On the radio they stay at what they do.
		if _d.ears.is_near(c.global_position):
			_face_you(c)
		return
	_face_you(c)
	_ack = _d.voices.order(window, _pick(ACKS.get(c.state, ACKS[""])), "status")

func _on_ended(window: String) -> void:
	if partner != window:
		return
	partner = ""
	var line := _ack
	_ack = null
	if _said != "" and line:
		_acknowledge(window, line, "accept")
		return
	_d.voices.drop(line)
	if window == "manager" and _said != "":
		await _pause(THINKS)
		if partner == window or has(window):
			return
	if _telling != window:
		_let_go(window)

func _acknowledge(window: String, line: Desk.Line, mood: String) -> void:
	var c := _d.person(window)
	if c == null:
		return
	_telling = window
	c.listen(true, mood)
	await _pause(0.35)
	await _d.voices.ready_for(line, 2.5)
	await _speak_to_you(window, line)
	_finish(window)

func _face_you(c: Character) -> void:
	c.look_at_node(_d.ears.node())
	c.listen(true)
	c.turn_to(_d.ears.position())
	_d.keep_drones_off(c.window_id, true)

## Back to work, unless you have turned to them again.
func _let_go(window: String) -> void:
	var c := _d.person(window)
	if c == null or partner == window:
		return
	c.look_at_node(null)
	c.listen(false)
	c.return_to_station()
	_d.keep_drones_off(window, false)

func _finish(window: String) -> void:
	if _telling == window:
		_telling = ""
		_let_go(window)

func _on_done(req: String, ok: bool, _error: Dictionary, _data: Dictionary) -> void:
	if req == _said and not ok and _d.person(partner):
		_d.person(partner).listen(true, "deny")
	if not _decided.has(req):
		return
	var what: Dictionary = _decided[req]
	_decided.erase(req)
	if not ok or _telling != "" or _d.person(what["window"]) == null:
		return
	var action: String = what["action"]
	var key := "approve" if action.begins_with("approve") else ("deny" if action == "deny" else "")
	_acknowledge(what["window"], _d.voices.order(what["window"], _pick(THANKS[key]), "status"), "deny" if key == "deny" else "accept")

# --- they talk to you ------------------------------------------------------------------------------------------------------------

## Something for your ears: an answer, or mail that is addressed to you. from is the party of the mail.
func tell(window: String, text: String, purpose: String, from := {}, urgent := false) -> void:
	if text.strip_edges() == "":
		return
	var item := {"window": window, "text": text, "purpose": purpose, "from": from, "left": PATIENCE}
	if urgent:
		_news.push_front(item)
	else:
		_news.append(item)

func _on_answer(window: String, answer: Dictionary) -> void:
	var text := str(answer.get("spoken", ""))
	tell(window, text if text != "" else str(answer.get("text", "")), "reply")

func _on_manager(line: Dictionary) -> void:
	var text := str(line.get("spoken", ""))
	tell("manager", text if text != "" else str(line.get("text", "")), "reply", {}, line.get("urgency", "") == "high" or str(line.get("reply_to", "")) != "")

func _process(delta: float) -> void:
	if _news.is_empty() or _d == null or not _d.started:
		return
	for i in range(_news.size() - 1, -1, -1):
		_news[i]["left"] -= delta
		if _news[i]["left"] <= 0.0:
			_news.remove_at(i)
	if _news.is_empty() or partner != "" or _telling != "":
		return
	var item: Dictionary = _news[0]
	var waited: float = PATIENCE - item["left"]
	if _d.calls.is_on_line(item["window"]) and waited < BUSY_LIMIT:
		return
	_news.pop_front()
	_deliver(item)

func _deliver(item: Dictionary) -> void:
	var window: String = item["window"]
	_telling = window if window != "" else "?"
	_item = item
	_told = 0.0
	var mark := _telling
	_d.calls.release(window)
	var from: Dictionary = item["from"]
	var voice := -1 if window != "" else Palette.hash_of(str(from.get("name", ""))) % 900
	var line := _d.voices.order(window, item["text"], item["purpose"], voice)
	var c := _d.person(window)
	if c and _d.ears.is_near(c.head_position()):
		_face_you(c)
		await _pause(0.4)
		await _d.voices.ready_for(line)
		await _speak_to_you(window, line)
	else:
		await _call_your_visor(window, str(from.get("name", "")), line)
	if _telling == mark:
		_item = {}
		_finish(mark)

func _speak_to_you(window: String, line: Desk.Line) -> void:
	var c := _d.person(window)
	if c == null or _telling != window:
		return
	c.listen(false)
	c.look_at_node(_d.ears.node())
	c.speak(line.stream, line.visemes, "face")
	if _d.ears.hears(c.head_position()):
		_d.subtitle(Store.name_of(window), line, Store.window(window).get("session", ""))
	await _tell_to_end(window, line.seconds)

func _call_your_visor(window: String, name: String, line: Desk.Line) -> void:
	var mark := _telling
	Sfx.play("line_click")
	var c := _d.person(window)
	if c:
		c.pick_up_phone()
	await _d.voices.ready_for(line)
	await _while_telling(mark, 0.5)
	if _telling != mark:
		return
	var speaker := Store.name_of(window) if window == "manager" or Store.windows.has(window) else name
	_d.subtitle(speaker + " (radio)", line, Store.window(window).get("session", ""))
	_play_radio(line.stream)
	c = _d.person(window)
	if c:
		c.speak(null, line.visemes, "phone")
	await _tell_to_end(mark, line.seconds)
	if _telling != mark and is_instance_valid(_radio):
		_radio.stop()
	Sfx.play("line_click")
	c = _d.person(window)
	if c:
		c.hang_up_phone()

## In your ear, not in the room.
func _play_radio(stream: AudioStream) -> void:
	if stream == null:
		return
	if _radio == null:
		_radio = AudioStreamPlayer.new()
		_radio.bus = &"Phone" if AudioServer.get_bus_index(&"Phone") >= 0 else &"Master"
		add_child(_radio)
	_radio.stream = stream
	_radio.play()

func _pause(seconds: float) -> void:
	await _while_telling(_telling, seconds)

func _while_telling(mark: String, seconds: float) -> void:
	var until := _d.clock + seconds
	while _d.clock < until and _telling == mark:
		await get_tree().process_frame

func _tell_to_end(mark: String, seconds: float) -> void:
	var from := _d.clock
	while _d.clock < from + seconds + 0.3 and _telling == mark:
		_told = (_d.clock - from) / maxf(seconds, 0.1)
		await get_tree().process_frame

func _pick(pool: Array) -> String:
	return pool[_d.dice.randi() % pool.size()]
