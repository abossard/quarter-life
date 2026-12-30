extends "res://ui/tests/rig.gd"
## The mouse and Escape in a browser, which keeps some of what a person does for itself.

var _has := false      ## the page has the mouse
var _gives := true     ## the browser hands it over when it is asked
var _asked := 0

## The game as in a browser, and the mouse is in the hands of the page.
func _open() -> void:
	Settings.web = true
	set_up()
	_has = true
	_gives = true
	_asked = 0
	hud.web_mouse.holds = func() -> bool:
		_has = _has and hud.web_mouse._wanted
		return _has
	hud.web_mouse.ask = func() -> void:
		_asked += 1
		_has = _gives
	_pass(0.1)

func _close(out: String) -> String:
	tear_down()
	Settings.web = false
	return out

func _pass(seconds: float) -> void:
	pass_time(hud.web_mouse, seconds)

## The browser takes this one, and all that the page notices is that the mouse is gone.
func _kept_escape() -> void:
	_has = false
	_pass(0.3)

func _sit() -> void:
	var ws := Workstation.new()
	level.add_child(ws)
	ws.setup(Store.window("ada"), Color.ORANGE)
	level.desks["ada"] = ws
	look_at_window("ada")
	tap(KEY_E)

func test_one_gets_out_of_a_terminal() -> String:
	_open()
	_sit()
	_pass(4.0)
	var out := ""
	if hud.web_mouse.holds.call(): out = "the browser still has the mouse, and will keep Escape"
	if hud.web_mouse.words() != "": out = "'%s' lies over the terminal" % hud.web_mouse.words()
	tap(KEY_ESCAPE)
	if net.all("term") != [["term", "ada", "\u001b"]] or hud.mode != "terminal": out = "a tap is not for the pane: %s" % [net.all("term")]
	# The browser was not done with the mouse yet: only what repeats arrives.
	for i in 8:
		key(KEY_ESCAPE, true, false, true)
		pass_time(hud.terminal, 0.1)
	if hud.mode != "play": out = "holding Escape does not lead out"
	_pass(1.0)
	if _asked != 0: out = "the mouse comes back while Escape is down, and with that it goes again"
	key(KEY_ESCAPE, false)
	_pass(0.1)
	if not _has or hud.mode != "play" or net.all("term").size() != 1: out = "afterwards: mouse %s, %s, %s" % [_has, hud.mode, net.all("term")]
	return _close(out)

func test_a_kept_escape_does_what_the_screen_says() -> String:
	_open()
	var out := ""
	hud.welcome.open()
	hud.answer.show_answer("ada", {"text": "Done.", "prompt": "Well?"})
	_kept_escape()
	if hud.answer.is_open() or not hud.welcome.is_open() or hud.mode != "play": out = "it does not close the answer alone"
	tap(KEY_W)
	_pass(1.5)
	if not _has: out = "the mouse does not come back with the next key"
	_kept_escape()
	if hud.welcome.is_open() or hud.mode != "play": out = "it does not skip the strip"
	tap(KEY_W)
	_pass(1.5)
	key(KEY_G)
	_kept_escape()
	if recorder.recording or hud.mode != "play": out = "it does not call off the call"
	tap(KEY_W)
	_pass(1.5)
	_kept_escape()
	if hud.mode != "menu": out = "with nothing open it does not bring the menu"
	return _close(out)

## Some browsers let the page have it all the same. Then it counts once.
func test_an_escape_that_arrives_counts_once() -> String:
	_open()
	hud.welcome.open()
	tap(KEY_ESCAPE)
	_kept_escape()
	return _close("" if not hud.welcome.is_open() and hud.mode == "play" else "the strip and %s" % hud.mode)

