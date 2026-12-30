extends Node
## Settings and input actions. Saved in user://settings.cfg. Actions are registered in code so that project.godot stays small.
##
## Keys are kept by their place on the keyboard, because walking is about the shape of the hand. Actions that stand for a
## word (LETTERS) begin on the key that carries their letter in the person's own layout. What is shown is always what is
## printed on the key: key_name(action). A mouse button is a code below zero.

signal changed(key: String)          ## also "keys", when a key was given to another action

const PATH := "user://settings.cfg"
const VERSION := 2         ## of the file; 1 had none
const KEYS := {
	"move_forward": [KEY_W], "move_back": [KEY_S], "move_left": [KEY_A], "move_right": [KEY_D],
	"look_left": [KEY_LEFT], "look_right": [KEY_RIGHT], "look_up": [KEY_UP], "look_down": [KEY_DOWN],
	"jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "use": [KEY_E],
	"talk": [KEY_V], "type": [KEY_T], "listen": [KEY_L], "interrupt": [KEY_X], "approve": [KEY_Y], "approve_always": [KEY_P], "deny": [KEY_N],
	"rename": [KEY_R], "call_manager": [KEY_G], "build_mode": [KEY_B], "undo": [KEY_Z],
	"flashlight": [KEY_F], "directory": [KEY_TAB], "crowbar": [KEY_1], "swing": [-MOUSE_BUTTON_LEFT, KEY_Q],
	"menu": [KEY_ESCAPE], "leave_terminal": [KEY_F12],
}
const LETTERS: Array[String] = ["approve", "approve_always", "deny", "undo", "type", "listen", "rename"]
## Actions that last for as long as their key is down, unless the person prefers to press once.
const HELD: Array[String] = ["talk", "call_manager", "sprint", "crouch", "interrupt"]
## Actions whose key counts only together with Command on a Mac, and with Control elsewhere.
const CHORDS: Array[String] = ["undo"]
## Always there, so that nobody can lock themselves out of the menu that changes keys.
const FIXED: Array[String] = ["menu"]

var quality := 1          ## 0 low, 1 medium, 2 high
var auto_quality := true  ## Pace chooses the quality by the time that pictures take
var mouse_sensitivity := 0.0022
var look_speed := 1.9     ## radians a second with the keys that look
var fov := 78.0
var volume_master := 0.9
var volume_voice := 1.0
var volume_music := 0.35
var volume_ambience := 0.7
var subtitles := true
var voices := true
var announcer := true
var auto_send_voice := true
var mic_device := "Default"
var head_bob := true
var hands_free := false   ## the manager listens without a key
var aging := true
var sleep_after := 180.0  ## seconds of idling before someone falls asleep
var text_scale := 1.0     ## 0.8 to 2
var hold_keys := true     ## false: press once to start, once more to stop
var press_once: Array = []   ## the same for single actions of HELD, while hold_keys is true
var calm := false         ## no flashing, bob or shake
var welcomed := false     ## the manager has shown the person around
var consent_asked := false   ## the manager has asked whom to hire

const SAVED: Array[String] = ["quality", "auto_quality", "mouse_sensitivity", "look_speed", "fov", "volume_master", "volume_voice", "volume_music", "volume_ambience", "subtitles", "voices", "announcer", "auto_send_voice", "mic_device", "head_bob",
	"hands_free", "aging", "sleep_after", "text_scale", "hold_keys", "press_once", "calm", "welcomed", "consent_asked"]

## (physical key) -> the key that the person's layout prints there. A test puts its own here.
var layout: Callable = _printed
var mac := OS.get_name() == "macOS" or OS.has_feature("web_macos")
var web := OS.has_feature("web")

var _keys := {}           ## action -> [code…]; the first is the one that is shown

func _init() -> void:
	var file := ConfigFile.new()
	var known := file.load(PATH) == OK
	if known:
		for key in SAVED:
			set(key, file.get_value("game", key, get(key)))
		if int(file.get_value("game", "version", 1)) < 2 and not web:
			auto_quality = quality == 1       # nobody chose the "no" that stands there: the menu did not offer it
	_keys = default_keys()
	if known and file.has_section("keys"):
		for action: String in KEYS:
			var codes: Variant = file.get_value("keys", action, _keys[action])
			if codes is Array and not action in FIXED:
				_keys[action] = codes.filter(func(c: Variant) -> bool: return c is int)
		_yield_keys()
	_register()

## An action that is newer than the file must not take a key that the person gave to something else.
func _yield_keys() -> void:
	var usual := default_keys()
	for action: String in _keys:
		if _keys[action] == usual[action]:
			_keys[action] = _keys[action].filter(func(code: int) -> bool:
				return not _keys.keys().any(func(other: String) -> bool: return other != action and _keys[other] != usual[other] and code in _keys[other]))

func put(key: String, value: Variant) -> void:
	set(key, value)
	_save()
	changed.emit(key)

func _save() -> void:
	var file := ConfigFile.new()
	file.set_value("game", "version", VERSION)
	for k in SAVED:
		file.set_value("game", k, get(k))
	var usual := default_keys()
	for action: String in _keys:
		if _keys[action] != usual[action]:
			file.set_value("keys", action, _keys[action])
	file.save(PATH)

# --- keys ---------------------------------------------------------------------------------------------------------------

