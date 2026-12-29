extends Control
## A gauge that you drag: the slider of the settings page. Arrow keys work too.

signal changed(value: float)

const Glass := preload("res://ui/glass.gd")
const CELLS := 28

var low := 0.0
var high := 1.0
var step := 0.01
var value := 0.0

var _drag := false

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(300, 36)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func put(v: float) -> void:
	v = clampf(snappedf(v, step), low, high)
	if not is_equal_approx(v, value):
		value = v
		changed.emit(v)
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		if _drag:
			grab_focus()
			_to_mouse(e.position.x)
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_to_mouse(e.position.x)
		accept_event()
	elif e.is_action_pressed("ui_left", true):
		put(value - maxf(step, (high - low) / CELLS))
		accept_event()
	elif e.is_action_pressed("ui_right", true):
		put(value + maxf(step, (high - low) / CELLS))
		accept_event()

func _to_mouse(x: float) -> void:
	put(lerpf(low, high, clampf((x - 4.0) / (size.x - 8.0), 0.0, 1.0)))

func _draw() -> void:
	var hot := has_focus() or _drag or get_global_rect().has_point(get_global_mouse_position())
	var c := Glass.ORANGE if not hot else Glass.ORANGE.lerp(Color.WHITE, 0.25)
	if has_focus():
		Glass.plate(self, Rect2(Vector2(-6, 0), size + Vector2(12, 0)), 8, Color.TRANSPARENT, Glass.ORANGE, 1.5)
	var part := (value - low) / (high - low)
	var w := (size.x - 8.0) / CELLS
	for i in CELLS:
		var on := clampf(part * CELLS - i, 0.0, 1.0)
		var r := Rect2(4 + i * w, 9, w - 3.0, size.y - 18)
		draw_rect(r, Glass.fade(Glass.FAINT, 0.7))
		if on > 0.0:
			draw_rect(Rect2(r.position, Vector2(r.size.x * on, r.size.y)), c)
	var x := 4 + part * (size.x - 8.0)
	draw_rect(Rect2(x - 2, 4, 4, size.y - 8), Color.WHITE if hot else Glass.PALE)
