extends "res://ui/tests/rig.gd"
## Everything that has a key can also be clicked.

func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)

func _button(under: Node, text: String) -> BaseButton:
	for b: BaseButton in under.find_children("*", "BaseButton", true, false):
		if b.is_visible_in_tree() and (text in str(b.get("text")) or text in str(b.get("label"))):
			return b
	return null

## "" when there is such a button and it took the click.
func _press_button(under: Node, text: String) -> String:
	await get_tree().process_frame
	await get_tree().process_frame
	var b := _button(under, text)
	if b == null:
		return "no button '%s'" % text
	_click(b.get_global_rect().get_center())
	await get_tree().process_frame
	return ""

func test_menu_and_settings() -> String:
	set_up()
	# Settings save themselves. Leave the file of whoever runs this as it was.
	var had := FileAccess.file_exists(Settings.PATH)
	var before := FileAccess.get_file_as_bytes(Settings.PATH) if had else PackedByteArray()
	var bob := Settings.head_bob
	Settings.head_bob = true
	hud.open_menu()
	var out := await _press_button(hud.menu, "SETTINGS")
	if out == "" and hud.menu._page_name != "settings": out = "a click does not open the settings"
	if out == "": out = await _press_button(hud.menu._page, "OFF")
	if out == "" and Settings.head_bob and Settings.auto_send_voice and Settings.voices and Settings.announcer and Settings.subtitles: out = "OFF switches nothing off"
	if out == "": out = await _press_button(hud.menu, "BACK TO THE KEEP")
	if out == "" and hud.mode != "play": out = "BACK does not go back"
	Settings.head_bob = bob
	for key: String in ["auto_send_voice", "voices", "announcer", "subtitles"]:
		Settings.set(key, true)
	if had: FileAccess.open(Settings.PATH, FileAccess.WRITE).store_buffer(before)
	else: DirAccess.remove_absolute(Settings.PATH)
	tear_down()
	return out

func test_directory_row() -> String:
	set_up()
	hud.open_directory()
	await get_tree().process_frame
	await get_tree().process_frame
	var picked := []
	hud.directory.chosen.connect(func(s: String, w: String) -> void: picked.append([s, w]))
	for r: Dictionary in hud.directory._rows:
		if r["window"] == "bob":
			var at := hud.directory._list.get_global_rect().position + Vector2(120, r["y"] + r["h"] / 2.0 - hud.directory._scroll)
			_click(at)
			var one := picked.size()
			_click(at)
			tear_down()
			if one != 0: return "one click already leaves"
			return "" if picked == [["s1", "bob"]] else "clicks choose %s" % [picked]
	tear_down()
	return "bob is not in the directory"

func test_prompt_and_text_box() -> String:
	set_up()
	Store.prompts["cleo"] = {"window": "cleo", "prompt_id": "p", "kind": "approval", "actions": ["approve", "deny"], "lines": ["x"], "risk": [{"rule": "r", "why": "w"}]}
	look_at_window("cleo")
	tap(KEY_Y)
	var out := await _press_button(hud.prompt, "APPROVE")
	if hud.prompt.state != "ready": out = "a click counts before the panel has stood still"
	for i in 6: await get_tree().process_frame
	pass_time(hud.prompt, 0.6)
	if out == "": out = await _press_button(hud.prompt, "APPROVE")
	if hud.prompt.state != "armed" or not net.all("respond").is_empty(): out = "a click skips the second question"
	pass_time(hud.prompt, 0.6)
	if out == "": out = await _press_button(hud.prompt, "YES")
	if out == "" and net.all("respond") != [["respond", "cleo", "approve", "", ["r"]]]: out = "respond: %s" % [net.all("respond")]
	hud.prompt.close()
	Store.prompts.erase("cleo")
	look_at_window("bob")
	tap(KEY_T)
	type_words("hey")
	if out == "": out = await _press_button(hud.talk, "SEND")
	if out == "" and net.all("say") != [["say", "bob", "hey"]]: out = "SEND: %s" % [net.all("say")]
	tear_down()
	return out

## Clicks at one place, or with a hand that shakes. Gives what left the game.
func _click_on_and_on(at: Vector2, pause: float, shaking := 0.0) -> Array:
	for i in 30:
		_click(at + Vector2(shaking * (i % 2), 0))
		pass_time(hud.prompt, pause)
		for n in 5: await get_tree().process_frame
	return net.calls.filter(func(c: Array) -> bool: return not c[0] in ["peek", "term"])

