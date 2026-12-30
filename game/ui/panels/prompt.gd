extends Control
## What an agent waits for, in its own words, and your answer.
##
## Nothing is ever approved by accident. The panel must be open, the prompt must have stood still for a moment in which no
## key was pressed, its end must have been on the glass, and the key must be pressed anew. A risk, and whatever allows more
## than this once, asks once more with another key. Turning down is always possible, and at once. For the mouse all that is the
## same, and an answer that comes to lie where something else was just clicked takes no click before the mouse has moved.
##
## Who types words is left alone: the box stays, whatever TUIOS says meanwhile, and its words only go to the question that
## was there when it was opened.

signal opened(window: String)
signal closed(window: String)
signal wants_terminal(window: String, opened_by: Key)

const Glass := preload("res://ui/glass.gd")
const Words := preload("res://ui/words.gd")
const KeyButton := preload("res://ui/panels/key_button.gd")

const WIDTH := 940.0
const GUARD := 0.45          ## seconds without a key before the panel takes one, after something that you did
const QUIET := 1.0           ## the same after a change that you did not make: you may be typing, or about to press
const MOVED := 16.0          ## how far the mouse goes before the next click is meant for what lies there now
const TOLERANCE := 8.0       ## how much of the last line may be under the edge
const PATIENCE := 9.0
const SHOWN: Array[String] = ["prompt_id", "request_id", "kind", "summary", "lines", "options", "actions", "always", "risk", "can_answer", "why_not"]   ## another one makes another prompt
const FIRST_READ := "Read it to its end first."
const NOTHING := "TUIOS does not say what this is about. Look at its terminal."
const PAGES := {KEY_PAGEUP: -0.85, KEY_PAGEDOWN: 0.85, KEY_UP: -0.2, KEY_DOWN: 0.2, KEY_HOME: -1000.0, KEY_END: 1000.0}   ## key -> how many heights of the glass it turns
const TITLES := {"approval": "ASKS FOR YOUR APPROVAL", "question": "HAS A QUESTION", "plan": "SHOWS YOU A PLAN", "auth": "NEEDS A SIGN-IN"}

var net: Object = Net        ## a test puts its own here
var window := ""
var state := ""              ## "" closed, "looking", "ready", "armed" (the second question), "text", "sent"
var most_y := INF            ## what lies below it starts here
var by_itself := false       ## the panel closed, and it was not you who closed it
var worded := false          ## you were writing in it

var _prompt := {}
var _age := 0.0              ## since the last change or key
var _wait := GUARD           ## how long that has to be
var _refused := false        ## a yes came before the end was read, and no other key since. A no may follow at once.
var _armed := {}             ## {action, value, text}
var _overtaken := ""         ## why the words in the box have nobody to go to any more
var _read := {}              ## texts of which the end was on the glass -> whether they were longer than it
var _long := false           ## the text is longer than the glass
var _clicked := Vector2.INF  ## where the mouse was pressed, until it moves on
var _under := ""             ## the key that lay there
var _told := ""              ## what the panel says about the last thing that happened
var _frame := []             ## what decides over that, one frame ago
var _still := 0              ## for how many frames it has been the same
var _req := ""
var _panel: PanelContainer
var _stripe := Control.new()
var _title: Label
var _sub: Label
var _scroll := ScrollContainer.new()
var _lines: Label
var _risks := VBoxContainer.new()
var _options := VBoxContainer.new()
var _edit := TextEdit.new()
var _status: Label
var _keys := HFlowContainer.new()
var _more := Control.new()   ## says that there are lines below the edge

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Glass.theme()
	_panel = Glass.panel(26, Glass.DIM)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_panel.add_child(box)
	_stripe.custom_minimum_size = Vector2(0, 10)
	_stripe.draw.connect(func() -> void: Glass.stripes(_stripe, Rect2(Vector2.ZERO, _stripe.size), _tint(), 20))
	box.add_child(_stripe)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", -4)
	box.add_child(head)
	_title = Glass.label("", 36, Glass.ORANGE, Glass.RAJ_BOLD)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_title)
	_sub = Glass.label("", 22, Glass.DIM)
	_sub.clip_text = true
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_sub)
	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", Glass.box(Glass.WELL, Glass.FAINT, 10, 1, 16))
	box.add_child(well)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	well.add_child(_scroll)
	_lines = Glass.label("", 20, Glass.PALE, Glass.MONO)
	_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_lines)
	_risks.add_theme_constant_override("separation", 6)
	box.add_child(_risks)
	_options.add_theme_constant_override("separation", 2)
	box.add_child(_options)
	_edit.custom_minimum_size = Vector2(0, 92)
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.context_menu_enabled = false
	_edit.placeholder_text = "Answer in your own words"
	_edit.gui_input.connect(_on_edit_input)
	box.add_child(_edit)
	_status = Glass.label("", 24, Glass.PALE)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_keys.add_theme_constant_override("h_separation", 20)
	box.add_child(_keys)
	_more.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more.draw.connect(_draw_more)
	add_child(_more)
	Bus.prompt_changed.connect(_on_prompt)
	Bus.request_done.connect(_on_request)
	Bus.window_removed.connect(func(w: String, _s: String) -> void:
		if w == window and not Store.windows.has(w):
			_on_prompt(w, {}))
	visible = false

