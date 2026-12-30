extends "res://ui/panels/form.gd"
## The page of the manager: who they are, how they sound, what they may do, and who does the thinking. Every change goes to
## the bridge at once (Net.manager_set) and is kept there, in a file that one can also edit by hand.

signal hire_wanted()

const Portraits := preload("res://ui/panels/portraits.gd")
const PRONOUNS: Array[String] = ["she/her", "he/him", "they/them"]
const SPEAKS: Array[String] = ["never", "important", "chatty"]
const EFFORTS: Array[String] = ["", "low", "medium", "high"]
const LAST_VOICE := 903
const SAMPLE := "Good evening. This is how I would sound. The kettle is on, and nobody needs you."

var net: Object = Net
var status: Label

var _portraits := Portraits.new()
var _asked: Array[String] = []
var _faces := {}               ## avatar id -> button
var _voice := -1
var _voice_gauge: Gauge
var _voice_words: Label
var _sample := ""
var _speaker := AudioStreamPlayer.new()
var _at_work: Array[Button] = []

func _ready() -> void:
	add_child(_portraits)
	add_child(_speaker)
	_speaker.bus = &"Voice" if AudioServer.get_bus_index(&"Voice") >= 0 else &"Master"
	_portraits.taken.connect(func(id: String, picture: Texture2D) -> void:
		if _faces.has(id):
			(_faces[id] as Button).set_meta("picture", picture)
			(_faces[id] as Button).queue_redraw())
	Bus.request_done.connect(_on_done)
	Bus.speech_ready.connect(func(speech: Dictionary) -> void:
		if speech["req_id"] == _sample and _sample != "":
			_speaker.stream = speech["stream"]
			_speaker.play())
	Bus.manager_changed.connect(func(_m: Dictionary) -> void: show_status())

func owns(req: String) -> bool:
	return req in _asked

func put(patch: Dictionary) -> void:
	_asked.append(net.manager_set(patch))
	if _asked.size() > 12:
		_asked.pop_front()

static func setting(key: String, usual: Variant) -> Variant:
	var more: Variant = Store.manager.get("settings")
	return more.get(key, usual) if more is Dictionary else usual

## Who is at work, in a sentence that also says what it costs.
static func at_work() -> String:
	match str(Store.manager.get("mode", "off")):
		"off": return "Nobody sits in the office."
		"agent":
			if Store.is_recorded():
				return "This evening is recorded, and so is the manager. Nothing here costs anything."
			var who := harness_name()
			return "%s does the thinking. It runs in TUIOS with your own account and may cost money." % who
	return "The built-in manager is at work. It costs nothing and uses no AI."

static func harness_name() -> String:
	var id := str(Store.manager.get("harness", ""))
	for c: Dictionary in Store.manager.get("choices", []):
		if str(c.get("id", "")) == id:
			return str(c.get("label", id))
	return id if id != "" else "A hired agent"

func show_status() -> void:
	var m := Store.manager
	var detail := str(m.get("detail", ""))
	status.text = at_work() + (" " + detail if str(m.get("mode", "")) == "agent" else "")
	status.add_theme_color_override("font_color", Glass.PALE)
	var now := {"builtin": 0, "ask": 0, "agent": 1}.get(str(m.get("mode", "off")), 2) as int
	for i in _at_work.size():
		_at_work[i].set_pressed_no_signal(i == now)

