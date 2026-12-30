class_name Hud
extends CanvasLayer
## Everything drawn over the game. Owner: player module.
##
## The visor (marks on glass) is always there. One panel at a time may take the keys: talking, a prompt, a terminal,
## the directory, a menu, the loading drawing… `mode` says which; the player stands still in all but "play". The line to
## the manager is no such panel: you walk on while you speak.
##
## Everything lies on `root`, which is smaller than the screen by Settings.text_scale and drawn larger by it.

signal entered()             ## the loading drawing is gone and the person can move
signal play_pressed()        ## in the title menu

const Glass := preload("res://ui/glass.gd")
const Words := preload("res://ui/words.gd")
const Crosshair := preload("res://ui/visor/crosshair.gd")
const Compass := preload("res://ui/visor/compass.gd")
const Place := preload("res://ui/visor/place.gd")
const Counters := preload("res://ui/visor/counters.gd")
const Calls := preload("res://ui/visor/calls.gd")
const Toasts := preload("res://ui/visor/toasts.gd")
const Subtitles := preload("res://ui/visor/subtitles.gd")
const Hints := preload("res://ui/visor/hints.gd")
const Entrance := preload("res://ui/visor/entrance.gd")
const Card := preload("res://ui/visor/card.gd")
const Errands := preload("res://ui/visor/errands.gd")
const Talk := preload("res://ui/panels/talk.gd")
const Prompt := preload("res://ui/panels/prompt.gd")
const Answer := preload("res://ui/panels/answer.gd")
const Terminal := preload("res://ui/panels/terminal.gd")
const Directory := preload("res://ui/panels/directory.gd")
const Menu := preload("res://ui/panels/menu.gd")
const Loading := preload("res://ui/panels/loading.gd")
const Radio := preload("res://ui/panels/radio.gd")
const Rename := preload("res://ui/panels/rename.gd")
const Hire := preload("res://ui/panels/hire.gd")
const Welcome := preload("res://ui/panels/welcome.gd")
const Ticker := preload("res://ui/visor/ticker.gd")
const Quiet := preload("res://ui/quiet.gd")
const WebMouse := preload("res://ui/web_mouse.gd")

const INTERRUPT_HOLD := 1.0
const TERMINAL_MARGIN := 1.1  ## how much more than the terminal's glass you see at it
const NEAR := 9.0            ## metres within which an answer opens by itself

## Set these after creation; without them the HUD looks for them in the tree.
var player: Player: get = _get_player
var level: Level: get = _get_level

var net: Object = Net        ## a test puts its own here
var mode := "play"           ## "play" | "talk" | "prompt" | "terminal" | "directory" | "menu" | "loading" | "rename" | "hire"
var target := {"kind": ""}

var root := Control.new()
var visor := Control.new()
var rim := ColorRect.new()
var crosshair := Crosshair.new()
var compass := Compass.new()
var place := Place.new()
var counters := Counters.new()
var calls := Calls.new()
var toasts := Toasts.new()
var subtitles := Subtitles.new()
var hints := Hints.new()
var entrance := Entrance.new()
var card := Card.new()
var errands := Errands.new()
var ticker := Ticker.new()
var talk := Talk.new()
var prompt := Prompt.new()
var answer := Answer.new()
var terminal := Terminal.new()
var directory := Directory.new()
var menu := Menu.new()
var loading := Loading.new()
var radio := Radio.new()
var rename := Rename.new()
var hire := Hire.new()
var welcome := Welcome.new()
var fader := ColorRect.new()
var quiet := Quiet.new()
var web_mouse: WebMouse       ## only in a browser, where the mouse has its own rules

var _marks := ShaderMaterial.new()
var _glass := ShaderMaterial.new()
var _power := 1.0
var _power_goal := 1.0
var _sway := Vector2.ZERO
var _look := Vector2.ZERO
var _alarm := 0.0
var _interrupt := -1.0
var told_elsewhere := {}     ## requests whose failure somebody else tells the person
var _studio_pointer := false
var _unread := {}            ## window -> answer that has not been opened
var _travelling := false
var _line_key := "call_manager"   ## the action that opened the line to the manager

func _init() -> void:
	layer = 10

