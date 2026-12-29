extends Control
## The mouse in a browser. A page gets hold of it only right after a click, and Escape always lets go of it, without the game
## seeing that key. So the game asks here for the mouse, and here it waits for the click.

signal lost()          ## the person let go with Escape

const Glass := preload("res://ui/glass.gd")
const PATIENCE := 0.5  ## seconds for the browser to hand the mouse over

var _wanted := false
var _held := false
var _since := 0.0

func _init() -> void:
	name = "WebMouse"
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func want(on: bool) -> void:
	if on == _wanted:
		return
	_wanted = on
	_since = 0.0
	if on:
		_ask()
	else:
		_held = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	queue_redraw()

func waits_for_click() -> bool:
	return _wanted and not _held and _since > PATIENCE and Net.user_arg("autoplay") == ""

## What led here was a click or a key most of the time, and then the browser agrees.
func _ask() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(delta: float) -> void:
	if not _wanted:
		return
	var waited := waits_for_click()
	_since += delta
	var has := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _held and not has:
		_held = false
		_since = 0.0
		lost.emit()
	elif has:
		_held = true
	if waited != waits_for_click():
		queue_redraw()

func _input(event: InputEvent) -> void:
	if waits_for_click() and event is InputEventMouseButton and event.is_pressed():
		_ask()
		get_viewport().set_input_as_handled()

func _draw() -> void:
	if not waits_for_click():
		return
	var words := "CLICK TO LOOK AROUND"
	var font := Glass.RAJ_BOLD
	var wide := Glass.measure(font, words, 26) + 56.0
	var r := Rect2((size.x - wide) * 0.5, size.y * 0.62, wide, 54.0)
	Glass.plate(self, r, 12.0, Glass.PANEL, Glass.ORANGE)
	Glass.text(self, font, Vector2(r.position.x, r.position.y + 36.0), words, 26, Glass.PALE, HORIZONTAL_ALIGNMENT_CENTER, wide)
