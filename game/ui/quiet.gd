extends Node
## Hands that are typing do not stop at once when a panel closes under them. For a while after that the keys are no commands,
## until nobody has pressed one for a moment. The last child of the HUD, so that it hears of a key before everybody else.

const PAUSE := 1.0            ## seconds without a key
const MOVES: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "look_left", "look_right", "look_up", "look_down", "jump", "sprint", "crouch"]

var _left := 0.0
var _writing := false         ## words were being typed, so that a W is a letter and no step
var _told := false
var _age := INF               ## since the last key
var _in_box := false          ## and that was a letter in a box

## writing: somebody may be in the middle of a sentence. Otherwise it was a single key that closed the panel, and who walks on
## may do so, until another letter says that it is a sentence after all.
func begin(writing: bool) -> void:
	_writing = writing or (_writing and is_on())
	_left = PAUSE
	_told = false

func is_on() -> bool:
	return _left > 0.0

## Whether a W is a letter now, and no step.
func takes_steps() -> bool:
	return is_on() and _writing

## Whether a letter went into a box just now. ENTER and ESC end a sentence.
func is_writing() -> bool:
	return _in_box and _age < PAUSE

func _process(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	_age += delta

func _input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META] and not (is_on() and _writing):
		return
	var box := get_viewport().gui_get_focus_owner()
	_age = 0.0
	_in_box = (box is LineEdit or box is TextEdit) and not k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_TAB]
	if not is_on() or box is LineEdit or box is TextEdit:
		return
	if not _writing and MOVES.any(func(action: String) -> bool: return e.is_action(action)):
		return
	get_viewport().set_input_as_handled()
	if k.echo:
		return   # it was down before
	_left = PAUSE
	_writing = true
	if not _told:
		_told = true
		Bus.toast.emit("The panel closed while you were at the keys. They do nothing until you pause.", "info")
