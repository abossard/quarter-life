extends Node
## Settings and input actions. Saved in user://settings.cfg. Actions are registered in code so that project.godot stays small.

signal changed(key: String)

const PATH := "user://settings.cfg"
const KEYS := {
	"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN], "move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "use": [KEY_E],
	"talk": [KEY_V], "type": [KEY_T], "listen": [KEY_L], "interrupt": [KEY_X], "approve": [KEY_Y], "deny": [KEY_N],
	"flashlight": [KEY_F], "directory": [KEY_TAB], "crowbar": [KEY_1], "menu": [KEY_ESCAPE],
}

var quality := 1          ## 0 low, 1 medium, 2 high
var mouse_sensitivity := 0.0022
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

const SAVED: Array[String] = ["quality", "mouse_sensitivity", "fov", "volume_master", "volume_voice", "volume_music", "volume_ambience", "subtitles", "voices", "announcer", "auto_send_voice", "mic_device", "head_bob"]

func _init() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: int in KEYS[action]:
			var e := InputEventKey.new()
			e.physical_keycode = key as Key
			InputMap.action_add_event(action, e)
	InputMap.add_action("swing")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("swing", click)
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		for key in SAVED:
			set(key, file.get_value("game", key, get(key)))

func put(key: String, value: Variant) -> void:
	set(key, value)
	var file := ConfigFile.new()
	for k in SAVED:
		file.set_value("game", k, get(k))
	file.save(PATH)
	changed.emit(key)
