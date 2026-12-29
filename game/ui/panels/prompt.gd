extends Control
## What an agent waits for, in its own words, and your answer.
##
## Nothing is ever approved by accident: the panel must be open, the prompt must have stood still for a moment, the key
## must be pressed anew, and a prompt with a risk asks once more with another key.

signal opened(window: String)
signal closed(window: String)
signal wants_terminal(window: String, opened_by: Key)

const Glass := preload("res://ui/glass.gd")
const KeyButton := preload("res://ui/panels/key_button.gd")

const WIDTH := 940.0
const GUARD := 0.45          ## seconds before a new or changed prompt takes an answer
const PATIENCE := 9.0
const TITLES := {"approval": "ASKS FOR YOUR APPROVAL", "question": "HAS A QUESTION", "plan": "SHOWS YOU A PLAN", "auth": "NEEDS A SIGN-IN"}

var net: Object = Net        ## a test puts its own here
var window := ""
var state := ""              ## "" closed, "looking", "ready", "armed" (a risk waits for the second yes), "text", "sent"
var most_y := INF            ## what lies below it starts here

var _prompt := {}
var _age := 0.0
var _armed := {}             ## {action, value}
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
var _keys := HBoxContainer.new()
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
	_keys.add_theme_constant_override("separation", 20)
	box.add_child(_keys)
	_more.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more.draw.connect(_draw_more)
	add_child(_more)
	Bus.prompt_changed.connect(_on_prompt)
	Bus.request_done.connect(_on_request)
	Bus.window_removed.connect(func(w: String, _s: String) -> void:
		if w == window and is_open():
			close())
	visible = false

func is_open() -> bool:
	return state != ""

func open(to: String) -> void:
	window = to
	_status.text = ""
	_edit.text = ""
	_prompt = Store.prompts.get(to, {})
	_set_state("ready" if not _prompt.is_empty() else "looking")
	net.peek(to)
	opened.emit(to)

func close() -> void:
	if not is_open():
		return
	var was := window
	_set_state("")
	window = ""
	closed.emit(was)

func can(action: String) -> bool:
	return state == "ready" and _prompt.get("can_answer", true) and action in _prompt.get("actions", [])

## Gives an answer: "approve", "approve_always", "deny", "choose" with an option number, "text" with words.
func answer(action: String, value := "") -> void:
	if _age < GUARD or not (can(action) or (state == "text" and action == "text")):
		return
	var risky: bool = action != "deny" and not (_prompt.get("risk", []) as Array).is_empty()
	if risky:
		_armed = {"action": action, "value": value}
		_set_state("armed")
		Sfx.play("ui_error")
		return
	_respond(action, value, [])

func confirm() -> void:
	if state != "armed" or _age < GUARD:
		return
	var rules: Array = []
	for r: Dictionary in _prompt["risk"]:
		rules.append(r.get("rule", ""))
	_respond(_armed["action"], _armed["value"], rules)

func _respond(action: String, value: String, ack: Array) -> void:
	# The daemon's prompt may have moved on while this one was on the glass.
	if Store.prompts.get(window, {}).get("prompt_id", "") != _prompt.get("prompt_id", ""):
		_on_prompt(window, Store.prompts.get(window, {"open": false}))
		return
	_req = net.respond(window, action, value, ack)
	_status.text = "Your answer is on its way."
	_set_state("sent")
	var yes := action.begins_with("approve")
	Sfx.play("ui_approve" if yes else "ui_send")

# --- what comes back --------------------------------------------------------------------------------------------------

func _on_prompt(w: String, prompt: Dictionary) -> void:
	if w != window or not is_open():
		return
	if not prompt.get("open", true) or prompt.is_empty():
		if state != "sent":
			Bus.toast.emit("%s no longer waits for an answer" % Store.name_of(w), "info")
		close()
		return
	var same: bool = prompt.get("prompt_id", "") == _prompt.get("prompt_id", "") and prompt.get("lines", []) == _prompt.get("lines", []) and prompt.get("risk", []) == _prompt.get("risk", [])
	if same and state != "looking":
		_prompt = prompt
		return
	if not _prompt.is_empty() and state != "looking":
		_status.text = "The prompt has changed. Read it again."
	_prompt = prompt
	_set_state("ready")

