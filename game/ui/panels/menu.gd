extends Control
## Title menu, pause menu, settings, help and credits. All of it works with the mouse and with the arrow keys.

signal resumed()
signal directory_wanted()
signal play_pressed()

signal hire_wanted()

const Glass := preload("res://ui/glass.gd")
const Form := preload("res://ui/panels/form.gd")
const KeysPage := preload("res://ui/panels/page_keys.gd")
const ManagerPage := preload("res://ui/panels/page_manager.gd")
const Detector := preload("res://player/voice_detector.gd")
const Recorder := preload("res://player/voice_recorder.gd")
const Logo := preload("res://ui/panels/logo.gd")

## {name} is what is printed on the key of that action.
const HELP := [
	["MOVE", [["{move_forward} {move_left} {move_back} {move_right}", "walk"], ["{sprint}", "run"], ["{jump}", "jump"], ["{crouch}", "crouch"], ["{flashlight}", "flashlight"], ["{crowbar}", "crowbar; click swings"]]],
	["PEOPLE", [["{talk}", "speak to whom you look at"], ["{call_manager}", "speak to the office, from anywhere"], ["{type}", "type instead"], ["{listen}", "hear the last answer"], ["{approve} / {deny}", "open what they ask; then approve or deny"], ["{interrupt}", "interrupt"], ["{rename}", "give somebody a name"]]],
	["THE KEEP", [["{use}", "sit down at a terminal, call the lift"], ["HOLD ESC", "get up from a terminal"], ["{directory}", "directory: go to anyone"], ["{build_mode}", "change the room you are in"], ["ESC", "this menu"]]],
]
## The same in a recording, where nobody hears: only for the keys that do something else there, or nothing.
const HELP_ON_TAPE := {"{talk}": "", "{call_manager}": "write to the office, from anywhere", "{type}": "write to whom you face"}
const LEGEND := [["working", "is working"], ["needs_input", "stands and waves: needs you"], ["done", "has finished, and you have not looked yet"], ["errored", "hit an error"], ["limit_reached", "waits for a usage limit"], ["idle", "has nothing to do"], ["asleep", "had nothing to do for a while"]]
const TABS := [["picture", "PICTURE"], ["sound", "SOUND"], ["access", "ACCESS"], ["keys", "KEYS"], ["people", "PEOPLE"], ["manager", "MANAGER"]]
const TEXT_SIZES: Array[float] = [0.8, 1.0, 1.25, 1.5, 1.75, 2.0]
const SLEEP := [[30.0, "30 S"], [180.0, "3 MIN"], [600.0, "10 MIN"], [1800.0, "30 MIN"]]
const ONCE := [["talk", "Speak"], ["call_manager", "Call the office"], ["sprint", "Run"], ["crouch", "Crouch"], ["interrupt", "Interrupt"]]

var is_title := false          ## the title menu, not the pause menu
var recorder: Recorder         ## borrowed from the talk panel for the microphone test
var ear: Detector              ## the one that listens hands-free, for its meter
var net: Object = Net          ## a test puts its own here

var _shade := ColorRect.new()
var _logo := Logo.new()
var _items := VBoxContainer.new()
var _status: Label
var _page: PanelContainer
var _page_name := ""
var _tab := "picture"
var _tabs := {}                ## name -> button
var _scroll: ScrollContainer
var _form: Form                ## the open page of the settings
var _laid_for := Vector2.ZERO  ## the canvas for which everything was put in its place
var _rows := {}                ## page name -> its button on the left
var _level_bar := Control.new()
var _testing := false
var _ear_bar: Control

func _ready() -> void:
	resized.connect(func() -> void:
		if visible:
			_lay_out.call_deferred())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Glass.theme()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = preload("res://ui/panels/menu_shade.gdshader")
	_shade.material = m
	add_child(_shade)
	add_child(_logo)
	_items.add_theme_constant_override("separation", 4)
	add_child(_items)
	_status = Glass.label("", 22, Glass.DIM)
	_status.anchor_top = 1.0
	_status.anchor_bottom = 1.0
	add_child(_status)
	_level_bar.draw.connect(_draw_level)
	visible = false