func _ready() -> void:
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_fit_text()
	get_viewport().size_changed.connect(_fit_text)
	Settings.changed.connect(_on_setting)
	visor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.shader = preload("res://ui/visor/marks.gdshader")
	visor.material = _marks
	_glass.shader = preload("res://ui/visor/rim.gdshader")
	rim.material = _glass
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rim)
	root.add_child(visor)
	terminal.news.twin_of = toasts
	for m: Control in [compass, place, counters, calls, errands, ticker, toasts, card, hints, entrance, crosshair]:
		m.set("hud", self)
		visor.add_child(m)
	# Not on the visor, which goes dark at a terminal: people still speak then.
	subtitles.use_parent_material = false
	subtitles.hud = self
	root.add_child(subtitles)
	radio.recorder = talk.recorder
	for p: Control in [answer, terminal, radio, talk, prompt, rename, hire, welcome, directory, menu]:
		root.add_child(p)
	if Settings.web:
		web_mouse = WebMouse.new()
		web_mouse.questioned = talk.recorder.is_asked_about
		web_mouse.left.connect(func() -> void:
			if mode == "play" and not talk.recorder.is_asked_about():     # that question is not to be covered
				open_menu())
		root.add_child(web_mouse)
	add_child(loading)   # a drawing for the whole sheet; it takes the text scale itself
	fader.color = Color.BLACK
	fader.modulate.a = 0.0
	fader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fader)
	add_child(quiet)
	menu.recorder = talk.recorder
	menu.ear = radio.detector
	menu.hire_wanted.connect(func() -> void:
		_leave("menu")
		open_hire())
	for o: Object in [talk, prompt, terminal, radio, rename, hire, menu]:
		o.set("net", net)
	talk.started.connect(_on_talk_started)
	talk.ended.connect(_on_talk_ended)
	talk.sent.connect(func(req: String, window: String, text: String) -> void:
		if window == "manager":
			radio.await_answer(req, text)
		else:
			errands.track(req, window, text))
	radio.started.connect(func() -> void: Bus.talk_started.emit("manager"))
	radio.ended.connect(func() -> void: Bus.talk_ended.emit("manager"))
	rename.closed.connect(_leave.bind("rename"))
	hire.closed.connect(_leave.bind("hire"))
	prompt.opened.connect(func(w: String) -> void:
		_enter("prompt")
		Bus.talk_started.emit(w))
	prompt.closed.connect(func(w: String) -> void:
		_leave("prompt")
		if prompt.by_itself:
			quiet.begin(prompt.worded)
		Bus.talk_ended.emit(w))
	prompt.wants_terminal.connect(open_terminal)
	terminal.opened.connect(func(w: String) -> void:
		_enter("terminal")
		Bus.terminal_opened.emit(w))
	terminal.closed.connect(_on_terminal_closed)
	directory.closed.connect(_leave.bind("directory"))
	directory.chosen.connect(travel)
	menu.resumed.connect(_leave.bind("menu"))
	menu.play_pressed.connect(func() -> void:
		_leave("menu")
		play_pressed.emit())
	menu.directory_wanted.connect(func() -> void:
		_leave("menu")
		open_directory())
	loading.finished.connect(_on_loaded)
	Bus.focus_changed.connect(func(t: Dictionary) -> void: target = t)
	Bus.prompt_status.connect(_on_status)
	Bus.answer_ready.connect(_on_answer)
	Bus.request_done.connect(_on_request)
	Bus.room_entered.connect(func(id: String) -> void: directory.here = id)
	Bus.room_left.connect(func(id: String) -> void:
		if directory.here == id:
			directory.here = "")
	if player:
		player.crowbar_struck.connect(func(_m: String, _p: Vector3) -> void: crosshair.strike())
	radio.listen()
	_sync_mouse()

func _on_setting(key: String) -> void:
	match key:
		"text_scale": _fit_text()
		"hands_free": radio.listen()
		"mic_device":
			radio.detector.turn(false)
			radio.listen()

## Larger text means a smaller canvas under a larger scale. Glyphs are drawn for the size at which they are seen.
func _fit_text() -> void:
	var view := get_viewport().get_visible_rect().size
	var s := clampf(Settings.text_scale, 0.8, 2.0)
	root.scale = Vector2.ONE * s
	root.size = view / s
	var window := get_viewport() as Window
	if window:
		window.oversampling_override = window.get_stretch_transform().get_scale().x * s if not is_equal_approx(s, 1.0) else 0.0

func _get_player() -> Player:
	if player == null and is_inside_tree():
		player = get_tree().get_first_node_in_group("player") as Player
	return player

func _get_level() -> Level:
	if level == null and is_inside_tree():
		var found := get_tree().root.find_children("*", "Level", true, false)
		if not found.is_empty():
			level = found[0] as Level
	return level

