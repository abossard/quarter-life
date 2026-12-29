extends Control
## You sit at a pane: the camera is at the CRT and every key goes to it. A frame makes that plain.
## Escape is a key like any other when tapped; held, it takes you back.

signal opened(window: String)
signal closed(window: String)

const Glass := preload("res://ui/glass.gd")
const TermKeys := preload("res://player/term_keys.gd")

const HOLD := 0.8
const TAP := 0.35

var net: Object = Net        ## a test puts its own here
var window := ""
var mac := OS.get_name() == "macOS"

var _esc := -1.0             ## how long Escape is down, or -1
var _opening_key := KEY_NONE
var _shown := 0.0
var _typed := 0.0            ## the key lamp
var _time := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	Bus.window_removed.connect(func(w: String, _s: String) -> void:
		if w == window and is_open():
			Bus.toast.emit("That pane has closed", "warn")
			close())

func is_open() -> bool:
	return window != ""

func open(to: String, opened_by := KEY_NONE) -> void:
	window = to
	_opening_key = opened_by
	_esc = -1.0
	visible = true
	opened.emit(to)

func close() -> void:
	if not is_open():
		return
	var was := window
	window = ""
	_esc = -1.0
	closed.emit(was)

func send(data: String) -> void:
	if data != "":
		_typed = 1.0
		net.term(window, data)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_esc = -1.0   # its release will never come

## Before anything else sees the key.
func _input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not is_open():
		return
	get_viewport().set_input_as_handled()
	if _opening_key != KEY_NONE:
		var same := k.physical_keycode == _opening_key
		if not same or not k.pressed:
			_opening_key = KEY_NONE
		if same:
			return
	var plain := not (k.shift_pressed or k.ctrl_pressed or k.alt_pressed or k.meta_pressed)
	if (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE) and plain:
		if k.pressed and not k.echo:
			_esc = 0.0
		elif not k.pressed:
			if _esc >= 0.0 and _esc < TAP:
				send(TermKeys.ESC)
			_esc = -1.0
		return
	if k.pressed and TermKeys.is_paste(k, mac):
		var kind: String = Store.window(window).get("kind", "")
		send(TermKeys.paste(DisplayServer.clipboard_get(), kind != "process"))
		return
	send(TermKeys.encode(k, mac))

func _process(delta: float) -> void:
	_shown = move_toward(_shown, 1.0 if is_open() else 0.0, delta * 3.2)
	visible = _shown > 0.0
	if not visible:
		return
	_time += delta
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
	if w.is_empty():
		return
	var name := Store.name_of(window).to_upper()
	var place: String = Store.session(w.get("session", "")).get("label", "")
	var title := "AT THE TERMINAL OF " + name
	var tw := Glass.measure(Glass.RAJ_BOLD, title, 26)
	var pw := Glass.measure(Glass.RAJ, place, 22)
	var head := Rect2(r.position.x + 40, r.position.y - 4, tw + pw + 96, 40)
	Glass.plate(self, head, 12, Color(0.03, 0.022, 0.014, 0.94 * a), Glass.fade(Glass.ORANGE, a), 2.0)
	draw_circle(head.position + Vector2(24, 20), 6.0, Glass.fade(Glass.ORANGE.lerp(Color.WHITE, _typed), a * (0.35 + 0.65 * maxf(_typed, 0.5 + 0.5 * sin(_time * 3.0)))), true, -1.0, true)
	Glass.text(self, Glass.RAJ_BOLD, head.position + Vector2(42, 29), title, 26, Glass.fade(Glass.ORANGE, a))
	Glass.text(self, Glass.RAJ, head.position + Vector2(58 + tw, 28), place, 22, Glass.fade(Glass.DIM, a))
	var left := "EVERY KEY GOES TO THIS PANE"
	var leave := "HOLD TO LEAVE"
	var lw := Glass.measure(Glass.RAJ, left, 22)
	var ew := Glass.measure(Glass.RAJ_BOLD, leave, 24)
	var foot := Rect2(r.end.x - 40 - (lw + ew + 130), r.end.y - 36, lw + ew + 130, 40)
	Glass.plate(self, foot, 12, Color(0.03, 0.022, 0.014, 0.94 * a), Glass.fade(Glass.ORANGE, a), 2.0)
	Glass.text(self, Glass.RAJ, foot.position + Vector2(20, 28), left, 22, Glass.fade(Glass.DIM, a))
	var kw := Glass.key_cap(self, foot.position + Vector2(lw + 42, 5), "ESC", 30, Glass.fade(Glass.ORANGE, a), clampf(_esc / HOLD, 0.0, 1.0))
	Glass.text(self, Glass.RAJ_BOLD, foot.position + Vector2(lw + 52 + kw, 28), leave, 24, Glass.fade(Glass.ORANGE, a))