func is_open() -> bool:
	return state != ""

func open(to: String) -> void:
	window = to
	by_itself = false
	worded = false
	_told = ""
	_edit.text = ""
	_overtaken = ""
	_clicked = Vector2.INF
	_read.clear()
	_prompt = Store.prompts.get(to, {})
	_set_state("ready" if not _prompt.is_empty() else "looking")
	net.peek(to)
	opened.emit(to)

func close() -> void:
	_close(false)

func _close(itself: bool) -> void:
	if not is_open():
		return
	by_itself = itself
	var was := window
	_set_state("")
	window = ""
	closed.emit(was)

## Whether the prompt takes this answer. "No" is taken also when the prompt cannot be shown whole, and at the second question.
func can(action: String) -> bool:
	if not action in _prompt.get("actions", []):
		return false
	if action == "approve_always" and (_prompt.get("always", []) as Array).is_empty():
		return false   # nobody said what it would allow
	return state in ["ready", "armed"] if action == "deny" else state == "ready" and _prompt.get("can_answer", true)

## The end of what the glass shows has been on it. To say yes to the beginning of something is no yes.
func has_read() -> bool:
	return _read.has(_lines.text)

func _guarded() -> bool:
	return _age < _wait

## Gives an answer: "approve", "approve_always", "deny", "choose" with an option number, "text" with words.
func answer(action: String, value := "") -> void:
	if _guarded() and not (action == "deny" and _refused) or not (can(action) or (state == "text" and action == "text")):
		return
	if action == "text" and _overtaken != "":
		_say(_overtaken)
		Sfx.play("ui_deny")
		return
	if action != "deny" and not has_read() and not (action == "text" and _prompt.get("kind", "") == "question"):
		_say(FIRST_READ)
		_refused = true
		Sfx.play("ui_deny")
		return
	var text := _second_question(action, value)
	if action != "deny" and (text != "" or not (_prompt.get("risk", []) as Array).is_empty()):
		_armed = {"action": action, "value": value, "text": text}
		_told = ""
		_set_state("armed")
		Sfx.play("ui_error")
		return
	_respond(action, value, [])

## What an answer allows beyond this one time, or an option that is too long for its line. "" when there is no such thing.
func _second_question(action: String, value: String) -> String:
	if action == "approve_always":
		return "From now on this is allowed without asking you:\n\n" + "\n".join(PackedStringArray(_prompt.get("always", [])))
	if action == "choose":
		var o := _option(int(value))
		if o.get("lasting", false) or not _fits(o):
			return "Your answer is:\n\n%s. %s" % [value, o.get("label", "")]
	return ""

func confirm() -> void:
	if state != "armed" or _guarded() or not has_read():
		return
	var rules: Array = []
	for r: Dictionary in _prompt["risk"]:
		rules.append(r.get("rule", ""))
	_respond(_armed["action"], _armed["value"], rules)

func _respond(action: String, value: String, ack: Array) -> void:
	# TUIOS may have moved on while this one was on the glass.
	var now: Dictionary = Store.prompts.get(window, {})
	if not _same(now, _prompt):
		_on_prompt(window, now)
		return
	_req = net.respond(window, action, value, ack, _prompt)
	worded = action == "text"
	_told = "Your answer is on its way."
	_set_state("sent", QUIET)
	var yes := action.begins_with("approve")
	Sfx.play("ui_approve" if yes else "ui_send")