func _on_request(req: String, ok: bool, error: Dictionary, _data: Dictionary) -> void:
	if state != "sent" or req != _req:
		return
	if ok:
		close()
	else:
		_status.text = str(error.get("message", "TUIOS did not take the answer."))
		_set_state("ready")
		Sfx.play("ui_error")

# --- keys -------------------------------------------------------------------------------------------------------------

func _unhandled_key_input(e: InputEvent) -> void:
	if not is_open() or not e.is_pressed() or e.is_echo():
		return
	get_viewport().set_input_as_handled()
	var k := e as InputEventKey
	if k.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		_scroll.scroll_vertical += int(_scroll.size.y * (0.85 if k.keycode == KEY_PAGEDOWN else -0.85))
	elif e.is_action_pressed("menu"):
		if state == "armed" or state == "text":
			_set_state("ready")
		else:
			close()
	elif state == "armed":
		if k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			confirm()
	elif e.is_action_pressed("use"):
		_to_terminal(k.physical_keycode)
	elif state != "ready":
		return
	elif e.is_action_pressed("approve"):
		answer("approve")
	elif e.is_action_pressed("deny"):
		answer("deny")
	elif e.is_action_pressed("type"):
		_write()
	elif k.physical_keycode == KEY_A:
		answer("approve_always")
	elif k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_9:
		_choose(k.physical_keycode - KEY_0)

func _choose(n: int) -> void:
	for o: Dictionary in _prompt.get("options", []):
		if int(o.get("n", 0)) == n:
			answer("choose", str(n))
			return

func _write() -> void:
	if can("text"):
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
		if k.shift_pressed:
			_edit.insert_text_at_caret("\n")
		elif not k.echo and _edit.text.strip_edges() != "":
			answer("text", _edit.text.strip_edges())
	elif k.keycode == KEY_ESCAPE:
		_edit.accept_event()
		_set_state("ready")

# --- the panel --------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_open():
		return
	var before := _age
	_age += delta
	if before < GUARD and _age >= GUARD:
		_lock_keys(false)
	if state == "sent" and _age > PATIENCE:
		_status.text = "No reply from TUIOS. The answer may not have arrived."
		_set_state("ready")
	elif state == "looking" and _age > 4.0:
		_status.text = "I cannot see what it waits for. Look at its terminal."
	_place()
	_more.queue_redraw()

func has_more() -> bool:
	var bar := _scroll.get_v_scroll_bar()
	return bar.max_value - bar.page - bar.value > 8.0

func _draw_more() -> void:
	if not has_more():
		return
	var words := "MORE BELOW   PAGE DOWN"
	var w := Glass.measure(Glass.RAJ_BOLD, words, 20) + 28
	var r := _scroll.get_global_rect()
	var at := Rect2(r.end.x - w - 14, r.end.y - 26, w, 30)
	Glass.plate(_more, at, 8, Glass.ORANGE)
	Glass.text(_more, Glass.RAJ_BOLD, at.position + Vector2(14, 22), words, 20, Color(0.05, 0.03, 0.01))

func _tint() -> Color:
	return Glass.RED if state == "armed" else Palette.state_color("needs_input")

