extends Node3D
## A small dark room with a few people from the fixture, to look at every screen of the UI in front of real things.
## tools/shot.sh res://ui/dev/stage.gd OUT [--only=focus,prompt] [--fine=1] [--recorded=1: as in the demo of the browser]

const FIXTURE := "res://dev/fixtures/keep.json"
const DESKS := {"w-builder": Vector3(-2.6, 0, -3.4), "w-deploy": Vector3(0.6, 0, -5.4), "w-reviewer": Vector3(3.9, 0, -4.2), "w-tests": Vector3(-5.0, 0, -7.2)}

class StageLevel extends Level:
	var desks := {}
	func build() -> void: pass
	func station(window_id: String) -> Workstation: return desks.get(window_id)
	func directory() -> Array:
		return [{"title": "Payments", "sessions": ["s-api", "s-front", "s-docs"]}, {"title": "Platform", "sessions": ["s-infra", "s-research"]}, {"title": "The attic", "sessions": ["s-dot"]}]
	func door_transform(_id: String) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, 0, 4))

var player := Player.new()
var hud := Hud.new()
var level := StageLevel.new()
var people := {}
var _frames := 0

func _ready() -> void:
	Settings.put("text_scale", float(Net.user_arg("text")) if Net.user_arg("text") != "" else 1.0)
	Settings.quality = 1 if "--fine=1" in OS.get_cmdline_user_args() else 0
	Settings.auto_send_voice = true
	add_child(level)
	_build_room()
	Net.start_fixture(FIXTURE)
	if Net.user_arg("recorded") == "":
		Store.hello.merge({"recorded": false, "voice": {"tts": true, "stt": true}}, true)     # as with a bridge
	for w: String in DESKS:
		_desk(w, DESKS[w])
	add_child(player)
	player.place(Transform3D(Basis.IDENTITY, Vector3(-1.0, 0, 0.4)))
	hud.player = player
	hud.level = level
	add_child(hud)
	Bus.floor_changed.emit(0, "Payments")
	Bus.room_entered.emit("s-api")

func ready_for_shot() -> bool:
	_frames += 1
	return _frames > 4

func _build_room() -> void:
	var we := WorldEnvironment.new()
	we.environment = Moods.make()
	add_child(we)
	_slab(Vector3(0, -0.1, -4), Vector3(16, 0.2, 18), Mats.get_mat("monastery_stone_floor", 2.5))
	_slab(Vector3(0, 2.6, -11.6), Vector3(16, 5.4, 0.4), Mats.get_mat("castle_brick_01", 2.4))
	_slab(Vector3(-7.6, 2.6, -4), Vector3(0.4, 5.4, 18), Mats.get_mat("castle_brick_01", 2.4))
	_slab(Vector3(7.6, 2.6, -4), Vector3(0.4, 5.4, 18), Mats.get_mat("castle_brick_01", 2.4))
	_slab(Vector3(0, 5.3, -4), Vector3(16, 0.3, 18), Mats.get_mat("dark_wooden_planks", 1.6))
	_lamp(Vector3(-2.4, 2.5, -3.6), Palette.TORCH, 3.2, 6.0, true)
	_lamp(Vector3(1.0, 2.3, -5.4), Color("#FFC27A"), 2.6, 5.0, false)
	_lamp(Vector3(5.0, 3.2, -8.5), Palette.MOON, 3.0, 9.0, false)
	_lamp(Vector3(-6.0, 2.6, -9.6), Color("#4FC3F7"), 2.4, 6.0, false)
	for p: Array in [["wooden_bookshelf_worn", Vector3(4.4, 0, -11.0), 0.0], ["vintage_grandfather_clock_01", Vector3(6.4, 0, -10.9), 0.0], ["barrel_01", Vector3(-6.4, 0, -4.2), 0.3], ["barrel_03", Vector3(-6.6, 0, -3.3), 1.2], ["metal_tool_chest", Vector3(6.3, 0, -6.2), -1.3], ["concrete_cat_statue", Vector3(4.4, 1.9, -11.0), 0.0], ["standing_chalkboard_01", Vector3(1.4, 0, -10.2), 0.1]]:
		var n := Props.make(p[0], "box", true)
		add_child(n)
		n.position = p[1]
		n.rotation.y = p[2]

