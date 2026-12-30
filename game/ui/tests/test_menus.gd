extends "res://ui/tests/rig.gd"
## Directory, menus and the loading drawing.

func test_directory_filters_and_travels() -> String:
	set_up()
	key(KEY_TAB)
	key(KEY_TAB, false)
	var out := ""
	if hud.mode != "directory": out = "Tab does not open it"
	await get_tree().process_frame
	type_words("cleo")
	await get_tree().process_frame   # a LineEdit reports its text at the end of the frame
	if hud.directory._filter.text != "cleo": out = "the filter holds '%s'" % hud.directory._filter.text
	var shown := hud.directory._rows.filter(func(r: Dictionary) -> bool: return r["kind"] == "desk").map(func(r: Dictionary) -> String: return r["window"])
	if shown != ["cleo"]: out = "shown: %s" % [shown]
	tap(KEY_ENTER)
	await get_tree().create_timer(0.9).timeout
	if hud.mode != "play" or player.global_position.distance_to(Vector3(20, 0, 0)) > 1.5: out = "Enter leads to %s, %s" % [player.global_position, hud.mode]
	if player.is_held() or hud.fader.modulate.a > 0.9: out = "arrived, but in the dark"
	tap(KEY_TAB)
	tap(KEY_TAB)
	if hud.mode != "play": out = "Tab does not close it"
	tear_down()
	return out

func test_escape_opens_and_closes_the_menu() -> String:
	set_up()
	tap(KEY_ESCAPE)
	var opened := hud.mode == "menu" and player.is_held()
	await get_tree().process_frame
	tap(KEY_ESCAPE)
	var closed := hud.mode == "play" and not player.is_held()
	tear_down()
	return "" if opened and closed else "opened %s, closed %s" % [opened, closed]

func test_every_page_of_the_menu_opens() -> String:
	set_up()
	var out := ""
	for page: String in ["settings", "help", "credits", "leave"]:
		hud.open_menu(page)
		await get_tree().process_frame
		if not hud.menu._page.visible or hud.menu._page.get_combined_minimum_size().y < 40: out = page + " is empty"
		if page != "leave" and get_viewport().gui_get_focus_owner() != hud.menu._rows[page]: out = page + " is open, and another row is lit"
		tap(KEY_ESCAPE)
		if hud.menu._page_name != "" or get_viewport().gui_get_focus_owner() != hud.menu._rows[page]: out = "Esc does not lead back to the row of " + page
		hud.menu.close()
		hud._leave("menu")
	var credits: String = hud.menu.credits_text()
	if not "Rocketbox" in credits: out = "the credits miss game/player/CREDITS.txt"
	tear_down()
	return out

## These are nobody's own sessions, and there is no microphone to choose.
func test_a_recording_calls_itself_one() -> String:
	set_up()
	var out := ""
	for recorded: bool in [true, false]:
		Store.hello["recorded"] = recorded
		hud.loading._tip = hud.loading.TIPS.size()
		if ("recorded" in hud.loading._tip_text()) != recorded: out = "the building plan says: " + hud.loading._tip_text()
		for page: String in ["help", "leave", "sound", "access"]:
			hud.open_menu(page)
			await get_tree().process_frame
			var words := " ".join(PackedStringArray(hud.menu._page.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)))
			if page != "access" and ("recorded" in words) != recorded: out = "%s says: %s" % [page, words]
			if page == "help" and ("speak to" in words) == recorded: out = "%s says: %s" % [page, words]
			if page in ["sound", "access"] and hud.menu._form.controls.has("mic_device" if page == "sound" else "hands_free") == recorded: out = "the microphone on the page " + page
			hud.menu.close()
			hud._leave("menu")
	tear_down()
	return out