# --- what comes back --------------------------------------------------------------------------------------------------

static func _same(a: Dictionary, b: Dictionary) -> bool:
	return SHOWN.all(func(what: String) -> bool: return a.get(what) == b.get(what))

func _on_prompt(w: String, prompt: Dictionary) -> void:
	if w != window or not is_open():
		return
	var gone: bool = prompt.is_empty() or not prompt.get("open", true)
	if not gone and state != "looking" and _same(prompt, _prompt):
		return
	if state == "text":
		# Somebody types. The words stay, and so does the box, or the rest of them would go to the keys of the game.
		_overtake(gone)
		return
	if gone:
		if state != "sent":
			worded = true   # who knows what the hands are doing
			Bus.toast.emit("%s no longer waits for an answer" % Store.name_of(w), "info")
		_close(true)
		return
	if not _prompt.is_empty() and state != "looking":
		_told = "The prompt has changed. Read it again."
	_take(prompt)

func _take(prompt: Dictionary) -> void:
	_prompt = prompt
	_read.clear()
	_set_state("ready", QUIET)

func _overtake(gone: bool) -> void:
	_overtaken = "Nobody waits for these words any more. ESC closes this." if gone else "The question has changed, so your words have not been sent. ESC shows the new one, and keeps them."
	_say(_overtaken)
	_fill_keys()
	Sfx.play("ui_error")

## Out of the box, or back from the second question.
func _step_back() -> void:
	if _overtaken == "":
		_set_state("ready")
		return
	_overtaken = ""
	var now: Dictionary = Store.prompts.get(window, {})
	if now.is_empty():
		close()
		return
	_told = "This is the question now. %s takes you back to your words." % Glass.key_name("type") if "text" in now.get("actions", []) else "This is the question now."
	_take(now)

func _on_request(req: String, ok: bool, error: Dictionary, _data: Dictionary) -> void:
	if state != "sent" or req != _req:
		return
	if ok:
		_close(true)
	else:
		_told = str(error.get("message", "TUIOS did not take the answer."))
		_set_state("ready", QUIET)
		Sfx.play("ui_error")

# --- keys -------------------------------------------------------------------------------------------------------------

## A click starts the wait anew, as a key does: who clicks on and on, or clicks to bring the game to the front, means no yes.
func _input(e: InputEvent) -> void:
	var m := e as InputEventMouse
	if m == null or not is_open():
		return
	if m.position.distance_to(_clicked) > MOVED:
		_clicked = Vector2.INF
	var b := m as InputEventMouseButton
	if b == null or not b.pressed or b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	if _guarded():
		_age = 0.0
	if not _clicked.is_finite():
		_clicked = m.position
		_under = ""
		for key in _keys.get_children() + _options.get_children():
			if key is BaseButton and _lies_there(key):
				_under = key.get("label")

func _lies_there(key: BaseButton) -> bool:
	return _clicked.is_finite() and key.is_visible_in_tree() and key.get_global_rect().has_point(_clicked)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_open():
		_age = 0.0
		_refused = false