# --- what other modules call ------------------------------------------------------------------------------------------

## true shows the blueprint while the level builds. false lets it finish and opens the game; `entered` follows.
func set_loading(on: bool) -> void:
	if on:
		loading.level = level
		_enter("loading")
		loading.begin()
	else:
		loading.level = level
		loading.end()

## The title menu over the live picture. `play_pressed` when the person wants to go in.
func show_title_menu() -> void:
	_enter("menu")
	menu.open(true)

func open_menu(page := "") -> void:
	_enter("menu")
	menu.open(false)
	if page != "":
		menu.open_page(page)

## The name, the title and the pronouns of somebody. For the manager this is a page of the settings.
func open_rename(window: String, opened_by := KEY_NONE) -> void:
	if window == "manager":
		open_menu("manager")
		return
	_enter("rename")
	rename.open(window, opened_by)

## Whom the manager is: the built-in one, or an agent that costs money. Asks; decides nothing.
func open_hire() -> void:
	_enter("hire")
	hire.open()

func open_directory(opened_by := KEY_NONE) -> void:
	directory.level = level
	_enter("directory")
	directory.open(opened_by)

func open_terminal(window: String, opened_by := KEY_NONE) -> void:
	var ws := level.station(window) if level else null
	if ws == null or player == null:
		Bus.toast.emit("I cannot reach that desk", "warn")
		return
	# A station may name the field of view that suits its glass, and then place the camera for it.
	var fov: float = ws.call("terminal_fov") if ws.has_method("terminal_fov") else Settings.fov
	var seat: Transform3D = ws.callv("terminal_view", [fov] if ws.get_method_argument_count("terminal_view") > 0 else [])
	# The seat fills the view with the glass. A wider look keeps its first and last line clear of the frame.
	player.view_to(ws.global_transform * seat, rad_to_deg(2.0 * atan(tan(deg_to_rad(fov / 2.0)) * TERMINAL_MARGIN)))
	terminal.open(window, opened_by)

## Fades out, walks the person to a desk or a door, and fades in.
func travel(session: String, window := "") -> void:
	if _travelling or player == null or level == null:
		return
	_travelling = true
	player.hold(&"travel", true)
	await create_tween().tween_property(fader, "modulate:a", 1.0, 0.22).finished
	var ws := level.station(window) if window != "" else null
	player.place(ws.visitor.global_transform if ws else level.door_transform(session))
	if ws:
		var who := character_of(window)
		player.look_toward(who.head_position() if who else ws.global_position + Vector3.UP * 1.1)
	await get_tree().create_timer(0.12).timeout
	player.hold(&"travel", false)
	_travelling = false
	create_tween().tween_property(fader, "modulate:a", 0.0, 0.32)

## Where the person or the desk of a window is, or null.
func place_of(window: String) -> Variant:
	var ws := level.station(window) if level else null
	return ws.global_position if ws and ws.is_inside_tree() else null

func character_of(window: String) -> Character:
	for c in get_tree().root.find_children("*", "Character", true, false):
		if (c as Character).window_id == window:
			return c
	return null

func shows_hints() -> bool:
	return mode == "play" and not _travelling

func shows_card() -> bool:
	return mode in ["play", "talk"] and not answer.is_open() and not (welcome.is_open() and target["kind"] == "")

# --- modes ------------------------------------------------------------------------------------------------------------

func _enter(m: String) -> void:
	mode = m
	radio.detector.mute(true)     # now, and not with the next picture: the key that opened this also hands over what was heard until now
	if player:
		player.hold(&"ui", true)
	_stop_interrupt()
	_sync_mouse()

func _leave(m: String) -> void:
	if mode != m:
		return
	mode = "play"
	if quiet.is_writing():
		quiet.begin(true)
	if player:
		player.hold(&"ui", false)
	_sync_mouse()

## Build mode has the stage. pointer: its panel is open and needs the mouse. covered: how much of the screen's right side it
## takes, which what people say keeps clear of.
func set_studio(on: bool, pointer: bool, covered := 0.0) -> void:
	_studio_pointer = pointer
	counters.visible = not on
	subtitles.offset_right = -covered
	if on:
		mode = "studio"
		_stop_interrupt()
		_sync_mouse()
	else:
		_leave("studio")

