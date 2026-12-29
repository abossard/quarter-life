extends "res://ui/tests/rig.gd"
## Sitting at a terminal: every key is the pane's, and only a held Escape is yours.

const ESC := "\u001b"

func _sit() -> void:
	var ws := Workstation.new()
	level.add_child(ws)
	ws.setup(Store.window("ada"), Color.ORANGE)
	level.desks["ada"] = ws
	look_at_window("ada")
	key(KEY_E)

func _typed() -> String:
	return "".join(PackedStringArray(net.all("term").map(func(c: Array) -> String: return c[2])))

func test_keys_go_to_the_pane() -> String:
	set_up()
	_sit()
	var out := ""
	if hud.mode != "terminal" or not player.is_held(): out = "E does not sit down"
	key(KEY_E, true, false, true)
	key(KEY_E, false)
	if _typed() != "": out = "the E that opened it was typed: '%s'" % _typed()
	# These all mean something in the game.
	for k: Key in [KEY_E, KEY_V, KEY_T, KEY_Y, KEY_1, KEY_TAB, KEY_UP]:
		tap(k)
	if _typed() != "evty1\t" + ESC + "[A": out = "typed %s" % _typed().c_escape()
	if hud.mode != "terminal" or not net.all("voice_begin").is_empty(): out = "a key did something in the game"
	if net.all("term").any(func(c: Array) -> bool: return c[1] != "ada"): out = "the wrong pane"
	tear_down()
	return out

func test_escape_tapped_and_held() -> String:
	set_up()
	_sit()
	key(KEY_E, false)
	var out := ""
	key(KEY_ESCAPE)
	pass_time(hud.terminal, 0.1)
	key(KEY_ESCAPE, false)
	if _typed() != ESC or not hud.terminal.is_open(): out = "a tap: '%s'" % _typed().c_escape()
	key(KEY_ESCAPE)
	for i in 5:
		key(KEY_ESCAPE, true, false, true)
		pass_time(hud.terminal, 0.2)
	key(KEY_ESCAPE, false)
	if hud.terminal.is_open() or hud.mode != "play" or player.is_held(): out = "holding Escape does not leave"
	if _typed() != ESC: out = "holding Escape typed something"
	tear_down()
	return out

func test_leaves_when_the_pane_is_gone() -> String:
	set_up()
	_sit()
	closes("ada")
	var out := "" if hud.mode == "play" and not hud.terminal.is_open() else "still sitting at a pane that is gone"
	tear_down()
	return out

func test_the_e_of_a_prompt_is_not_typed() -> String:
	set_up()
	_sit()
	key(KEY_E, false)
	hud.terminal.close()
	Store.prompts["ada"] = {"window": "ada", "prompt_id": "p", "actions": ["approve"], "lines": ["x"], "risk": []}
	tap(KEY_Y)
	pass_time(hud.prompt, 0.6)
	key(KEY_E)
	key(KEY_E, true, false, true)
	key(KEY_E, false)
	var out := "" if hud.mode == "terminal" and _typed() == "" else "%s, typed '%s'" % [hud.mode, _typed()]
	# It was the first letter of a sentence, and the pane asks something that a 1 would answer.
	for c in "ither 1 or 2":
		type_words(c)
		hud.terminal._process(0.2)
	if out == "" and _typed() != "": out = "the rest of a sentence went to the question: '%s'" % _typed()
	pass_time(hud.terminal, 0.5)
	tap(KEY_1)
	if out == "" and _typed() != "1": out = "the pane takes no keys: '%s'" % _typed()
	Store.prompts.erase("ada")
	tear_down()
	return out

func test_the_book_of_the_manager_is_only_for_reading() -> String:
	set_up()
	var ws := Workstation.new()
	level.add_child(ws)
	ws.setup(ManagerOffice.desk_window(), Color.ORANGE)
	level.desks["manager"] = ws
	look_at_window("manager")
	tap(KEY_E)
	var out := "" if hud.mode == "terminal" else "one cannot sit down at the desk of the manager"
	tap(KEY_L)
	if not net.all("term").is_empty(): out = "keys go to a pane that is not there"
	hud.terminal.close()
	Store.manager["mode"] = "agent"
	tap(KEY_E)
	tap(KEY_L)
	if net.all("term") != [["term", "manager", "l"]]: out = "a hired manager has a pane: %s" % [net.all("term")]
	hud.terminal.close()
	Store.manager["mode"] = "off"
	tap(KEY_E)
	if hud.mode != "play": out = "a dark screen opens"
	tear_down()
	return out

func test_what_was_meant_for_a_pane_that_closed_goes_nowhere() -> String:
	set_up()
	_sit()
	key(KEY_E, false)
	type_words("make te")
	closes("ada")
	look_at_window("bob")
	var before := net.calls.size()
	for c in "st && run it, or type exit":
		type_words(c)
		hud.quiet._process(0.7)
	var out := "" if hud.mode == "play" and net.calls.size() == before and not player.flashlight.visible else "the letters went to the game: %s, %s" % [hud.mode, net.calls.slice(before)]
	tear_down()
	return out