func test_a_click_is_asked_for_only_from_who_needs_it() -> String:
	_open()
	hud.welcome.open()
	_kept_escape()
	var out := ""
	tap(KEY_W)
	_pass(0.5)
	if _asked != 0: out = "it asks while the browser refuses anyway"
	_pass(1.0)
	if _asked != 1 or not _has or hud.web_mouse.words() != "": out = "walking on: asked %d times, '%s'" % [_asked, hud.web_mouse.words()]
	_has = false
	hud.web_mouse.on_window(true)
	hud.web_mouse.on_window(false)
	tap(KEY_ESCAPE)
	_pass(1.5)
	if _asked != 1 or hud.web_mouse.words() != "": out = "at once: asked %d times, '%s'" % [_asked, hud.web_mouse.words()]
	var m := InputEventMouseMotion.new()
	m.relative = Vector2(60, 0)
	get_viewport().push_input(m, true)
	if not "CLICK" in hud.web_mouse.words(): out = "who moves the mouse does not hear of the click"
	return _close(out)

func test_a_browser_that_never_gives_the_mouse() -> String:
	_open()
	_gives = false
	hud.welcome.open()
	_kept_escape()
	_pass(5.0)
	var out := ""
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	for i in 2:
		if not "CLICK" in hud.web_mouse.words(): out = "before click %d: '%s'" % [i, hud.web_mouse.words()]
		if not "MOUSE" in hud.welcome._foot(): out = "the first steps give the mouse up too early: '%s'" % hud.welcome._foot()
		get_viewport().push_input(click, true)
		_pass(1.0)
	if not "ARROW KEYS" in hud.web_mouse.words(): out = "nobody hears of the arrow keys: '%s'" % hud.web_mouse.words()
	var before := _asked
	tap(KEY_W)
	_pass(10.0)
	if hud.web_mouse.words() != "" or _asked != before: out = "it goes on about it: '%s', asked %d times" % [hud.web_mouse.words(), _asked]
	if not "ARROW KEYS" in hud.welcome._foot(): out = "the first steps praise a mouse that does nothing: '%s'" % hud.welcome._foot()
	# One of the first two came too early, or the person has allowed it by now.
	_gives = true
	get_viewport().push_input(click, true)
	_pass(0.1)
	if not _has: out = "a click does not help any more"
	if not "MOUSE" in hud.welcome._foot(): out = "the mouse is back, and the first steps say '%s'" % hud.welcome._foot()
	return _close(out)

## The plate has nothing to say to who reads.
func test_the_plate_covers_nobodys_words() -> String:
	_open()
	hud.welcome.open()
	_kept_escape()
	_pass(5.0)
	Bus.subtitle.emit("Odile Marchetti", "Good evening. I run this place, as far as it lets itself be run. Walk about, talk to anybody, sit down where you like. If you need me, call me on the radio.", 9.0, Color.ORANGE)
	hud._process(0.02)
	return _close("" if hud.web_mouse.low < hud.subtitles.top() else "it may go down to %d, and the words begin at %d" % [hud.web_mouse.low, hud.subtitles.top()])

## Without this the engine never lets go of a key whose release went to another window.
func test_who_leaves_the_window_does_not_walk_on() -> String:
	_open()
	var e := InputEventKey.new()
	e.keycode = KEY_W
	e.physical_keycode = KEY_W
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	var out := "" if Input.is_action_pressed("move_forward") else "the test holds no key"
	hud.web_mouse.on_window(true)
	if Input.is_action_pressed("move_forward") or Input.is_physical_key_pressed(KEY_W): out = "W stays down"
	if hud.mode != "menu": out = "the way back is not the menu: %s" % hud.mode
	# What the engine still had in its hands when the window went.
	var again := e.duplicate() as InputEventKey
	again.echo = true
	Input.parse_input_event(again)
	Input.flush_buffered_events()
	_pass(0.1)
	if Input.is_action_pressed("move_forward"): out = "a repeat presses W for good"
	hud.web_mouse.on_window(false)
	_pass(0.5)
	if hud.mode != "menu": out = "the window counts as an Escape: %s" % hud.mode
	hud.menu.close()
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	_pass(0.1)
	_kept_escape()
	if Input.is_action_pressed("move_forward"): out = "W stays down when the mouse goes"
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	return _close(out)

