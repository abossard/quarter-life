extends Control
## You talk to one person: hold a key and speak, look at what was understood, send it. Or type it.
##
## State: "" closed, "opening" the microphone, "recording", "hearing" (the engine works), "editing" the transcript,
## "typing", "refused" (says why speech does not work and offers typing).

signal started(window: String)
signal ended(window: String)
signal sent(req: String, window: String, text: String)

const Glass := preload("res://ui/glass.gd")
const Words := preload("res://ui/words.gd")
const KeyButton := preload("res://ui/panels/key_button.gd")
const Waveform := preload("res://ui/panels/waveform.gd")
const Recorder := preload("res://player/voice_recorder.gd")

const WIDTH := 800.0
const BELOW := 54.0         ## what lies between the panel and the lower edge
const LONGEST := 60.0        ## seconds of speech in one go
const SHORTEST := 0.35
const REVIEW := 2.6          ## seconds in which you can still stop a transcript
const PATIENCE := 25.0       ## seconds that the speech engine gets

var net: Object = Net        ## a test puts its own here
var recorder := Recorder.new()
var state := ""
var window := ""
var edit := TextEdit.new()
var by_itself := false       ## the clock sent it, and not you

var _panel: PanelContainer
var _title: Label
var _note: Label
var _clock: Label
var _wave := Waveform.new()
var _message: Label
var _count := Control.new()
var _keys := HFlowContainer.new()
var _req := ""
var _asked: Array[String] = []   ## the last voice requests, also those that were called off
var _time := 0.0             ## in this state
var _review := 0.0
var _cut_off := false        ## you did not end this recording yourself, so it may be half a sentence
var _opening_key := KEY_NONE

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Glass.theme()
	add_child(recorder)
	recorder.chunk.connect(func(pcm: PackedByteArray) -> void:
		if state == "recording" or state == "opening":
			net.voice_chunk(pcm))
	_panel = Glass.panel(22)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	box.add_child(head)
	_title = Glass.label("", 32, Glass.ORANGE, Glass.RAJ_BOLD)
	head.add_child(_title)
	_note = Glass.label("", 22, Glass.DIM)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.size_flags_vertical = Control.SIZE_SHRINK_END
	_note.clip_text = true
	_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_note)
	_clock = Glass.label("", 28, Glass.ORANGE, Glass.RAJ_BOLD)
	head.add_child(_clock)
	_wave.recorder = recorder
	_wave.custom_minimum_size = Vector2(0, 104)
	box.add_child(_wave)
	_message = Glass.label("", 25, Glass.PALE)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_message)
	edit.custom_minimum_size = Vector2(0, 112)
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.context_menu_enabled = false
	edit.caret_blink = true
	edit.scroll_smooth = true
	edit.gui_input.connect(_on_edit_input)
	edit.text_changed.connect(_on_text_changed)
	box.add_child(edit)
	_count.custom_minimum_size = Vector2(0, 5)
	_count.draw.connect(_draw_count)
	box.add_child(_count)
	_keys.add_theme_constant_override("h_separation", 22)
	box.add_child(_keys)
	Bus.transcript_ready.connect(_on_transcript)
	Bus.request_done.connect(_on_request)
	_set_state("")

func is_open() -> bool:
	return state != ""

## True for a voice request. What goes wrong with it is told in this panel, or nowhere when nobody waits for it.
func owns(req: String) -> bool:
	return req in _asked

# --- what the person does ---------------------------------------------------------------------------------------------

func begin_voice(to: String) -> void:
	if state != "refused" and is_open():
		return
	if state == "":
		_open(to)
	_cut_off = false
	_req = ""
	if not Store.hello.get("voice", {}).get("stt", false):
		_refuse("No speech engine is running, so I cannot turn your voice into text.")
		return
	var why := recorder.start()
	if why != "":
		_refuse(why)
		return
	_req = net.voice_begin(to)
	_asked.append(_req)
	if _asked.size() > 8:
		_asked.pop_front()
	_set_state("opening")
	Sfx.play("rec_start", -6.0)   # the microphone hears it, too

## A recording hears nobody. The keys for speaking open the box for writing there, and it says why.
func write_instead(to: String, opened_by := KEY_NONE) -> void:
	if is_open():
		return
	begin_typing(to, "", opened_by)
	_message.text = "Nobody in a recording can hear you, so please write it."
	_message.visible = true