## Nothing but the panel gets the keys. Held keys repeat, and a key with Ctrl, Alt or Cmd is meant for something else: both do
## nothing here.
func _unhandled_key_input(e: InputEvent) -> void:
	if not is_open() or not e.is_pressed():
		return
	get_viewport().set_input_as_handled()
	var k := e as InputEventKey
	if k.echo or k.ctrl_pressed or k.alt_pressed or k.meta_pressed or k.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
		return
	if e.is_action_pressed("menu"):
		if state == "armed" or state == "text":
			_step_back()
		else:
			close()
		return
	if k.keycode in PAGES:
		_turn(PAGES[k.keycode])
		return
	if state == "armed" and not k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not ["approve", "approve_always", "deny"].any(func(a: String) -> bool: return e.is_action(a)):
		_set_state("ready", QUIET)   # these are words, and an ENTER after them would be no yes
		return
	if _refused and e.is_action_pressed("deny") and can("deny"):
		answer("deny")
		return
	_refused = _refused and (e.is_action("approve") or e.is_action("approve_always") or k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_9)
	if _guarded():
		_age = 0.0   # somebody types: only a pause ends the wait
		if k.keycode == KEY_SPACE and _told == FIRST_READ:
			_turn(0.85)   # the panel has just asked for it
		return
	if state == "text":
		_edit.grab_focus()
	elif k.keycode == KEY_SPACE:
		_turn(0.85)
	elif e.is_action_pressed("deny") and can("deny"):
		answer("deny")
	elif state == "armed" and k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		confirm()
	elif state != "armed" and e.is_action_pressed("use"):
		_to_terminal(k.physical_keycode)
	elif state in ["looking", "sent"]:
		return
	elif e.is_action_pressed("approve") and can("approve"):
		answer("approve")
	elif e.is_action_pressed("approve_always") and can("approve_always"):
		answer("approve_always")
	elif e.is_action_pressed("type") and can("text"):
		_write()
	elif k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_9 and can("choose") and not _option(k.physical_keycode - KEY_0).is_empty():
		_choose(k.physical_keycode - KEY_0)
	else:
		# Somebody who writes "sorry" without a box means no Y. A key that has no answer here is a letter, too: "type that again".
		_age = 0.0
		_wait = QUIET
	if _refused:
		_age = 0.0   # and so may this one be: "3 your path is wrong"
		_wait = QUIET

func _turn(pages: float) -> void:
	_scroll.scroll_vertical += int(_scroll.size.y * pages)

func _option(n: int) -> Dictionary:
	for o: Dictionary in _prompt.get("options", []):
		if int(o.get("n", 0)) == n:
			return o
	return {}

func _choose(n: int) -> void:
	answer("choose", str(n))

func _write() -> void:
	if can("text") and not _guarded():
		_told = ""
		_set_state("text")
		_edit.grab_focus()

func _to_terminal(by := KEY_NONE) -> void:
	var w := window
	close()
	wants_terminal.emit(w, by)

func _on_edit_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed:
		return
	if k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_edit.accept_event()
		if k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
			return
		if k.shift_pressed:
			_edit.insert_text_at_caret("\n")
		elif not k.echo:
			_send_words()
	elif k.keycode == KEY_ESCAPE:
		_edit.accept_event()
		if not k.echo:
			_step_back()

func _send_words() -> void:
	if _edit.text.strip_edges() != "":
		answer("text", _edit.text.strip_edges())

# --- the panel --------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_open():
		return
	_age += delta
	_look()
	_lock_keys()
	if state == "sent" and _age > PATIENCE:
		_told = "No reply from TUIOS. The answer may not have arrived."
		_set_state("ready", QUIET)
	elif state == "looking" and _age > 4.0 and _told == "":
		_say("I cannot see what it waits for. Look at its terminal.")
	_place()
	_more.queue_redraw()

## Lines are below the edge. Asked of the text itself, because the scroll bar hears of it one frame late.
func has_more() -> bool:
	return _lines.get_combined_minimum_size().y - _scroll.size.y - _scroll.scroll_vertical > TOLERANCE

## Notes when the end of the text is on the glass. Only a layout that has stood still for some frames tells the truth.
func _look() -> void:
	var now := [_lines.text, _lines.size, _scroll.size, _panel.size]
	_still = _still + 1 if now == _frame else 0
	_frame = now
	if _still < 3 or state == "looking" or has_read() or _lines.text == NOTHING or _lines.size.x < 100.0 or _scroll.size.y < 20.0:
		return
	if not has_more():
		_read[_lines.text] = _long
		if _told == FIRST_READ:
			_say("")
	elif _long:
		return
	else:
		_long = true
	_fill_keys()

func _draw_more() -> void:
	if not has_more():
		return
	var words := "MORE BELOW   %s" % Settings.key_label(KEY_SPACE)
	var w := Glass.measure(Glass.RAJ_BOLD, words, 20) + 28
	var r := _more.get_global_transform().affine_inverse() * _scroll.get_global_rect()
	var at := Rect2(r.end.x - w - 14, r.end.y - 6, w, 28)    # on the edge of the well, so that it covers no words
	Glass.plate(_more, at, 8, Glass.ORANGE)
	Glass.text(_more, Glass.RAJ_BOLD, at.position + Vector2(14, 21), words, 20, Color(0.05, 0.03, 0.01))