## Who clicks to read on goes on clicking when the end is there. No yes may slip under the mouse then.
func test_no_yes_slips_under_the_mouse() -> String:
	var out := ""
	var lines: Array = range(60).map(func(i: int) -> String: return "line %d" % i)
	for first: String in ["READ TO THE END FIRST", "ALWAYS…", "Yes, and always", "ANSWER IN WORDS", "TERMINAL", "LATER"]:
		for part: float in [0.05, 0.6]:
			for pause: float in [0.1, 0.7]:
				for risk: Array in [[], [{"rule": "r", "why": "It is risky."}]]:
					set_up()
					Store.prompts["cleo"] = {"window": "cleo", "prompt_id": "p", "kind": "approval", "actions": ["approve", "approve_always", "deny", "choose", "text"], "always": ["Bash(make:*)"], "lines": lines,
						"options": [{"n": 1, "label": "Yes"}, {"n": 2, "label": "Yes, and always", "lasting": true}], "risk": risk}
					look_at_window("cleo")
					tap(KEY_Y)
					for i in 6: await get_tree().process_frame
					if first != "READ TO THE END FIRST": tap(KEY_END)
					pass_time(hud.prompt, 1.1)
					for i in 6: await get_tree().process_frame
					var b := _button(hud.prompt, first)
					var shaking := 30.0 if pause < 0.45 else 0.0
					if b == null:
						out = "no button '%s'" % first
					else:
						var at := b.get_global_rect()
						var said := await _click_on_and_on(at.position + at.size * Vector2(part, 0.5), pause, shaking)
						if not said.is_empty(): out = "clicks on '%s' say %s" % [first, said]
					Store.prompts.clear()
					tear_down()
					if out != "": return out
	# The way back from the second question: a yes comes to lie where STEP BACK was.
	var met := 0
	for quick: bool in [false, true]:
		for more: Array in [[], ["text"], ["choose"], ["choose", "text"]]:
			set_up()
			Store.prompts["cleo"] = {"window": "cleo", "prompt_id": "p", "kind": "approval", "actions": ["approve", "approve_always", "deny"] + more, "always": ["Bash(make:*)"], "lines": ["x"], "options": [{"n": 1, "label": "Yes"}], "risk": []}
			look_at_window("cleo")
			tap(KEY_Y)
			for i in 6: await get_tree().process_frame
			pass_time(hud.prompt, 1.1)
			var yes := _button(hud.prompt, "APPROVE").get_global_rect()
			tap(KEY_P)
			for i in 6: await get_tree().process_frame
			pass_time(hud.prompt, 1.1)
			var both := yes.intersection(_button(hud.prompt, "STEP BACK").get_global_rect())
			if both.has_area():
				met += 1
				var said := await _click_on_and_on(both.position + both.size * Vector2(0.2, 0.5), 0.1 if quick else 0.7, both.size.x * 0.6 if quick else 0.0)
				if hud.prompt.state != "ready" or not said.is_empty(): out = "clicks on STEP BACK, %s, quick %s: %s, %s" % [more, quick, hud.prompt.state, said]
			Store.prompts.clear()
			tear_down()
	return out if met > 0 else "no yes comes to lie there, so this tests nothing"

## DENY comes to lie where ALWAYS… was.
func test_no_no_slips_under_the_mouse() -> String:
	var out := ""
	var met := 0
	for more: Array in [[], ["text"], ["choose"], ["choose", "text"]]:
		set_up()
		Store.prompts["cleo"] = {"window": "cleo", "prompt_id": "p", "kind": "approval", "actions": ["approve", "approve_always", "deny"] + more, "always": ["Bash(make:*)"], "lines": ["x"], "options": [{"n": 1, "label": "Yes"}], "risk": []}
		look_at_window("cleo")
		tap(KEY_Y)
		var rects: Array[Rect2] = []
		for key: String in ["ALWAYS…", "DENY"]:
			for i in 6: await get_tree().process_frame
			pass_time(hud.prompt, 1.1)
			rects.append(_button(hud.prompt, key).get_global_rect())
			tap(KEY_P if key == "ALWAYS…" else KEY_ESCAPE)
		for i in 6: await get_tree().process_frame
		pass_time(hud.prompt, 1.1)
		var both := rects[0].intersection(rects[1])
		if both.has_area():
			met += 1
			var said := await _click_on_and_on(both.get_center(), 0.7)
			if hud.prompt.state != "armed" or not said.is_empty(): out = "clicks on ALWAYS…, %s: %s, %s" % [more, hud.prompt.state, said]
		Store.prompts.clear()
		tear_down()
	return out if met > 0 else "no DENY comes to lie there, so this tests nothing"

## The first click after another program had the screen only brings the game to the front.
func test_a_click_that_brings_the_game_back_is_no_answer() -> String:
	set_up()
	Store.prompts["cleo"] = {"window": "cleo", "prompt_id": "p", "kind": "approval", "actions": ["approve", "deny"], "lines": ["x"], "risk": []}
	look_at_window("cleo")
	tap(KEY_Y)
	for i in 6: await get_tree().process_frame
	pass_time(hud.prompt, 0.6)
	hud.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	pass_time(hud.prompt, 5.0)
	hud.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	var out := await _press_button(hud.prompt, "APPROVE")
	if not net.all("respond").is_empty(): out = "it answers"
	pass_time(hud.prompt, 0.6)
	if out == "": out = await _press_button(hud.prompt, "APPROVE")
	if out == "" and net.all("respond").size() != 1: out = "a second one does not either"
	Store.prompts.erase("cleo")
	tear_down()
	return out
