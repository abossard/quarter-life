extends Control
## A slider that shows what it does: its track is painted with what one gets at every place. A notch marks the room's own
## value, and Backspace goes back there.

signal changed(value: float)
signal cleared()

const Glass := preload("res://ui/glass.gd")
const CELLS := 40

var title := ""
var low := 0.0
var high := 1.0
var step := 0.01
var big_step := 0.05
var own := 0.0
var value := 0.0
var is_own := true
var paint := func(_part: float) -> Color: return Color.WHITE
var tell := func(v: float) -> String: return "%d%%" % roundi(v * 100.0)
var points := 24

var _drag := false

func _init() -> void:
	focus_mode = FOCUS_ALL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for s: Signal in [focus_entered, focus_exited, mouse_entered, mouse_exited]:
		s.connect(queue_redraw)

func _ready() -> void:
	custom_minimum_size = Vector2(0, points * 1.3 + 42)

func show_value(v: float, room_has_it := false) -> void:
	if not _drag:
		value = clampf(v, low, high)
		is_own = room_has_it
		queue_redraw()

func put(v: float) -> void:
	v = clampf(snappedf(v, step), low, high)
	# The own value is easy to hit.
	if _drag and absf(v - own) < (high - low) * 0.012:
		v = own
	if not is_equal_approx(v, value) or is_own:
		value = v
		is_own = false
		changed.emit(v)
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	var b := e as InputEventMouseButton
	if b and b.button_index == MOUSE_BUTTON_LEFT:
		_drag = b.pressed
		if _drag:
			grab_focus()
			_to(b.position.x)
	elif e is InputEventMouseMotion and _drag:
		_to((e as InputEventMouseMotion).position.x)
	elif e.is_action_pressed("ui_left", true):
		put(value - big_step)
	elif e.is_action_pressed("ui_right", true):
		put(value + big_step)
	elif e is InputEventKey and e.is_pressed() and (e as InputEventKey).keycode in [KEY_BACKSPACE, KEY_DELETE]:
		cleared.emit()
	else:
		return
	accept_event()

func _to(x: float) -> void:
	put(lerpf(low, high, clampf((x - 8.0) / (size.x - 16.0), 0.0, 1.0)))

func _draw() -> void:
	var hot := has_focus() or _drag
	var y := points * 1.3
	Glass.text(self, Glass.RAJ_BOLD, Vector2(2, points), title, points, Glass.ORANGE if hot else Glass.PALE)
	Glass.text(self, Glass.RAJ, Vector2(2, points), tell.call(value) + ("   its own" if is_own else ""), points, Glass.DIM if is_own else Glass.ORANGE, Glass.RIGHT, size.x - 4)
	var bar := Rect2(8, y + 4, size.x - 16, 20)
	draw_rect(bar.grow(3), Color(0, 0, 0, 0.5))
	for i in CELLS:
		draw_rect(Rect2(bar.position.x + i * bar.size.x / CELLS, bar.position.y, bar.size.x / CELLS - 1.5, bar.size.y), paint.call((i + 0.5) / CELLS))
	var notch := bar.position.x + inverse_lerp(low, high, own) * bar.size.x
	draw_colored_polygon(PackedVector2Array([Vector2(notch - 6, bar.end.y + 11), Vector2(notch + 6, bar.end.y + 11), Vector2(notch, bar.end.y + 4)]), Glass.DIM)
	var x := bar.position.x + inverse_lerp(low, high, value) * bar.size.x
	var knob := Rect2(x - 6, bar.position.y - 6, 12, bar.size.y + 12)
	draw_rect(knob.grow(2), Color(0.02, 0.015, 0.01))
	draw_rect(knob, Color.WHITE if hot else Glass.PALE)
	if has_focus():
		Glass.plate(self, Rect2(Vector2.ZERO, size).grow_individual(0, 0, 0, -1), 9, Color.TRANSPARENT, Glass.ORANGE, 1.5)