func _tint() -> Color:
	return Glass.RED if state == "armed" else Palette.state_color("needs_input")

## What has just happened, and below it why the prompt cannot be answered from here.
func _say(text: String) -> void:
	_told = text
	var why := str(_prompt.get("why_not", ""))
	var limits := ""
	if state in ["ready", "text"] and (why != "" or not _prompt.get("can_answer", true)):
		if not _prompt.get("can_answer", true):
			limits = "You can only turn this down from here. " if can("deny") else "You cannot answer from here. "
		limits += why if why != "" else "Use its terminal."
	_status.text = "\n".join(PackedStringArray([_told, limits].filter(func(t: String) -> bool: return t != "")))
	_status.visible = _status.text != "" or state == "looking"

func _set_state(s: String, wait := GUARD) -> void:
	state = s
	_age = 0.0
	_wait = wait
	_refused = false
	visible = s != ""
	if s == "":
		_edit.release_focus()
		return
	if s == "ready" and _panel.modulate.a < 0.1:
		_panel.modulate.a = 1.0
	var agent := Store.agent(window)
	var who := Words.both_names(window).to_upper()
	if _short():
		who = Store.name_of(window).to_upper()     # the name in TUIOS begins the line below instead
	_title.text = "%s %s" % [who, TITLES.get(_prompt.get("kind", "approval"), "NEEDS YOU")]
	if s == "armed":
		_title.text = "ARE YOU SURE?"
	_title.add_theme_color_override("font_color", Glass.RED if s == "armed" else Glass.ORANGE)
	var place: String = Store.session(Store.window(window).get("session", "")).get("label", "")
	var since := Glass.ago(float(agent.get("state_since", 0)))
	_sub.text = "  ·  ".join(PackedStringArray(([Words.real_name(window)] if _short() and Words.real_name(window) != "" else []) + [str(agent.get("harness_label", "")), place] + ([since + " waiting"] if since != "" else [])))
	var before := _lines.text
	_lines.text = "Looking over its shoulder…" if s == "looking" else _body()
	if _lines.text != before:
		_scroll.scroll_vertical = 0
		_still = 0
		_long = _read.get(_lines.text, false)
	_stripe.visible = not _short()
	(_panel.get_theme_stylebox("panel") as StyleBox).set_content_margin_all(14.0 if _short() else 26.0)
	_risks.visible = not (_prompt.get("risk", []) as Array).is_empty()
	_fill_risks()
	_fill_options()
	_edit.visible = s == "text"
	_say(_told)
	_status.add_theme_color_override("font_color", Palette.state_color("needs_input"))
	_fill_keys()
	_stripe.queue_redraw()
	_place()

func _body() -> String:
	if state == "armed" and _armed.get("text", "") != "":
		return _armed["text"]
	var lines: Array = _prompt.get("lines", [])
	var text := "\n".join(PackedStringArray(lines)).strip_edges(false, true)
	if text.strip_edges() == "":
		text = str(_prompt.get("summary", ""))
	return text if text != "" else NOTHING

func _fill_risks() -> void:
	for c in _risks.get_children():
		c.queue_free()
	for r: Dictionary in _prompt.get("risk", []):
		var p := PanelContainer.new()
		var red := Glass.box(Color(1, 0.2, 0.1, 0.14), Glass.RED, 8, 1, 11)
		if _short():
			red.content_margin_top = 4.0
			red.content_margin_bottom = 4.0
		p.add_theme_stylebox_override("panel", red)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var rule := Glass.label("RISK", 24, Glass.RED, Glass.RAJ_BOLD)
		rule.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(rule)
		var why := Glass.label(str(r.get("why", r.get("rule", ""))), 24, Color("#FFC9BD"))
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.max_lines_visible = 3
		why.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		why.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(why)
		p.add_child(row)
		_risks.add_child(p)

func _fill_options() -> void:
	for c in _options.get_children():
		c.queue_free()
	_options.visible = state == "ready" and can("choose")
	if not _options.visible:
		return
	for o: Dictionary in _prompt.get("options", []):
		var n := int(o.get("n", 0))
		var b := KeyButton.create(str(n), Glass.fit(Glass.RAJ_BOLD, str(o.get("label", "")), 23, _wide() - 130), _choose.bind(n))
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.set_meta("needs_reading", true)
		_options.add_child(b)
	_lock_keys()

