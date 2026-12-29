extends VBoxContainer
## Page 4: the shelves, and what of them stands in the room already.

const Glass := preload("res://ui/glass.gd")
const Keys := preload("res://studio/keys.gd")
const Kinds := preload("res://studio/kinds.gd")
const Shelf := preload("res://studio/shelf.gd")
const PLACED := "IN THIS ROOM"

static var _last := 0        ## the shelf that was open

var studio: Studio
var panel: Node
var _names: Array = []
var _tabs := HFlowContainer.new()
var _buttons: Array[Button] = []
var _shelf := Shelf.new()
var _line: Label
var _placed: ItemList

func _init() -> void:
	add_theme_constant_override("separation", 10)

func _ready() -> void:
	_names = Kinds.SHELVES.keys() + [PLACED]
	_tabs.add_theme_constant_override("h_separation", 5)
	_tabs.add_theme_constant_override("v_separation", 5)
	add_child(_tabs)
	var group := ButtonGroup.new()
	for i in _names.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.add_theme_font_size_override("font_size", panel.size_of(17))
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var box := (Glass.theme().get_stylebox(state, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
			box.set_content_margin_all(4)
			box.content_margin_left = 10
			box.content_margin_right = 10
			b.add_theme_stylebox_override(state, box)
		b.pressed.connect(_open.bind(i))
		b.focus_entered.connect(func() -> void:
			if _last != i:
				b.button_pressed = true
				_open(i))
		_tabs.add_child(b)
		_buttons.append(b)
	_shelf.size_flags_vertical = SIZE_EXPAND_FILL
	_shelf.custom_minimum_size = Vector2(0, 400)
	_shelf.points = panel.size_of(16)
	_shelf.moved.connect(_tell)
	_shelf.chosen.connect(func(id: String) -> void: studio.start_placing({"id": id}))
	add_child(_shelf)
	_placed = ItemList.new()
	_placed.size_flags_vertical = SIZE_EXPAND_FILL
	_placed.custom_minimum_size = Vector2(0, 400)
	_placed.add_theme_font_size_override("font_size", panel.size_of(24))
	_placed.add_theme_stylebox_override("panel", Glass.box(Glass.WELL, Glass.FAINT, 9, 1, 10))
	_placed.add_theme_stylebox_override("focus", Glass.box(Color.TRANSPARENT, Glass.ORANGE, 9, 2, 10))
	for s: String in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus", "cursor", "cursor_unfocused", "hovered"]:
		_placed.add_theme_stylebox_override(s, Glass.box(Color(1, 0.6, 0.2, 0.2), Glass.ORANGE if "cursor" in s else Color.TRANSPARENT, 0, 1 if "cursor" in s else 0, 4))
	for c: String in ["font_color", "font_selected_color", "font_hovered_color", "font_hovered_selected_color"]:
		_placed.add_theme_color_override(c, Glass.PALE)
	_placed.add_theme_constant_override("v_separation", 10)
	_placed.item_selected.connect(func(i: int) -> void:
		studio.look_at_thing(_placed.get_item_metadata(i))
		_tell())
	_placed.item_activated.connect(func(i: int) -> void: studio.start_placing(studio.thing(_placed.get_item_metadata(i))))
	add_child(_placed)
	_line = Glass.label("", panel.size_of(22), Glass.DIM)
	_line.clip_text = true
	add_child(_line)

func first() -> Control:
	return _placed if _names[_last] == PLACED else _shelf

func hints() -> Array:
	if _names[_last] == PLACED:
		return [["ENTER", "move it"], [Keys.label(KEY_DELETE), "take away"], ["TAB", "shelves"]]
	return [["← ↑ ↓ →", "look"], ["ENTER", "take it"], ["TAB", "other shelves"]]

func refresh() -> void:
	var there := studio.things()
	for i in _names.size():
		_buttons[i].text = _names[i] if _names[i] != PLACED else "%s  %d" % [PLACED, there.size()]
	var was := _placed.get_selected_items()
	_placed.clear()
	for p: Dictionary in there:
		var i := _placed.add_item("%s     %s" % [Kinds.title_of(p["id"]), Kinds.size_line(p["id"], p.get("scale", 1.0))])
		_placed.set_item_metadata(i, p["key"])
		_placed.set_item_tooltip_enabled(i, false)
	if not was.is_empty() and _placed.item_count > 0:
		_placed.select(mini(was[0], _placed.item_count - 1))
	_open(_last)

func _open(i: int) -> void:
	var same := i == _last and not _shelf.ids.is_empty()
	_last = i
	for n in _buttons.size():
		_buttons[n].set_pressed_no_signal(n == i)
	var placed: bool = _names[i] == PLACED
	_shelf.visible = not placed
	_shelf.set_process(not placed)
	_placed.visible = placed
	if not placed:
		_shelf.show_shelf(Kinds.SHELVES[_names[i]], same)
	_tell()

func _tell() -> void:
	if _names[_last] == PLACED:
		_line.text = "Nothing yet. Everything on the shelves is free." if studio.things().is_empty() else "%d of %d. Click a thing in the room to pick it up." % [studio.things().size(), Looks.MOST_PROPS]
		return
	var id := _shelf.current()
	if id != "":
		_line.text = "%s   ·   %s   ·   %s" % [Kinds.title_of(id), Kinds.size_line(id), ["stands on the floor", "stands on a desk or on the floor", "hangs on a wall", "hangs from the ceiling"][Kinds.mount_of(id)]]

func key(k: InputEventKey) -> bool:
	if _names[_last] == PLACED and k.keycode in [KEY_DELETE, KEY_BACKSPACE] and not _placed.get_selected_items().is_empty() and not k.echo:
		studio.remove(_placed.get_item_metadata(_placed.get_selected_items()[0]))
		return true
	# On the shelves the page keys turn to the next one.
	if k.keycode in [KEY_PAGEDOWN, KEY_PAGEUP]:
		_open(posmod(_last + (1 if k.keycode == KEY_PAGEDOWN else -1), _names.size()))
		first().grab_focus()
		return true
	return false
