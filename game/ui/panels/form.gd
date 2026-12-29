extends VBoxContainer
## Rows of a form: words on the left, on the right something to change. Used by every page of the settings, by the page of
## the manager and by the panel that names people. Everything in it can be reached with the arrow keys and Tab.

const Glass := preload("res://ui/glass.gd")
const Gauge := preload("res://ui/panels/slider.gd")

var controls := {}             ## name of a row -> the control that takes the focus
var narrow := false            ## one column, and the control below its words when it is long

static func make(is_narrow := false) -> VBoxContainer:
	var f := new()
	f.set("narrow", is_narrow)
	f.add_theme_constant_override("separation", 9)
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return f

func head(text: String) -> void:
	var l := Glass.label(text, 21, Glass.DIM, Glass.wide(Glass.RAJ_BOLD, 3))
	l.custom_minimum_size.y = 34
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(l)

func note(text: String, color := Glass.DIM) -> Label:
	var l := Glass.label(text, 21, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(l)
	return l

func row(text: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 12)
	var l := Glass.label(text, 24, Glass.PALE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text != "" else TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size.y = 40
	r.add_child(l)
	add_child(r)
	return r

func slide(text: String, key: String, low: float, high: float, step: float, show: Callable) -> void:
	var r := row(text)
	var s := Gauge.new()
	s.low = low
	s.high = high
	s.step = step
	s.value = float(Settings.get(key))
	s.custom_minimum_size.x = 176
	r.add_child(s)
	var l := Glass.label(show.call(s.value), 24, Glass.ORANGE, Glass.RAJ_BOLD)
	l.custom_minimum_size.x = 58
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(l)
	s.changed.connect(func(v: float) -> void:
		Settings.put(key, v)
		l.text = show.call(v))
	controls[key] = s

func toggle(text: String, key: String) -> void:
	segments(key, row(text), ["OFF", "ON"], 1 if Settings.get(key) else 0, func(i: int) -> void: Settings.put(key, i == 1))

func choice(text: String, key: String, names: Array) -> void:
	segments(key, row(text), names, int(Settings.get(key)), func(i: int) -> void: Settings.put(key, i))

## Buttons of which one is down, at the end of a row or in a line of their own. now is -1 when nothing is chosen yet.
func segments(name_of_row: String, to: Container, names: Array, now: int, pick: Callable) -> Array[Button]:
	var group := ButtonGroup.new()
	var holder := HFlowContainer.new()
	holder.add_theme_constant_override("h_separation", 3)
	holder.add_theme_constant_override("v_separation", 3)
	if to is HBoxContainer:
		holder.size_flags_horizontal = Control.SIZE_SHRINK_END
	to.add_child(holder)
	var out: Array[Button] = []
	var width := 0.0
	for i in names.size():
		var b := button(names[i])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == now
		b.custom_minimum_size.x = 62
		b.pressed.connect(func() -> void:
			pick.call(i)
			Sfx.play("ui_move"))
		holder.add_child(b)
		out.append(b)
		width += maxf(b.get_combined_minimum_size().x, 62.0) + 3.0
		if i == maxi(now, 0):
			controls[name_of_row] = b
	if to is HBoxContainer:
		holder.custom_minimum_size.x = width
	return out

static func button(text: String, action := Callable()) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 21)
	b.custom_minimum_size.y = 36
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for s: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := (Glass.theme().get_stylebox(s, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
		box.set_content_margin_all(4)
		box.content_margin_left = 11
		box.content_margin_right = 11
		b.add_theme_stylebox_override(s, box)
	if action.is_valid():
		b.pressed.connect(action)
	return b

## A line to write in. done is called with the text when it was changed and left, or sent off with Enter.
func write(key: String, text: String, value: String, hint: String, done: Callable, most := 80) -> LineEdit:
	var e := LineEdit.new()
	e.text = value
	e.placeholder_text = hint
	e.max_length = most
	e.context_menu_enabled = false
	e.add_theme_font_size_override("font_size", 23)
	for s: String in ["normal", "focus"]:
		var box := (Glass.theme().get_stylebox(s, "LineEdit") as StyleBoxFlat).duplicate() as StyleBoxFlat
		box.set_content_margin_all(5)
		box.content_margin_left = 12
		if s == "focus":
			box.border_color = Glass.ORANGE
			box.set_border_width_all(2)
		e.add_theme_stylebox_override(s, box)
	if narrow:
		var l := Glass.label(text, 21, Glass.DIM)
		add_child(l)
		add_child(e)
	else:
		row(text).add_child(e)
		e.custom_minimum_size.x = 250
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var said := [value]
	var tell := func() -> void:
		if done.is_valid() and e.text.strip_edges() != said[0]:
			said[0] = e.text.strip_edges()
			done.call(said[0])
	e.text_submitted.connect(func(_t: String) -> void: tell.call())
	e.focus_exited.connect(tell)
	controls[key] = e
	return e
