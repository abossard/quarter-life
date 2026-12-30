extends Control
## The line to the manager: a key or your voice opens it, and what you say goes out as soon as you stop. No editing here.
## You go on walking while you speak. The answer is a voice and a subtitle; that is the business of the director.
##
## State: "" closed, "opening" the microphone, "recording", "hearing" (words are being found), "thinking" (the manager has
## them), "refused" (says why, and goes away by itself).

signal started()
signal ended()

const Glass := preload("res://ui/glass.gd")
const Recorder := preload("res://player/voice_recorder.gd")
const Detector := preload("res://player/voice_detector.gd")

const WHO := "manager"
const LONGEST := 60.0
const SHORTEST := 0.35
const PATIENCE := 25.0        ## seconds that the speech engine gets
const THINKING := 40.0        ## seconds that the words stay without an answer
const READING := 6.5          ## seconds that a refusal stays
const WIDTH := 620.0
const HIGH := 76.0

var net: Object = Net         ## a test puts its own here
var recorder: Recorder        ## the one of the talk panel
var detector := Detector.new()
var state := ""
var words := ""               ## what was understood
var in_person := false        ## the manager stands in front of you
var hands_free := false       ## nobody pressed a key for this one

var _req := ""
var _asked: Array[String] = []
var _time := 0.0
var _shown := 0.0
var _say_why := ""
var _bars := PackedFloat32Array()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.resize(48)
	add_child(detector)
	detector.began.connect(_on_voice)
	detector.went_on.connect(func(pcm: PackedByteArray) -> void:
		if hands_free and state == "recording":
			net.voice_chunk(pcm))
	detector.ended.connect(func() -> void:
		if hands_free and state == "recording":
			_send())
	detector.called_off.connect(func() -> void:
		if hands_free:
			cancel())
	if recorder:
		recorder.chunk.connect(func(pcm: PackedByteArray) -> void:
			if is_open_to_you() and not hands_free:
				net.voice_chunk(pcm))
	Bus.transcript_ready.connect(_on_transcript)
	Bus.request_done.connect(_on_request)
	Bus.manager_said.connect(_on_said)
	Bus.connected.connect(func(_h: Dictionary) -> void: listen())

func is_open() -> bool:
	return state != ""

## The microphone is open for the manager.
func is_open_to_you() -> bool:
	return state in ["opening", "recording"]

func owns(req: String) -> bool:
	return req in _asked

## 0 to 1.
func level() -> float:
	return (detector.recorder if hands_free else recorder).level if state == "recording" else 0.0

## For the lamp on the visor: "" when hands-free is off.
func hands_free_state() -> String:
	return "hearing" if hands_free and state == "recording" else detector.state

# --- what the person does ---------------------------------------------------------------------------------------------

## Hands-free, when the person wants that. The microphone stays shut until it is known that somebody at the other end hears.
func listen() -> void:
	detector.turn(Settings.hands_free and not Store.hello.is_empty() and not Store.is_recorded())

func begin(near := false) -> void:
	if is_open_to_you():
		return
	in_person = near
	hands_free = false
	var why := _why_not()
	if why == "":
		detector.mute(true)
		why = recorder.start()
		if why != "":
			why = _or_type(why)
	if why != "":
		refuse(why)
		return
	_open_line()
	_set_state("opening")
	Sfx.play("radio_in" if not near else "rec_start", -6.0)

## cut_off: you have left the game while you spoke. There is no box here in which half a sentence could wait.
func release(cut_off := false) -> void:
	if not is_open_to_you() or hands_free:
		return
	var length := recorder.seconds
	var heard := recorder.heard
	var trouble := recorder.trouble() if length == 0.0 else ""
	var nothing := recorder.why_nothing(_time) if length == 0.0 else ""
	recorder.stop()
	if trouble != "":
		_drop(_or_type(trouble))
	elif cut_off:
		_drop("You left while you were speaking, so I have not passed it on.")
	elif nothing != "":
		_drop(_or_type(nothing))
	elif length < SHORTEST:
		_drop("That was too short. %s for as long as you speak." % ("Hold %s" % Glass.key_name("call_manager")) if Settings.holds("call_manager") else "That was too short.")
	elif not heard:
		_drop("The microphone is silent. Is it muted, or not allowed for this app? You can pick another one in the settings.")
	else:
		_send()

