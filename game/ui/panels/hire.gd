extends Control
## Who does the manager's thinking: the one that is built in, or an agent that is hired. Says in plain words what that
## costs, before anything is chosen. Nothing is marked beforehand, and to close the panel is an answer, too: then
## everything stays as it is.

signal closed()

const Glass := preload("res://ui/glass.gd")
const KeyButton := preload("res://ui/panels/key_button.gd")

const WIDTH := 860.0
const MONEY := "A hired agent runs in TUIOS with your own account at its maker. It uses what your plan allows, and it may cost money. The built-in manager costs nothing and uses no AI: it finds people, changes rooms and passes on messages, but it does not chat. You can change this at any time, in the settings under Manager."

var net: Object = Net          ## a test puts its own here
var chosen := ""               ## "" nothing yet, "builtin", or the id of an agent

var _panel: PanelContainer
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _box := VBoxContainer.new()
var _go: BaseButton
var _status: Label
var _req := ""
var _cards := {}               ## id -> card

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Glass.theme()
	_panel = Glass.panel(26, Glass.DIM)
	add_child(_panel)
	_box.add_theme_constant_override("separation", 12)
	_panel.add_child(_box)
	Bus.request_done.connect(_on_done)
	visible = false

func is_open() -> bool:
	return visible

func owns(req: String) -> bool:
	return req != "" and req == _req

func open() -> void:
	chosen = ""
	_req = ""
	Settings.put("consent_asked", true)
	_fill()
	visible = true
	Sfx.play("ui_open")

func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func choose(id: String) -> void:
	if _req != "":
		return
	chosen = id
	for other: String in _cards:
		(_cards[other] as Control).queue_redraw()
	_label_go()
	Sfx.play("ui_select")

## The second, separate step. Choosing alone hires nobody.
func confirm() -> void:
	if chosen == "" or _req != "":
		return
	_req = net.manager_set({"mode": "builtin"} if chosen == "builtin" else {"mode": "agent", "harness": chosen})
	_status.text = "One moment…"
	_status.visible = true
	Sfx.play("ui_send")

func _on_done(req: String, ok: bool, error: Dictionary, _data: Dictionary) -> void:
	if not visible or not owns(req):
		return
	_req = ""
	if ok:
		close()
	else:
		_status.text = str(error.get("message", "That did not work. Nothing was changed."))
		Sfx.play("ui_error")

## The ones that can start now stand first; the rest say what is missing.
static func choices() -> Array:
	var out: Array = Store.manager.get("choices", []).duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _ready_rank(a) < _ready_rank(b))
	return out

static func _ready_rank(c: Dictionary) -> int:
	return 2 if not c.get("installed", false) else (1 if str(c.get("signed_in", "")) == "no" else 0)

static func why_not(c: Dictionary) -> String:
	return "is not installed on this machine" if not c.get("installed", false) else ("is not signed in" if str(c.get("signed_in", "")) == "no" else "")

## The line under a name. Short, because the end of it is the price, and that must never be cut off.
static func about(c: Dictionary) -> String:
	var why := why_not(c)
	return "It " + why + "." if why != "" else ("Signed in." if str(c.get("signed_in", "")) == "yes" else "Installed.") + " Uses your account and may cost money."

func _fill() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		if c != _scroll:
			c.queue_free()
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_cards.clear()
	_box.add_child(_wrapped(Glass.label("WHO SHALL DO THE THINKING?", 36, Glass.ORANGE, Glass.RAJ_BOLD)))
	if _scroll.get_child_count() == 0:
		_scroll.add_child(_list)
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll.follow_focus = true
		_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list.add_theme_constant_override("separation", 8)
	_box.add_child(_scroll)
	_list.add_child(_wrapped(Glass.label(MONEY, 23, Glass.PALE)))
	_card("builtin", "%s, built in" % Store.name_of("manager"), "At work now. Costs nothing, uses no AI." if Store.manager.get("mode", "") != "agent" else "Costs nothing, uses no AI.", "")
	for c: Dictionary in choices():
		_card(str(c.get("id", "")), str(c.get("label", c.get("id", ""))), about(c), why_not(c))
	if choices().is_empty():
		_list.add_child(_wrapped(Glass.label("TUIOS has not named an agent that could be hired. The built-in manager goes on.", 21, Glass.DIM)))
	_status = _wrapped(Glass.label("", 22, Palette.state_color("needs_input")))
	_status.visible = false
	_box.add_child(_status)
	var keys := HFlowContainer.new()
	keys.add_theme_constant_override("h_separation", 20)
	_box.add_child(keys)
	_go = KeyButton.create(Settings.key_label(KEY_ENTER), "", confirm)
	keys.add_child(_go)
	keys.add_child(KeyButton.create("UP / DOWN", "CHOOSE", Callable(), Glass.DIM))
	keys.add_child(KeyButton.create("ESC", "LEAVE IT AS IT IS", close, Glass.DIM))
	_label_go()

