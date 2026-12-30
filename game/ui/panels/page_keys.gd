extends "res://ui/panels/form.gd"
## Every key can be given to something else. Press a button here, then the key. What is shown is what is printed on the
## keys of the person's own layout.

const GROUPS := [
	["MOVE", [["move_forward", "Walk forward"], ["move_back", "Walk back"], ["move_left", "Step left"], ["move_right", "Step right"], ["sprint", "Run"], ["jump", "Jump"], ["crouch", "Crouch"]]],
	["LOOK WITHOUT A MOUSE", [["look_left", "Look left"], ["look_right", "Look right"], ["look_up", "Look up"], ["look_down", "Look down"]]],
	["PEOPLE", [["talk", "Speak"], ["call_manager", "Call the office"], ["type", "Type instead"], ["listen", "Hear the last answer"], ["approve", "Approve"], ["approve_always", "Always allow"], ["deny", "Deny"], ["interrupt", "Interrupt"], ["rename", "Give a name"]]],
	["THE KEEP", [["use", "Sit down, use"], ["directory", "Directory"], ["build_mode", "Build mode"], ["undo", "Take a change back"], ["flashlight", "Flashlight"], ["crowbar", "Crowbar"], ["swing", "Swing it"], ["leave_terminal", "Leave a terminal"], ["menu", "Menu"]]],
]

var _waiting := []            ## [action, slot, button] while a key is awaited
var _said: Label

func fill(a: VBoxContainer, b: VBoxContainer) -> void:
	_said = note("Press a button, then the key that it should have. %s leaves it as it is." % Settings.key_label(KEY_ESCAPE).capitalize(), Glass.PALE)
	for i in GROUPS.size():
		var to: VBoxContainer = a if i < 2 else b
		if i == 3:
			to = a if not narrow else b
		to.call("head", GROUPS[i][0])
		for l: Array in GROUPS[i][1]:
			_line(to, l[0], l[1])

func reset_button() -> Button:
	return button("ALL KEYS AS THEY WERE", func() -> void:
		Settings.reset_keys()
		_label_all()
		_said.text = "Every key is where it was at the beginning.")

func _line(to: VBoxContainer, action: String, text: String) -> void:
	var r: HBoxContainer = to.call("row", text)
	for slot in 2:
		var b := button("")
		b.custom_minimum_size.x = 84
		b.set_meta("key", [action, slot])
		b.disabled = action in Settings.FIXED
		b.pressed.connect(_wait_for.bind(action, slot, b))
		r.add_child(b)
		controls["%s%d" % [action, slot]] = b
		_label(b)
		if action in Settings.FIXED:
			break

func _label(b: Button) -> void:
	var key: Array = b.get_meta("key")
	var n := Settings.keys_of(key[0]).size()
	b.text = Settings.key_name(key[0], key[1]) if key[1] < n else ("NONE" if key[1] == 0 else "+")

func _label_all() -> void:
	for b: Button in controls.values():
		_label(b)

func is_waiting() -> bool:
	return not _waiting.is_empty()

func _wait_for(action: String, slot: int, b: Button) -> void:
	_stop_waiting()
	_waiting = [action, slot, b]
	b.text = "PRESS…"
	_said.text = "Now press the key, or a button of the mouse."
	Sfx.play("ui_select")

func _stop_waiting() -> void:
	if is_waiting():
		var b: Button = _waiting[2]
		_waiting = []
		_label(b)

## Before the button itself, or the menu, sees the key.
func _input(e: InputEvent) -> void:
	if not is_waiting() or not is_visible_in_tree() or not e.is_pressed() or e.is_echo() or not (e is InputEventKey or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	var code := Settings.code_of(e)
	var action: String = _waiting[0]
	var slot: int = _waiting[1]
	if code == KEY_ESCAPE:
		_stop_waiting()
		_said.text = "It stays as it is."
		return
	if code == 0 or action in Settings.CHORDS and code in [KEY_CTRL, KEY_META]:
		return       # Control or Command goes down first and is there in any case. The key comes after it.
	var loser := Settings.bind(action, slot, code)
	_stop_waiting()
	_label_all()
	if loser == "menu":
		_said.text = "That key always opens the menu."
		Sfx.play("ui_deny")
	elif loser != "":
		_said.text = "%s now belongs to “%s”. “%s” lost it%s." % [Settings.key_label(code, action), words_for(action), words_for(loser), "" if not Settings.keys_of(loser).is_empty() else " and has no key now"]
		Sfx.play("ui_send")
	else:
		_said.text = "%s it is, for “%s”." % [Settings.key_label(code, action), words_for(action)]
		Sfx.play("ui_send")

static func words_for(action: String) -> String:
	for g: Array in GROUPS:
		for l: Array in g[1]:
			if l[0] == action:
				return l[1]
	return action
