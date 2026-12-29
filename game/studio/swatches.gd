extends Control
## Colours with names. One focus for all of them: the arrow keys go from one to the next.

signal picked(colour: String)

const Glass := preload("res://ui/glass.gd")
const COLOURS := [["Amber", "#FFB347"], ["Ember", "#FF7043"], ["Wine", "#C62F5B"], ["Rose", "#FF6FB5"], ["Violet", "#B388FF"], ["Cobalt", "#5C7CFA"], ["Sky", "#4FC3F7"],
	["Mint", "#46E3B7"], ["Leaf", "#7BE0A0"], ["Lime", "#C6E377"], ["Gold", "#FFD166"], ["Bone", "#EDE3D0"]]
const COLUMNS := 6

var now := ""
var points := 20
var _at := 0

func _init() -> void:
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func _ready() -> void:
	custom_minimum_size = Vector2(0, 2 * (44 + points * 1.35 + 8))

func show_colour(c: String) -> void:
	now = c
	for i in COLOURS.size():
		if COLOURS[i][1] == c and not has_focus():
			_at = i
	queue_redraw()

static func name_of(c: String) -> String:
	for l: Array in COLOURS:
		if l[1] == c:
			return l[0]
	return c

func _cell(i: int) -> Rect2:
	var w := size.x / COLUMNS
	var h := size.y / 2.0
	return Rect2((i % COLUMNS) * w + 3, (i / COLUMNS) * h + 3, w - 6, h - 6)

func _gui_input(e: InputEvent) -> void:
	var b := e as InputEventMouseButton
	if b and b.pressed and b.button_index == MOUSE_BUTTON_LEFT:
		for i in COLOURS.size():
			if _cell(i).has_point(b.position):
				_at = i
				grab_focus()
				picked.emit(COLOURS[i][1])
	elif e.is_action_pressed("ui_accept"):
		picked.emit(COLOURS[_at][1])
	elif e.is_action_pressed("ui_left", true) and _at % COLUMNS > 0:
		_go(-1)
	elif e.is_action_pressed("ui_right", true) and _at % COLUMNS < COLUMNS - 1:
		_go(1)
	elif e.is_action_pressed("ui_up", true) and _at >= COLUMNS:
		_go(-COLUMNS)
	elif e.is_action_pressed("ui_down", true) and _at < COLUMNS:
		_go(COLUMNS)
	else:
		return
	accept_event()

func _go(by: int) -> void:
	_at += by
	Sfx.play("ui_move")
	queue_redraw()

func _draw() -> void:
	for i in COLOURS.size():
		var r := _cell(i)
		var c := Color(COLOURS[i][1])
		var here: bool = COLOURS[i][1] == now
		var disc := Rect2(r.position + Vector2(4, 4), Vector2(r.size.x - 8, 40 - 8))
		Glass.plate(self, disc, 8, c)
		if here:
			# A tick as well as a frame.
			var m := disc.get_center()
			draw_polyline(PackedVector2Array([m + Vector2(-9, 0), m + Vector2(-2, 7), m + Vector2(10, -8)]), Palette.INK, 4.0, true)
		draw_string(Glass.RAJ_BOLD if here else Glass.RAJ, Vector2(r.position.x, r.position.y + 40 + points), COLOURS[i][0], Glass.CENTER, r.size.x, points, Glass.ORANGE if here else Glass.PALE)
		if here or (has_focus() and i == _at):
			Glass.plate(self, r, 9, Color.TRANSPARENT, Color.WHITE if has_focus() and i == _at else Glass.DIM, 2.5 if has_focus() and i == _at else 1.0)