static func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _label_go() -> void:
	var says := "CHOOSE FIRST"
	if chosen == "builtin":
		says = "KEEP THE BUILT-IN ONE"
	elif chosen != "":
		says = "HIRE WITH MY ACCOUNT"
	_go.set("label", says)
	_go.disabled = chosen == ""
	_go.update_minimum_size()
	_go.queue_redraw()

## A row one can choose. The ring gets a dot, and the word "chosen" stands there, too.
func _card(id: String, title: String, about: String, why: String) -> void:
	var b := Button.new()
	b.custom_minimum_size.y = 62
	b.disabled = why != ""
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(choose.bind(id))
	b.draw.connect(func() -> void:
		var on := chosen == id
		var tint := Glass.fade(Glass.DIM, 0.5) if why != "" else Glass.ORANGE
		var c := Vector2(30, 31)
		b.draw_arc(c, 10.0, 0, TAU, 32, tint, 2.0, true)
		if on:
			Glass.plate(b, Rect2(Vector2.ZERO, b.size), 9, Color(1, 0.6, 0.2, 0.18), Glass.ORANGE, 2.0)
			b.draw_circle(c, 5.6, Glass.ORANGE, true, -1.0, true)
		elif why != "":
			b.draw_line(c - Vector2(5, 0), c + Vector2(5, 0), tint, 2.0, true)
		var said := "CHOSEN" if on else ""
		Glass.text(b, Glass.RAJ_BOLD, Vector2(56, 28), Glass.fit(Glass.RAJ_BOLD, title, 25, b.size.x - 170.0), 25, tint)
		Glass.text(b, Glass.RAJ, Vector2(56, 51), Glass.fit(Glass.RAJ, about, 20, b.size.x - 70.0), 20, Glass.PALE if why == "" else tint)
		Glass.text(b, Glass.RAJ_BOLD, Vector2(b.size.x - 110.0, 28), said, 20, Glass.ORANGE, Glass.RIGHT, 94))
	_list.add_child(b)
	_cards[id] = b

func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e.is_pressed():
		return
	get_viewport().set_input_as_handled()
	var k := e as InputEventKey
	if e.is_action_pressed("menu"):
		Sfx.play("ui_cancel")
		close()
	elif k.keycode in [KEY_DOWN, KEY_UP, KEY_TAB]:
		_step(-1 if k.keycode == KEY_UP or k.shift_pressed else 1)
	elif k.keycode in [KEY_ENTER, KEY_KP_ENTER] and not k.echo:
		confirm()

func _step(by: int) -> void:
	var open_to := _cards.keys().filter(func(id: String) -> bool: return not (_cards[id] as Button).disabled)
	var at := open_to.find(chosen)
	choose(open_to[posmod(at + by, open_to.size()) if at >= 0 else (0 if by > 0 else open_to.size() - 1)])
	_scroll.ensure_control_visible(_cards[chosen])

func _process(_delta: float) -> void:
	if not visible:
		return
	var wide := minf(WIDTH, size.x - 36.0)
	var rest := _panel.get_combined_minimum_size().y - _scroll.custom_minimum_size.y
	_scroll.custom_minimum_size.y = clampf(_list.get_combined_minimum_size().y, 80.0, size.y - 30.0 - rest)
	_panel.size = Vector2(wide, 0)
	_panel.position = ((size - _panel.size) / 2.0).max(Vector2(18, 10)).round()