func test_loading_ends_and_lets_the_person_in() -> String:
	set_up()
	var seen := []
	hud.entered.connect(func() -> void: seen.append(1))
	hud.set_loading(true)
	var held := player.is_held()
	for i in 6:
		Bus.build_progress.emit("walls", i / 5.0, "api")
		await get_tree().process_frame
	hud.set_loading(false)
	for i in 400:
		if not seen.is_empty(): break
		await get_tree().create_timer(0.02).timeout
	var out := ""
	if not held: out = "the person walks while the keep is built"
	elif seen.size() != 1: out = "entered came %d times" % seen.size()
	elif hud.mode != "play" or player.is_held(): out = "still in %s" % hud.mode
	tear_down()
	return out

## Every panel must fit on the glass, whatever its shape and however long the texts.
func test_panels_stay_on_the_screen() -> String:
	var window := get_window()
	var before := window.size
	var out := ""
	for shape: Vector2i in [Vector2i(1280, 720), Vector2i(3440, 1440), Vector2i(1024, 768)]:
		window.size = shape
		await get_tree().process_frame
		out = await _check_panels()
		if out != "":
			out += " at %s" % shape
			break
	window.size = before
	return out

func _check_panels() -> String:
	set_up()
	var out := ""
	var view := hud.visor.get_viewport_rect().grow(1.0)
	if view.size.y > 1300.0 or view.size.x < 1500.0: out = "this test has a screen of %s" % view.size
	hud.answer.show_answer("ada", {"question": "word ".repeat(60), "text": "Lorem ipsum dolor sit amet. ".repeat(80)})
	pass_time(hud.answer, 1.0)
	await get_tree().process_frame
	pass_time(hud.answer, 0.1)
	if not view.encloses(hud.answer._panel.get_global_rect()): out = "answer: %s in %s" % [hud.answer._panel.get_global_rect(), view]
	hud.answer.close()
	Store.prompts["cleo"] = {"window": "cleo", "prompt_id": "p", "kind": "question", "actions": ["choose", "text"], "lines": ["long ".repeat(40)] + range(80).map(func(i: int) -> String: return "line %d" % i),
		"options": range(1, 6).map(func(i: int) -> Dictionary: return {"n": i, "label": "a very long option ".repeat(12)}), "risk": [{"rule": "r", "why": "because ".repeat(30)}]}
	hud.prompt.open("cleo")
	for i in 3:
		await get_tree().process_frame
	if not view.encloses(hud.prompt._panel.get_global_rect()): out = "prompt: %s in %s" % [hud.prompt._panel.get_global_rect(), view]
	hud.prompt.close()
	Store.prompts.erase("cleo")
	hud.talk.begin_typing("ada", "a line of text\n".repeat(60))
	for i in 3:
		await get_tree().process_frame
	if not view.encloses(hud.talk._panel.get_global_rect()): out = "talk: %s in %s" % [hud.talk._panel.get_global_rect(), view]
	hud.talk.cancel()
	for page: String in ["settings", "help", "credits", "leave"]:
		hud.open_menu(page)
		for i in 3:
			await get_tree().process_frame
		if not view.encloses(hud.menu._page.get_global_rect()): out = "%s: %s in %s" % [page, hud.menu._page.get_global_rect(), view]
		hud.menu.close()
		hud._leave("menu")
	tear_down()
	return out

