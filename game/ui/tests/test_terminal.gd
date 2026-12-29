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
	Bus.window_removed.emit("ada", "s1")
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
	key(KEY_E)
	key(KEY_E, true, false, true)
	key(KEY_E, false)
	var out := "" if hud.mode == "terminal" and _typed() == "" else "%s, typed '%s'" % [hud.mode, _typed()]
	Store.prompts.erase("ada")
	tear_down()
	return out
