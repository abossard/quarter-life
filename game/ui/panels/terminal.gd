extends Control
## You sit at a pane: the camera is at the CRT and every key goes to it. A frame makes that plain.
## Escape is a key like any other when tapped; held, it takes you back. Another key does it at once (Settings, leave_terminal).
##
## A pane that somebody holds takes nothing until you have said that you mean it.

signal opened(window: String)
signal closed(window: String)

const Glass := preload("res://ui/glass.gd")
const Words := preload("res://ui/words.gd")
const TermKeys := preload("res://player/term_keys.gd")
const Toasts := preload("res://ui/visor/toasts.gd")

const HOLD := 0.8
const TAP := 0.35
const GUARD := 0.45          ## seconds without a key before a pane that asks something takes one
const TELL := 0.2            ## seconds

var net: Object = Net        ## a test puts its own here
var window := ""
var mac := Settings.mac
var by_itself := false       ## it closed under your hands
var ime := _tell_system      ## a test listens here
var news := Toasts.new()     ## warnings and errors: the visor is dark while one sits here

var _esc := -1.0             ## how long Escape is down, or -1
var _opening_key := KEY_NONE
var _shown := 0.0
var _typed := 0.0            ## the key lamp
var _time := 0.0
var _refused := 0.0         ## a key was turned away
var _wait := 0.0             ## what is left of GUARD
var _agreed := ""            ## the hold that you decided to pass over
var _line := true
var _composing := ""         ## what an input method has so far, and nobody has sent yet
var _tell_in := 0.0          ## seconds until the system hears again that somebody writes
var _held := {}              ## the key that is down, and what it typed

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	news.aside = true
	add_child(news)
	Bus.connected.connect(func(_h: Dictionary) -> void: _line = true)
	Bus.disconnected.connect(func(_r: String) -> void: _line = false)
	Bus.window_removed.connect(func(w: String, _s: String) -> void:
		if w == window and is_open():
			Bus.toast.emit("That pane has moved to another room" if Store.windows.has(w) else "That pane has closed", "warn")
			by_itself = true
			close())

func is_open() -> bool:
	return window != ""

func open(to: String, opened_by := KEY_NONE) -> void:
	window = to
	by_itself = false
	_opening_key = opened_by
	_esc = -1.0
	_agreed = ""
	# Whoever was still typing when the pane opened must not answer its question.
	_wait = GUARD if Store.prompts.has(to) or Store.agent(to).get("state", "") == "needs_input" else 0.0
	_held = {}
	_composing = ""
	news.aside = false
	visible = true
	_compose(not is_book())
	opened.emit(to)

func close() -> void:
	if not is_open():
		return
	var was := window
	window = ""
	_esc = -1.0
	news.aside = true
	_compose(false)
	closed.emit(was)

## Dead keys, and the input methods for Chinese, Japanese and Korean, work only while the system knows that somebody writes.
## What they make comes as a key without a name, with the character.
func _compose(on: bool) -> void:
	_tell_in = TELL
	ime.call(on)

func _tell_system(on: bool) -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_IME):
		DisplayServer.window_set_ime_active(on)
		if on:
			# Where the list of choices opens: by the line in which the text is shown that is not sent yet.
			var at := get_viewport().get_screen_transform() * (get_global_transform_with_canvas() * Vector2(size.x * 0.3, size.y - 60.0))
			DisplayServer.window_set_ime_position(Vector2i(at))

## Whether what one types gets to the pane at all.
func has_line() -> bool:
	var tuios: Variant = Store.hello.get("tuios")
	return _line and not (tuios is Dictionary and not (tuios as Dictionary).get("connected", true))

## The built-in manager has no pane. Their screen shows a book, and nobody types in there.
func is_book() -> bool:
	return window == "manager" and Store.manager.get("mode", "") != "agent"

func send(data: String) -> void:
	if data != "" and not is_book():
		_typed = 1.0
		net.term(window, data)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_esc = -1.0   # its release will never come
		_held = {}
	elif what == NOTIFICATION_OS_IME_UPDATE and is_open():
		_composing = DisplayServer.ime_get_text()