func is_open() -> bool:
	return visible

func _narrow() -> bool:
	return size.x < 1360.0 or size.y < 760.0

## Puts the list, the mark and the open page where the canvas has room for them. After a change of the text size the page
## is made again; the focus stays on the row where it was.
func _lay_out() -> void:
	var narrow := _narrow()
	_logo.position = Vector2(92, 88) if not narrow else Vector2(26, 14)
	_items.position = Vector2(74, 330) if not narrow else Vector2(20, 104)
	_items.add_theme_constant_override("separation", 4 if not narrow else 0)
	for b: Button in _items.get_children():
		b.custom_minimum_size = Vector2(380, 54) if not narrow else Vector2(340, 40)
		b.add_theme_font_size_override("font_size", 36 if not narrow else 27)
	_status.offset_left = 94 if not narrow else 28
	_status.offset_top = -72 if not narrow else -36
	_items.visible = not narrow or _page_name == ""
	_logo.visible = not narrow or _page_name == ""
	_logo.radius = (62.0 if _page_name == "" else 40.0) if not narrow else 34.0
	_logo.queue_redraw()
	if _laid_for != size and _page_name != "":
		_laid_for = size
		var row := _focused_row()
		_show_page(_page_name)
		if _form and _form.controls.has(row):
			(_form.controls[row] as Control).grab_focus()
	_laid_for = size

func _focused_row() -> String:
	var now := get_viewport().gui_get_focus_owner()
	if _form:
		for key: String in _form.controls:
			var c: Control = _form.controls[key]
			if c == now or (c.get_parent() is HFlowContainer and now and now.get_parent() == c.get_parent()):
				return key
	return ""

func owns(req: String) -> bool:
	return _form is ManagerPage and (_form as ManagerPage).owns(req)

func open(title := false) -> void:
	is_title = title
	visible = true
	_fill_items()
	_show_page("")
	_lay_out()
	_status.text = _link_line()
	Sfx.play("ui_open")

func open_page(name: String) -> void:
	if not visible:
		open(false)
	for t: Array in TABS:
		if t[0] == name:
			_tab = name
			name = "settings"
	_show_page(name)
	if name != "leave" and _rows.has(name):
		if _narrow():
			_focus_page()
		else:
			(_rows[name] as Control).grab_focus()

func _focus_page() -> void:
	if _tabs.has(_tab) and _page_name == "settings":
		(_tabs[_tab] as Control).grab_focus()
	elif _scroll:
		_scroll.grab_focus()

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
		_rows[l[1]] = _item(l[0], _turn_to.bind(l[1]))
		_items.add_child(_rows[l[1]])
	for b: Button in _items.get_children():
		b.focus_entered.connect(func() -> void: Sfx.play("ui_move"))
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
	return b

func _turn_to(name: String) -> void:
	_show_page(name)
	if _narrow() and name != "leave":
		_focus_page()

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
	if Store.is_recorded():
		return "A recorded evening     %s     %s" % [Glass.count(Store.sessions.size(), "room"), Glass.count(Store.agents().size(), "person", "people")]
	var t: Dictionary = Store.hello.get("tuios", {})
	var v: Dictionary = Store.hello.get("voice", {})
	if not t.get("connected", false):
		return "TUIOS is not connected"
	var voice := "     voice %s     hearing %s" % ["on" if v.get("tts", false) else "off", "on" if v.get("stt", false) else "off"]
	return "TUIOS %s     %s     %s" % [t.get("version", ""), Glass.count(Store.sessions.size(), "room"), Glass.count(Store.agents().size(), "person", "people")] + (voice if not _narrow() else "")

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
	_form = null
	_scroll = null
	_tabs.clear()
	_page_name = name
	for page: String in _rows:
		_mark_row(_rows[page], page == name)
	_status.visible = name == ""
	_items.visible = not _narrow() or name == ""
	_logo.visible = _items.visible
	if not _narrow():
		_logo.radius = 62.0 if name == "" else 40.0
		_logo.queue_redraw()
	if name == "":
		return
	_page = Glass.panel(34 if not _narrow() else 20, Glass.FAINT, 28)
	add_child(_page)
	match name:
		"settings": _settings()
		"help": _help()
		"credits": _credits()
		"leave": _leave()
	_fit_page()