func _slab(at: Vector3, size: Vector3, m: Material) -> void:
	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = m
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	shape.shape = b
	body.add_child(shape)
	body.add_child(mi)
	body.position = at
	add_child(body)

func _lamp(at: Vector3, color: Color, energy: float, reach: float, shadow: bool) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.shadow_enabled = shadow
	add_child(l)

func _desk(window: String, at: Vector3) -> void:
	var w := Store.window(window)
	var ws := Workstation.new()
	add_child(ws)
	ws.position = at
	ws.setup(w, Color("#4FC3F7"))
	level.desks[window] = ws
	if ws.find_children("*", "MeshInstance3D", true, false).is_empty():
		_stand_in_desk(ws, window)
	if not w.get("agent") is Dictionary:
		return
	var c := CharacterFactory.create(w)
	add_child(c)
	c.assign(ws)
	people[window] = c
	if c.find_children("*", "MeshInstance3D", true, false).is_empty():
		var statue := Props.make("gothic_statue", "", true)
		c.add_child(statue)
		c.global_transform = Transform3D(Basis(Vector3.UP, 0.3), ws.to_global(Vector3(1.5, 0, 0.3)))
		c.collision_layer = 4
		var shape := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.8
		shape.shape = cap
		shape.position.y = 0.9
		c.add_child(shape)

## Only while the station module is a stub.
func _stand_in_desk(ws: Workstation, window: String) -> void:
	var desk := Props.make("metal_office_desk", "box", true)
	ws.add_child(desk)
	desk.position = Vector3(0, 0, -0.47)
	var tv := Props.make("television_02", "", true)
	ws.add_child(tv)
	tv.position = Vector3(-0.1, 0.79, -0.55)
	var view := SubViewport.new()
	view.size = Vector2i(900, 560)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var dark := ColorRect.new()
	dark.color = Color("#07120C")
	dark.size = view.size
	view.add_child(dark)
	var text := Label.new()
	text.add_theme_font_override("font", Hud.Glass.MONO)
	text.add_theme_font_size_override("font_size", 17)
	text.add_theme_color_override("font_color", Color("#9BE8B0"))
	text.position = Vector2(16, 14)
	var strip := RegEx.create_from_string("\u001b\\[[0-9;]*m")
	Bus.screen_updated.connect(func(w: String, s: Dictionary) -> void:
		if w == window:
			text.text = strip.sub(str(s["content"]), "", true))
	view.add_child(text)
	ws.add_child(view)
	var quad := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.62, 0.39)
	quad.mesh = q
	var m := StandardMaterial3D.new()
	m.emission_enabled = true
	m.albedo_color = Color.BLACK
	m.emission_texture = view.get_texture()
	m.emission_energy_multiplier = Mats.energy(1.4)
	quad.material_override = m
	ws.screen.add_child(quad)
	ws.screen.position = Vector3(-0.1, 1.12, -0.1)

# --- pictures ---------------------------------------------------------------------------------------------------------

func _look_at_person(window: String, distance := 2.6) -> void:
	var c: Character = people[window]
	var head := c.head_position()
	player.place(Transform3D(Basis.IDENTITY, Vector3(head.x - 0.5, 0, head.z + distance)))
	player.look_toward(head + Vector3(0.05, -0.1, 0))

func _reset() -> void:
	for p in [hud.talk, hud.radio, hud.prompt, hud.terminal, hud.directory, hud.menu, hud.answer, hud.rename, hud.hire, hud.welcome]:
		if p.has_method("cancel"):
			p.cancel()
		else:
			p.close()
	hud._enter("play")
	hud._leave("play")
	player.view_back(0.01)
	player.set_flashlight(false)
	player.crowbar.drawn = false
	hud.entrance._age = 99.0
	hud.subtitles._lines.clear()
	hud.subtitles.queue_redraw()
	Store.sessions["s-api"]["windows"][0].erase("hold")

func _say_state(window: String, changes: Dictionary) -> void:
	var a := Store.agent(window).duplicate()
	a.merge(changes, true)
	Net.receive({"type": "agent", "window": window, "agent": a})

