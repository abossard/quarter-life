extends Control
## The person names somebody: a name, a title, pronouns, and whether the manager has to leave it at that. The name in TUIOS
## stands above all of it and cannot be changed here.

signal closed()

const Glass := preload("res://ui/glass.gd")
const Words := preload("res://ui/words.gd")
const Form := preload("res://ui/panels/form.gd")
const KeyButton := preload("res://ui/panels/key_button.gd")

const WIDTH := 660.0
const PRONOUNS: Array[String] = ["she/her", "he/him", "they/them"]

var net: Object = Net         ## a test puts its own here
var window := ""

var _panel: PanelContainer
var _box := VBoxContainer.new()
var _scroll: ScrollContainer     ## the lines, when they are too many for the glass
var _form: Form
var _name: LineEdit
var _title: LineEdit
var _pronouns: LineEdit
var _locked := true
var _status: Label
var _req := ""
var _asked := []              ## what has been sent
var _gone := false
var _opening_key := KEY_NONE

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Glass.theme()
	_panel = Glass.panel(24, Glass.DIM)
	add_child(_panel)
	_box.add_theme_constant_override("separation", 10)
	_panel.add_child(_box)
	Bus.request_done.connect(_on_done)
	Bus.window_removed.connect(func(w: String, _s: String) -> void:
		if w == window and visible and not Store.windows.has(w):
			# Not under typing hands: the rest of the name would go to the keys of the game.
			_gone = true
			_say("They have left. ESC closes this.", true))
	visible = false

func is_open() -> bool:
	return visible

func owns(req: String) -> bool:
	return req != "" and req == _req

func open(to: String, opened_by := KEY_NONE) -> void:
	window = to
	_opening_key = opened_by
	_req = ""
	_gone = false
	_locked = true
	_fill(Store.agent(to))
	visible = true
	_name.grab_focus()
	_name.select_all()
	Sfx.play("ui_open")

func close() -> void:
	if not visible:
		return
	visible = false
	window = ""
	closed.emit()

func save() -> void:
	if _req != "":
		return
	if _gone:
		_say("They have left. ESC closes this.", true)
		Sfx.play("ui_deny")
		return
	var name := _name.text.strip_edges()
	if name == "":
		_say("Everybody needs a name. The one from TUIOS will do.", true)
		_name.text = Store.real_name_of(window)
		_name.grab_focus()
		return
	_asked = _written()
	_req = net.name_set(window, name, _title.text.strip_edges(), _pronouns.text.strip_edges(), _locked)
	_say("The plate is being engraved…", false)
	Sfx.play("ui_send")

func _on_done(req: String, ok: bool, error: Dictionary, _data: Dictionary) -> void:
	if not visible or not owns(req):
		return
	if ok and _written() != _asked:
		_req = ""
		_say("%s it is. You have changed it since: %s engraves that, too." % [_asked[0], Settings.key_label(KEY_ENTER)], false)
		return
	if ok:
		Bus.toast.emit("%s it is." % _name.text.strip_edges(), "info")
		close()
		return
	_req = ""
	_say(str(error.get("message", "That name was not taken.")), true)
	Sfx.play("ui_error")

func _written() -> Array:
	return [_name.text.strip_edges(), _title.text.strip_edges(), _pronouns.text.strip_edges(), _locked]

func _say(text: String, bad: bool) -> void:
	_status.text = text
	_status.visible = text != ""
	_status.add_theme_color_override("font_color", Glass.RED if bad else Glass.DIM)

func _fill(agent: Dictionary) -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var narrow := size.x < 760.0
	_box.add_child(Glass.label("A NAME FOR THE PLATE", 34, Glass.ORANGE, Glass.RAJ_BOLD))
	var real := HFlowContainer.new()
	real.add_theme_constant_override("h_separation", 10)
	real.add_child(Glass.label("In TUIOS this is", 21, Glass.DIM))
	real.add_child(Glass.label(Store.real_name_of(window), 19, Glass.PALE, Glass.MONO))
	real.add_child(Glass.label("·  %s  ·  that stays as it is" % agent.get("harness_label", agent.get("harness", "")), 21, Glass.DIM))
	_box.add_child(real)
	var form := Form.make(narrow)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(form)
	_box.add_child(_scroll)
	_form = form
	_name = form.write("name", "Name", Store.name_of(window), "What everybody calls them", Callable(), 60)
	_title = form.write("title", "Title", str(agent.get("title", "")), "What the plate says below it", Callable(), 80)
	_pronouns = form.write("pronouns", "Pronouns", str(agent.get("pronouns", "")), "she/her, he/him, they/them, or their own", Callable(), 40)
	var quick: HBoxContainer = form.row("")
	form.segments("quick", quick, PRONOUNS, PRONOUNS.find(_pronouns.text), func(i: int) -> void: _pronouns.text = PRONOUNS[i])
	form.segments("locked", form.row("The manager may change this later"), ["YES", "NO, IT STAYS"], 1 if _locked else 0, func(i: int) -> void: _locked = i == 1)
	_status = Glass.label("", 21, Glass.DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	_box.add_child(_status)
	var keys := HFlowContainer.new()
	keys.add_theme_constant_override("h_separation", 20)
	_box.add_child(keys)
	keys.add_child(KeyButton.create(Settings.key_label(KEY_ENTER), "ENGRAVE IT", save))
	keys.add_child(KeyButton.create("TAB", "NEXT LINE", Callable(), Glass.DIM))
	keys.add_child(KeyButton.create("ESC", "LEAVE IT", close, Glass.DIM))
	for e: LineEdit in [_name, _title, _pronouns]:
		e.keep_editing_on_text_submit = true
		e.text_submitted.connect(func(_t: String) -> void: save())
		e.gui_input.connect(_on_key.bind(e))

## The key that opened the panel is still down and repeats. That is no part of the name.
func _on_key(e: InputEvent, line: LineEdit) -> void:
	var k := e as InputEventKey
	if k and e.is_action_pressed("menu"):
		# The line would only stop writing, and it takes a second Escape to leave.
		line.accept_event()
		Sfx.play("ui_cancel")
		close()
	elif k == null or _opening_key == KEY_NONE or k.physical_keycode != _opening_key:
		pass
	elif k.pressed and k.echo:
		line.accept_event()
	else:
		_opening_key = KEY_NONE

func _unhandled_key_input(e: InputEvent) -> void:
	if visible and e.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		Sfx.play("ui_cancel")
		close()

func _process(_delta: float) -> void:
	if not visible:
		return
	var wide := minf(WIDTH, size.x - 48.0)
	var lines := _form.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = 0.0
	_scroll.custom_minimum_size.y = clampf(size.y - 24.0 - _panel.get_combined_minimum_size().y, 90.0, lines)
	_panel.size = Vector2(wide, 0)
	_panel.position = ((size - _panel.size) / 2.0).max(Vector2(24, 10)).round()