func cancel() -> void:
	if is_open_to_you():
		if not hands_free:
			recorder.stop()
		net.voice_end(_req, "cancel")
	elif state == "hearing":
		net.voice_end(_req, "cancel")
	elif state == "":
		return
	Sfx.play("ui_cancel")
	_set_state("")

## Words that were typed are shown and awaited like spoken ones.
func await_answer(req: String, text: String) -> void:
	_req = req
	words = text
	in_person = false
	hands_free = false
	_set_state("thinking")

func refuse(why: String) -> void:
	_say_why = why
	_set_state("refused")
	Sfx.play("ui_error")

# --- inside -----------------------------------------------------------------------------------------------------------

func _why_not() -> String:
	if Store.manager.get("mode", "off") == "off":
		return "Nobody sits in the office. You can change that in the settings, under Manager."
	if not Store.hello.get("voice", {}).get("stt", false):
		return _or_type("No speech engine is running, so I cannot turn your voice into text.")
	return ""

static func _or_type(why: String) -> String:
	return "%s Press %s to type." % [why, Glass.key_name("type")]

func _open_line() -> void:
	words = ""
	_req = net.voice_begin(WHO)
	_asked.append(_req)
	if _asked.size() > 8:
		_asked.pop_front()

func _drop(why: String) -> void:
	net.voice_end(_req, "cancel")
	refuse(why)

func _send() -> void:
	net.voice_end(_req, "say")
	Sfx.play("radio_out" if not in_person else "rec_stop", -4.0)
	_set_state("hearing")

func _on_voice(first: PackedByteArray) -> void:
	if state in ["opening", "recording", "hearing"] or _why_not() != "":
		return
	in_person = false
	hands_free = true
	_open_line()
	net.voice_chunk(first)
	_set_state("recording")

func _on_transcript(req: String, text: String, error: String) -> void:
	if req != _req or state != "hearing":
		return
	words = text.strip_edges()
	if error != "":
		refuse("I could not make out the words: %s" % error)
	elif words == "":
		# A cough is no reason to complain when nobody pressed a key.
		if hands_free:
			_set_state("")
		else:
			refuse("I heard you, but no words.")
	else:
		_set_state("thinking")

func _on_request(req: String, ok: bool, error: Dictionary, _data: Dictionary) -> void:
	if not ok and req == _req and req != "" and is_open():
		if is_open_to_you() and not hands_free:
			recorder.stop()
		refuse(str(error.get("message", "The office does not answer.")))

func _on_said(line: Dictionary) -> void:
	if state in ["thinking", "hearing"] and str(line.get("reply_to", "")) == _req:
		_set_state("")

func _set_state(s: String) -> void:
	var was := is_open_to_you()
	state = s
	_time = 0.0
	if is_open_to_you() and not was:
		_bars.fill(0.0)
		started.emit()
	elif was and not is_open_to_you():
		ended.emit()

func _process(delta: float) -> void:
	_time += delta
	match state:
		"opening":
			if recorder.seconds > 0.0:
				_set_state("recording")
			elif recorder.is_too_late(_time):
				var why := recorder.why_nothing(_time)
				recorder.stop()
				_drop(_or_type(why))
		"recording":
			if not hands_free and recorder.seconds > LONGEST:
				release()
		"hearing":
			if _time > PATIENCE:
				_drop("The speech engine does not answer.")
		"thinking":
			if _time > THINKING:
				_set_state("")
		"refused":
			if _time > READING and not recorder.is_asked_about():     # else it says what to do with a question that is still open
				_set_state("")
	_shown = move_toward(_shown, 1.0 if state != "" else 0.0, delta * 6.0)
	if state == "recording":
		_bars.remove_at(0)
		_bars.append(level())
	visible = _shown > 0.0
	if visible:
		queue_redraw()

## How much room it takes over the keys, for the subtitles.
func height() -> float:
	return _high() + 14.0 if state != "" else 0.0

func _wide() -> float:
	return minf(WIDTH, size.x - 48.0)

## Why nobody hears you may need a second line.
func _high() -> float:
	return HIGH + 22.0 if state == "refused" and Glass.measure(Glass.RAJ, _say_why, 19) >= _wide() - 48.0 else HIGH

var low := 188.0              ## how far over the lower edge it lies

