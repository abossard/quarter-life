extends "res://ui/dev/stage.gd"
## Every panel and page without the room behind it, at any text size: quick to draw, so that all of them can be looked at.
## tools/shot.sh res://ui/dev/panels.gd OUT [--only=manager] [--text=2]

func _ready() -> void:
	super()
	_hire_choices()

func _build_room() -> void:
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color("#3A2F27")
	add_child(we)

## One desk, for the terminal, and nobody at it.
func _desk(window: String, at: Vector3) -> void:
	if window == "w-builder":
		var ws := Workstation.new()
		add_child(ws)
		ws.position = at
		ws.setup(Store.window(window), Color("#4FC3F7"))
		level.desks[window] = ws

func _hire_choices() -> void:
	Store.manager = {"mode": "ask", "name": "Odile Marchetti", "pronouns": "she/her", "avatar": "business_female_02", "state": "idle", "title": "Keeper of the Keep",
		"choices": [{"id": "claude", "label": "Claude Code", "installed": true, "signed_in": "yes"}, {"id": "codex", "label": "Codex", "installed": true, "signed_in": "unknown"}, {"id": "gemini", "label": "Gemini CLI", "installed": true, "signed_in": "no"}, {"id": "opencode", "label": "OpenCode", "installed": false, "signed_in": "no"}],
		"settings": {"model": "", "effort": "", "personality": "calm, dry, kind", "language": "en", "speaks_up": "important", "instructions": "", "may_restyle": true}}

func _page(name: String) -> void:
	_reset()
	Store.manager["mode"] = "agent" if name == "manager" else "ask"
	Store.manager["harness"] = "claude"
	hud.open_menu(name)

func shots() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for page: String in ["picture", "sound", "access", "keys", "people", "manager", "help", "credits", "leave"]:
		list.append({"name": page, "settle": 10, "do": _page.bind(page)})
	list.append({"name": "menu", "settle": 10, "do": func() -> void:
		_reset()
		hud.open_menu()})
	list.append({"name": "hire", "settle": 10, "do": func() -> void:
		_reset()
		Store.manager["mode"] = "ask"
		hud.open_hire()
		hud.hire.choose("claude")})
	list.append({"name": "rename", "settle": 10, "do": func() -> void:
		_reset()
		hud.open_rename("w-builder")})
	list.append({"name": "welcome", "settle": 20, "do": func() -> void:
		_reset()
		hud.welcome.open()
		hud.errands._rows.clear()
		hud.target = {"kind": ""}
		hud.welcome.tick("walk")
		for m in 4:
			Bus.mail_received.emit(_fixture("mail"))
		Bus.subtitle.emit("Odile Marchetti", "Good evening, and welcome. I run this place, as far as it lets itself be run.", 60.0, Palette.TORCH)})
	list.append({"name": "held", "settle": 40, "do": func() -> void:
		_reset()
		Store.sessions["s-api"]["windows"][0]["hold"] = {"by": "w-reviewer", "reason": "a deploy is running", "until": 0}
		hud.open_terminal("w-builder")})
	for s: Dictionary in super():
		if s["name"] in ["typing", "unheard", "answer", "prompt", "question", "risk", "always", "not_whole", "overtaken", "prompt_long", "prompt_read", "terminal", "directory", "title_menu"]:
			list.append(s)
	list.append({"name": "loading", "do": _loading.bind(0.86, 0.71)})
	for s in list:
		if s.has("settle") and not (s["do"] as Callable).get_method() == "_settle":
			s["do"] = _settle.bind(s["do"], s["settle"])
	return list

func _look_at_person(_window: String, _distance := 2.6) -> void:
	player.place(Transform3D(Basis.IDENTITY, Vector3.ZERO))