## The key went up. cut_off: something else ended it, so that the words must not go out before you have seen them.
func release_voice(cut_off := false) -> void:
	if state != "recording" and state != "opening":
		return
	_cut_off = cut_off
	var length := recorder.seconds
	var heard := recorder.heard
	var nothing := recorder.why_nothing(_time) if length == 0.0 else ""
	recorder.stop()
	Sfx.play("rec_stop")
	if nothing != "":
		net.voice_end(_req, "cancel")
		_refuse(nothing)
	elif length < SHORTEST:
		net.voice_end(_req, "cancel")
		_refuse("That was too short. Hold %s for as long as you speak." % Glass.key_name("talk") if Settings.holds("talk") else "That was too short.")
	elif not heard:
		net.voice_end(_req, "cancel")
		_refuse("The microphone is silent. Is it muted, or not allowed for this app? You can pick another one in the settings.")
	else:
		net.voice_end(_req, "transcribe")
		_set_state("hearing")

func begin_typing(to: String, text := "", opened_by := KEY_NONE) -> void:
	if state != "refused" and is_open():
		return
	_opening_key = opened_by
	if state == "":
		_open(to)
	edit.text = text
	_set_state("typing")
	edit.grab_focus()
	edit.set_caret_line(edit.get_line_count() - 1)
	edit.set_caret_column(edit.get_line(edit.get_line_count() - 1).length())

func send() -> void:
	if state != "typing" and state != "editing":
		return
	var text := edit.text.strip_edges()
	if text == "":
		cancel()
		return
	var to := window
	var req: String = net.say(to, text)
	_close()
	sent.emit(req, to, text)
	Sfx.play("ui_send")

func cancel() -> void:
	if not is_open():
		return
	if state in ["opening", "recording"]:
		recorder.stop()
		net.voice_end(_req, "cancel")
	elif state == "hearing":
		net.voice_end(_req, "cancel")
	_close()
	Sfx.play("ui_cancel")

# --- what comes back --------------------------------------------------------------------------------------------------

func _on_transcript(req: String, text: String, error: String) -> void:
	if state != "hearing" or req != _req:
		return
	text = text.strip_edges()
	if error != "":
		_refuse("I could not make out the words: %s" % error)
	elif text == "":
		_refuse("I heard you, but no words.")
	else:
		edit.text = text
		_review = REVIEW if Settings.auto_send_voice and not _cut_off else 0.0
		_set_state("editing")
		edit.grab_focus()
		edit.set_caret_line(edit.get_line_count() - 1)
		edit.set_caret_column(edit.get_line(edit.get_line_count() - 1).length())

func _on_request(req: String, ok: bool, error: Dictionary, _data: Dictionary) -> void:
	if not ok and req == _req and req != "" and state in ["opening", "recording", "hearing"]:
		recorder.stop()
		_refuse(str(error.get("message", "Speech does not work now.")))

# --- inside -----------------------------------------------------------------------------------------------------------

func _open(to: String) -> void:
	window = to
	by_itself = false
	_cut_off = false
	_req = ""
	started.emit(to)

func _close() -> void:
	var was := window
	_set_state("")
	window = ""
	_opening_key = KEY_NONE
	edit.release_focus()
	ended.emit(was)

func _refuse(why: String) -> void:
	_message.text = why
	_set_state("refused")
	Sfx.play("ui_error")

func _on_text_changed() -> void:
	Sfx.play("ui_type")
	_review = 0.0   # you are correcting it; no clock now
	_label_keys()

func _on_edit_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		_review = 0.0
	if not e is InputEventKey:
		return
	var k := e as InputEventKey
	if _opening_key != KEY_NONE and k.physical_keycode == _opening_key:
		if k.pressed and k.echo:
			edit.accept_event()   # the key that opened the box is still down
			return
		_opening_key = KEY_NONE
	if not k.pressed:
		return
	if k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		edit.accept_event()
		if k.shift_pressed:
			edit.insert_text_at_caret("\n")
		elif not k.echo:
			send()
	elif k.keycode == KEY_ESCAPE:
		edit.accept_event()
		cancel()
	elif not k.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
		_review = 0.0