func _sync_mouse() -> void:
	var free := mode in ["directory", "menu", "prompt", "rename", "hire"] or (mode == "studio" and _studio_pointer) or (mode == "talk" and not talk.state in ["opening", "recording"])
	var want := Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED
	if web_mouse:
		# Free wherever nobody looks around. A browser that holds the mouse keeps Escape for itself.
		web_mouse.want({"terminal": Input.MOUSE_MODE_HIDDEN, "talk": Input.MOUSE_MODE_VISIBLE}.get(mode, want))
		return
	if Input.mouse_mode != want:
		Input.mouse_mode = want

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not web_mouse:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_stop_interrupt()
		if is_node_ready():
			talk.release_voice(true)   # the key goes up in another window
			radio.release(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and is_node_ready():
		_sync_mouse()

# --- keys -------------------------------------------------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if e.is_echo():
		return
	if radio.is_open_to_you():
		var box := get_viewport().gui_get_focus_owner()     # a letter in there is no key of the radio
		var again: bool = (e.is_action_pressed("call_manager") or e.is_action_pressed("talk")) and not (box is LineEdit or box is TextEdit)
		if e.is_action_released(_line_key) and Settings.holds(_line_key) or again and not Settings.holds(_line_key):
			radio.release()
			get_viewport().set_input_as_handled()
		elif e.is_action_pressed("menu"):
			radio.cancel()
			get_viewport().set_input_as_handled()
		return
	if Settings.holds("talk") and e.is_action_released("talk"):
		talk.release_voice()
	if mode == "talk" and talk.state in ["opening", "recording", "hearing", "refused"] and e.is_pressed():
		if e.is_action_pressed("menu"):
			talk.cancel()
			get_viewport().set_input_as_handled()
		elif talk.state == "refused" and e.is_action_pressed("talk"):
			talk.begin_voice(talk.window)
			get_viewport().set_input_as_handled()
		elif not Settings.holds("talk") and e.is_action_pressed("talk"):
			talk.release_voice()
			get_viewport().set_input_as_handled()
		elif talk.state == "refused" and e.is_action_pressed("type"):
			talk.begin_typing(talk.window, "", (e as InputEventKey).physical_keycode)
			get_viewport().set_input_as_handled()
	elif mode == "play" and answer.is_open():
		var b := e as InputEventMouseButton
		if b and b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			answer.scroll(-1.0 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0)
			get_viewport().set_input_as_handled()

func _unhandled_input(e: InputEvent) -> void:
	if mode != "play" or _travelling:
		return
	if e.is_action_released("interrupt") and Settings.holds("interrupt"):
		_stop_interrupt()
	if not e.is_pressed() or not (e is InputEventKey or e is InputEventAction):
		return
	var k := e as InputEventKey
	if answer.is_open() and k and k.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		answer.page(-1.0 if k.keycode == KEY_PAGEUP else 1.0)
		get_viewport().set_input_as_handled()
	elif not e.is_echo() and _press(e, k.physical_keycode if k else KEY_NONE):
		get_viewport().set_input_as_handled()

## True when the key did something here.
func _press(e: InputEvent, key: Key) -> bool:
	var window: String = target.get("window", "")
	var someone := window != "" and not Store.agent(window).is_empty()
	var reader := window if someone else (answer.window if answer.is_open() else "")
	if e.is_action_pressed("menu"):
		if radio.state in ["hearing", "thinking", "refused"]:
			radio.cancel()
		elif answer.is_open():
			answer.close()
		elif welcome.is_open():
			welcome.close()
		else:
			open_menu()
	elif Store.is_recorded() and reader != "" and e.is_action_pressed("talk"):
		talk.write_instead(reader, key)
	elif Store.is_recorded() and Store.manager.get("mode", "off") != "off" and (e.is_action_pressed("call_manager") or e.is_action_pressed("talk")):
		talk.write_instead("manager", key)
	elif e.is_action_pressed("call_manager"):
		_open_line("call_manager")
	elif e.is_action_pressed("directory"):
		open_directory(key)
	elif e.is_action_pressed("use") and window != "" and target["kind"] in ["character", "station"] and not (window == "manager" and Store.manager.get("mode", "off") == "off"):
		open_terminal(window, key)
	elif e.is_action_pressed("talk"):
		if reader == "":
			_open_line("talk")
		else:
			talk.begin_voice(reader)
	elif e.is_action_pressed("type"):
		if reader == "" and Store.manager.get("mode", "off") == "off":
			radio.refuse("Nobody sits in the office. You can change that in the settings, under Manager.")
		else:
			talk.begin_typing(reader if reader != "" else "manager", "", key)
	elif e.is_action_pressed("rename") and (someone or window == "manager"):
		open_rename(window, key)
	elif e.is_action_pressed("listen"):
		_listen(reader)
	elif someone and (e.is_action_pressed("approve") or e.is_action_pressed("deny")):
		# This only opens the panel. The answer takes another press, there.
		if not Store.prompts.has(window) and Store.agent(window).get("state", "") != "needs_input":
			return false
		prompt.open(window)
	elif someone and e.is_action_pressed("interrupt") and Store.agent(window).get("state", "") == "working":
		_interrupt = 0.0 if _interrupt < 0.0 else -1.0   # pressed again, it is called off
	else:
		return false
	return true

func _open_line(action: String) -> void:
	_line_key = action
	radio.begin(target.get("window", "") == "manager" and target["kind"] == "character")

func _listen(window: String) -> void:
	if window == "":
		if _unread.is_empty():
			return
		window = _unread.keys().back()
	if _unread.has(window):
		_show_answer(window, _unread[window])
	else:
		net.read_answer(window)

func _stop_interrupt() -> void:
	_interrupt = -1.0

func _hold_interrupt(delta: float) -> void:
	var window: String = target.get("window", "")
	if _interrupt < 0.0:
		return
	if Store.agent(window).get("state", "") != "working":
		_stop_interrupt()
		return
	_interrupt += delta
	if _interrupt >= INTERRUPT_HOLD:
		_stop_interrupt()
		net.interrupt(window)
		Bus.toast.emit("%s: stop, please" % Words.both_names(window), "warn")
		Sfx.play("ui_send")

# --- events -----------------------------------------------------------------------------------------------------------

func _on_talk_started(window: String) -> void:
	_enter("talk")
	Bus.talk_started.emit(window)

func _on_talk_ended(window: String) -> void:
	_leave("talk")
	if talk.by_itself:
		quiet.begin(true)   # they may be about to correct what has just gone out
	Bus.talk_ended.emit(window)

func _on_terminal_closed(window: String) -> void:
	if player:
		player.view_back()
	_leave("terminal")
	if terminal.by_itself:
		quiet.begin(true)
	Bus.terminal_closed.emit(window)

func _on_status(req: String, _window: String, status: String, detail: String) -> void:
	errands.set_status(req, status, detail)

func _on_request(req: String, ok: bool, error: Dictionary, _data: Dictionary) -> void:
	if told_elsewhere.erase(req) or ok or req == "" or talk.owns(req) or radio.owns(req) or rename.owns(req) or menu.owns(req) or hire.owns(req):
		return
	if errands.status_of(req) != "":
		errands.set_status(req, "failed", str(error.get("message", "")))
	else:
		Bus.toast.emit(str(error.get("message", "That did not work.")), "error")

func _on_answer(window: String, a: Dictionary) -> void:
	errands.set_status(str(a.get("req_id", "")), "answered", "")
	var at: Variant = place_of(window)
	var near: bool = at != null and player != null and player.global_position.distance_to(at) < NEAR
	var asked: bool = target.get("window", "") == window or near
	if mode == "play" and asked:
		_show_answer(window, a)
	else:
		_unread[window] = a
		Bus.toast.emit("%s has answered. Press %s to read it." % [Words.both_names(window), Glass.key_name("listen")], "info")

func _show_answer(window: String, a: Dictionary) -> void:
	_unread.erase(window)
	errands.drop(str(a.get("req_id", "")))
	answer.show_answer(window, a)
	Sfx.play("ui_open")

func _on_loaded() -> void:
	_leave("loading")
	_power = 0.0
	fader.modulate.a = 1.0
	create_tween().tween_property(fader, "modulate:a", 0.0, 1.1)
	var people := Store.agents().size()
	entrance.show_title("The Multiplex", "%s   %s ON SHIFT" % [Glass.count(Store.sessions.size(), "ROOM"), Glass.count(people, "PERSON", "PEOPLE")], Glass.ORANGE)
	entered.emit()

# --- each frame -------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_hold_interrupt(delta)
	_sync_talk_mouse()
	crosshair.hold = clampf(_interrupt / INTERRUPT_HOLD, 0.0, 1.0) if _interrupt > 0.0 else 0.0
	crosshair.mic = talk.recorder.level if talk.state in ["opening", "recording"] else (radio.level() if radio.is_open_to_you() and radio.in_person else -1.0)
	_carry_radio()
	if player:
		player.hold(&"quiet", quiet.takes_steps())     # the player asks which keys are down, whoever took them
	hints.held = "interrupt" if _interrupt > 0.0 else ""
	hints.held_for = crosshair.hold
	_make_room()
	if answer.is_open() and mode == "play":
		var at: Variant = place_of(answer.window)
		if at != null and player and player.global_position.distance_to(at) > NEAR * 2.5:
			answer.close()
	_draw_visor(delta)

## The walkie-talkie in the hand, and the ear that listens without a key.
func _carry_radio() -> void:
	if player and player.walkie:
		var w := player.walkie
		w.goal = "away" if radio.in_person or not radio.is_open() else ("talk" if radio.is_open_to_you() else "wait")
		w.on_air = radio.is_open_to_you()
		w.level = radio.level()
	if Settings.hands_free:
		radio.detector.mute(mode != "play" or _travelling or _game_speaks() or talk.recorder.recording or Store.manager.get("mode", "off") == "off")

## Whether a voice of the game comes out of the loudspeakers now. The bus knows, whoever plays it and from how far away.
static func _game_speaks() -> bool:
	var i := AudioServer.get_bus_index(&"Speech")
	return i >= 0 and maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)) > -48.0