func _fixture(type: String, window := "") -> Dictionary:
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	for e: Dictionary in f["timeline"]:
		if e["msg"]["type"] == type and (window == "" or e["msg"].get("window", "") == window):
			return e["msg"]
	return {}

func _now(ago: float) -> float:
	return (Time.get_unix_time_from_system() - ago) * 1000.0

func _voice(n: int) -> void:
	hud.talk.recorder.begin(48000.0)
	var t := 0
	for i in n:
		var buf := PackedVector2Array()
		for k in 480:
			var env := absf(sin(t * 0.00011)) * (0.4 + 0.6 * absf(sin(t * 0.0007))) * (0.25 + 0.75 * randf())
			var s := sin(t * 0.06) * env * 0.5
			buf.append(Vector2(s, s))
			t += 1
		hud.talk.recorder.feed(buf)

## Stops the swing in the picture after the next frame.
func _swing(kind: int, at: float) -> void:
	_reset()
	player.place(Transform3D(Basis(Vector3.UP, 0.5), Vector3(-3.4, 0, -1.0)))
	var bar := player.crowbar
	bar.drawn = true
	bar._raise = 1.0
	bar._kind = kind
	bar._recover = 0.0
	bar._time = at * bar.SWING - get_process_delta_time()

## The worst place for orange on glass: pale stone in full light, far from the room.
func _pale_wall() -> void:
	var m := (Mats.get_mat("castle_brick_01", 2.4) as BaseMaterial3D).duplicate() as BaseMaterial3D
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(2.6, 2.5, 2.3)
	_slab(Vector3(0, 2.6, 26.0), Vector3(16, 9.0, 0.4), m)
	_slab(Vector3(0, -0.1, 29.0), Vector3(16, 0.2, 8.0), m)

## Lets panels and people come to rest without drawing it. A frame takes seconds on a machine without a graphics card.
func _settle(scene: Callable, frames: int) -> void:
	scene.call()
	RenderingServer.render_loop_enabled = false
	for i in frames:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true

## Holds the line to the manager open, with a voice on it.
func _call_manager() -> void:
	_reset()
	Store.manager = {"mode": "builtin", "name": "Odile Marchetti", "pronouns": "she/her", "avatar": "business_female_02", "state": "idle"}
	player.place(Transform3D(Basis(Vector3.UP, 0.12), Vector3(-0.6, 0, 2.6)))
	hud.radio._open_line()
	hud.radio._set_state("opening")
	hud.radio._set_state("recording")
	hud.radio.recorder.begin(48000.0)

func _talk_on() -> void:
	_call_manager()
	_voice(420)
	for i in 48:
		hud.radio._bars[i] = absf(sin(i * 0.31)) * absf(sin(i * 0.083 + 0.4)) * 0.9 + 0.05

func _wait_for_words() -> void:
	_call_manager()
	hud.radio._set_state("hearing")
	Bus.transcript_ready.emit(hud.radio._req, "Make it a bit warmer in here, and who is waiting for me?", "")

## A person about whom everything is known.
func _everything() -> void:
	_reset()
	var hour := 3600.0
	_say_state("w-builder", {"state": "working", "state_since": _now(260), "queued": 2, "unread": 3, "since": _now(hour * 22.0), "display_name": "Ada Rebound", "title": "Engineer of the second try", "pronouns": "she/her", "now": "Bash: go test ./internal/http", "message": "running the tests of the retry branch"})
	var w := Store.window("w-builder")
	w.merge({"branch": "fix/retry-jitter", "hold": {"by": "reviewer", "reason": "a deploy is running", "name": "staging"}}, true)
	var s := Store.session(w["session"])
	s.merge({"dirty": true, "tasks": [{"id": 4, "title": "Retry with jitter and a cap", "state": "doing", "window": "w-builder", "blocked": ""}], "ports": [{"port": 8080, "program": "api", "window": "w-builder"}]}, true)
	_look_at_person("w-builder")

func _quiet_lines() -> void:
	_reset()
	Settings.hands_free = true
	hud.radio.detector.state = "listening"
	player.place(Transform3D(Basis(Vector3.UP, 0.12), Vector3(-0.6, 0, 2.6)))
	hud.ticker.watched = {"w-tests": true, "w-builder": true}
	Store.window("w-tests")["command"] = {"line": "go test ./...", "exit": 1}
	Bus.command_finished.emit("w-tests", 1, "go test ./...")
	Bus.command_finished.emit("w-builder", 0, "make build")

