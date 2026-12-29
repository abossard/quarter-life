extends RefCounted
## Names of keys as they are printed on the person's own keyboard.

## Bindings are for places on the keyboard; what is printed there depends on the layout.
static func label(place: Key) -> String:
	match place:
		KEY_ESCAPE: return "ESC"
		KEY_ENTER: return "ENTER"
		KEY_CTRL: return "CTRL"
		KEY_SHIFT: return "SHIFT"
		KEY_SPACE: return "SPACE"
		KEY_TAB: return "TAB"
		KEY_DELETE: return "DEL"
		KEY_BACKSPACE: return "BACK"
	var there := DisplayServer.keyboard_get_label_from_physical(place) if DisplayServer.get_name() != "headless" else place
	return OS.get_keycode_string(there if there != KEY_NONE else place).to_upper()

static func of_action(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return label((e as InputEventKey).physical_keycode)
	return "?"

static func undo() -> String:
	return "CMD+Z" if Settings.mac else "CTRL+Z"

## Undo goes by the letter and not by the place: Z is somewhere else on a Swiss keyboard. Another key can be bound to it.
static func is_undo(k: InputEventKey) -> bool:
	if not k.pressed or not k.is_command_or_control_pressed():
		return false
	if k.keycode == KEY_Z:
		return true
	for e in InputMap.action_get_events(&"undo"):
		if e is InputEventKey and (e as InputEventKey).physical_keycode != KEY_Z and (e as InputEventKey).physical_keycode == k.physical_keycode:
			return true
	return false