func _set_state(s: String) -> void:
	state = s
	_age = 0.0
	visible = s != ""
	if s == "":
		_edit.release_focus()
		return
	if s == "ready" and _panel.modulate.a < 0.1:
		_panel.modulate.a = 1.0
	var agent := Store.agent(window)
	var who := Store.name_of(window).to_upper()
	_title.text = "%s %s" % [who, TITLES.get(_prompt.get("kind", "approval"), "NEEDS YOU")]
	if s == "armed":
		_title.text = "ARE YOU SURE?"
	_title.add_theme_color_override("font_color", Glass.RED if s == "armed" else Glass.ORANGE)
	var place: String = Store.session(Store.window(window).get("session", "")).get("label", "")
	var since := Glass.ago(float(agent.get("state_since", 0)))
	_sub.text = "  ·  ".join(PackedStringArray([str(agent.get("harness_label", "")), place] + ([since + " waiting"] if since != "" else [])))
	_lines.text = "Looking over its shoulder…" if s == "looking" else _body()
	if s != "armed":
		_scroll.scroll_vertical = 0
	_risks.visible = not (_prompt.get("risk", []) as Array).is_empty()
	_fill_risks()
	_fill_options()
	_edit.visible = s == "text"
	if not _prompt.get("can_answer", true) and s == "ready":
		var why := str(_prompt.get("why_not", ""))
		_status.text = "You cannot answer from here. " + (why if why != "" else "Use its terminal.")
	_status.visible = _status.text != "" or s == "looking"
	_status.add_theme_color_override("font_color", Palette.state_color("needs_input"))
	_fill_keys()
	_lock_keys(true)
	_stripe.queue_redraw()
	_place()

func _body() -> String:
	var lines: Array = _prompt.get("lines", [])
	return "\n".join(PackedStringArray(lines)).strip_edges(false, true) if not lines.is_empty() else str(_prompt.get("summary", ""))

func _fill_risks() -> void:
	for c in _risks.get_children():
		c.queue_free()
	for r: Dictionary in _prompt.get("risk", []):
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Glass.box(Color(1, 0.2, 0.1, 0.14), Glass.RED, 8, 1, 11))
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
		var b := KeyButton.create(str(n), Glass.fit(Glass.RAJ_BOLD, str(o.get("label", "")), 23, WIDTH - 130), _choose.bind(n))
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_options.add_child(b)

func _fill_keys() -> void:
	for c in _keys.get_children():
		c.queue_free()
	var green := Palette.state_color("working")
	if state == "armed":
		_keys.add_child(KeyButton.create("ENTER", "YES, DO IT ANYWAY", confirm, Glass.RED))
		_keys.add_child(KeyButton.create("ESC", "STEP BACK", _set_state.bind("ready")))
		return
	if state == "text":
		_keys.add_child(KeyButton.create("ENTER", "SEND", func() -> void: answer("text", _edit.text.strip_edges())))
		_keys.add_child(KeyButton.create("ESC", "STEP BACK", _set_state.bind("ready"), Glass.DIM))
		return
	if state == "ready":
		if can("approve"):
			_keys.add_child(KeyButton.create(Glass.key_name("approve"), "APPROVE", answer.bind("approve"), green))
		if can("approve_always"):
			_keys.add_child(KeyButton.create("A", "ALWAYS", answer.bind("approve_always"), green))
		if can("deny"):
			_keys.add_child(KeyButton.create(Glass.key_name("deny"), "DENY", answer.bind("deny"), Glass.RED.lerp(Glass.ORANGE, 0.25)))
		if can("text"):
			_keys.add_child(KeyButton.create(Glass.key_name("type"), "ANSWER IN WORDS", _write))
	_keys.add_child(KeyButton.create(Glass.key_name("use"), "TERMINAL", _to_terminal))
	_keys.add_child(KeyButton.create("ESC", "LATER" if state != "sent" else "CLOSE", close, Glass.DIM))

func _lock_keys(on: bool) -> void:
	for b in _keys.get_children() + _options.get_children():
		if b is BaseButton and not b.get("key") in ["ESC", Glass.key_name("use")]:
			(b as BaseButton).disabled = on
			(b as BaseButton).queue_redraw()

## The words take the height that the risks, the options and the keys leave. What does not fit there scrolls.
func _place() -> void:
	var rest := _panel.get_combined_minimum_size().y - _scroll.custom_minimum_size.y
	var low := minf(most_y, size.y - 32.0)
	var tallest := clampf(low - 16.0 - rest, 96.0, 430.0)
	_scroll.custom_minimum_size = Vector2(WIDTH - 90, minf(_lines.get_combined_minimum_size().y, tallest))
	_panel.size = Vector2(WIDTH, 0)
	var at := (size - _panel.size) / 2.0 - Vector2(0, 24)
	_panel.position = Vector2(at.x, maxf(minf(at.y, low - _panel.size.y), 16.0)).round()