func test_nothing_covers_what_is_being_said() -> String:
	var window := get_window()
	var before := window.size
	window.size = Vector2i(1280, 720)
	await get_tree().process_frame
	set_up()
	var out := PackedStringArray()
	hud.answer.show_answer("ada", {"question": "How is it?", "text": "Lorem ipsum dolor sit amet. ".repeat(80)})
	Bus.subtitle.emit("Ada", "The retry branch is ready. ".repeat(6), 60.0, Color.WHITE)
	await _settle()
	var alone := _bottom(hud.answer._panel)
	if alone > hud.subtitles.top(): out.append("the answer ends at %d, the subtitle starts at %d" % [alone, hud.subtitles.top()])
	if hud.answer._panel.size.y < 360.0: out.append("the answer has only %d of height" % hud.answer._panel.size.y)
	hud.talk.begin_typing("ada", "a line of text\n".repeat(3))
	await _settle()
	if _bottom(hud.answer._panel) > minf(hud.subtitles.top(), hud.talk._panel.global_position.y): out.append("the answer lies on the talk panel")
	hud.talk.cancel()
	hud.answer.close()
	Store.prompts["cleo"] = {"window": "cleo", "prompt_id": "p", "kind": "approval", "actions": ["approve", "deny"], "options": [], "risk": [],
		"lines": range(80).map(func(i: int) -> String: return "line %d" % i)}
	hud.prompt.open("cleo")
	Bus.toast.emit("bob calls ada", "info")
	await _settle()
	var age: float = hud.toasts._list[0]["age"]
	await _settle()
	if _bottom(hud.prompt._panel) > hud.subtitles.top(): out.append("the prompt ends at %d, the subtitle starts at %d" % [_bottom(hud.prompt._panel), hud.subtitles.top()])
	if hud.toasts._list.is_empty() or hud.toasts._list[0]["age"] != age: out.append("a message runs out while the prompt hides it")
	if not _is_seen(hud.subtitles): out.append("subtitles do not show under a prompt")
	hud.prompt.close()
	Store.prompts.erase("cleo")
	hud.terminal.open("ada")
	await _settle()
	if hud.mode != "terminal" or not _is_seen(hud.subtitles): out.append("subtitles do not show at a terminal")
	hud.terminal.close()
	tear_down()
	window.size = before
	return ", ".join(out)

func _settle() -> void:
	for i in 40:
		pass_time(hud, 0.05)
		for n: Node in [hud.answer, hud.talk, hud.prompt, hud.toasts]:
			pass_time(n, 0.05)
		if i % 10 == 0:
			await get_tree().process_frame

func _bottom(c: Control) -> float:
	return c.get_global_rect().end.y

## Neither hidden nor faded, and not on the visor while that is dark.
func _is_seen(c: Control) -> bool:
	var a := 1.0
	var n: Node = c
	while n is CanvasItem:
		a *= (n as CanvasItem).modulate.a
		if n == hud.visor and hud._power < 1.0:
			return false
		n = n.get_parent()
	return c.is_visible_in_tree() and a > 0.9

## ENTER goes to what one has chosen, whatever happened to the list meanwhile.
func test_the_choice_stays_when_the_world_changes() -> String:
	set_up()
	hud.open_directory()
	var dir := hud.directory
	var chosen := func() -> String: return "%s %s %s" % [dir._rows[dir._at]["kind"], dir._rows[dir._at]["session"], dir._rows[dir._at]["window"]]
	var choose := func(window: String) -> void:
		for i in dir._rows.size():
			if dir._rows[i]["window"] == window: dir._at = i
	var world := func(s1: Array, s2: Array) -> void:
		var list := []
		for s: Array in [["s1", "Api", s1], ["s2", "Dots", s2]]:
			list.append({"id": s[0], "name": s[0], "label": s[1], "windows": (s[2] as Array).map(func(id: String) -> Dictionary: return _window(id, s[0], "idle"))})
		Store.apply_world({"sessions": list})
	choose.call("bob")
	world.call(["zoe", "ada", "bob"], ["tom", "cleo"])
	var out: String = "" if chosen.call() == "desk s1 bob" else "new windows moved it to " + chosen.call()
	# With a filter the first match was chosen again.
	dir._filter.text = "s"
	dir._rebuild()
	choose.call("cleo")
	world.call(["zoe", "ada", "bob"], ["tom", "cleo"])
	if chosen.call() != "desk s2 cleo": out = "with a filter it moved to " + chosen.call()
	# It goes with somebody who moves, and to the room of somebody who leaves.
	world.call(["zoe", "ada", "bob", "cleo"], ["tom"])
	if chosen.call() != "desk s1 cleo": out = "it lost who moved: " + chosen.call()
	world.call(["zoe", "ada", "bob"], ["tom"])
	if chosen.call() != "room s1 ": out = "after the desk went it is on " + chosen.call()
	world.call([], [])
	Store.apply_world({"sessions": []})
	if not dir._rows.is_empty(): out = "rows for nothing"
	tear_down()
	return out