## As high as what is on it, up to the edge of the glass. The rest scrolls.
func _fit_page() -> void:
	var narrow := _narrow()
	var edge := 70.0 if not narrow else 12.0
	var wide := (900.0 if _page_name != "leave" else 690.0) if not narrow else minf(size.x - 24.0, 900.0)
	if _scroll:
		var inside := (_scroll.get_child(0) as Control).get_combined_minimum_size().y
		var rest := _page.get_combined_minimum_size().y - _scroll.custom_minimum_size.y
		_scroll.custom_minimum_size.y = clampf(inside, 40.0, size.y - edge * 2.0 - rest)
	_page.size = Vector2(wide, 0)
	_page.position = Vector2(size.x - edge - wide if not narrow else (size.x - wide) / 2.0, edge).round()

## A page: its title, and below it a part that scrolls. Returns the box for what is on it.
func _column(title: String, tabs := false) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12 if not _narrow() else 6)
	_page.add_child(box)
	var head := HFlowContainer.new()
	head.add_theme_constant_override("h_separation", 26)
	box.add_child(head)
	if _narrow():
		var back := Form.button("BACK", _leave_page)
		head.add_child(back)
	if not (tabs and _narrow()):
		head.add_child(Glass.label(title, 40 if not _narrow() else 30, Glass.ORANGE, Glass.wide(Glass.RAJ_BOLD, 2)))
	if tabs:
		_fill_tabs(head)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	box.add_child(_scroll)
	var inside := MarginContainer.new()
	inside.add_theme_constant_override("margin_right", 14)
	inside.add_theme_constant_override("margin_left", 4)
	inside.add_theme_constant_override("margin_bottom", 4)
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(inside)
	var out := VBoxContainer.new()
	out.add_theme_constant_override("separation", 12)
	inside.add_child(out)
	return out

func _fill_tabs(to: Container) -> void:
	var row := HFlowContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("h_separation", 3)
	row.add_theme_constant_override("v_separation", 3)
	to.add_child(row)
	var group := ButtonGroup.new()
	for t: Array in TABS:
		var b := Form.button(t[1])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = t[0] == _tab
		b.pressed.connect(func() -> void:
			Sfx.play("ui_move")
			_tab = t[0]
			_show_page("settings")
			(_tabs[_tab] as Control).grab_focus())
		row.add_child(b)
		_tabs[t[0]] = b

func _settings() -> void:
	var box := _column("SETTINGS", true)
	var narrow := _narrow()
	match _tab:
		"keys": _form = KeysPage.new()
		"manager":
			_form = ManagerPage.new()
			(_form as ManagerPage).net = net
			(_form as ManagerPage).hire_wanted.connect(func() -> void:
				visible = false
				hire_wanted.emit())
		_: _form = Form.make(narrow)
	_form.narrow = narrow
	_form.add_theme_constant_override("separation", 9)
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_form)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 46)
	box.add_child(cols)
	var a := Form.make(narrow)
	cols.add_child(a)
	var b := a
	if not narrow:
		b = Form.make(false)
		cols.add_child(b)
	match _tab:
		"picture": _picture(a, b)
		"sound": _sound(a, b)
		"access": _access(a, b)
		"people": _people(a, b)
		"keys":
			(_form as KeysPage).fill(a, b)
			var row := HFlowContainer.new()
			row.add_child((_form as KeysPage).reset_button())
			box.add_child(row)
		"manager": (_form as ManagerPage).fill(a, b)
	for part: Form in [a, b]:
		_form.controls.merge(part.controls)

