extends "res://ui/tests/rig.gd"
## Small things on the glass: commands that ended, a held pane, the first steps.

const Words := preload("res://ui/words.gd")

func _pane() -> void:
	Store.window("bob").merge({"kind": "shell", "command": {"line": "make test", "exit": 2}}, true)

func test_a_command_ends_in_a_pane_that_one_watches() -> String:
	set_up()
	_pane()
	Bus.command_finished.emit("bob", 2, "make test")
	var stranger := hud.ticker._lines.size()
	hud.ticker.watched["bob"] = true
	Bus.command_finished.emit("bob", 2, "make test")
	var line: Dictionary = hud.ticker._lines[0] if not hud.ticker._lines.is_empty() else {}
	Store.window("bob")["command"] = {"line": "tail -f log"}
	Bus.command_finished.emit("bob", 0, "tail -f log")
	var silent: Dictionary = hud.ticker._lines[0] if not hud.ticker._lines.is_empty() else {}
	pass_time(hud.ticker, hud.ticker.LIFE + 0.5)
	var left := hud.ticker._lines.size()
	tear_down()
	if stranger != 0: return "every pane of the keep reports here"
	if line.get("state") != "errored" or not "failed with 2" in line.get("text", ""): return "%s" % line
	if silent.get("state") != "unknown" or "finished" in silent.get("text", ""): return "it claims to know how a command ended: %s" % silent
	return "" if left == 0 else "the line stays"

func test_a_held_pane_warns_before_you_type() -> String:
	set_up()
	Store.window("ada")["hold"] = {"by": "bob", "reason": "a deploy is running"}
	var ws := Workstation.new()
	level.add_child(ws)
	ws.setup(Store.window("ada"), Color.ORANGE)
	level.desks["ada"] = ws
	look_at_window("ada")
	tap(KEY_E)
	var out := ""
	if not "deploy" in hud.terminal.warning(): out = "no warning: '%s'" % hud.terminal.warning()
	tap(KEY_L)
	if not net.all("term").is_empty(): out = "it types into a held pane"
	tap(KEY_ENTER)
	if hud.terminal.warning() != "" or not net.all("term").is_empty(): out = "Enter does not pass over it, or was typed: %s" % [net.all("term")]
	tap(KEY_L)
	if net.all("term") != [["term", "ada", "l"]]: out = "after that: %s" % [net.all("term")]
	Store.window("ada")["hold"] = {"by": "cleo", "reason": "backup"}
	if not "backup" in hud.terminal.warning(): out = "a new hold does not warn again"
	tear_down()
	return out

func test_the_four_first_steps() -> String:
	set_up()
	Settings.welcomed = false
	var over := []
	hud.welcome.finished.connect(func(skipped: bool) -> void: over.append(skipped))
	hud.welcome.open()
	hud.welcome._process(0.1)
	var out := ""
	player.hold(&"travel", true)
	hud.welcome._process(0.1)
	player.global_position += Vector3(0, 0, 9)
	player.hold(&"travel", false)
	hud.welcome._process(0.1)
	if hud.welcome.next() != "walk": out = "who is taken somewhere has walked"
	player.global_position += Vector3(6, 0, 0)
	hud.welcome._process(0.1)
	if hud.welcome.next() == "walk": out = "walking is not noticed"
	pass_time(hud.welcome, 2.0)
	if hud.welcome.height() < 100.0: out = "it does not show"
	Store.prompts["cleo"] = {"window": "cleo", "open": true, "kind": "question", "summary": "Which?", "lines": ["Which?"], "actions": ["text"], "can_answer": true}
	look_at_window("cleo")
	tap(KEY_Y)
	tap(KEY_ESCAPE)
	tap(KEY_T)
	tap(KEY_ESCAPE)
	if hud.welcome._ticks.has("talk"): out = "to look at a question or at an empty box is no talk"
	tap(KEY_T)
	type_words("the blue one")
	tap(KEY_ENTER)
	if not hud.welcome._ticks.has("talk"): out = "talking is not noticed: %s" % [hud.welcome._ticks.keys()]
	Bus.terminal_opened.emit("ada")
	hud.directory.chosen.emit("s1", "ada")
	await get_tree().create_timer(0.9).timeout     # on the way there no key does anything
	if hud.welcome.next() != "": out = "%s is missing" % hud.welcome.next()
	pass_time(hud.welcome, 12.0)
	if hud.welcome.height() > 0.0 or not over.is_empty(): out = "it lies over the person one looks at: %s, %s" % [hud.welcome.height(), over]
	Bus.focus_changed.emit({"kind": ""})
	pass_time(hud.welcome, 0.3)
	tap(KEY_ESCAPE)
	if hud.mode != "menu" or not over.is_empty(): out = "Esc skips it while nobody sees it"
	hud.menu.close()
	hud._leave("menu")
	hud.answer.show_answer("cleo", {"text": "Blue it is."})
	pass_time(hud.welcome, 12.0)
	if hud.welcome.height() > 0.0: out = "it lies over an answer"
	tap(KEY_ESCAPE)
	if hud.answer.is_open() or not over.is_empty(): out = "Esc does not close the answer first"
	pass_time(hud.welcome, 12.0)
	if over != [false] or not Settings.welcomed: out = "it does not end: %s" % [over]
	Store.prompts.clear()
	Settings.welcomed = false
	hud.welcome.open()
	tap(KEY_ESCAPE)
	if hud.mode != "play" or over != [false, true] or not Settings.welcomed: out = "Esc does not skip it: %s, %s" % [hud.mode, over]
	tear_down()
	return out

