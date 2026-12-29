extends VBoxContainer
## Page 3: what the room is called, and what it says under the name. Typed or spoken.

const Glass := preload("res://ui/glass.gd")
const Keys := preload("res://studio/keys.gd")
const Dictation := preload("res://studio/dictation.gd")
const PAUSE := 0.7           ## seconds without a letter until the sign over the door is painted

var studio: Studio
var panel: Node
var _fields := {}            ## "name" | "motto" -> LineEdit
var _mics := {}
var _ears := Dictation.new()
var _for := "name"
var _sign := Control.new()
var _changed := ""
var _quiet := 0.0
var _by_key := false

func _init() -> void:
	add_theme_constant_override("separation", 12)

func _ready() -> void:
	if studio.hud:
		_ears.recorder = studio.hud.talk.recorder
	add_child(_ears)
	_ears.heard.connect(_on_heard)
	_ears.failed.connect(func(why: String) -> void:
		studio.said.emit(why, true)
		_show_mics())
	_sign.custom_minimum_size = Vector2(0, 190)
	_sign.draw.connect(_draw_sign)
	add_child(_sign)
	_field("name", "NAME", "A name for the room", Looks.NAME_LENGTH)
	_field("motto", "MOTTO", "What it says under the name", Looks.MOTTO_LENGTH)
	var note := Glass.label("The session keeps its own name, and a small tag under the sign still says it.", panel.size_of(21), Glass.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)