## What people say stays readable: the panels end above it, and where no keys are shown it takes their place.
func _make_room() -> void:
	if talk.is_open():
		subtitles.lift = maxf(talk.height() + 38.0 - subtitles.low(), 0.0)
	else:
		subtitles.lift = {"prompt": 16.0, "terminal": 76.0 + (terminal.warning_height() + 8.0 if terminal.warning_height() > 0.0 else 0.0)}.get(mode, subtitles.low()) - subtitles.low()
	if mode == "play":
		subtitles.lift += welcome.height()
		radio.low = subtitles.low() + welcome.height()
		subtitles.lift += radio.height()
	subtitles.visible = mode in ["play", "talk", "prompt", "terminal"]
	var free := subtitles.top() - 16.0
	prompt.most_y = free
	if web_mouse:
		web_mouse.low = minf(free, root.size.y - radio.low - radio.height() - 16.0)
	answer.most_y = minf(free, answer.size.y - talk.height() - 12.0) if talk.is_open() else free
	answer.aside = not mode in ["play", "talk"]
	welcome.aside = mode != "play"
	toasts.aside = not mode in ["play", "talk"]

var _talk_state := ""
func _sync_talk_mouse() -> void:
	if talk.state != _talk_state:
		_talk_state = talk.state
		_sync_mouse()