## Before anything else sees the key.
func _input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not is_open():
		return
	get_viewport().set_input_as_handled()
	if k.keycode == KEY_NONE and k.physical_keycode == KEY_NONE and k.unicode == 0:
		return
	if _opening_key != KEY_NONE:
		var same := k.physical_keycode == _opening_key
		if not same or not k.pressed:
			_opening_key = KEY_NONE
		if same:
			return
	if e.is_action_pressed("leave_terminal"):
		close()
		return
	var plain := not (k.shift_pressed or k.ctrl_pressed or k.alt_pressed or k.meta_pressed)
	var escape := (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE) and plain
	if _wait > 0.0 and k.pressed and not k.echo:
		_wait = GUARD
		_refused = 1.0
	if _wait > 0.0 and not escape:
		return
	if escape:
		if k.pressed and not k.echo:
			_esc = 0.0
		elif k.pressed and _esc < 0.0 and Settings.web:
			_esc = TAP        # the browser kept the first one, and this one is held already
		elif not k.pressed:
			if _esc >= 0.0 and _esc < TAP and _wait == 0.0:   # it would be a no
				send(TermKeys.ESC)
			_esc = -1.0
		return
	if warning() != "":
		if k.pressed and not k.echo and k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_agreed = Words.hold_of(window)
			Sfx.play("ui_send")
		elif k.pressed and not k.echo and not k.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
			_refused = 1.0
			Sfx.play("ui_deny")
		return
	if k.pressed and TermKeys.is_paste(k, mac):
		var kind: String = Store.window(window).get("kind", "")
		send(TermKeys.paste(DisplayServer.clipboard_get(), kind != "process"))
		return
	var typed := TermKeys.encode(k, mac)
	if k.echo and typed == "" and _held.get("key") == k.physical_keycode:
		# With an input method a Mac repeats a held letter without saying which.
		typed = _held["typed"]
	elif k.pressed and not k.echo:
		_held = {"key": k.physical_keycode, "typed": typed}
	send(typed)

## Who holds this pane and why, as long as you have not passed over it. "" when you may type.
func warning() -> String:
	var hold := Words.hold_of(window)
	return hold if hold != _agreed else ""

func _process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_refused = move_toward(_refused, 0.0, delta * 2.5)
	_shown = move_toward(_shown, 1.0 if is_open() else 0.0, delta * 3.2)
	visible = _shown > 0.0
	if not visible:
		return
	_time += delta
	_tell_in -= delta
	# X11 wants to hear it twice, and again when the window was away. Not in the middle of a word: that could end it.
	if is_open() and not is_book() and _tell_in <= 0.0 and _composing == "":
		_compose(true)
	_typed = move_toward(_typed, 0.0, delta * 5.0)
	if _esc >= 0.0:
		_esc += delta
		if _esc >= HOLD:
			close()
	queue_redraw()

func _draw() -> void:
	var a := smoothstep(0.0, 1.0, _shown)
	var inset := 18.0 + (1.0 - a) * 60.0
	var r := Rect2(Vector2(inset, inset), size - Vector2(inset, inset) * 2.0)
	# Dark to the edge, so that the pane is the only bright thing.
	for i in 6:
		draw_rect(Rect2(Vector2.ONE * i * 3.0, size - Vector2.ONE * i * 6.0), Color(0, 0, 0, 0.5 * a), false, 3.0)
	Glass.plate(self, r, 26, Color.TRANSPARENT, Color(0, 0, 0, 0.6 * a), 7.0)
	Glass.plate(self, r, 26, Color.TRANSPARENT, Glass.fade(Glass.ORANGE, a), 2.5)
	var w := Store.window(window)
	if w.is_empty() and window != "manager":
		return
	var name := Words.both_names(window).to_upper()
	var place: String = Words.room(Store.session(w.get("session", ""))) if window != "manager" else "The office"
	var narrow := size.x < 1100.0
	var title := Glass.fit(Glass.RAJ_BOLD, name if narrow else ("AT THE DESK OF " if is_book() else "AT THE TERMINAL OF ") + name, 26, size.x * 0.55)
	var tw := Glass.measure(Glass.RAJ_BOLD, title, 26)
	var pw := Glass.measure(Glass.RAJ, place, 22)
	var head := Rect2(r.position.x + 40, r.position.y - 4, tw + pw + 96, 40)
	Glass.plate(self, head, 12, Color(0.03, 0.022, 0.014, 0.94 * a), Glass.fade(Glass.ORANGE, a), 2.0)
	draw_circle(head.position + Vector2(24, 20), 6.0, Glass.fade(Glass.ORANGE.lerp(Color.WHITE, _typed), a * (0.35 + 0.65 * maxf(_typed, Glass.beat(3.0, 0.0)))), true, -1.0, true)
	Glass.text(self, Glass.RAJ_BOLD, head.position + Vector2(42, 29), title, 26, Glass.fade(Glass.ORANGE, a))
	Glass.text(self, Glass.RAJ, head.position + Vector2(58 + tw, 28), place, 22, Glass.fade(Glass.DIM, a))
	var left := "THE BOOK OF THE OFFICE. IT IS ONLY FOR READING" if is_book() else ("EVERY KEY GOES TO THIS PANE" if not narrow else "EVERY KEY GOES HERE")
	var dead := not is_book() and not has_line()
	if dead:
		left = "NO LINE TO TUIOS. WHAT YOU TYPE IS LOST"
	left = Glass.fit(Glass.RAJ, left, 22, size.x * 0.5)
	var leave := "HOLD TO LEAVE" if Settings.hold_keys else "LEAVE"
	var lw := Glass.measure(Glass.RAJ, left, 22)
	var ew := Glass.measure(Glass.RAJ_BOLD, leave, 24)
	_draw_warning(r, a)
	var foot := Rect2(r.end.x - 40 - (lw + ew + 130), r.end.y - 36, lw + ew + 130, 40)
	Glass.plate(self, foot, 12, Color(0.03, 0.022, 0.014, 0.94 * a), Glass.fade(Glass.ORANGE, a), 2.0)
	Glass.text(self, Glass.RAJ, foot.position + Vector2(20, 28), left, 22, Glass.fade(Glass.RED if dead else Glass.DIM, a))
	if _composing != "":
		var text := Glass.fit(Glass.MONO, _composing, 24, foot.position.x - r.position.x - 100.0)
		var line := Rect2(r.position.x + 40, foot.position.y, Glass.measure(Glass.MONO, text, 24) + 40, 40)
		Glass.plate(self, line, 12, Color(0.03, 0.022, 0.014, 0.94 * a), Glass.fade(Glass.DIM, a), 2.0)
		Glass.text(self, Glass.MONO, line.position + Vector2(20, 28), text, 24, Glass.fade(Glass.PALE, a))
		draw_rect(Rect2(line.position + Vector2(20, 33), Vector2(line.size.x - 40, 2)), Glass.fade(Glass.PALE, 0.6 * a))
	var kw := Glass.key_cap(self, foot.position + Vector2(lw + 42, 5), "ESC" if Settings.hold_keys else Glass.key_name("leave_terminal"), 30, Glass.fade(Glass.ORANGE, a), clampf(_esc / HOLD, 0.0, 1.0))
	Glass.text(self, Glass.RAJ_BOLD, foot.position + Vector2(lw + 52 + kw, 28), leave, 24, Glass.fade(Glass.ORANGE, a))