## The pane goes on in another room, and so does what the person was about to say about it.
func test_a_pane_that_moves_closes_no_panel() -> String:
	set_up()
	_pane()
	var move := func(id: String, to: String) -> void:
		var world := Store.world.duplicate(true)
		for s: Dictionary in world["sessions"]:
			for w: Dictionary in (s["windows"] as Array).filter(func(x: Dictionary) -> bool: return x["id"] == id):
				(s["windows"] as Array).erase(w)
				w["session"] = to
				(world["sessions"].filter(func(x: Dictionary) -> bool: return x["id"] == to)[0]["windows"] as Array).append(w)
		Store.apply_world(world)
	var out := ""
	Store.prompts["cleo"] = {"window": "cleo", "open": true, "kind": "question", "summary": "Which?", "lines": ["Which?"], "actions": ["text"], "can_answer": true}
	hud.prompt.open("cleo")
	pass_time(hud.prompt, 1.0)
	hud.prompt._write()
	hud.prompt._edit.text = "the second one"
	move.call("cleo", "s1")
	if hud.prompt.state != "text" or hud.prompt._edit.text != "the second one": out = "the answer that one was writing is gone"
	hud.prompt.close()
	hud.open_rename("ada")
	move.call("ada", "s2")
	if hud.mode != "rename": out = "the plate that one was writing is gone"
	hud.rename.close()
	hud.ticker.watched["bob"] = true
	move.call("bob", "s2")
	if not hud.ticker.watched.has("bob"): out = "a pane that one watches is forgotten"
	Store.apply_world({"sessions": []})
	if not hud.ticker.watched.is_empty(): out = "a pane that is gone is still watched"
	tear_down()
	return out

## What somebody says is read, not the calls of a minute ago that would shine through it.
func test_old_calls_give_way_to_who_speaks() -> String:
	set_up()
	for i in 3:
		Bus.mail_received.emit({"from": {"name": "ada", "window": "ada"}, "to": {"name": "bob", "window": "bob"}, "text": "The retry branch is ready. Can you look at the jitter once more?", "session": "s"})
	pass_time(hud.calls, 1.0)
	var before: float = hud.calls._aside
	Bus.subtitle.emit("Ada", "It goes well. I was at this: porting settings.tsx. I have used 55 percent of my context. I will tell you when it is done.", 3.0, Color.ORANGE)
	pass_time(hud.calls, 1.0)
	var during: float = hud.calls._aside
	pass_time(hud.subtitles, 4.0)
	Bus.subtitle.emit("Ada", "Yes.", 3.0, Color.ORANGE)
	pass_time(hud.calls, 1.0)
	var short: float = hud.calls._aside
	tear_down()
	return "" if before == 1.0 and during == 0.0 and short == 1.0 else "%s without a word, %s with many, %s with one" % [before, during, short]

## A room has the name that somebody gave it, everywhere at once, and TUIOS's own name stays in sight.
func test_a_room_that_got_a_name() -> String:
	set_up()
	var id: String = Store.sessions.keys()[0]
	var real := Looks.real_name_of(Store.session(id))
	var out := ""
	if Words.room(Store.session(id)) != real: out = "without a name of its own: " + Words.room(Store.session(id))
	hud.directory.open()
	Store.apply_look(id, {"name": "The Tannery"}, "person")
	var rows: Array = hud.directory._rows.filter(func(r: Dictionary) -> bool: return r["kind"] == "room" and r["session"] == id)
	if Words.room(Store.session(id)) != "The Tannery (%s)" % real: out = Words.room(Store.session(id))
	elif rows.is_empty() or rows[0]["title"] != "The Tannery": out = "the open directory says %s" % [rows]
	for words: String in ["tannery", real]:
		hud.directory._filter.text = words
		hud.directory._rebuild()
		if out == "" and not hud.directory._rows.any(func(r: Dictionary) -> bool: return r["session"] == id): out = "nobody finds it by '%s'" % words
	Store.apply_look(id, {}, "person")
	tear_down()
	return out