## The browser's question whether it may listen takes the keyboard. The menu would cover why.
func test_the_question_for_the_microphone_brings_no_menu() -> String:
	_open()
	key(KEY_G)
	recorder.ear = "asking"
	hud.web_mouse.on_window(true)
	_pass(0.5)       # the mouse goes later than the keyboard
	_has = false
	_pass(1.0)
	var out := "" if hud.mode == "play" and hud.radio.state == "refused" and not recorder.recording else "%s, %s" % [hud.mode, hud.radio.state]
	hud.web_mouse.on_window(false)
	return _close(out)

## Firefox leaves the keyboard with the page, and takes only the mouse.
## When the browser takes the mouse, it puts the arrow back where it was, and tells that as a long way of the mouse.
func test_the_question_for_the_microphone_turns_no_head() -> String:
	_open()
	recorder.ear = "asking"
	var met := []
	var look := Looker.new()
	look.met = met
	add_child(look)
	move_child(look, 0)      # it is asked last
	var out := ""
	for away: bool in [true, false]:
		hud.web_mouse.on_window(away)
		met.clear()
		var m := InputEventMouseMotion.new()
		m.relative = Vector2(-495, 22)
		get_viewport().push_input(m, true)
		if met.is_empty() != away: out = "away %s: %d ways of the mouse reach the player" % [away, met.size()]
	look.free()
	return _close(out)

class Looker extends Node:
	var met: Array
	func _input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			met.append(e)

func test_the_question_for_the_microphone_takes_only_the_mouse() -> String:
	_open()
	key(KEY_G)
	recorder.ear = "asking"
	_kept_escape()
	var out := "" if hud.radio.state == "opening" else "it counts as an Escape: %s" % hud.radio.state
	key(KEY_G, false)
	if hud.radio.state != "refused": out = "nobody hears of the question: '%s'" % hud.radio.state
	tap(KEY_W)
	_pass(3.0)
	if _has: out = "a key takes the mouse away from who wants to answer"
	recorder.ear = ""
	tap(KEY_W)
	_pass(0.1)
	if not _has: out = "the mouse does not come back after the answer"
	return _close(out)

func _press_button(button: MouseButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		get_viewport().push_input(e, true)

## No browser hands the mouse over for the wheel, and it has something to turn.
func test_the_wheel_is_no_click() -> String:
	_open()
	hud.welcome.open()
	_kept_escape()
	_gives = false
	_pass(5.0)
	hud.answer.show_answer("ada", {"text": "One more line.\n".repeat(200), "prompt": "Well?"})
	await get_tree().process_frame
	await get_tree().process_frame
	for i in 3:
		_press_button(MOUSE_BUTTON_WHEEL_DOWN)
		_pass(1.0)
	var out := ""
	if _asked != 0 or not "CLICK" in hud.web_mouse.words(): out = "it counts as a click: asked %d times, '%s'" % [_asked, hud.web_mouse.words()]
	if hud.answer._body.get_v_scroll_bar().value == 0.0: out = "the answer does not turn"
	return _close(out)

## Who has only a keyboard cannot click, and nobody blinks at them with every key.
func test_a_keyboard_alone_and_a_browser_that_never_gives_the_mouse() -> String:
	_open()
	_gives = false
	hud.welcome.open()
	_kept_escape()
	_pass(5.0)
	var out := ""
	var said := {}
	for i in 40:
		tap(KEY_W)
		_pass(1.0)
		said[hud.web_mouse.words()] = i
	if hud.web_mouse.words() != "" or not "THE ARROW KEYS LOOK AROUND" in said: out = "%s, now '%s'" % [said, hud.web_mouse.words()]
	return _close(out)

## One click that worked, long ago, is no click in vain.
func test_a_click_that_worked_is_forgotten() -> String:
	_open()
	hud.welcome.open()
	_kept_escape()
	_pass(2.0)
	_press_button(MOUSE_BUTTON_LEFT)
	_pass(0.2)
	var out := "" if _has else "a click does not bring the mouse"
	hud.welcome.open()
	_kept_escape()
	_pass(2.0)
	_gives = false
	tap(KEY_W)
	_pass(1.0)
	_press_button(MOUSE_BUTTON_LEFT)
	_pass(4.0)
	if not "CLICK" in hud.web_mouse.words(): out = "it gives up after one click: '%s'" % hud.web_mouse.words()
	return _close(out)