## ESC is a no to most dialogs. Tapped by somebody who wanted to close another panel, it must not be one.
func test_an_escape_right_after_sitting_down_is_no_answer() -> String:
	var out := ""
	for known: bool in [true, false]:   # the bridge has told of the prompt already, or only of the state
		set_up()
		Store.agent("ada")["state"] = "needs_input"
		if known: Store.prompts["ada"] = {"window": "ada", "prompt_id": "p", "actions": ["deny"], "lines": ["x"], "risk": []}
		_sit()
		key(KEY_E, false)
		for i in 3:
			tap(KEY_ESCAPE)
			hud.terminal._process(0.2)
		tap(KEY_1)
		if _typed() != "" or hud.mode != "terminal": out = "known %s: '%s' goes to the question" % [known, _typed().c_escape()]
		pass_time(hud.terminal, 0.5)
		tap(KEY_ESCAPE)
		if out == "" and _typed() != "\u001b": out = "ESC does not work any more: '%s'" % _typed().c_escape()
		key(KEY_ESCAPE)
		pass_time(hud.terminal, 1.0)
		if out == "" and hud.mode != "play": out = "ESC does not lead out any more"
		Store.prompts.erase("ada")
		tear_down()
	return out

## The visor is dark while one types. What goes wrong then has to be seen here.
func test_what_goes_wrong_is_told_at_the_terminal() -> String:
	set_up()
	_sit()
	var news := hud.terminal.news
	var out := ""
	pass_time(hud, 0.1)
	Bus.notice.emit("info", "Loading voices 40%", 0.4)
	Bus.notice.emit("warn", "The daemon does not answer.", -1.0)
	pass_time(news, 1.0)
	pass_time(hud.toasts, 60.0)
	var shown := news._list.filter(news._is_mine)
	if news.modulate.a < 1.0 or not news.is_visible_in_tree() or shown.size() != 1 or shown[0]["text"] != "The daemon does not answer.": out = "at the terminal: %s" % [shown]
	if hud.toasts._list.size() != 2 or hud.toasts._list.any(func(t: Dictionary) -> bool: return t["age"] > 2.0): out = "the visor's messages do not wait: %s" % [hud.toasts._list]
	# What was read there is not told again, and what was not is told now.
	pass_time(news, 6.0)
	if hud.toasts._list.size() != 1 or hud.toasts._list[0]["level"] != "info": out = "left over: %s" % [hud.toasts._list]
	Bus.window_removed.emit("ada", "s1")
	pass_time(news, 0.5)
	if hud.toasts._list[0]["text"] != "That pane has moved to another room" or news.modulate.a > 0.0: out = "nobody says why the terminal closed"
	tear_down()
	return out

func test_says_when_the_line_is_dead() -> String:
	set_up()
	_sit()
	var out := "" if hud.terminal.has_line() else "dead from the start"
	Bus.disconnected.emit("test")
	if hud.terminal.has_line(): out = "it does not see that the bridge is gone"
	Bus.connected.emit({})
	Store.hello["tuios"] = {"connected": false}
	if hud.terminal.has_line(): out = "it does not see that the daemon is gone"
	Store.hello["tuios"] = {"connected": true}
	if not hud.terminal.has_line(): out = "the line is back"
	tear_down()
	return out

## With an input method on, a Mac tells that a held letter repeats, but not which one it is.
func test_a_held_key_repeats() -> String:
	set_up()
	_sit()
	key(KEY_E, false)
	var press := func(code: Key, unicode: int, echo: bool) -> void:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.unicode = unicode
		e.pressed = true
		e.echo = echo
		get_viewport().push_input(e, true)
	press.call(KEY_J, 0x6A, false)
	press.call(KEY_J, 0, true)
	press.call(KEY_J, 0, true)
	press.call(KEY_K, 0, true)
	press.call(KEY_K, 0x6B, false)
	press.call(KEY_K, 0x6B, true)
	# A dead key, and what came of it: a key without a name.
	press.call(KEY_N, 0, false)
	press.call(KEY_NONE, 0xF1, false)
	var out := "" if _typed() == "jjjkkñ" else "typed '%s'" % _typed()
	tear_down()
	return out

## Of two letters in one frame a Mac with an input method sends a nameless key without a character in between.
func test_the_e_that_is_held_is_not_typed_on_a_mac() -> String:
	set_up()
	_sit()
	for i in 3:
		key(KEY_E, true, false, true)
		var nothing := InputEventKey.new()
		nothing.pressed = true
		nothing.echo = true
		get_viewport().push_input(nothing, true)
	key(KEY_E, false)
	tap(KEY_E)
	var out := "" if _typed() == "e" else "typed '%s'" % _typed()
	tear_down()
	return out

## Dead keys and input methods work only while the system knows that somebody writes.
func test_the_system_knows_that_one_writes() -> String:
	set_up()
	var t := hud.terminal
	var told: Array[bool] = []
	t.ime = func(on: bool) -> void: told.append(on)
	_sit()
	var out := "" if told == [true] else "at first %s" % [told]
	pass_time(t, 1.0)
	if out == "" and (told.size() < 4 or told.has(false)): out = "X11 heard %s" % [told]
	t._composing = "ni"
	told.clear()
	pass_time(t, 1.0)
	if out == "" and not told.is_empty(): out = "disturbed in the middle of a word"
	t._composing = ""
	t.close()
	pass_time(t, 1.0)
	if out == "" and told != [false]: out = "after getting up %s" % [told]
	told.clear()
	t.open("manager")
	pass_time(t, 1.0)
	if out == "" and told.has(true): out = "one writes into the book"
	t.close()
	tear_down()
	return out
