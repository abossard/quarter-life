extends Node
## What the UI tests share: a small world, a Net that only writes down what it is asked, and keys pressed as a person would.

const HARNESS := {"harness": "claude", "harness_label": "Claude Code", "model": "opus", "subagents": []}

class FakeNet extends RefCounted:
	var calls: Array = []        ## [method, arguments…]
	var named: Array = []        ## what each answer to a prompt said that it answers: [prompt_id, request_id]
	var _n := 0
	func _id(what: Array) -> String:
		_n += 1
		calls.append(what)
		return "r%d" % _n
	func say(window: String, text: String) -> String: return _id(["say", window, text])
	func voice_begin(window: String) -> String: return _id(["voice_begin", window])
	func voice_chunk(pcm: PackedByteArray) -> void: calls.append(["voice_chunk", pcm.size()])
	func voice_end(req: String, action: String) -> void: calls.append(["voice_end", req, action])
	func peek(window: String) -> void: calls.append(["peek", window])
	func respond(window: String, action: String, value: String, ack: Array, prompt: Dictionary) -> String:
		named.append([prompt.get("prompt_id", ""), prompt.get("request_id", "")])
		return _id(["respond", window, action, value, ack])
	func read_answer(window: String) -> String: return _id(["read_answer", window])
	func term(window: String, data: String) -> void: calls.append(["term", window, data])
	func interrupt(window: String) -> String: return _id(["interrupt", window])
	func name_set(window: String, display_name: String, title: String, pronouns: String, locked: bool) -> String: return _id(["name_set", window, display_name, title, pronouns, locked])
	func manager_set(patch: Dictionary) -> String: return _id(["manager_set", patch])
	func tts(window: String, text: String, purpose: String, voice := -1) -> String: return _id(["tts", window, text, purpose, voice])
	func watch(_windows: Array) -> void: pass
	func all(method: String) -> Array: return calls.filter(func(c: Array) -> bool: return c[0] == method)

## A microphone that works, or says why not.
class FakeRecorder extends "res://player/voice_recorder.gd":
	var why := ""
	var ear := ""                ## what a browser says of it
	func _ear_state() -> String: return ear
	func start() -> String:
		_share()
		if why == "":
			begin(48000.0)
		return why
	func speak(length: float, loudness := 0.4) -> void:
		var frames := PackedVector2Array()
		for i in int(48000.0 * length):
			frames.append(Vector2.ONE * sin(i * 0.05) * loudness)
		feed(frames)

## A keep of two rooms and a desk that stands where one can sit down.
class FakeLevel extends Level:
	var desks := {}
	func build() -> void: pass
	func station(id: String) -> Workstation: return desks.get(id)
	func directory() -> Array: return [{"title": "Payments", "sessions": ["s1"]}, {"title": "Attic", "sessions": ["s2"]}]
	func door_transform(id: String) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(20 if id == "s2" else 10, 0, 0))

var hud: Hud
var net: FakeNet
var player: Player
var level: FakeLevel
var recorder: FakeRecorder

const MANAGER := {"mode": "builtin", "name": "Odile Marchetti", "pronouns": "she/her", "avatar": "business_female_02", "state": "idle", "voice": -1,
	"choices": [{"id": "gemini", "label": "Gemini CLI", "installed": true, "signed_in": "no"}, {"id": "claude", "label": "Claude Code", "installed": true, "signed_in": "yes"}, {"id": "codex", "label": "Codex", "installed": false, "signed_in": "unknown"}],
	"settings": {"model": "", "effort": "", "personality": "calm", "language": "en", "speaks_up": "important", "instructions": "", "may_restyle": true}}

## A pane is closed, as Store tells it. When the pane is still in Store, it only moved to another room.
func closes(window: String) -> void:
	var session: String = Store.window(window).get("session", "")
	Store.windows.erase(window)
	Store.prompts.erase(window)
	Bus.window_removed.emit(window, session)

func set_up() -> void:
	Settings.auto_send_voice = true
	Store.manager = MANAGER.duplicate(true)
	Store.hello = {"voice": {"stt": true, "tts": true}}
	Store.apply_world({"sessions": [
		{"id": "s1", "name": "api", "label": "Api", "windows": [_window("ada", "s1", "working"), _window("bob", "s1", "idle")]},
		{"id": "s2", "name": "dots", "label": "Dots", "windows": [_window("cleo", "s2", "needs_input")]}]})
	net = FakeNet.new()
	recorder = FakeRecorder.new()
	level = FakeLevel.new()
	add_child(level)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	level.add_child(ground)
	player = Player.new()
	add_child(player)
	hud = Hud.new()
	hud.net = net
	hud.talk.recorder.free()
	hud.talk.recorder = recorder
	hud.player = player
	hud.level = level
	add_child(hud)

func tear_down() -> void:
	hud.free()
	player.free()
	Store.manager = {"mode": "off"}
	Store.prompts.clear()
	level.free()
	Store.apply_world({"sessions": []})
	Store.hello = {}

func _window(id: String, session: String, state: String) -> Dictionary:
	var agent := HARNESS.duplicate()
	agent.merge({"name": id, "state": state, "state_since": 0})
	return {"id": id, "session": session, "title": id, "kind": "agent", "cols": 80, "rows": 24, "agent": agent}

func look_at_window(id: String) -> void:
	Bus.focus_changed.emit({"kind": "character", "window": id, "node": null, "title": id, "actions": []})

## Presses or releases a key. unicode follows from the key and shift.
func key(code: Key, down := true, shift := false, echo := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.shift_pressed = shift
	e.pressed = down
	e.echo = echo
	if down and code < KEY_SPECIAL:
		e.unicode = code if shift or code < KEY_A or code > KEY_Z else code + 32
	get_viewport().push_input(e, true)

func tap(code: Key, shift := false) -> void:
	key(code, true, shift)
	key(code, false, shift)

func type_words(s: String) -> void:
	for c in s.to_upper():
		tap(c.unicode_at(0) as Key)

## Lets time pass for one part of the UI, without waiting for it.
func pass_time(of: Node, seconds: float) -> void:
	for i in ceili(seconds / 0.05):
		of._process(0.05)