func shots() -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		{"name": "walk", "do": func() -> void:
			_reset()
			player.place(Transform3D(Basis(Vector3.UP, 0.12), Vector3(-0.6, 0, 2.6)))
			hud.entrance._age = 1.9
			Bus.mail_received.emit(_fixture("mail"))},
		{"name": "focus", "settle": 24, "do": func() -> void:
			_reset()
			Bus.mail_received.emit(_fixture("mail"))
			_say_state("w-builder", {"state_since": _now(260), "queued": 1, "unread": 2})
			_look_at_person("w-builder")},
		{"name": "waiting", "settle": 24, "do": func() -> void:
			_reset()
			Net.receive(_fixture("agent", "w-deploy"))
			_say_state("w-deploy", {"state_since": _now(75)})
			Net.receive(_fixture("prompt"))
			_look_at_person("w-deploy", 2.3)
			Bus.subtitle.emit("Ada Rebound", "The retry branch is ready. Can you look at the backoff in client.go before I merge it?", 60.0, Color("#4FC3F7"))
			Bus.toast.emit("reviewer calls builder", "info")
			Bus.notice.emit("warn", "Fetching the voice model 43%", 0.43)},
		{"name": "bright", "settle": 24, "do": func() -> void:
			_reset()
			_pale_wall()
			Bus.mail_received.emit(_fixture("mail"))
			_say_state("w-deploy", {"state": "needs_input", "state_since": _now(75)})
			player.place(Transform3D(Basis.IDENTITY, Vector3(0, 0, 30.0)))
			hud.entrance.show_title("Castle API", "3 PEOPLE ON SHIFT   1 MACHINE RUNNING", Color("#4FC3F7"))},
		{"name": "machine", "do": func() -> void:
			_reset()
			player.place(Transform3D(Basis.IDENTITY, Vector3(-5.0, 0, -5.2)))
			player.look_toward(level.desks["w-tests"].screen.global_position)},
		{"name": "radio", "settle": 24, "do": _talk_on},
		{"name": "radio_words", "settle": 24, "do": _wait_for_words},
		{"name": "everything", "settle": 24, "do": _everything},
		{"name": "quiet", "settle": 16, "do": _quiet_lines},
		{"name": "record", "settle": 24, "do": func() -> void:
			_reset()
			_look_at_person("w-builder")
			hud.talk._open("w-builder")
			_voice(420)
			hud.talk._set_state("recording")},
		{"name": "transcript", "settle": 24, "do": func() -> void:
			_reset()
			_look_at_person("w-builder")
			hud.talk._open("w-builder")
			hud.talk._set_state("hearing")
			hud.talk._req = "v1"
			Bus.transcript_ready.emit("v1", "Add jitter to the backoff, cap the wait at thirty seconds, and tell the reviewer when the tests pass.", "")},
		{"name": "typing", "do": func() -> void:
			_reset()
			_look_at_person("w-reviewer")
			hud.talk.begin_typing("w-reviewer", "Please look at client.go again.\nThe cap is in, and there is a test for it now.")},
		{"name": "unheard", "do": func() -> void:
			_reset()
			_look_at_person("w-reviewer")
			hud.talk.write_instead("w-reviewer")},
		{"name": "refused", "do": func() -> void:
			_reset()
			_look_at_person("w-reviewer")
			hud.talk._open("w-reviewer")
			hud.talk._refuse("The microphone is silent. Is it muted, or not allowed for this app? You can pick another one in the settings.")},
		{"name": "answer", "settle": 24, "do": func() -> void:
			_reset()
			hud.errands.track("r1", "w-builder", "Did the retry branch land?")
			hud.errands.set_status("r1", "working", "")
			hud.errands.track("r2", "w-codex", "Use snake case for the endpoint")
			_look_at_person("w-reviewer")
			hud.answer.show_answer("w-reviewer", {"question": "Is the backoff right now?", "text": "## Looks good\n\nThe retry loop now has **jitter** and a cap. I checked three things:\n\n- `client.go` waits at most 30 s\n- the timer stops when the context ends\n- [b]no[/b] request is sent twice\n\n```go\nd := min(base<<n, 30*time.Second)\nd += rand.N(d / 4)\n```\n\nOne thing is left: the test in `client_test.go` sleeps for real. Use a fake clock there, or it will cost the build four seconds each time. I can do that if you like."})},
		{"name": "prompt", "settle": 24, "do": func() -> void:
			_reset()
			Net.receive(_fixture("agent", "w-deploy"))
			_say_state("w-deploy", {"state_since": _now(75)})
			Net.receive(_fixture("prompt"))
			_look_at_person("w-deploy", 2.3)
			hud.prompt.open("w-deploy")
			hud.prompt._age = 1.0},
		{"name": "risk", "settle": 24, "do": func() -> void:
			_risky()
			Bus.subtitle.emit("Bao Shipley", "I would like to push this. It is late, and the build is green.", 60.0, Color("#FF9A3C"))
			hud.prompt.open("w-deploy")
			_answer("approve")
			hud.prompt._age = 1.0},
		{"name": "question", "settle": 24, "do": func() -> void:
			_reset()
			Net.receive({"type": "prompt", "window": "w-deploy", "open": true, "kind": "question", "summary": "Which region?", "lines": ["Which region should the staging copy run in?"], "options": [{"n": 1, "label": "eu-central-1, where production runs"}, {"n": 2, "label": "us-east-1, it costs less"}, {"n": 3, "label": "Both, behind the same load balancer"}], "actions": ["choose", "text"], "prompt_id": "p7", "risk": [], "can_answer": true, "why_not": ""})
			hud.prompt.open("w-deploy")
			hud.prompt._age = 1.0},
		{"name": "always", "settle": 24, "do": func() -> void:
			_asks({"always": ["Bash(go test:*)", "Bash(golangci-lint run:*)", "Edit(/home/ada/castle/internal/**)"]})
			_answer("approve_always")},
		{"name": "not_whole", "settle": 24, "do": func() -> void:
			_asks({"can_answer": false, "why_not": "TUIOS cannot tell whether this is the whole prompt. Read it in the terminal and answer it there.", "actions": ["deny"]})
			hud.prompt._age = 1.0},
		{"name": "overtaken", "settle": 24, "do": func() -> void:
			_asks({"kind": "question", "lines": ["Which region should the staging copy run in?"], "actions": ["choose", "text"], "prompt_id": "p20"})
			hud.prompt._age = 1.0
			hud.prompt._write()
			hud.prompt._edit.text = "The one where production runs, but ask me before you"
			Net.receive(Store.prompts["w-deploy"].merged({"lines": ["Delete the old copy?"], "prompt_id": "p21"}, true))},
		{"name": "prompt_long", "settle": 24, "do": func() -> void:
			_reset()
			var lines: Array = ["Write(internal/http/client.go)", ""]
			for i in 40:
				lines.append("  %3d + %s" % [i + 118, ["func (c *Client) doWithRetry(ctx context.Context) error {", "\tfor attempt := range c.maxAttempts {", "\t\tif err := c.do(ctx); err == nil {", "\t\t\treturn nil", "\t\t}"][i % 5]])
			Net.receive({"type": "prompt", "window": "w-deploy", "open": true, "kind": "approval", "summary": "Write", "lines": lines, "options": [], "actions": ["approve", "deny"], "prompt_id": "p11", "risk": [{"rule": "x", "why": "This file is outside the folder of the session."}], "can_answer": true, "why_not": ""})
			hud.prompt.open("w-deploy")
			hud.prompt._age = 1.0},
		{"name": "prompt_read", "settle": 24, "do": func() -> void:
			_asks({"lines": range(40).map(func(i: int) -> String: return "  %3d + a line of the new file" % (i + 118))})
			for i in 12: await get_tree().process_frame
			hud.prompt._turn(1000.0)
			hud.prompt._age = 1.0},
		{"name": "terminal", "settle": 40, "do": func() -> void:
			_reset()
			Bus.subtitle.emit("Ximena Nitz (radio)", "I am through with client.go. Two small things, then it can go in.", 60.0, Color("#4FC3F7"))
			hud.open_terminal("w-builder")},
		{"name": "directory", "do": func() -> void:
			_reset()
			player._view_weight = 0.0
			hud.open_directory()},
		{"name": "directory_filter", "do": func() -> void:
			_reset()
			hud.open_directory()
			hud.directory._filter.text = "work"
			hud.directory._filter.caret_column = 4
			hud.directory._rebuild()},
		{"name": "pause", "do": func() -> void:
			_reset()
			_look_at_person("w-builder", 4.0)
			hud.open_menu()},
		{"name": "title_menu", "do": func() -> void:
			_reset()
			hud.show_title_menu()},
		{"name": "settings", "do": func() -> void:
			_reset()
			hud.open_menu("settings")},
		{"name": "help", "do": func() -> void:
			_reset()
			hud.open_menu("help")},
		{"name": "credits", "do": func() -> void:
			_reset()
			hud.open_menu("credits")},
		{"name": "leave", "do": func() -> void:
			_reset()
			hud.open_menu("leave")},
		{"name": "crowbar", "settle": 14, "do": func() -> void:
			_reset()
			player.place(Transform3D(Basis(Vector3.UP, 0.5), Vector3(-3.4, 0, -1.0)))
			player.crowbar.drawn = true},
		{"name": "crowbar_up", "wait": 1, "do": _swing.bind(0, 0.17)},
		{"name": "crowbar_swing", "wait": 1, "do": _swing.bind(0, 0.30)},
		{"name": "crowbar_through", "wait": 1, "do": _swing.bind(0, 0.48)},
		{"name": "crowbar_down", "wait": 1, "do": _swing.bind(1, 0.45)},
		{"name": "flashlight", "settle": 8, "do": func() -> void:
			_reset()
			player.place(Transform3D(Basis(Vector3.UP, -0.25), Vector3(1.8, 0, -6.6)))
			player.set_flashlight(true)},
		{"name": "loading_early", "do": _loading.bind(0.18, 0.12)},
		{"name": "loading_late", "do": _loading.bind(0.86, 0.71)},
	]
	for s in list:
		if s.has("settle"):
			s["do"] = _settle.bind(s["do"], s["settle"])
	return list