func _process(delta: float) -> void:
	if state == "":
		return
	_time += delta
	match state:
		"opening":
			if recorder.seconds > 0.0:
				_set_state("recording")
			elif recorder.is_too_late(_time):
				var why := recorder.why_nothing(_time)
				recorder.stop()
				net.voice_end(_req, "cancel")
				_refuse(why)
		"recording":
			_clock.text = "%d:%02d" % [int(recorder.seconds) / 60, int(recorder.seconds) % 60]
			if recorder.seconds > LONGEST:
				release_voice(true)
		"hearing":
			if _time > PATIENCE:
				net.voice_end(_req, "cancel")
				_refuse("The speech engine does not answer.")
		"editing":
			if _review > 0.0:
				_review -= delta
				if _review <= 0.0:
					by_itself = true
					send()
			_count.queue_redraw()
	if edit.visible:
		_fit_edit()
	_place()

func _set_state(s: String) -> void:
	state = s
	_time = 0.0
	visible = s != ""
	if s == "":
		return
	var talking := s in ["opening", "recording", "hearing"]
	_wave.visible = talking
	_wave.frozen = s == "hearing"
	edit.visible = s in ["editing", "typing"]
	_count.visible = s == "editing" and _review > 0.0
	_message.visible = s == "refused"
	_title.text = Glass.fit(Glass.RAJ_BOLD, "TO " + Words.both_names(window).to_upper(), 32, _wide() * 0.6)
	_title.add_theme_color_override("font_color", Glass.RED if s == "refused" else Glass.ORANGE)
	_clock.text = ""
	_clock.visible = talking
	_note.text = {"opening": "Opening the microphone", "recording": "Listening", "hearing": "Finding the words", "editing": "You were cut off. This is what I understood" if _cut_off else "This is what I understood", "typing": "This evening is recorded" if Store.is_recorded() else "Your words go in as a prompt", "refused": ""}[s]
	edit.placeholder_text = "Write to %s" % Store.name_of(window)
	_label_keys()
	_place()

func _label_keys() -> void:
	for c in _keys.get_children():
		c.queue_free()
	match state:
		"opening", "recording":
			_keys.add_child(KeyButton.create(Glass.key_name("talk"), "LET GO TO SEND" if Settings.holds("talk") else "PRESS AGAIN TO SEND", release_voice))
			_keys.add_child(KeyButton.create("ESC", "CANCEL", cancel, Glass.DIM))
		"hearing":
			_keys.add_child(KeyButton.create("ESC", "CANCEL", cancel, Glass.DIM))
		"editing", "typing":
			_keys.add_child(KeyButton.create(Settings.key_label(KEY_ENTER), "SEND NOW" if state == "editing" and _review > 0.0 else "SEND", send))
			_keys.add_child(KeyButton.create("SHIFT+" + Settings.key_label(KEY_ENTER), "NEW LINE", func() -> void: edit.insert_text_at_caret("\n"), Glass.DIM))
			_keys.add_child(KeyButton.create("ESC", "CANCEL", cancel, Glass.DIM))
			_count.visible = state == "editing" and _review > 0.0
		"refused":
			_keys.add_child(KeyButton.create(Glass.key_name("type"), "TYPE INSTEAD", begin_typing.bind(window)))
			_keys.add_child(KeyButton.create("ESC", "CLOSE", cancel, Glass.DIM))

## As high as its text, up to a point. Asked each frame: how the text wraps is only known after the layout.
func _fit_edit() -> void:
	var rows := 0
	for i in edit.get_line_count():
		rows += 1 + edit.get_line_wrap_count(i)
	var high := rows * edit.get_line_height() + 34.0
	edit.custom_minimum_size.y = clampf(high, 78.0, minf(300.0, size.y * 0.34))
	if high <= edit.size.y:
		edit.scroll_vertical = 0.0

func _place() -> void:
	var wide := _wide()
	_panel.size = Vector2(wide, 0)
	_panel.position = Vector2((size.x - wide) / 2.0, size.y - BELOW - _panel.size.y).round()

func _wide() -> float:
	return minf(WIDTH, size.x - 40.0)

## How much of the screen's bottom the panel takes, for the subtitles.
func height() -> float:
	return _panel.size.y + BELOW if is_open() else 0.0

func _draw_count() -> void:
	_count.draw_rect(Rect2(Vector2.ZERO, _count.size), Glass.FAINT)
	_count.draw_rect(Rect2(Vector2.ZERO, Vector2(_count.size.x * clampf(_review / REVIEW, 0.0, 1.0), _count.size.y)), Glass.ORANGE)
