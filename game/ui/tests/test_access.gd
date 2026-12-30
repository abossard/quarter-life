extends "res://ui/tests/rig.gd"
## Everybody can play: large text, own keys, other keyboards, calm mode.

const Glass := preload("res://ui/glass.gd")

## Every page and panel at both ends of the scale, on a small and on a wide screen.
func test_everything_fits_at_every_text_size() -> String:
	var window := get_window()
	var before := window.size
	var out := ""
	for shape: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 768)]:
		window.size = shape
		for scale: float in [0.8, 1.0, 2.0]:
			set_up()
			Settings.text_scale = scale
			hud._on_setting("text_scale")
			await get_tree().process_frame
			for page: String in ["picture", "sound", "access", "keys", "people", "manager", "help", "credits", "leave"]:
				hud.open_menu(page)
				for i in 3:
					await get_tree().process_frame
				out = _off_glass("the page %s at %d %%, %s" % [page, scale * 100, shape], [hud.menu._page], out)
				hud.menu.close()
				hud._leave("menu")
			hud.open_rename("ada")
			for i in 3:
				await get_tree().process_frame
			out = _off_glass("the plate at %d %%, %s" % [scale * 100, shape], [hud.rename._panel], out)
			hud.rename.close()
			hud.open_hire()
			for i in 3:
				await get_tree().process_frame
			out = _off_glass("the hiring at %d %%, %s" % [scale * 100, shape], [hud.hire._panel], out)
			for signed: String in ["yes", "unknown"]:
				var line: String = hud.hire.about({"installed": true, "signed_in": signed})
				if out == "" and Glass.fit(Glass.RAJ, line, 20, (hud.hire._cards["claude"] as Control).size.x - 70.0) != line:
					out = "the price of an agent is cut off at %d %%, %s: %s" % [scale * 100, shape, line]
			hud.hire.close()
			hud.answer.show_answer("ada", {"question": "Is it done?", "text": "The first line.\nThe second line.\nThe third line.\nThe fourth line."})
			for i in 30:
				await get_tree().process_frame
			out = _off_glass("the answer at %d %%, %s" % [scale * 100, shape], [hud.answer._panel], out)
			if out == "" and hud.answer._body.size.y < 60.0:
				out = "the answer at %d %%, %s: only %d of it shows" % [scale * 100, shape, int(hud.answer._body.size.y)]
			hud.answer.close()
			for i in 4:
				await get_tree().process_frame
			Store.prompts["cleo"] = {"prompt_id": "p", "open": true, "kind": "approval", "can_answer": true, "actions": ["approve", "deny"], "options": [], "lines": ["rm -rf build", "git push --force", "make"],
				"risk": [{"rule": "a", "why": "It deletes a folder and all that is in it."}, {"rule": "b", "why": "It rewrites the history of main for everyone."}]}
			hud.prompt.open("cleo")
			for armed in 2:
				for i in 4:
					await get_tree().process_frame
				out = _off_glass("the prompt at %d %%, %s" % [scale * 100, shape], [hud.prompt._panel], out)
				if out == "" and hud.prompt._scroll.size.y < 60.0:
					out = "the prompt at %d %%, %s: only %d of it shows" % [scale * 100, shape, int(hud.prompt._scroll.size.y)]
				hud.prompt._set_state("armed")
			hud.prompt.close()
			tear_down()
			if out != "":
				break
		if out != "":
			break
	Settings.text_scale = 1.0
	window.size = before
	return out

## Panels lie on the glass, and what stands in a page is no wider than the page.
func _off_glass(what: String, panels: Array, already: String) -> String:
	if already != "":
		return already
	var glass := Rect2(Vector2.ZERO, hud.root.size).grow(1.0)
	for p: Control in panels:
		var r := Rect2(p.position, p.size)
		if p.get_parent() != hud.root:
			r = hud.root.get_global_transform().affine_inverse() * p.get_global_rect()
		if not glass.encloses(r):
			return "%s: %s is not on the glass of %s" % [what, r, hud.root.size]
		for l: Control in p.find_children("*", "Label", true, false) + p.find_children("*", "Button", true, false):
			if not l.is_visible_in_tree() or l.size.x <= 0.0:
				continue
			var inner := l.get_global_rect()
			var outer := p.get_global_rect().grow(2.0)
			if inner.position.x < outer.position.x or inner.end.x > outer.end.x:
				return "%s: '%s' sticks out, %s of %s" % [what, str(l.get("text")).left(40), inner, outer]
	return ""

func test_a_key_can_be_given_away_and_comes_back() -> String:
	var was := Settings._keys.duplicate(true)
	var loser := Settings.bind("listen", 0, KEY_G)
	var out := ""
	if loser != "call_manager": out = "nobody is told who lost the key: '%s'" % loser
	if Settings.key_name("listen") != "G" or Settings.key_name("call_manager") != "?": out = "%s, %s" % [Settings.key_name("listen"), Settings.key_name("call_manager")]
	var e := InputEventKey.new()
	e.physical_keycode = KEY_G
	e.pressed = true
	if not e.is_action_pressed("listen") or e.is_action_pressed("call_manager"): out = "the game does not follow"
	if Settings.bind("listen", 0, KEY_ESCAPE) != "menu" or Settings.key_name("menu") != "ESC": out = "the menu can be locked away"
	Settings.reset_keys()
	if Settings._keys != was: out = "reset does not bring them back"
	return out