func _risky() -> void:
	_reset()
	_say_state("w-deploy", {"state": "needs_input", "state_since": _now(75)})
	_look_at_person("w-deploy", 2.3)
	Net.receive({"type": "prompt", "window": "w-deploy", "open": true, "kind": "approval", "summary": "Bash: git push --force origin main", "lines": ["Bash(git push --force origin main && rm -rf build/cache)", "", "Do you want to proceed?"], "options": [], "actions": ["approve", "deny"], "prompt_id": "p9", "risk": [{"rule": "force-push", "why": "This rewrites the history of main for everyone."}, {"rule": "rm-rf", "why": "It deletes a folder and all that is in it."}], "can_answer": true, "why_not": ""})

## Deploy asks for something, and the panel shows it.
func _asks(changes: Dictionary) -> void:
	_risky()
	Net.receive(Store.prompts["w-deploy"].merged({"lines": ["Bash(go test ./... && golangci-lint run)", "", "Do you want to proceed?"], "risk": [], "actions": ["approve", "approve_always", "deny"], "prompt_id": "p19"}, true).merged(changes, true))
	hud.prompt.open("w-deploy")

## As if somebody had read it to its end and waited.
func _answer(action: String) -> void:
	hud.prompt._read[hud.prompt._lines.text] = false
	hud.prompt._age = 1.0
	hud.prompt.answer(action)
	hud.prompt._age = 1.0

func _loading(ink: float, fraction: float) -> void:
	_reset()
	hud.set_loading(true)
	var stages: Array = [["Surveying the ground", "6 sessions, 3 floors"], ["Digging the well", "for a quarter of a core"], ["Raising floor 0", "Payments: Castle API, Frontend, Docs"],
		["Raising floor 1", "Platform: Infra, Research"], ["Winding the lift", "3 stops"], ["Furnishing Castle API", "5 workstations for builder, reviewer, deploy"], ["Furnishing Frontend", "3 workstations for settings page, contrast"]]
	for s: Array in stages.slice(0, 2 + int(fraction * 7)):
		Bus.build_progress.emit(s[0], fraction, s[1])
	hud.loading.jump(ink)