func fill(a: VBoxContainer, b: VBoxContainer) -> void:
	var m := Store.manager
	status = note("", Glass.PALE)
	_at_work = segments("mode", self, ["BUILT IN", "HIRED AGENT", "NOBODY"], 0, func(i: int) -> void:
		if i == 1:
			hire_wanted.emit()
		else:
			put({"mode": ["builtin", "", "off"][i]}))
	show_status()
	a.call("head", "WHO THEY ARE")
	a.call("write", "name", "Name", str(m.get("name", "")), "Somebody picks one", func(t: String) -> void: put({"name": t}), 60)
	var said: LineEdit = a.call("write", "pronouns", "Pronouns", str(m.get("pronouns", "")), "she/her, he/him, they/them, or their own", func(t: String) -> void: put({"pronouns": t}), 40)
	a.call("segments", "pronouns_quick", a.call("row", ""), PRONOUNS, PRONOUNS.find(said.text), func(i: int) -> void:
		said.text = PRONOUNS[i]
		put({"pronouns": PRONOUNS[i]}))
	a.call("write", "personality", "Personality", str(setting("personality", "")), "dry, warm, quietly amused", func(t: String) -> void: put({"personality": t}), 300)
	a.call("head", "VOICE")
	_voice_rows(a)
	a.add_child(Glass.label("Speaks up without being asked", 24, Glass.PALE))
	a.call("segments", "speaks_up", a, ["NEVER", "IF IT MATTERS", "OFTEN"], SPEAKS.find(str(setting("speaks_up", "important"))), func(i: int) -> void: put({"speaks_up": SPEAKS[i]}))
	a.call("write", "language", "Language", str(setting("language", "en")), "en, de, fr, pt-BR…", func(t: String) -> void: put({"language": t}), 12)
	b.call("head", "FACE")
	_gallery(b)
	b.call("head", "WORK")
	b.call("segments", "may_restyle", b.call("row", "May change rooms"), ["NO", "YES"], 1 if setting("may_restyle", true) else 0, func(i: int) -> void: put({"may_restyle": i == 1}))
	b.call("write", "model", "Model", str(setting("model", "")), "as the agent likes", func(t: String) -> void: put({"model": t}), 80)
	b.call("segments", "effort", b.call("row", "Effort"), ["USUAL", "LOW", "MEDIUM", "HIGH"], EFFORTS.find(str(setting("effort", ""))), func(i: int) -> void: put({"effort": EFFORTS[i]}))
	b.call("note", "What else they should know. A hired agent reads it; so it reads model and effort.")
	_instructions(b)

func _voice_rows(to: VBoxContainer) -> void:
	_voice = int(Store.manager.get("voice", -1))
	if Store.is_recorded():             # with any other voice they would babble
		to.call("note", "The manager has one voice in this recording. With your own TUIOS there are %d to choose from." % (LAST_VOICE + 1))
		to.add_child(button("SAY SOMETHING", say_something))
		return
	var r: HBoxContainer = to.call("row", "Voice")
	_voice_gauge = Gauge.new()
	_voice_gauge.low = 0
	_voice_gauge.high = LAST_VOICE
	_voice_gauge.step = 1
	_voice_gauge.value = maxi(_voice, 0)
	_voice_gauge.custom_minimum_size.x = 176
	_voice_gauge.changed.connect(func(v: float) -> void:
		_voice = int(v)
		_name_voice())
	_voice_gauge.focus_exited.connect(_keep_voice)
	r.add_child(_voice_gauge)
	_voice_words = Glass.label("", 24, Glass.ORANGE, Glass.RAJ_BOLD)
	_voice_words.custom_minimum_size.x = 58
	_voice_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.add_child(_voice_words)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 6)
	buttons.alignment = FlowContainer.ALIGNMENT_END
	to.add_child(buttons)
	var hear := button("SAY SOMETHING", say_something)
	buttons.add_child(hear)
	buttons.add_child(button("AS THE PRONOUNS SUGGEST", func() -> void:
		_voice = -1
		_name_voice()
		_keep_voice()))
	controls["voice"] = _voice_gauge
	_name_voice()

func _name_voice() -> void:
	_voice_words.text = str(_voice) if _voice >= 0 else "AUTO"

func _keep_voice() -> void:
	if _voice != int(Store.manager.get("voice", -1)):
		put({"voice": _voice})