## Y and Z change places on a German or Swiss keyboard; approve is Y wherever that is printed.
func test_labels_follow_the_keyboard() -> String:
	var usual: Callable = Settings.layout
	var mac: bool = Settings.mac
	Settings.layout = func(code: int) -> int: return {KEY_Y: KEY_Z, KEY_Z: KEY_Y}.get(code, code)
	Settings.reset_keys()
	var out := ""
	if Settings.keys_of("approve") != [KEY_Z] or Settings.key_name("approve") != "Y": out = "approve lies on %s and is called %s" % [Settings.keys_of("approve"), Settings.key_name("approve")]
	var undo := Settings.key_name("undo")
	Settings.mac = not mac
	if [undo, Settings.key_name("undo")] != (["CMD+Z", "CTRL+Z"] if mac else ["CTRL+Z", "CMD+Z"]): out = "undo is called %s, and on another machine %s" % [undo, Settings.key_name("undo")]
	Settings.mac = mac
	# A French one: walking stays where the hand is, and is shown as Z Q S D.
	Settings.layout = func(code: int) -> int: return {KEY_Q: KEY_A, KEY_A: KEY_Q, KEY_W: KEY_Z, KEY_Z: KEY_W}.get(code, code)
	Settings.reset_keys()
	if Settings.keys_of("move_forward") != [KEY_W] or Settings.key_name("move_forward") != "Z": out = "forward is %s" % Settings.key_name("move_forward")
	Settings.mac = true
	if Settings.key_label(KEY_META) != "CMD" or Settings.key_label(KEY_ALT) != "OPTION": out = "a Mac has no key called %s" % Settings.key_label(KEY_META)
	Settings.reset_keys()
	if KEY_CTRL in Settings.keys_of("crouch"): out = "Control and an arrow change the desktop of a Mac"
	Settings.mac = mac
	Settings.layout = usual
	Settings.reset_keys()
	return out

func test_the_capture_of_a_key_on_its_page() -> String:
	set_up()
	hud.open_menu("keys")
	await get_tree().process_frame
	var page: Node = hud.menu.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("is_waiting"))[0]
	var buttons := page.find_children("*", "Button", true, false) if page.get_child_count() > 0 else []
	if buttons.is_empty():
		buttons = hud.menu._page.find_children("*", "Button", true, false)
	var mine := buttons.filter(func(b: Button) -> bool: return b.text == "L")
	var out := ""
	if mine.is_empty():
		out = "no button shows the key L"
	else:
		(mine[0] as Button).pressed.emit()
		if not page.is_waiting(): out = "a click on a key does not wait for another"
		tap(KEY_K)
		if Settings.key_name("listen") != "K" or page.is_waiting(): out = "listen lies on %s" % Settings.key_name("listen")
	# Whoever reads CTRL+Z holds Control down first, and that is not the key.
	var crouch: Array = Settings.keys_of("crouch").duplicate()
	(page.controls["undo0"] as Button).pressed.emit()
	for key: Key in [KEY_CTRL, KEY_META, KEY_U]:
		tap(key)
	if Settings.keys_of("undo") != [KEY_U] or Settings.keys_of("crouch") != crouch: out = "undo lies on %s, crouch on %s" % [Settings.keys_of("undo"), Settings.keys_of("crouch")]
	Settings.reset_keys()
	tear_down()
	return out

func test_a_name_on_the_card_is_never_cut_for_the_state() -> String:
	var card := preload("res://ui/visor/card.gd")
	for inner: float in [256.0, 296.0, 396.0]:
		for title: String in ["Bo", "Ada Rebound", "Ingrid Formwerk", "Tomasz Stopwatch"]:
			for label: String in ["WORKING", "NEEDS YOU"]:
				var h: Dictionary = card.name_beside(title, label, "12 min", inner)
				var wide := Glass.measure(Glass.RAJ_BOLD, h["title"], h["px"]) + (0.0 if h["below"] else card._chip_width(h["tag"]) + 12.0)
				if h["title"] != title.to_upper() or not (h["tag"] as String).begins_with(label):
					return "%s, %s at %d: %s" % [title, label, inner, h]
				if wide > inner:
					return "%s runs into %s at %d" % [title, label, inner]
	return ""

func test_each_state_has_its_own_word() -> String:
	var words := {}
	for s: String in ["working", "needs_input", "idle", "done", "errored", "asleep", "unknown"]:
		words[Glass.state_label(s)] = s
	return "" if words.size() == 7 and not words.has("") else "%s" % [words]

func test_a_long_reason_takes_rows() -> String:
	var said := "Ada Rebound keeps hands off: a deploy is running and nobody may touch it before it is done"
	var rows := Glass.rows(Glass.RAJ_BOLD, said, 24, 420.0, 3)
	if " ".join(rows) != said:
		return "words are lost: %s" % [rows]
	for r in rows:
		if Glass.measure(Glass.RAJ_BOLD, r, 24) > 420.0:
			return "a row is too wide: %s" % r
	var cut := Glass.rows(Glass.RAJ_BOLD, said, 24, 200.0, 2)
	return "" if cut.size() == 2 and cut[1].ends_with("…") else "what does not fit is not marked: %s" % [cut]

## A key that the person chose before there was an "always allow" stays theirs.
func test_a_new_action_takes_no_key_of_the_person() -> String:
	var was: Dictionary = Settings._keys.duplicate(true)
	var out := ""
	if Settings.keys_of("approve_always") != [KEY_P]: out = "always lies on %s" % [Settings.keys_of("approve_always")]
	for action: String in Settings.KEYS:
		if action != "approve_always" and KEY_P in Settings.KEYS[action]: out = "P is also for %s" % action
	Settings._keys["listen"] = [KEY_P]
	Settings._yield_keys()
	if Settings.keys_of("listen") != [KEY_P] or KEY_P in Settings.keys_of("approve_always"): out = "listen %s, always %s" % [Settings.keys_of("listen"), Settings.keys_of("approve_always")]
	Settings._keys = was
	Settings._register()
	return out
