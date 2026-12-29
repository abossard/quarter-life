extends "res://station/dev/stage.gd"
## One desk and all that TUIOS can put on it, changed live. --style=castle or lab; --id= another seed.

const Samples := preload("res://station/dev/samples.gd")

var desk := Workstation.new()
var _id := "w-things"
var _window := {}
var _session := {}

func build() -> void:
	room(0.0, 5.0)
	lamp(Vector3(-1.9, 2.9, 1.4), Palette.TORCH, 2.0)
	lamp(Vector3(2.3, 3.0, 1.2), Palette.MOON, 2.2)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--style="): desk.style_hint = a.trim_prefix("--style=")
		if a.begins_with("--id="): _id = a.trim_prefix("--id=")
	_window = Samples.window(_id)
	_window["session"] = "s-things"
	_send()
	add_child(desk)
	desk.setup(Store.window(_id), Palette.ORANGE)
	desk.screen.show_screen(Samples.dense())
	await frames(50)

func _send(changed := {}, agent := {}, session := {}) -> void:
	_window = _window.duplicate(true)
	_window.merge(changed, true)
	if _window["agent"] is Dictionary:
		(_window["agent"] as Dictionary).merge(agent, true)
	_session = {"id": "s-things", "name": "castle-api", "accent": "#FF8A1E", "workspaces": [{"n": 1, "name": "build"}]}.merged(_session, true).merged(session, true)
	_session["windows"] = [_window]
	Store.apply_world({"type": "world", "sessions": [_session]})

func _everything() -> void:
	var w: Dictionary = Samples.everything(_window)
	_send(w, w["agent"], {"ports": [{"port": 3000, "window": _id, "program": "vite"}, {"port": 5432, "window": _id, "program": "postgres"}]})
	await frames(90)

func shots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var front := {"from": Vector3(0.55, 1.68, 1.55), "look": Vector3(0.02, 1.06, -0.45), "fov": 62.0, "wait": 4}
	var add := func(name: String, from: Vector3, look: Vector3, fov := 45.0, what := Callable()) -> void:
		var s := {"name": name, "from": from, "look": look, "fov": fov, "wait": 4}
		if what.is_valid(): s["do"] = what
		out.append(s)
	out.append(front.merged({"name": "quiet"}))
	out.append(front.merged({"name": "everything", "do": _everything}))
	add.call("left", Vector3(-0.35, 1.42, 0.45), Vector3(-0.60, 0.86, -0.32))
	add.call("right", Vector3(0.40, 1.42, 0.55), Vector3(0.56, 0.90, -0.32))
	add.call("candle", Vector3(-0.32, 1.10, 0.22), Vector3(-0.46, 0.89, -0.235), 38.0)
	add.call("rope", Vector3(0.05, 1.12, 0.50), Vector3(0.0, 0.86, -0.05), 40.0)
	add.call("register", Vector3(0.45, 1.16, 0.32), Vector3(0.45, 0.88, -0.11), 40.0)
	add.call("recorder", Vector3(0.42, 1.20, 0.05), Vector3(0.53, 0.93, -0.64), 40.0)
	add.call("tubes", Vector3(0.45, 1.38, -0.15), Vector3(0.54, 1.10, -0.90), 40.0)
	add.call("rack", Vector3(-0.52, 1.18, -0.08), Vector3(-0.505, 0.84, -0.56), 38.0)
	add.call("plate", Vector3(0.0, 1.55, 0.35), Vector3(0.0, 1.45, -0.40), 45.0)
	add.call("mail", Vector3(0.50, 1.12, 0.22), Vector3(0.62, 0.84, -0.12), 42.0)
	add.call("tray", Vector3(-0.68, 1.22, 0.16), Vector3(-0.72, 0.80, -0.27), 42.0)
	add.call("beacon", Vector3(0.75, 1.75, 0.35), Vector3(0.90, 1.85, -0.92), 45.0)
	out.append(front.merged({"name": "asleep", "do": func() -> void:
		_send({"hold": {}, "recording": false, "command": {}, "checkpoints": 2}, {"state": "idle", "state_since": Store.now_ms() - 4.0e5, "queued": 0, "unread": 0}, {"ports": []})
		await frames(220)}))
	out.append(front.merged({"name": "stub", "do": func() -> void:
		_send({}, {"state": "needs_input", "state_since": Store.now_ms(), "context_percent": 96})
		await frames(130)}))
	add.call("stub_near", Vector3(-0.32, 1.10, 0.22), Vector3(-0.46, 0.86, -0.235), 38.0)
	out.append(front.merged({"name": "calm", "do": func() -> void:
		Settings.calm = true
		Settings.changed.emit("calm")
		_send({}, {"state": "errored"})
		await frames(40)}))
	return out