func _warning_width() -> float:
	return minf(size.x - 100.0, 860.0)

func _reason(why: String) -> PackedStringArray:
	return Glass.rows(Glass.RAJ_BOLD, "HANDS OFF FOR NOW. " + why, 24, _warning_width() - 84.0, 3)

## What the warning takes above the lower edge. 0 when there is none.
func warning_height() -> float:
	var why := warning() if is_open() else ""
	return 88.0 + _reason(why).size() * 28.0 if why != "" else 0.0

func _draw_warning(r: Rect2, a: float) -> void:
	var why := warning()
	if why == "":
		return
	var amber := Palette.state_color("needs_input")
	var wide := _warning_width()
	var shake := 0.0 if Settings.calm else sin(_time * 60.0) * 6.0 * _refused
	var rows := _reason(why)
	var tall := warning_height()
	var box := Rect2(r.position.x + (r.size.x - wide) / 2.0 + shake, r.end.y - 56.0 - tall, wide, tall)
	Glass.plate(self, box, 16, Color(0.05, 0.035, 0.012, 0.95 * a), Glass.fade(amber, a), 2.0 + 2.0 * _refused)
	Glass.stripes(self, Rect2(box.position + Vector2(18, 12), Vector2(wide - 36, 7)), Glass.fade(amber, 0.8 * a), 16)
	Glass.state_mark(self, box.position + Vector2(36, 45), 12.0, "needs_input", Glass.fade(amber, a))
	for i in rows.size():
		Glass.text(self, Glass.RAJ_BOLD, box.position + Vector2(60, 53 + i * 28), rows[i], 24, Glass.fade(amber, a))
	var x := box.position.x + 24.0
	box.position.y += (rows.size() - 1) * 28.0
	x += Glass.key_cap(self, Vector2(x, box.position.y + 72), Settings.key_label(KEY_ENTER), 30, Glass.fade(Glass.ORANGE, a)) + 10
	Glass.text(self, Glass.RAJ_BOLD, Vector2(x, box.position.y + 95), "TYPE ANYWAY", 22, Glass.fade(Glass.ORANGE, a))
	x += Glass.measure(Glass.RAJ_BOLD, "TYPE ANYWAY", 22) + 30
	if wide > 620.0:
		Glass.text(self, Glass.RAJ, Vector2(x, box.position.y + 95), "Until then nothing you press goes in.", 22, Glass.fade(Glass.PALE, a))
