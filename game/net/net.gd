extends Node
## Bridge client. Owner: director module. Stub: plays a fixture from --fixture=res://… or nothing.
## Public surface: every send_* below, and `mode`.

var mode := "none"   ## "bridge" | "fixture" | "none"
var _timeline: Array = []
var _clock := 0.0
var _next := 0

func start_fixture(path: String) -> void:
	mode = "fixture"
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_timeline = f.get("timeline", [])
	_clock = 0.0
	_next = 0
	_pump()

func _process(delta: float) -> void:
	if mode == "fixture":
		_clock += delta
		_pump()

func _pump() -> void:
	while _next < _timeline.size() and _timeline[_next]["t"] <= _clock:
		receive(_timeline[_next]["msg"])
		_next += 1

func receive(msg: Dictionary) -> void:
	match msg.get("type", ""):
		"hello":
			Store.hello = msg
			if msg.has("now"):
				Store.clock_offset = float(msg["now"]) - Time.get_unix_time_from_system() * 1000.0
			Bus.connected.emit(msg)
		"world": Store.apply_world(msg)
		"window": Store.apply_window(msg["window"])
		"agent": Store.apply_agent(msg["window"], msg.get("agent"))
		"screen":
			Store.screens[msg["window"]] = msg
			Bus.screen_updated.emit(msg["window"], msg)
		"mail": Bus.mail_received.emit(msg)
		"prompt":
			if msg.get("open", true): Store.prompts[msg["window"]] = msg
			else: Store.prompts.erase(msg["window"])
			Bus.prompt_changed.emit(msg["window"], msg)
		"command": Bus.command_finished.emit(msg.get("window", ""), int(msg.get("exit", 0)), msg.get("line", ""))
		"manager":
			Store.manager = msg
			Bus.manager_changed.emit(msg)
		"manager_says": Bus.manager_said.emit(msg)
		"look": Store.apply_look(msg["session"], msg.get("look", {}), msg.get("by", "default"))
		"guide_to": Bus.guide_requested.emit(msg.get("session", ""), msg.get("window", ""))

func next_id() -> String: return ""
func watch(_windows: Array) -> void: pass
func say(_window: String, _text: String) -> String: return next_id()
func voice_begin(_window: String) -> String: return next_id()
func voice_chunk(_pcm16k: PackedByteArray) -> void: pass
func voice_end(_req_id: String, _action: String) -> void: pass
func tts(_window: String, _text: String, _purpose: String, _voice := -1) -> String: return next_id()
func peek(_window: String) -> void: pass
func respond(_window: String, _action: String, _value := "", _risk_ack: Array = []) -> String: return next_id()
func read_answer(_window: String) -> String: return next_id()
func term(_window: String, _data: String) -> void: pass
func interrupt(_window: String) -> String: return next_id()
func look_set(_session: String, _look: Dictionary, _preview := false) -> String: return next_id()
func look_undo(_session: String) -> String: return next_id()
func name_set(_window: String, _display_name: String, _title: String, _pronouns: String, _locked: bool) -> String: return next_id()
func manager_set(_manager: Dictionary) -> String: return next_id()