func _draw_visor(delta: float) -> void:
	_power_goal = 0.0 if mode in ["menu", "directory", "loading", "terminal", "hire"] else 1.0
	_power = move_toward(_power, _power_goal, delta * (1.5 if _power_goal > _power else 6.0))
	visor.visible = _power > 0.01
	visor.modulate.a = move_toward(visor.modulate.a, 0.45 if mode in ["prompt", "rename"] else 1.0, delta * 4.0)
	rim.visible = mode != "loading"
	subtitles.visible = subtitles.visible or mode == "studio"
	if player:
		var look := Vector2(player.yaw, player.pitch)
		var turn := Vector2(wrapf(look.x - _look.x, -PI, PI), look.y - _look.y) / maxf(delta, 0.001)
		_look = look
		var goal := (Vector2(turn.x, turn.y) * 5.0).limit_length(16.0)
		goal.y += clampf(-player.velocity.y * 0.9, -7.0, 7.0) if not player.is_on_floor() else 0.0
		if Settings.calm:
			goal = Vector2.ZERO
		_sway = _sway.lerp(goal, 1.0 - exp(-10.0 * delta))
	var aside := 1.0 if mode == "play" else 0.0
	calls.modulate.a = move_toward(calls.modulate.a, aside, delta * 5.0)
	errands.modulate.a = move_toward(errands.modulate.a, aside, delta * 5.0)
	var waits := 1.0 if not compass.waiting().is_empty() and mode == "play" else 0.0
	_alarm = move_toward(_alarm, waits, delta * 0.7)
	_marks.set_shader_parameter("view_size", visor.size * root.scale)
	_marks.set_shader_parameter("ui_scale", root.scale.x)
	_marks.set_shader_parameter("sway", _sway)
	_marks.set_shader_parameter("power", _power)
	_glass.set_shader_parameter("view_size", visor.size)
	_glass.set_shader_parameter("marks", _power * visor.modulate.a)
	_glass.set_shader_parameter("title", entrance.patch())
	_glass.set_shader_parameter("alarm", _alarm * 0.20 * Glass.beat(3.0, 0.0))
	_glass.set_shader_parameter("amount", 1.0 if mode != "terminal" else 0.0)
