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