static func _percent(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)

func _picture(a: Form, b: Form) -> void:
	a.head("PICTURE")
	_quality(a)
	a.slide("Field of view", "fov", 60, 110, 1, func(v: float) -> String: return "%d°" % int(v))
	b.head("LOOKING AROUND")
	b.slide("Mouse", "mouse_sensitivity", 0.0004, 0.006, 0.0001, func(v: float) -> String: return "%.1f" % (v * 1000.0))
	b.slide("Arrow keys", "look_speed", 0.6, 4.0, 0.1, func(v: float) -> String: return "%.1f" % v)
	b.toggle("Head moves with the steps", "head_bob")

## The machine may choose by itself, once the game watches it.
func _quality(a: Form) -> void:
	var pace := Pace.current
	if pace == null:
		a.choice("Quality", "quality", ["LOW", "MEDIUM", "HIGH"])
		return
	var says: Array[Label] = []
	a.segments("quality", a.row("Quality"), ["AUTO", "LOW", "MEDIUM", "HIGH"], 0 if pace.chooses() else Settings.quality + 1, func(i: int) -> void:
		pace.pinned = false
		Settings.auto_quality = i == 0
		if i == 0:
			Settings.put("auto_quality", true)
		else:
			Settings.put("quality", i - 1)
		says[0].text = pace.says())
	says.append(a.note(pace.says()))

func _sound(a: Form, b: Form) -> void:
	a.head("LOUDNESS")
	a.slide("Everything", "volume_master", 0, 1, 0.01, _percent)
	a.slide("Voices", "volume_voice", 0, 1, 0.01, _percent)
	a.slide("Music", "volume_music", 0, 1, 0.01, _percent)
	a.slide("The keep", "volume_ambience", 0, 1, 0.01, _percent)
	b.head("SPEECH")
	b.toggle("People speak aloud", "voices")
	b.toggle("Announcer", "announcer")
	b.toggle("Subtitles", "subtitles")
	b.head("YOUR VOICE")
	if Store.is_recorded():
		b.note("This evening is recorded, so nobody listens. In your own TUIOS you talk to people, and here you choose the microphone.")
		return
	b.toggle("Send after a short look", "auto_send_voice")
	_microphone(b)

func _access(a: Form, b: Form) -> void:
	a.head("READING AND SEEING")
	a.add_child(Glass.label("Size of all text", 24, Glass.PALE))
	a.segments("text_scale", a, TEXT_SIZES.map(func(v: float) -> String: return _percent(v)), _nearest(TEXT_SIZES, Settings.text_scale), func(i: int) -> void: Settings.put("text_scale", TEXT_SIZES[i]))
	a.toggle("Subtitles", "subtitles")
	a.toggle("Calm: no flashing, swaying, shaking", "calm")
	a.toggle("Head moves with the steps", "head_bob")
	if not Store.is_recorded():
		a.head("SPEAKING WITHOUT A KEY")
		a.toggle("The office listens all the time", "hands_free")
		a.note("Your computer waits for a voice that is louder than the room, and only then sends it. A lamp at the top left shows when the microphone is open. It pauses while somebody in the keep speaks.")
		_ear_meter(a)
	b.head("KEYS THAT ONE HOLDS DOWN")
	b.segments("hold_keys", b.row("All of them"), ["HOLD", "PRESS ONCE"], 0 if Settings.hold_keys else 1, func(i: int) -> void:
		Settings.put("hold_keys", i == 0)
		_again("hold_keys"))
	for l: Array in ONCE:
		var action: String = l[0]
		for one in b.segments("once_" + action, b.row(l[1]), ["HOLD", "PRESS ONCE"], 0 if Settings.holds(action) else 1, func(i: int) -> void:
			var list := Settings.press_once.duplicate()
			list.erase(action)
			if i == 1:
				list.append(action)
			Settings.put("press_once", list)):
			one.disabled = not Settings.hold_keys
	b.note("Pressed once, it goes on until you press it again. %s leaves a terminal at once." % Settings.key_word("leave_terminal"))

