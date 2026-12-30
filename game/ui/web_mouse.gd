extends Control
## The mouse and the Escape key in a browser, see docs/PROTOCOL.md, "In a browser". A page gets hold of the mouse only after a
## click or a key. Escape always lets go of it, and the page never sees that key.
##
## So the game asks for the mouse again when the person presses something, and wants a click only from those who need one. An
## Escape that the browser kept is pressed once more here, and everybody in the game gets it as usual.

signal left()          ## the mouse went with the whole window: another tab, another program, a question of the browser

const Glass := preload("res://ui/glass.gd")
const Quiet := preload("res://ui/quiet.gd")

const PATIENCE := 0.5  ## seconds for the browser to hand the mouse over
const REST := 1.3      ## seconds after Escape in which it hands over nothing
const FRESH := 4.0     ## seconds in which a click or a key counts for it
const SURE := 0.12     ## seconds until it is clear that the mouse went alone, and not with the window
const IDLE := 3.0      ## seconds without the mouse before we ask for a click, when nobody moves it
const MOVED := 40.0    ## pixels of a mouse that wants to look around
const REFUSED := 2     ## clicks in vain
const KEYS_REFUSED := 3   ## the same for keys. A browser that takes no key for an answer may still take a click
const WHEEL: Array[MouseButton] = [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
const TELLING := 7.0   ## seconds for the words about the other way to look

var ask := _ask_browser      ## a test puts its own here
var holds := _browser_gave
var questioned := func() -> bool: return false   ## the browser has a question of its own on the screen, and it takes the mouse to answer
var low := INF               ## the plate ends above this line

var _watching := Net.user_arg("autoplay") != ""   ## a film: nobody looks around
var _wanted := false
var _held := false
var _away := false           ## the window has no keyboard
var _let_go := false         ## the keys once more, with the next picture
var _ours := true            ## we gave the mouse back ourselves. Then the browser hands it over without a new key
var _fresh := 0.0
var _rest := 0.0
var _gone := -1.0            ## seconds since the mouse went, until SURE
var _asked := -1.0           ## seconds since we asked, -1 when no answer is due
var _by_click := false
var _refusals := 0
var _keys_refused := 0
var _telling := 0.0
var _escape := false         ## it is down. Whoever gets the mouse now loses it at once
var _heard := 0.0            ## the game got an Escape itself just now. Some browsers pass it on
var _since := 0.0
var _moved := 0.0
var _shown := ""
var _shown_low := INF
var _calls: Array[JavaScriptObject] = []   ## the page forgets a listener that nobody keeps

func _init() -> void:
	name = "WebMouse"
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _ready() -> void:
	var page: Variant = JavaScriptBridge.get_interface("window")
	if page == null:
		return
	for word: String in ["blur", "focus"]:
		var call := JavaScriptBridge.create_callback(func(_e: Array) -> void: on_window(word == "blur"))
		_calls.append(call)
		page.addEventListener(word, call)
	# A yes may come after a panel has opened. The engine would not notice: it calls a mouse hidden that is both hidden and held.
	var sheet: Variant = page.document
	var late := JavaScriptBridge.create_callback(func(_e: Array) -> void:
		if not _wanted and sheet.pointerLockElement != null:
			sheet.exitPointerLock())
	_calls.append(late)
	sheet.addEventListener("pointerlockchange", late)

## Captured is what the browser may refuse. Everything else it does.
func want(mode: Input.MouseMode) -> void:
	var on := mode == Input.MOUSE_MODE_CAPTURED
	if not on:
		Input.mouse_mode = mode
	if on == _wanted:
		return
	_wanted = on
	_held = false
	_gone = -1.0
	_asked = -1.0
	_since = 0.0
	_moved = 0.0
	if on:
		_try()
	queue_redraw()

func waits_for_click() -> bool:
	return _is_without() and _asked < 0.0 and _rest <= 0.0 and _refusals < REFUSED and (_moved > MOVED or _since > IDLE and _keys_refused < KEYS_REFUSED)

## What stands on the plate now, or "".
func words() -> String:
	if waits_for_click():
		return "CLICK TO LOOK AROUND"
	return what_looks() if _telling > 0.0 and _is_without() else ""

## What turns the eyes in this browser, for those who tell people about it.
func what_looks() -> String:
	if _refusals < REFUSED and _keys_refused < KEYS_REFUSED:
		return "THE MOUSE LOOKS AROUND"
	var plain := Settings.keys_of("look_left") == Settings.KEYS["look_left"] and Settings.keys_of("look_right") == Settings.KEYS["look_right"]
	return "THE ARROW KEYS LOOK AROUND" if plain else "%s AND %s LOOK AROUND" % [Glass.key_name("look_left"), Glass.key_name("look_right")]

func _is_without() -> bool:
	return _wanted and not _held and not _away and _gone < 0.0 and not _watching

func _ask_browser() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _browser_gave() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

## Asks when there is a chance.
func _try() -> void:
	if _held or _asked >= 0.0 or _rest > 0.0 or _escape or Input.is_physical_key_pressed(KEY_ESCAPE) or not (_ours or _fresh > 0.0):
		return
	if not _by_click and (_refusals >= REFUSED or questioned.call()):
		return
	_ours = false
	_fresh = 0.0
	_asked = 0.0
	ask.call()

func _process(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	_fresh = maxf(_fresh - delta, 0.0)
	_heard = maxf(_heard - delta, 0.0)
	if _let_go:
		# Keys wait in the engine for the next picture, and a repeat among them presses again what the window has just let go.
		_let_go = false
		_tell(true)
		if not _away:
			_tell(false)
	if not _wanted:
		return
	_telling = maxf(_telling - delta, 0.0)
	_since = _since + delta if not _escape else 0.0
	if holds.call():
		_held = true
		_ours = true
		_asked = -1.0
		_gone = -1.0
		_refusals = 0
		_keys_refused = 0
		_by_click = false
	elif _held:
		_lose()
		_gone = 0.0 if _heard <= 0.0 and not _away else -1.0     # with the window it may go half a second later
	elif _gone >= 0.0:
		_gone += delta
		if _gone > SURE:
			_gone = -1.0
			if not questioned.call():     # Firefox takes the mouse for that and leaves us the keyboard
				_press_escape()
	elif _asked >= 0.0:
		_asked += minf(delta, 0.1)      # no answer can come in the middle of a long picture
		if _asked > PATIENCE:
			_asked = -1.0
			if _by_click:
				_refusals += 1
			else:
				_keys_refused += 1
			if _refusals == REFUSED if _by_click else _keys_refused == KEYS_REFUSED:
				_telling = TELLING
			_by_click = false
	else:
		_try()
	if words() != _shown or low != _shown_low:
		queue_redraw()

func _lose() -> void:
	_held = false
	_ours = false
	_rest = REST
	_since = 0.0
	_moved = 0.0
	# Who walks presses the key anew, and with that key the browser gives the mouse back.
	for action in Quiet.MOVES:
		Input.action_release(action)

## The key that the browser kept, for everybody who waits for it.
func _press_escape() -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ESCAPE
		e.physical_keycode = KEY_ESCAPE
		e.pressed = down
		get_viewport().push_input(e)

## The page lost the keyboard, or has it again. The engine tells its programs so, but not in a browser: there a key that was down
## stayed down for good. What it sends elsewhere is sent here, and that lets go of every key, too.
func on_window(away: bool) -> void:
	var had := _wanted and (_held or _gone >= 0.0)
	_away = away
	_escape = false
	if away and had:
		_lose()
		_rest = 0.0      # that was no Escape
		_gone = -1.0
	_let_go = _let_go or away
	_tell(away)
	if away and had:
		left.emit()
	queue_redraw()

func _tell(away: bool) -> void:
	get_tree().notification(NOTIFICATION_APPLICATION_FOCUS_OUT if away else NOTIFICATION_APPLICATION_FOCUS_IN)

func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE):
		_escape = k.pressed
		if k.pressed and not k.echo:
			_heard = PATIENCE
			_gone = -1.0
		return
	if _watching:
		return
	if _away and _wanted and event is InputEventMouseMotion:
		# The arrow goes back to where it was when the browser took it, and nobody has looked that way.
		get_viewport().set_input_as_handled()
		return
	if k and k.pressed and not k.echo:
		_escape = false
		_fresh = FRESH        # _process asks, when the key has not opened a panel
	elif event is InputEventMouseMotion and _is_without():
		_moved += (event as InputEventMouseMotion).relative.length()
	elif event is InputEventMouseButton and event.is_pressed() and not (event as InputEventMouseButton).button_index in WHEEL:
		_escape = false
		_fresh = FRESH
		if _is_without():
			_by_click = true
			_try()
			if _refusals < REFUSED:
				get_viewport().set_input_as_handled()     # it was for the mouse, and hits nothing

func _draw() -> void:
	var text := words()
	_shown = text
	_shown_low = low
	if text == "":
		return
	var font := Glass.RAJ_BOLD
	var wide := Glass.measure(font, text, 26) + 56.0
	var r := Rect2((size.x - wide) * 0.5, minf(size.y * 0.62, low - 54.0), wide, 54.0)
	Glass.plate(self, r, 12.0, Glass.PANEL, Glass.ORANGE)
	Glass.text(self, font, Vector2(r.position.x, r.position.y + 36.0), text, 26, Glass.PALE, HORIZONTAL_ALIGNMENT_CENTER, wide)