func _field(key: String, title: String, hint: String, most: int) -> void:
	add_child(Glass.label(title, panel.size_of(20), Glass.DIM, Glass.wide(Glass.RAJ_BOLD, 3)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	var f := LineEdit.new()
	f.placeholder_text = hint
	f.max_length = most
	f.size_flags_horizontal = SIZE_EXPAND_FILL
	f.context_menu_enabled = false
	f.add_theme_font_size_override("font_size", panel.size_of(28))
	f.text_changed.connect(func(_t: String) -> void:
		_changed = key
		_quiet = 0.0
		Sfx.play("ui_type")
		_sign.queue_redraw())
	f.text_submitted.connect(func(_t: String) -> void: _keep(true))
	f.focus_exited.connect(_keep.bind(false))
	f.focus_entered.connect(func() -> void: _for = key)
	row.add_child(f)
	_fields[key] = f
	var m := Button.new()
	m.focus_mode = FOCUS_ALL
	m.custom_minimum_size.x = panel.size_of(172)
	m.add_theme_font_size_override("font_size", panel.size_of(20))
	m.button_down.connect(func() -> void:
		_for = key
		_talk(true))
	m.button_up.connect(_talk.bind(false))
	row.add_child(m)
	_mics[key] = m
	_show_mics()

func _show_mics() -> void:
	for key: String in _mics:
		var words := "HOLD TO SAY IT"
		if _for == key and _ears.state != "":
			words = "LISTENING" if _ears.state == "listening" else "ONE MOMENT"
		(_mics[key] as Button).text = words
		(_mics[key] as Button).disabled = not Dictation.is_possible()

func first() -> Control:
	return _fields["name"]

func hints() -> Array:
	var out := [["ENTER", "paint it"]]
	if panel.is_typing():
		out.append(["ESC", "leave the field"])
	elif Dictation.is_possible():
		out.append([Keys.of_action("talk"), "hold and say it"])
	return out

func refresh() -> void:
	var look := Looks.tidy(studio.look())
	for key: String in _fields:
		var f: LineEdit = _fields[key]
		if _changed != key and f.text != look[key]:
			f.text = look[key]
	(_fields["name"] as LineEdit).placeholder_text = Looks.real_name_of(studio.room.session)
	_show_mics()
	_sign.queue_redraw()

## The talk key works on this page when no field has the letters.
func key(k: InputEventKey) -> bool:
	if panel.is_typing() or not k.is_action_pressed("talk"):
		return false
	if not k.echo:
		_by_key = true
		_talk(true)
	return true

func _input(e: InputEvent) -> void:
	if _by_key and e.is_action_released("talk"):
		_by_key = false
		_talk(false)

func _talk(on: bool) -> void:
	if on:
		_ears.start(studio.hud)
	else:
		_ears.stop()
	_show_mics()

func _on_heard(text: String) -> void:
	var f: LineEdit = _fields[_for]
	f.text = text.left(f.max_length)
	_changed = _for
	_show_mics()
	_keep(true)

## Saves what is written. said: the person pressed Enter.
func _keep(said: bool) -> void:
	if not studio.is_open():
		return
	_try()
	studio.keep("The sign painter is on it." if said else "")

## Shows it in the room. It is saved when the person leaves the field.
func _try() -> void:
	if _changed != "":
		var text: String = (_fields[_changed] as LineEdit).text.strip_edges()
		studio.preview(_changed, text if text != "" else null, true)
		_changed = ""

func _process(delta: float) -> void:
	if _ears.state != "":
		_sign.queue_redraw()
	if _changed == "":
		return
	_quiet += delta
	if _quiet >= PAUSE:
		_try()

## The sign as it will hang there.
func _draw_sign() -> void:
	var title: String = (_fields["name"] as LineEdit).text.strip_edges()
	var real := Looks.real_name_of(studio.room.session)
	var motto: String = (_fields["motto"] as LineEdit).text.strip_edges()
	var accent := studio.room.accent
	var r := Rect2(_sign.size.x * 0.06, 26, _sign.size.x * 0.88, 112)
	for x: float in [0.18, 0.82]:
		_sign.draw_line(Vector2(r.position.x + r.size.x * x, 0), Vector2(r.position.x + r.size.x * x, r.position.y), Color("#5B5148"), 3.0)
	_sign.draw_rect(r, Color("#0D1013"))
	_sign.draw_rect(r, Color("#6B5F52"), false, 4.0)
	var shown := (title if title != "" else real).to_upper()
	var size := 58
	while size > 18 and Glass.measure(Glass.RAJ_BOLD, shown, size) > r.size.x - 50:
		size -= 2
	var y := r.position.y + (68 if motto != "" else 78) - (58 - size) * 0.35
	for g in 3:
		_sign.draw_string_outline(Glass.RAJ_BOLD, Vector2(r.position.x, y), shown, Glass.CENTER, r.size.x, size, 18 - g * 6, Color(accent, 0.10))
	_sign.draw_string(Glass.RAJ_BOLD, Vector2(r.position.x, y), shown, Glass.CENTER, r.size.x, size, accent.lerp(Color.WHITE, 0.45))
	if motto != "":
		var small := 22
		while small > 11 and Glass.measure(Glass.RAJ, motto, small) > r.size.x - 40:
			small -= 1
		_sign.draw_string(Glass.RAJ, Vector2(r.position.x, r.end.y - 14), motto, Glass.CENTER, r.size.x, small, Color("#C9BFA8"))
	if title != "" and title != real:
		var w := Glass.measure(Glass.RAJ, real, 20) + 36
		var tag := Rect2(r.get_center().x - w * 0.5, r.end.y + 8, w, 30)
		_sign.draw_rect(tag, Color("#8E9296"))
		_sign.draw_string(Glass.RAJ_BOLD, tag.position + Vector2(0, 22), real, Glass.CENTER, w, 20, Color("#1B1D1F"))
	if _ears.state == "listening":
		var bars := _ears.recorder.bars
		var n := 60
		for i in n:
			var h := 4.0 + bars[bars.size() - n + i] * 60.0
			_sign.draw_rect(Rect2(r.position.x + 20 + i * (r.size.x - 40) / n, r.get_center().y - h * 0.5, (r.size.x - 40) / n - 3, h), Color(Glass.RED, 0.9))
