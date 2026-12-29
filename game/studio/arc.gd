extends Control
## Large pictures on an arc, seen from its middle: a carousel that is turned with the arrow keys, the wheel or a drag.

signal moved()
signal chosen()

const Glass := preload("res://ui/glass.gd")
const FOLDER := "res://studio/assets/themes/%s.webp"
const STEP := 0.62           ## radians between two pictures
const STRIPS := 14
const RADIUS := 1.62         ## of the arc, in widths of a picture

var pictures: Array[String] = []
var now := ""                ## the one that the room is
var accent := Color.WHITE

var _at := 0.0               ## place on the arc, in pictures; it goes round
var _goal := 0
var _drag := 0.0
var _dragging := false
static var _loaded := {}

func _init() -> void:
	focus_mode = FOCUS_ALL
	clip_contents = true
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func picture() -> String:
	return pictures[posmod(_goal, pictures.size())]

func show_picture(name: String) -> void:
	_goal = maxi(pictures.find(name), 0)
	_at = _goal
	queue_redraw()

func turn(by: int) -> void:
	_goal += by
	Sfx.play("ui_move")
	moved.emit()

static func texture_of(name: String) -> Texture2D:
	if not _loaded.has(name):
		_loaded[name] = load(FOLDER % name)
	return _loaded[name]

func _gui_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_left", true):
		turn(-1)
	elif e.is_action_pressed("ui_right", true):
		turn(1)
	elif e.is_action_pressed("ui_accept"):
		chosen.emit()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				grab_focus()
				_drag = 0.0
				_dragging = true
			elif _dragging:
				_dragging = false
				if absf(_drag) < 6.0:
					# A click beside the middle turns that one here, a click in the middle takes it.
					var side := (b.position.x - size.x * 0.5) / size.x
					if absf(side) < 0.27:
						chosen.emit()
					else:
						turn(1 if side > 0.0 else -1)
				else:
					_goal = roundi(_at)
					moved.emit()
		elif b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			turn(-1 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		else:
			return
	elif e is InputEventMouseMotion and _dragging:
		_drag += absf((e as InputEventMouseMotion).relative.x)
		if _drag > 6.0:
			_at -= (e as InputEventMouseMotion).relative.x / (size.x * 0.55)
			_goal = roundi(_at)
			moved.emit()
	else:
		return
	accept_event()

func _process(delta: float) -> void:
	if not _dragging and not is_equal_approx(_at, _goal):
		_at = lerpf(_at, _goal, 1.0 - exp(-(30.0 if Settings.calm else 9.0) * delta))
		if absf(_at - _goal) < 0.002:
			_at = _goal
		queue_redraw()

func _draw() -> void:
	var n := pictures.size()
	if n == 0 or size.y < 40.0:
		return
	# The outer ones first, so that the middle one lies on top.
	var order: Array = range(floori(_at) - 2, floori(_at) + 4)
	order.sort_custom(func(a: int, b: int) -> bool: return absf(a - _at) > absf(b - _at))
	for i: int in order:
		if absf(i - _at) < 2.4:
			_draw_slide(pictures[posmod(i, n)], i - _at)
	var w := 14.0
	for i in n:
		var here := i == posmod(_goal, n)
		draw_circle(Vector2(size.x * 0.5 + (i - (n - 1) * 0.5) * w * 1.6, size.y - 10), 5.0 if here else 3.2, Glass.ORANGE if here else Glass.fade(Glass.DIM, 0.5), true, -1.0, true)

func _draw_slide(name: String, off: float) -> void:
	var t := texture_of(name)
	var w := minf(size.x * 0.70, (size.y - 78.0) * 16.0 / 9.0)
	var angle := off * STEP
	var fade := clampf(1.0 - absf(off) * 0.42, 0.0, 1.0)
	var light := Color(fade, fade, fade, clampf(2.4 - absf(off), 0.0, 1.0))
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	for k in STRIPS + 1:
		# A slide bends with the arc; what is farther round is nearer to the eye's side and turned away.
		var u := k / float(STRIPS) - 0.5
		var a := angle + u / RADIUS
		var depth := 1.0 + (1.0 - cos(a)) * 1.5
		var x := size.x * 0.5 + sin(a) * RADIUS * w / depth
		var h := w * 9.0 / 16.0 * 0.5 / depth
		var y := (size.y - 26.0) * 0.5
		top.append(Vector2(x, y - h))
		low.append(Vector2(x, y + h))
	for k in STRIPS:
		var u0 := k / float(STRIPS)
		var u1 := (k + 1) / float(STRIPS)
		if absf(top[k + 1].x - top[k].x) > 0.3:
			draw_polygon(PackedVector2Array([top[k], top[k + 1], low[k + 1], low[k]]), PackedColorArray([light, light, light, light]), PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)]), t)
	var edge := PackedVector2Array(top)
	var back := low.duplicate()
	back.reverse()
	edge.append_array(back)
	edge.append(top[0])
	var near := clampf(1.0 - absf(off) * 1.6, 0.0, 1.0)
	draw_polyline(edge, Glass.fade(Glass.ORANGE, 0.25 + 0.6 * near), 1.5 + near * (2.5 if has_focus() else 0.5), true)
	if name == now and absf(off) < 1.6:
		var at := low[0] + Vector2(12, -34) * (1.0 - absf(off) * 0.3)
		var tag := Rect2(at, Vector2(Glass.measure(Glass.RAJ_BOLD, "YOU ARE HERE", 19) + 20, 26))
		if near > 0.2:
			Glass.plate(self, tag, 6, Glass.fade(accent, near))
			draw_string(Glass.RAJ_BOLD, tag.position + Vector2(10, 20), "YOU ARE HERE", Glass.LEFT, -1, 19, Glass.fade(Palette.INK, near))
