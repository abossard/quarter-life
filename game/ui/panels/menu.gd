extends Control
## Title menu, pause menu, settings, help and credits. All of it works with the mouse and with the arrow keys.

signal resumed()
signal directory_wanted()
signal play_pressed()

const Glass := preload("res://ui/glass.gd")
const KeyButton := preload("res://ui/panels/key_button.gd")
const Gauge := preload("res://ui/panels/slider.gd")
const Recorder := preload("res://player/voice_recorder.gd")
const Logo := preload("res://ui/panels/logo.gd")

const HELP := [
	["MOVE", [["W A S D", "walk"], ["SHIFT", "run"], ["SPACE", "jump"], ["CTRL", "crouch"], ["F", "flashlight"], ["1", "crowbar; click swings"]]],
	["PEOPLE", [["V", "hold and speak"], ["T", "type a prompt"], ["L", "hear the last answer"], ["Y / N", "open what they ask; then approve or deny"], ["X", "hold to interrupt"]]],
	["THE KEEP", [["E", "sit down at a terminal, call the lift"], ["HOLD ESC", "get up from a terminal"], ["TAB", "directory: go to anyone"], ["ESC", "this menu"]]],
]
const LEGEND := [["working", "is working"], ["needs_input", "stands and waves: needs you"], ["done", "has finished, and you have not looked yet"], ["errored", "hit an error"], ["limit_reached", "waits for a usage limit"], ["idle", "has nothing to do"]]

var is_title := false          ## the title menu, not the pause menu
var recorder: Recorder         ## borrowed from the talk panel for the microphone test

var _shade := ColorRect.new()
var _logo := Logo.new()
var _items := VBoxContainer.new()
var _status: Label
var _page: PanelContainer
var _page_name := ""
var _rows := {}                ## page name -> its button on the left
var _level_bar := Control.new()
var _testing := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Glass.theme()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://ui/panels/menu_shade.gdshader")
	_shade.material = m
	add_child(_shade)
	_logo.position = Vector2(92, 88)
	add_child(_logo)
	_items.position = Vector2(74, 330)
	_items.add_theme_constant_override("separation", 4)
	add_child(_items)
	_status = Glass.label("", 22, Glass.DIM)
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	_status.offset_left = 94
	_status.offset_top = -72
	add_child(_status)
	_level_bar.draw.connect(_draw_level)
	visible = false

func is_open() -> bool:
	return visible

func open(title := false) -> void:
	is_title = title
	visible = true
	_fill_items()
	_show_page("")
	_status.text = _link_line()
	Sfx.play("ui_open")

func open_page(name: String) -> void:
	if not visible:
		open(false)
	_show_page(name)
	if name != "leave" and _rows.has(name):
		(_rows[name] as Control).grab_focus()

func close() -> void:
	if not visible:
		return
	_stop_test()
	visible = false
	Sfx.play("ui_close")
	resumed.emit()

func _fill_items() -> void:
	for c in _items.get_children():
		_items.remove_child(c)
		c.queue_free()
	var list: Array = [["ENTER THE KEEP", _enter]] if is_title else [["BACK TO THE KEEP", close], ["DIRECTORY", _directory]]
	for l: Array in list:
		_items.add_child(_item(l[0], l[1]))
	_rows.clear()
	for l: Array in [["SETTINGS", "settings"], ["HOW IT WORKS", "help"], ["CREDITS", "credits"], ["LEAVE", "leave"]]:
		_rows[l[1]] = _item(l[0], _show_page.bind(l[1]))
		_items.add_child(_rows[l[1]])
	(_items.get_child(0) as Control).grab_focus()