## What every action has before the person changes it, in this layout and on this machine.
func default_keys() -> Dictionary:
	var out := {}
	var taken := {}
	for action: String in KEYS:
		out[action] = KEYS[action].duplicate()
		if not action in LETTERS:
			for code: int in KEYS[action]:
				taken[code] = true
	if mac or web:
		# Control with an arrow changes the desktop on a Mac, and Control with W closes the page in a browser.
		out["crouch"] = [KEY_C]
	for action in LETTERS:
		var place := _place_of_letter(KEYS[action][0])
		if place != KEY_NONE and not taken.has(place):
			out[action] = [place]
			taken[place] = true
	return out

## Where there is no display there is no keyboard either.
static func _printed(code: int) -> int:
	if OS.has_feature("web"):
		return int(page_keys(_page_argument()).get(code, code))
	return code if DisplayServer.get_name() == "headless" else int(DisplayServer.keyboard_get_label_from_physical(code))

static func _page_argument() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--keys="):
			return a.trim_prefix("--keys=")
	return ""

const PLACES := {"Minus": KEY_MINUS, "Equal": KEY_EQUAL, "BracketLeft": KEY_BRACKETLEFT, "BracketRight": KEY_BRACKETRIGHT, "Backslash": KEY_BACKSLASH,
	"Semicolon": KEY_SEMICOLON, "Quote": KEY_APOSTROPHE, "Backquote": KEY_QUOTELEFT, "Comma": KEY_COMMA, "Period": KEY_PERIOD, "Slash": KEY_SLASH}

## A browser cannot be asked by the engine what its keys print. The page tells it once, as "KeyY=z KeyZ=y …".
static func page_keys(text: String) -> Dictionary:
	var out := {}
	for pair in text.split(" ", false):
		var place := pair.get_slice("=", 0)
		var print := pair.substr(place.length() + 1).to_upper()
		if print.length() != 1:
			continue
		if PLACES.has(place):
			out[PLACES[place]] = print.unicode_at(0)
		elif place.length() == 4 and place.begins_with("Key") and place[3] >= "A" and place[3] <= "Z":
			out[place.unicode_at(3)] = print.unicode_at(0)
	return out

## Where the layout prints this letter, or none.
func _place_of_letter(letter: int) -> int:
	if int(layout.call(letter)) == letter:
		return letter
	for place in range(KEY_A, KEY_Z + 1):
		if int(layout.call(place)) == letter:
			return place
	return KEY_NONE

func keys_of(action: String) -> Array:
	return _keys.get(action, [])

## Gives an action a key in place of its key number `slot`, or adds it. Whoever had the key loses it: their name comes back,
## or "". An action that has no key left can still be given one.
func bind(action: String, slot: int, code: int) -> String:
	if action in FIXED or code in keys_of("menu"):
		return "menu"
	var loser := ""
	for other: String in _keys:
		if other != action and code in _keys[other]:
			(_keys[other] as Array).erase(code)
			loser = other
	var mine: Array = _keys[action]
	mine.erase(code)
	if slot < mine.size():
		mine[slot] = code
	else:
		mine.append(code)
	_register()
	_save()
	changed.emit("keys")
	return loser

func reset_keys() -> void:
	_keys = default_keys()
	_register()
	_save()
	changed.emit("keys")

func _register() -> void:
	for action: String in _keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		for code: int in _keys[action]:
			InputMap.action_add_event(action, _event_of(code))

static func _event_of(code: int) -> InputEvent:
	if code < 0:
		var click := InputEventMouseButton.new()
		click.button_index = -code as MouseButton
		return click
	var key := InputEventKey.new()
	key.physical_keycode = code as Key
	return key

## The code of a pressed key or mouse button, or 0.
static func code_of(e: InputEvent) -> int:
	if e is InputEventKey:
		var k := e as InputEventKey
		return k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
	if e is InputEventMouseButton:
		return -(e as InputEventMouseButton).button_index
	return 0

## What is printed on the first key of an action, in capitals. "?" when it has none.
func key_name(action: String, slot := 0) -> String:
	var codes := keys_of(action)
	return key_label(codes[slot], action) if slot < codes.size() else "?"

## The same for any key; with the action that it is for, when that is one of CHORDS.
func key_label(code: int, action := "") -> String:
	if action in CHORDS:
		return ("CMD+" if mac else "CTRL+") + key_label(code)
	if code < 0:
		return {MOUSE_BUTTON_LEFT: "CLICK", MOUSE_BUTTON_RIGHT: "RIGHT CLICK", MOUSE_BUTTON_MIDDLE: "WHEEL CLICK", MOUSE_BUTTON_WHEEL_UP: "WHEEL UP", MOUSE_BUTTON_WHEEL_DOWN: "WHEEL DOWN"}.get(-code, "MOUSE %d" % -code)
	match code:
		KEY_ESCAPE: return "ESC"
		KEY_CTRL: return "CTRL"
		KEY_SHIFT: return "SHIFT"
		KEY_SPACE: return "SPACE"
		KEY_TAB: return "TAB"
		KEY_META: return "CMD" if mac else "SUPER"
		KEY_ALT: return "OPTION" if mac else "ALT"
		KEY_ENTER: return "RETURN" if mac else "ENTER"
		KEY_BACKSPACE: return "DELETE" if mac else "BACKSPACE"
	var printed := int(layout.call(code))
	var text := OS.get_keycode_string((printed if printed != KEY_NONE else code) as Key).to_upper()
	return text if text != "" else "?"

## The same inside a sentence: "Shift", "Tab", but "F12" and "V".
func key_word(action: String) -> String:
	var name := key_name(action)
	return name.capitalize() if name.length() > 3 or name in ["TAB", "ESC"] else name

## True for a key that must stay down; false when one press starts and the next one ends it.
func holds(action: String) -> bool:
	return hold_keys and not action in press_once
