extends VBoxContainer
## Page 5: back, back to the beginning, and the look of another room.

const Glass := preload("res://ui/glass.gd")
const Keys := preload("res://studio/keys.gd")
const Arc := preload("res://studio/arc.gd")

var studio: Studio
var panel: Node
var _undo := Button.new()
var _list := VBoxContainer.new()
var _ids: Array = []

func _init() -> void:
	add_theme_constant_override("separation", 12)

func _ready() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var reset := Button.new()
	_undo.text = "UNDO THE LAST CHANGE"
	_undo.pressed.connect(studio.undo)
	reset.text = "AS IT WAS BUILT"
	reset.pressed.connect(studio.reset)
	for b: Button in [_undo, reset]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", panel.size_of(23))
		b.custom_minimum_size.y = panel.size_of(56)
		row.add_child(b)
	var note := Glass.label("The last twenty changes can be taken back, also those of the manager.", panel.size_of(21), Glass.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
	add_child(Glass.label("MAKE IT LOOK LIKE", panel.size_of(20), Glass.DIM, Glass.wide(Glass.RAJ_BOLD, 3)))
	_list.add_theme_constant_override("separation", 8)
	add_child(_list)

func first() -> Control:
	return _undo

func hints() -> Array:
	return [["↑ ↓", "choose"], ["ENTER", "do it"]]

func refresh() -> void:
	var ids := Store.sessions.keys().filter(func(id: String) -> bool: return id != studio.session_id)
	if ids != _ids:
		_ids = ids
		for c in _list.get_children():
			c.queue_free()
		for id: String in ids:
			_list.add_child(_card(id))
	for c: Control in _list.get_children():
		if c.has_method("queue_redraw"):
			c.queue_redraw()

func _card(id: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size.y = panel.size_of(76)
	b.pressed.connect(studio.copy_from.bind(id))
	b.focus_entered.connect(func() -> void: Sfx.play("ui_move"))
	b.draw.connect(_draw_card.bind(b, id))
	return b

func _draw_card(b: Button, id: String) -> void:
	var s := Store.session(id)
	if s.is_empty():
		return
	var look := Looks.of(s)
	var room := studio.level.room(id) if studio.level else null
	var theme_id: String = room.theme if room else (look["theme"] if look["theme"] != "" else Palette.theme_for(str(s.get("name", ""))))
	var h := b.size.y - 12
	var picture := Rect2(8, 6, h * 16.0 / 9.0, h)
	b.draw_texture_rect(Arc.texture_of(theme_id), picture, false)
	b.draw_rect(picture, Glass.FAINT, false, 1.0)
	var c := Looks.accent_of(s)
	b.draw_rect(Rect2(picture.end.x + 10, 10, 7, b.size.y - 20), c)
	var x := picture.end.x + 30
	var big: int = panel.size_of(25)
	var small: int = panel.size_of(20)
	var wide := b.size.x - x - 14
	b.draw_string(Glass.RAJ_BOLD, Vector2(x, b.size.y * 0.5 - 2), Glass.fit(Glass.RAJ_BOLD, Looks.name_of(s), big, wide), Glass.LEFT, -1, big, Glass.PALE)
	var things := (look["props"] as Array).size()
	var words: String = preload("res://studio/page_room.gd").THEMES[theme_id][0].capitalize()
	if things > 0:
		words += "   ·   " + Glass.count(things, "thing")
	b.draw_string(Glass.RAJ, Vector2(x, b.size.y * 0.5 + small), Glass.fit(Glass.RAJ, words, small, wide), Glass.LEFT, -1, small, Glass.DIM)