func _item(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(380, 54)
	b.add_theme_font_override("font", Glass.wide(Glass.RAJ_BOLD, 2))
	b.add_theme_font_size_override("font_size", 36)
	var on := Glass.box(Color(1, 0.6, 0.2, 0.16), Glass.ORANGE, 10, 0, 6)
	on.border_width_left = 5
	on.content_margin_left = 20
	_mark_row(b, false)
	for s in ["hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(s, on)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.pressed.connect(action)
	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(func() -> void: Sfx.play("ui_move"))
	return b

## The row of the open page stays marked, wherever the focus goes.
func _mark_row(b: Button, open_now: bool) -> void:
	var look := Glass.box(Color(1, 0.6, 0.2, 0.05) if open_now else Color.TRANSPARENT, Glass.ORANGE if open_now else Color.TRANSPARENT, 0, 0, 6)
	look.border_width_left = 5 if open_now else 0
	look.content_margin_left = 20
	b.add_theme_stylebox_override("normal", look)
	b.add_theme_color_override("font_color", Glass.PALE if open_now else Glass.ORANGE)

## Back to the list, on the row where you left it.
func _leave_page() -> void:
	var row: Control = _rows.get(_page_name, _items.get_child(0))
	_show_page("")
	row.grab_focus()

func _link_line() -> String:
	var t: Dictionary = Store.hello.get("tuios", {})
	var v: Dictionary = Store.hello.get("voice", {})
	if not t.get("connected", false):
		return "TUIOS is not connected"
	return "TUIOS %s     %s     %s     voice %s     hearing %s" % [t.get("version", ""), Glass.count(Store.sessions.size(), "room"), Glass.count(Store.agents().size(), "person", "people"), "on" if v.get("tts", false) else "off", "on" if v.get("stt", false) else "off"]

func _enter() -> void:
	_stop_test()
	visible = false
	play_pressed.emit()

func _directory() -> void:
	visible = false
	directory_wanted.emit()

func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e.is_action_pressed("menu") or e.is_echo():
		return
	get_viewport().set_input_as_handled()
	if _page_name != "":
		_leave_page()
	elif not is_title:
		close()

# --- pages ------------------------------------------------------------------------------------------------------------

func _show_page(name: String) -> void:
	_stop_test()
	if _page:
		_page.queue_free()
		_page = null
	_page_name = name
	for page: String in _rows:
		_mark_row(_rows[page], page == name)
	_logo.radius = 62.0 if name == "" else 40.0
	_logo.queue_redraw()
	_status.visible = name == ""
	if name == "":
		return
	_page = Glass.panel(34, Glass.FAINT, 28)
	add_child(_page)
	_page.anchor_left = 1.0
	_page.anchor_right = 1.0
	_page.offset_left = -970.0 if name != "leave" else -760.0
	_page.offset_right = -70
	_page.offset_top = 70
	if name == "credits":
		_page.anchor_bottom = 1.0
		_page.offset_bottom = -70
	match name:
		"settings": _settings()
		"help": _help()
		"credits": _credits()
		"leave": _leave()

func _column(title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_page.add_child(box)
	box.add_child(Glass.label(title, 40, Glass.ORANGE, Glass.wide(Glass.RAJ_BOLD, 2)))
	return box

func _head(to: Container, text: String) -> void:
	var l := Glass.label(text, 21, Glass.DIM, Glass.wide(Glass.RAJ_BOLD, 3))
	l.custom_minimum_size.y = 34
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	to.add_child(l)

func _settings() -> void:
	var box := _column("SETTINGS")
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 54)
	box.add_child(cols)
	var a := VBoxContainer.new()
	var b := VBoxContainer.new()
	for c: VBoxContainer in [a, b]:
		c.add_theme_constant_override("separation", 9)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(c)
	_head(a, "PICTURE AND MOVEMENT")
	_choice(a, "Quality", "quality", ["LOW", "MEDIUM", "HIGH"])
	_slide(a, "Field of view", "fov", 60, 110, 1, func(v: float) -> String: return "%d°" % int(v))
	_slide(a, "Mouse speed", "mouse_sensitivity", 0.0004, 0.006, 0.0001, func(v: float) -> String: return "%.1f" % (v * 1000.0))
	_switch(a, "Head movement", "head_bob")
	_head(a, "TALKING TO PEOPLE")
	_switch(a, "Send speech after a pause", "auto_send_voice")
	_microphone(a)
	_head(b, "SOUND")
	var percent := func(v: float) -> String: return "%d%%" % roundi(v * 100.0)
	_slide(b, "Everything", "volume_master", 0, 1, 0.01, percent)
	_slide(b, "Voices", "volume_voice", 0, 1, 0.01, percent)
	_slide(b, "Music", "volume_music", 0, 1, 0.01, percent)
	_slide(b, "The keep", "volume_ambience", 0, 1, 0.01, percent)
	_head(b, "SPEECH")
	_switch(b, "People speak aloud", "voices")
	_switch(b, "Announcer", "announcer")
	_switch(b, "Subtitles", "subtitles")

func _row(to: Container, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := Glass.label(text, 24, Glass.PALE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size.y = 40
	row.add_child(l)
	to.add_child(row)
	return row

func _slide(to: Container, text: String, key: String, low: float, high: float, step: float, show: Callable) -> void:
	var row := _row(to, text)
	var s := Gauge.new()
	s.low = low
	s.high = high
	s.step = step
	s.value = float(Settings.get(key))
	s.custom_minimum_size.x = 176
	row.add_child(s)
	var l := Glass.label(show.call(s.value), 24, Glass.ORANGE, Glass.RAJ_BOLD)
	l.custom_minimum_size.x = 54
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	s.changed.connect(func(v: float) -> void:
		Settings.put(key, v)
		l.text = show.call(v))

func _switch(to: Container, text: String, key: String) -> void:
	_segments(_row(to, text), ["OFF", "ON"], 1 if Settings.get(key) else 0, func(i: int) -> void: Settings.put(key, i == 1))

func _choice(to: Container, text: String, key: String, names: Array) -> void:
	_segments(_row(to, text), names, int(Settings.get(key)), func(i: int) -> void: Settings.put(key, i))

func _segments(row: HBoxContainer, names: Array, now: int, pick: Callable) -> void:
	var group := ButtonGroup.new()
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 3)
	row.add_child(holder)
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == now
		b.add_theme_font_size_override("font_size", 21)
		b.custom_minimum_size = Vector2(62, 36)
		for s: String in ["normal", "hover", "pressed", "focus"]:
			var box := (Glass.theme().get_stylebox(s, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
			box.set_content_margin_all(4)
			box.content_margin_left = 10
			box.content_margin_right = 10
			b.add_theme_stylebox_override(s, box)
		b.pressed.connect(func() -> void:
			pick.call(i)
			Sfx.play("ui_move"))
		holder.add_child(b)

func _microphone(to: Container) -> void:
	var row := _row(to, "Microphone")
	var pick := OptionButton.new()
	pick.add_theme_font_size_override("font_size", 21)
	pick.custom_minimum_size = Vector2(242, 38)
	pick.clip_text = true
	pick.fit_to_longest_item = false
	var devices := AudioServer.get_input_device_list()
	for i in devices.size():
		pick.add_item(devices[i], i)
		if devices[i] == Settings.mic_device:
			pick.select(i)
	pick.item_selected.connect(func(i: int) -> void:
		_stop_test()
		Settings.put("mic_device", pick.get_item_text(i)))
	row.add_child(pick)
	var test := _row(to, "")
	test.get_child(0).queue_free()
	var b := Button.new()
	b.text = "TEST IT"
	b.add_theme_font_size_override("font_size", 21)
	b.custom_minimum_size = Vector2(112, 38)
	b.pressed.connect(func() -> void:
		if _testing:
			_stop_test()
			b.text = "TEST IT"
		elif recorder and recorder.start() == "":
			_testing = true
			b.text = "STOP")
	test.add_child(b)
	if _level_bar.get_parent():
		_level_bar.get_parent().remove_child(_level_bar)
	_level_bar.custom_minimum_size = Vector2(0, 38)
	_level_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test.add_child(_level_bar)

func _stop_test() -> void:
	if _testing and recorder:
		recorder.stop()
	_testing = false
	if _level_bar.get_parent():
		_level_bar.get_parent().remove_child(_level_bar)

func _process(_delta: float) -> void:
	if _testing:
		_level_bar.queue_redraw()

func _draw_level() -> void:
	const CELLS := 24
	var w := _level_bar.size.x / CELLS
	for i in CELLS:
		var on := _testing and recorder.level * CELLS > i
		var c := Glass.RED if i >= CELLS - 3 else Glass.ORANGE
		_level_bar.draw_rect(Rect2(i * w, 11, w - 3, _level_bar.size.y - 22), c if on else Glass.fade(c, 0.18))

func _exit_tree() -> void:
	if _level_bar.get_parent() == null:
		_level_bar.queue_free()

func _help() -> void:
	var box := _column("HOW IT WORKS")
	var intro := Glass.label("This keep is your TUIOS. A room is a session, a desk is a window, and whoever sits there is an agent. What you say to them goes in as a prompt from you. When two of them talk on the phone, that is real mail.", 24, Glass.PALE)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(intro)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 44)
	box.add_child(cols)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for c: VBoxContainer in [left, right]:
		c.add_theme_constant_override("separation", 5)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(c)
	for i in HELP.size():
		var to := left if i != 1 else right
		_head(to, HELP[i][0])
		for k: Array in HELP[i][1]:
			to.add_child(_key_line(k[0], k[1]))
	_head(right, "THE LIGHT OVER A DESK")
	for l: Array in LEGEND:
		right.add_child(_legend_line(l[0], l[1]))

func _key_line(key: String, what: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var cap := Control.new()
	cap.custom_minimum_size = Vector2(124, 32)
	cap.draw.connect(func() -> void:
		var x := 0.0
		for part in key.split(" ", false) if key != "HOLD ESC" else PackedStringArray([key]):
			if part == "/":
				x += 4
				continue
			x += Glass.key_cap(cap, Vector2(x, 2), part, 27, Glass.ORANGE) + 4)
	row.add_child(cap)
	var l := Glass.label(what, 23, Glass.PALE)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	return row

func _legend_line(state: String, what: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var lamp := Control.new()
	lamp.custom_minimum_size = Vector2(26, 30)
	lamp.draw.connect(func() -> void:
		lamp.draw_circle(Vector2(12, 16), 11, Glass.fade(Palette.state_color(state), 0.25), true, -1.0, true)
		lamp.draw_circle(Vector2(12, 16), 6.5, Palette.state_color(state), true, -1.0, true))
	row.add_child(lamp)
	row.add_child(Glass.label(what, 23, Glass.PALE))
	return row

func _credits() -> void:
	var box := _column("CREDITS")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_ALL
	box.add_child(scroll)
	var text := RichTextLabel.new()
	text.bbcode_enabled = false
	text.fit_content = true
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("normal_font_size", 22)
	scroll.add_child(text)
	preload("res://ui/panels/answer.gd").write(text, credits_text())

## Our own lines, then the CREDITS.txt of every module that has one.
static func credits_text() -> String:
	var out := "# Quarter-Life\nIt is like half a life, but a quarter.\n\nThe keep, its rooms and its people are drawn from a running TUIOS. The game is its own work; it uses no names, sounds or art from any commercial game.\n\n# Built with\nGodot Engine, MIT licence. Copyright 2014 to present Godot Engine contributors, 2007 to 2014 Juan Linietsky and Ariel Manzur.\nTUIOS, the terminal multiplexer underneath.\n\n# Typefaces, SIL Open Font License\nCinzel, Rajdhani, VT323, JetBrains Mono with Nerd Font symbols.\n"
	for dir in DirAccess.get_directories_at("res://"):
		var path := "res://%s/CREDITS.txt" % dir
		if FileAccess.file_exists(path):
			var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
			# Lines that only underline a heading say nothing here.
			var kept := Array(lines).filter(func(l: String) -> bool: return l == "" or l.lstrip("=-").strip_edges() != "")
			out += "\n# %s\n%s\n" % [dir.capitalize(), "\n".join(PackedStringArray(kept))]
	return out

func _leave() -> void:
	var box := _column("LEAVE THE KEEP?")
	var l := Glass.label("Your agents stay. They work on in TUIOS, and the lights stay on.", 25, Glass.PALE)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var yes := Button.new()
	yes.text = "  LEAVE  "
	yes.pressed.connect(func() -> void: get_tree().quit())
	row.add_child(yes)
	var no := Button.new()
	no.text = "  STAY  "
	no.pressed.connect(_leave_page)
	row.add_child(no)
	no.grab_focus()