## Builds the open page anew and keeps the place.
func _again(row: String) -> void:
	var at := _scroll.scroll_vertical
	_show_page("settings")
	if _form.controls.has(row):
		(_form.controls[row] as Control).grab_focus()
	_scroll.set_deferred("scroll_vertical", at)

static func _nearest(list: Array[float], v: float) -> int:
	var best := 0
	for i in list.size():
		if absf(list[i] - v) < absf(list[best] - v):
			best = i
	return best

func _people(a: Form, b: Form) -> void:
	a.head("AGE")
	a.toggle("People grow old with their session", "aging")
	a.note("Somebody who has just started is young. After two days they are in their sixties. Nobody dies of it.")
	b.head("SLEEP")
	var times: Array[float] = []
	times.assign(SLEEP.map(func(s: Array) -> float: return s[0]))
	b.add_child(Glass.label("Who has nothing to do falls asleep after", 24, Glass.PALE))
	b.segments("sleep_after", b, SLEEP.map(func(s: Array) -> String: return s[1]), _nearest(times, Settings.sleep_after), func(i: int) -> void: Settings.put("sleep_after", times[i]))
	b.note("They wake up when you speak to them, when mail arrives, or when there is work.")

## What the ear hears, how loud the room is, and how loud a voice has to be.
func _ear_meter(to: Form) -> void:
	var meter := Control.new()
	meter.custom_minimum_size.y = 26
	meter.draw.connect(func() -> void:
		if ear == null or ear.state == "":
			return
		var w := meter.size.x
		meter.draw_rect(Rect2(0, 8, w, 10), Glass.fade(Glass.FAINT, 0.6))
		meter.draw_rect(Rect2(0, 8, w * ear.recorder.level, 10), Glass.RED if ear.state == "hearing" else Glass.ORANGE)
		var need := clampf((maxf(ear.floor_db + Detector.OVER, Detector.LEAST) + 52.0) / 46.0, 0.0, 1.0)
		meter.draw_rect(Rect2(w * need - 1.5, 3, 3, 20), Glass.PALE))
	to.add_child(meter)
	_ear_bar = meter

func _microphone(to: Form) -> void:
	var row := to.row("Microphone")
	var pick := OptionButton.new()
	pick.add_theme_font_size_override("font_size", 21)
	pick.custom_minimum_size = Vector2(230, 38)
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
	to.controls["mic_device"] = pick
	var test := to.row("")
	test.get_child(0).queue_free()
	var b := Form.button("TEST IT")
	b.custom_minimum_size.x = 112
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
	if not visible:
		return
	if _testing:
		_level_bar.queue_redraw()
	if is_instance_valid(_ear_bar):
		_ear_bar.queue_redraw()
	if _page:
		_fit_page()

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

func _head(to: Container, text: String) -> void:
	var l := Glass.label(text, 21, Glass.DIM, Glass.wide(Glass.RAJ_BOLD, 3))
	l.custom_minimum_size.y = 34
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	to.add_child(l)