func _fits(o: Dictionary) -> bool:
	var label := str(o.get("label", ""))
	return Glass.fit(Glass.RAJ_BOLD, label, 23, _wide() - 130) == label

func _fill_keys() -> void:
	for c in _keys.get_children():
		_keys.remove_child(c)
		c.queue_free()
	var green := Palette.state_color("working")
	var no := Glass.RED.lerp(Glass.ORANGE, 0.25)
	if state == "armed":
		# Stepping back comes first: a second click where the first one was must not say yes.
		_key("ESC", "STEP BACK", _step_back)
		if can("deny"):
			_key(Glass.key_name("deny"), "DENY", answer.bind("deny"), no)
		_read_on()
		_key(Settings.key_label(KEY_ENTER), "YES, FROM NOW ON" if _armed.get("action", "") == "approve_always" else "YES, DO IT ANYWAY", confirm, Glass.RED).set_meta("needs_reading", true)
	elif state == "text":
		if _overtaken == "":
			_key(Settings.key_label(KEY_ENTER), "SEND", _send_words)
		_key("ESC", "STEP BACK" if _overtaken == "" or Store.prompts.has(window) else "CLOSE", _step_back, Glass.DIM)
	else:
		if can("approve") or can("approve_always") or can("choose"):
			_read_on()
		if can("approve"):
			_key(Glass.key_name("approve"), "APPROVE", answer.bind("approve"), green).set_meta("needs_reading", true)
		if can("approve_always"):
			_key(Glass.key_name("approve_always"), "ALWAYS…", answer.bind("approve_always"), green).set_meta("needs_reading", true)
		if can("deny"):
			_key(Glass.key_name("deny"), "DENY", answer.bind("deny"), no)
		if can("text"):
			_key(Glass.key_name("type"), "ANSWER IN WORDS", _write)
		_key(Glass.key_name("use"), "TERMINAL", _to_terminal)
		_key("ESC", "LATER" if state != "sent" else "CLOSE", close, Glass.DIM)
	_lock_keys()

func _key(cap: String, words: String, does: Callable, tint := Glass.ORANGE) -> BaseButton:
	var b := KeyButton.create(cap, words, does, tint)
	_keys.add_child(b)
	return b

## It stays where it is when the end was seen. Otherwise the yes would move under the mouse of somebody who clicks to read on.
func _read_on() -> void:
	if not _long:
		return
	var b := _key(Settings.key_label(KEY_SPACE), "READ TO THE END FIRST", _turn.bind(0.85))
	if has_read():
		b.custom_minimum_size = b.get_minimum_size()
		b.set("label", "THAT WAS ALL OF IT")
		b.set_meta("done", true)

func _lock_keys() -> void:
	for b in _keys.get_children() + _options.get_children():
		if not b is BaseButton:
			continue
		var answers: bool = not b.get("key") in ["ESC", Glass.key_name("use"), Settings.key_label(KEY_SPACE)]
		var on: bool = answers and (_guarded() and not (_refused and b.get("label") == "DENY") or _lies_there(b as BaseButton) and b.get("label") != _under) \
			or b.has_meta("needs_reading") and not has_read() or b.has_meta("done")
		if (b as BaseButton).disabled != on:
			(b as BaseButton).disabled = on
			(b as BaseButton).queue_redraw()

## With large text the words of the prompt need the room of the ornaments.
func _short() -> bool:
	return size.y < 620.0

func _wide() -> float:
	return minf(WIDTH, size.x - 40.0)

## The words take the height that the risks, the options and the keys leave. What does not fit there scrolls.
func _place() -> void:
	var rest := _panel.get_combined_minimum_size().y - _scroll.custom_minimum_size.y
	var low := minf(most_y, size.y - (8.0 if _short() else 32.0))
	var tallest := clampf(low - (8.0 if _short() else 16.0) - rest, 60.0, 430.0)
	_scroll.custom_minimum_size = Vector2(0, minf(_lines.get_combined_minimum_size().y, tallest))
	_panel.size = Vector2(_wide(), 0)
	var at := (size - _panel.size) / 2.0 - Vector2(0, 24)
	_panel.position = Vector2(at.x, maxf(minf(at.y, low - _panel.size.y), 8.0 if _short() else 16.0)).round()