func say_something() -> void:
	_keep_voice()
	if not Store.hello.get("voice", {}).get("tts", false):
		status.text = "No speech engine is running, so nobody has a voice now."
		return
	_sample = net.tts("manager", SAMPLE, "reply", _voice)

## One picture for everybody in the roster. The chosen one has a frame, a tick and a name for the ear.
func _gallery(to: VBoxContainer) -> void:
	var frame := ScrollContainer.new()
	frame.custom_minimum_size.y = 232
	frame.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.follow_focus = true
	to.add_child(frame)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_child(flow)
	var now := str(Store.manager.get("avatar", ""))
	for e: Dictionary in Cast.roster():
		var id: String = e["id"]
		var b := Button.new()
		b.custom_minimum_size = Vector2(86, 106)
		b.tooltip_text = str(e.get("role", id.replace("_", " ")))
		var picture := _portraits.ask(id)
		if picture:
			b.set_meta("picture", picture)
		for s: String in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
		b.draw.connect(_draw_face.bind(b, id))
		b.pressed.connect(func() -> void:
			put({"avatar": id})
			for other: Button in _faces.values():
				other.set_meta("chosen", other == b)
				other.queue_redraw())
		b.set_meta("chosen", id == now)
		flow.add_child(b)
		_faces[id] = b
		if id == now or not controls.has("avatar"):
			controls["avatar"] = b
	frame.visibility_changed.connect(func() -> void:
		if not frame.is_visible_in_tree():
			_portraits.forget())
	(func() -> void:
		if is_instance_valid(frame) and _faces.has(now):
			frame.ensure_control_visible(_faces[now])).call_deferred()

func _draw_face(b: Button, _id: String) -> void:
	var r := Rect2(Vector2(2, 2), b.size - Vector2(4, 4))
	var picture: Variant = b.get_meta("picture") if b.has_meta("picture") else null
	b.draw_rect(r, Color(0.10, 0.085, 0.075))
	if picture is Texture2D:
		b.draw_texture_rect(picture, r, false, Color.WHITE if b.get_meta("chosen") or b.has_focus() or b.is_hovered() else Color(0.72, 0.70, 0.68))
	else:
		b.draw_arc(r.get_center() - Vector2(0, 16), 14, 0, TAU, 24, Glass.FAINT, 2.0, true)
		b.draw_arc(r.get_center() + Vector2(0, 32), 26, PI, TAU, 24, Glass.FAINT, 2.0, true)
	if b.has_focus() or b.is_hovered():
		b.draw_rect(r.grow(1), Glass.PALE, false, 2.0)
	if b.get_meta("chosen"):
		b.draw_rect(r, Glass.ORANGE, false, 3.0)
		b.draw_rect(Rect2(r.end - Vector2(24, 24), Vector2(24, 24)), Glass.ORANGE)
		Glass.state_mark(b, r.end - Vector2(12, 12), 8.0, "done", Palette.INK)

func _instructions(to: VBoxContainer) -> void:
	var e := TextEdit.new()
	e.text = str(setting("instructions", ""))
	e.placeholder_text = "I work in the evenings. Please keep the rooms dark, and never wake Farida."
	e.custom_minimum_size.y = 96
	e.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	e.context_menu_enabled = false
	e.tab_input_mode = false
	e.add_theme_font_size_override("font_size", 21)
	var said := [e.text]
	e.focus_exited.connect(func() -> void:
		if e.text != said[0]:
			said[0] = e.text
			put({"instructions": e.text}))
	to.add_child(e)
	controls["instructions"] = e

func _on_done(req: String, ok: bool, error: Dictionary, _data: Dictionary) -> void:
	if not owns(req) or not is_visible_in_tree():
		return
	if ok:
		show_status()
	else:
		status.text = str(error.get("message", "That was not taken. Nothing was changed."))
		status.add_theme_color_override("font_color", Glass.RED)
		Sfx.play("ui_error")