func _help() -> void:
	var box := _column("HOW IT WORKS")
	var intro := Glass.label("This evening is recorded, and everybody in it is made up. With your own TUIOS, a room is a session, a desk is a window, and whoever sits there is an agent. What you say to them goes in as a prompt from you, and what they say on the phone is real mail." if Store.is_recorded()
		else "This keep is your TUIOS. A room is a session, a desk is a window, and whoever sits there is an agent. What you say to them goes in as a prompt from you. When two of them talk on the phone, that is real mail.", 24, Glass.PALE)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(intro)
	var cols: BoxContainer = VBoxContainer.new() if _narrow() else HBoxContainer.new()
	cols.add_theme_constant_override("separation", 44 if not _narrow() else 5)
	box.add_child(cols)
	_scroll.focus_mode = Control.FOCUS_ALL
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
			var what: String = HELP_ON_TAPE.get(k[0], k[1]) if Store.is_recorded() else k[1]
			if what != "":
				to.add_child(_key_line(_with_keys(k[0]), what))
	_head(right, "THE LIGHT OVER A DESK")
	for l: Array in LEGEND:
		right.add_child(_legend_line(l[0], l[1]))

static func _with_keys(text: String) -> String:
	var names := {}
	for action: String in Settings.KEYS:
		names[action] = Settings.key_name(action).replace(" ", "\u00a0")
	return text.format(names)

func _key_line(key: String, what: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var cap := Control.new()
	cap.custom_minimum_size = Vector2(124, 32)
	cap.draw.connect(func() -> void:
		var x := 0.0
		for part in key.split(" ", false) if key != "HOLD ESC" else PackedStringArray(["HOLD ESC" if Settings.hold_keys else Settings.key_name("leave_terminal")]):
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
		Glass.state_mark(lamp, Vector2(13, 16), 9.5, state))
	row.add_child(lamp)
	var l := Glass.label(what, 23, Glass.PALE)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	return row

func _credits() -> void:
	var box := _column("CREDITS")
	_scroll.focus_mode = Control.FOCUS_ALL
	var text := RichTextLabel.new()
	text.bbcode_enabled = false
	text.fit_content = true
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("normal_font_size", 22)
	box.add_child(text)
	preload("res://ui/panels/answer.gd").write(text, credits_text())

## Our own lines, then the CREDITS.txt of every module that has one.
static func credits_text() -> String:
	var out := "# Quarter-Life\nIt is like half a life, but a quarter.\n\nThe keep, its rooms and its people are drawn from a running TUIOS. The game is its own work; it uses no names, sounds or art from any commercial game.\n\n# Built with\nGodot Engine, MIT licence, see the end.\nTUIOS, the terminal multiplexer underneath.\n\n# Typefaces, SIL Open Font License\nCinzel, Rajdhani, VT323, JetBrains Mono with Nerd Font symbols, Kalam.\n"
	for dir in DirAccess.get_directories_at("res://"):
		var path := "res://%s/CREDITS.txt" % dir
		if FileAccess.file_exists(path):
			var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
			# Lines that only underline a heading say nothing here.
			var kept := Array(lines).filter(func(l: String) -> bool: return l == "" or l.lstrip("=-").strip_edges() != "")
			out += "\n# %s\n%s\n" % [dir.capitalize(), "\n".join(PackedStringArray(kept))]
	out += "\n# Godot Engine\n%s\n\nIt contains, among others:\n" % Engine.get_license_text().strip_edges()
	for part: Dictionary in Engine.get_copyright_info():
		var terms := {}
		for piece: Dictionary in part["parts"]:
			terms[piece["license"]] = true
		out += "%s: %s\n" % [part["name"], ", ".join(PackedStringArray(terms.keys()))]
	return out

func _leave() -> void:
	var box := _column("LEAVE THE KEEP?")
	var l := Glass.label("This evening is recorded, and it begins again whenever you come. With your own TUIOS, your agents would stay and work on." if Store.is_recorded()
		else "Your agents stay. They work on in TUIOS, and the lights stay on.", 25, Glass.PALE)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var yes := Button.new()
	yes.text = "  LEAVE  "
	yes.pressed.connect(func() -> void: Leave.game(get_tree()))
	row.add_child(yes)
	var no := Button.new()
	no.text = "  STAY  "
	no.pressed.connect(_leave_page)
	row.add_child(no)
	no.grab_focus()
