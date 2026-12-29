class_name CommandRegister
extends DeskThing
## The desk bell and a little printer: the last command that finished, on a slip, with how it went. One ring when it went well,
## a thud and a puff of dust when it did not. Origin: underside, middle.

const SLOT := Vector3(-0.028, 0.080, -0.006)
const SLIP := Vector2(0.090, 0.150)

var line := ""
var code := 0
var rings := 0                      ## how often it has rung or thudded

var _bell: Node3D
var _case := Node3D.new()
var _slip := Node3D.new()
var _words: Label3D
var _result: Label3D
var _print: Tween
var _strike: Tween

func _init() -> void:
	super()
	body.add_child(_case)
	var model := StationKit.make("register")
	_case.add_child(model)
	_bell = model.get_node("Bell")
	# It is struck so often that it stays out of the mesh of the desk.
	for n: Node3D in model.get_children():
		n.set_meta("moves", true)
	_slip.position = SLOT
	_slip.rotation.x = -0.42
	_case.add_child(_slip)
	var paper := MeshInstance3D.new()
	paper.mesh = StationKit.strip(SLIP, 0.022)
	paper.material_override = StationKit.surface("slip")
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slip.add_child(paper)
	_words = StationKit.label(preload("res://assets/fonts/VT323.ttf"), 64, Color("#1E2430"), 0.0150)
	_words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_words.line_spacing = -10.0
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.position = Vector3(-0.040, SLIP.y * 0.84 - 0.002, 0.0012)
	_words.width = 0.080 / _words.pixel_size
	_slip.add_child(_words)
	_result = StationKit.label(StationKit.SIGN, 64, Color.BLACK, 0.0200)
	_result.position = Vector3(0, 0.030, 0.0012)
	_slip.add_child(_result)

## What the slip says. Prints a new one when it is another command than before, or when again is true.
func show_command(new_line: String, exit: int, again := false) -> void:
	new_line = StationKit.clean(new_line, 44)
	if shown and not again and new_line == line and exit == code:
		return
	line = new_line
	code = exit
	_words.text = "$ " + line
	_result.text = "\u2713 OK" if exit == 0 else "\u2717 EXIT %d" % exit
	_result.modulate = Color("#12693A") if exit == 0 else Color("#B5180E")
	StationKit.fit(_result, 0.080, 0.0200)
	reveal(true)
	if _print:
		_print.kill()
	_slip.scale = Vector3.ONE
	if not moves():
		return
	# It comes out line by line, not all at once.
	_slip.scale.y = 0.04
	_print = create_tween()
	for i in 6:
		_print.tween_property(_slip, "scale:y", (i + 1) / 6.0, 0.07)
		_print.tween_interval(0.06)
	_sound("teletype_line", -6.0)

## The command has just finished.
func ring(new_line: String, exit: int) -> void:
	show_command(new_line, exit, true)
	rings += 1
	if _strike:
		_strike.kill()
	_case.position = Vector3.ZERO
	_bell.rotation = Vector3.ZERO
	if not moves():
		return
	_strike = create_tween()
	if exit == 0:
		_sound("desk_bell")
		_strike.tween_method(func(t: float) -> void: _bell.rotation = Vector3(cos(t * 60.0), 0.0, sin(t * 60.0)) * 0.09 * exp(-t * 4.0), 0.0, 1.0, 1.0)
		_strike.tween_property(_bell, "rotation", Vector3.ZERO, 0.05)
	else:
		_strike.tween_property(_case, "position:y", 0.026, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_strike.tween_property(_case, "position:y", 0.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_strike.tween_callback(func() -> void:
			_sound("desk_thud")
			StationFx.puff(self, Vector3(0.0, 0.012, 0.05)))