func _draw() -> void:
	var a := smoothstep(0.0, 1.0, _shown)
	var wide := _wide()
	var high := _high()
	var r := Rect2((size.x - wide) / 2.0, size.y - low - high + (1.0 - a) * 14.0, wide, high)
	var bad := state == "refused"
	var tint := Glass.RED if bad else Glass.ORANGE
	Glass.plate(self, r, 16, Color(0.024, 0.020, 0.018, 0.84 * a), Glass.fade(tint, 0.55 * a))
	var name := Store.name_of(WHO).to_upper()
	var left := r.position + Vector2(24, 0)
	_lamp(r.position + Vector2(34, 26), tint, a)
	var says: String = {"opening": "OPENING THE LINE", "recording": "HEARS YOU" if hands_free else "IS ON THE LINE", "hearing": "FINDING THE WORDS", "thinking": "THINKS ABOUT IT", "refused": "CANNOT HEAR YOU", "": ""}[state]
	var head_x := left.x + 28.0
	var fit_name := Glass.fit(Glass.RAJ_BOLD, name, 23, wide * 0.42)
	Glass.text(self, Glass.RAJ_BOLD, Vector2(head_x, r.position.y + 33), fit_name, 23, Glass.fade(tint, a))
	var nw := Glass.measure(Glass.RAJ_BOLD, fit_name, 23)
	Glass.text(self, Glass.RAJ, Vector2(head_x + nw + 12, r.position.y + 33), says, 20, Glass.fade(Glass.DIM, a))
	if is_open_to_you():
		_draw_bars(Rect2(left.x, r.position.y + 42, wide - 48.0, 24), a)
		var hint := "ESC  CANCEL" if not hands_free else ""
		Glass.text(self, Glass.RAJ_BOLD, Vector2(r.end.x - 150, r.position.y + 33), hint, 19, Glass.fade(Glass.DIM, a), Glass.RIGHT, 126)
	elif state == "hearing":
		_draw_run(Rect2(left.x, r.position.y + 50, wide - 48.0, 6), a)
	elif bad:
		draw_multiline_string(Glass.RAJ, Vector2(left.x, r.position.y + 54), _say_why, Glass.LEFT, wide - 48.0, 19, 1 if high == HIGH else 2, Glass.fade(Glass.PALE, a), TextServer.BREAK_WORD_BOUND, TextServer.JUSTIFICATION_NONE)
	elif words != "":
		Glass.text(self, Glass.RAJ, Vector2(left.x, r.position.y + 60), Glass.fit(Glass.RAJ, "“%s”" % Glass.one_line(words), 21, wide - 90.0), 21, Glass.fade(Glass.PALE, a))
		for i in 3:
			var up := 0.0 if Settings.calm else maxf(sin(_time * 6.0 - i * 0.9), 0.0) * 5.0
			draw_circle(Vector2(r.end.x - 52 + i * 11, r.position.y + 54 - up), 3.0, Glass.fade(Glass.ORANGE, a), true, -1.0, true)

## Full while you are heard, a ring while somebody works on it, a cross when it failed.
func _lamp(at: Vector2, c: Color, a: float) -> void:
	c = Glass.fade(c, a)
	if state == "refused":
		Glass.state_mark(self, at, 8.0, "errored", c)
	elif is_open_to_you():
		draw_circle(at, 5.0 + 4.0 * level(), c, true, -1.0, true)
		draw_arc(at, 10.5, 0, TAU, 28, Glass.fade(c, 0.5), 1.5, true)
	else:
		Glass.state_mark(self, at, 9.0, "working", c)

func _draw_bars(r: Rect2, a: float) -> void:
	var step := r.size.x / _bars.size()
	var mid := r.get_center().y
	for i in _bars.size():
		var h := maxf(_bars[i] * r.size.y * 0.5, 1.2)
		var c := Glass.ORANGE.lerp(Glass.RED, clampf((_bars[i] - 0.85) * 6.0, 0.0, 1.0))
		draw_rect(Rect2(r.position.x + i * step, mid - h, step * 0.55, h * 2.0), Glass.fade(c, a * (0.35 + 0.65 * float(i) / _bars.size())))

func _draw_run(r: Rect2, a: float) -> void:
	draw_rect(r, Glass.fade(Glass.FAINT, a * 0.6))
	var at := 0.5 if Settings.calm else 0.5 - 0.5 * cos(_time * 3.0)
	draw_rect(Rect2(r.position.x + at * (r.size.x - 90.0), r.position.y, 90.0, r.size.y), Glass.fade(Glass.ORANGE, a))
