class_name NamePlate
extends Node3D
## The brass plate over the tube: who sits here, which branch, and behind a window at its end a flap with the state as a shape and a word.
## Origin: underside, middle.

const NAME_FONT: Font = preload("res://station/fonts/engraved.tres")
const TILT := -10.0
const WIDE := 0.392                 ## room for the engraving
const LEFT := -0.279
const SHAPES := {"working": 1, "needs_input": 2, "idle": 3, "done": 4, "errored": 5, "limit_reached": 6, "unknown": 7,
	"asleep": 8, "running": 9, "shell": 10, "ended": 11}
## Not states of an agent, so Palette has neither a word nor a colour for them.
const PANE_WORDS := {"asleep": ["ASLEEP", Color("#8A93B8")], "running": ["RUNNING", Color("#D8B070")], "shell": ["SHELL", Color("#9AA39A")], "ended": ["ENDED", Color("#8A7A70")]}

var state := ""                     ## as asked for, one of SHAPES; the flap may still be turning

var _face := Node3D.new()
var _name: Label3D
var _lines: Label3D
var _flap := Node3D.new()
var _card := ShaderMaterial.new()
var _word: Label3D
var _shown := ""
var _written := PackedStringArray()
var _turn: Tween

func _init() -> void:
	add_child(StationKit.make("plate"))
	_face.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(TILT)), Vector3(0, 0.083, 0)).translated_local(Vector3(0, 0, 0.0040))
	add_child(_face)
	# Engraving: a dark cut, filled with the luminous paint of old instruments, so that it reads in the dark.
	_name = StationKit.label(NAME_FONT, 96, Color("#FFD9A0"), 0.040)
	_name.outline_size = 12
	_name.outline_modulate = Color("#120A03")
	_name.shaded = false
	_name.position = Vector3(LEFT, 0.0270, 0.0)
	_lines = StationKit.label(StationKit.SIGN, 64, Color("#E8A860") * 0.95, 0.0205)
	_lines.shaded = false
	_lines.line_spacing = -12.0
	_lines.position = Vector3(LEFT, -0.0275, 0.0)
	for l: Label3D in [_name, _lines]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_face.add_child(l)
	_flap.position = Vector3(0.206, 0, -0.0062)
	_face.add_child(_flap)
	var q := QuadMesh.new()
	q.size = Vector2(0.150, 0.092)
	var card := MeshInstance3D.new()
	card.mesh = q
	_card.shader = preload("res://station/state_card.gdshader")
	card.material_override = _card
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flap.add_child(card)
	_word = StationKit.label(StationKit.SIGN, 64, Color.WHITE, 0.030)
	_word.shaded = false
	_word.position = Vector3(0, -0.0255, 0.0006)
	_flap.add_child(_word)

## title: who; job: the name in TUIOS and the workspace; branch: with its mark in front, "" for none.
func write(title: String, job: String, branch: String) -> void:
	# To shorten a name takes a while, and most messages do not change it.
	var words := PackedStringArray([title, job, branch])
	if words == _written:
		return
	_written = words
	_name.text = shorten(title, NAME_FONT, 96, WIDE / 0.00031)
	_name.pixel_size = 0.00055
	StationKit.fit(_name, WIDE, 0.045)
	var small := 0.000305
	var lines := PackedStringArray()
	if job != "":
		lines.append(shorten(job, StationKit.SIGN, 64, WIDE / small))
	if branch != "":
		lines.append(shorten(branch, StationKit.SIGN, 64, WIDE / small))
	_lines.text = "\n".join(lines)
	_lines.pixel_size = small
	# With one line under it the name may sink a little.
	_name.position.y = 0.0270 if lines.size() > 1 else 0.0200
	_lines.position.y = -0.0275 if lines.size() > 1 else -0.0310

## Cuts from the middle until it fits: a branch is known by its beginning and its end.
static func shorten(text: String, font: Font, size: int, wide: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= wide:
		return text
	# In halves: to measure a text whose letters this machine has to look for takes a while, and any program may set a title.
	var best := text.left(3) + "\u2026"
	var low := 5
	var high := text.length() - 1
	while low <= high:
		var keep := (low + high) / 2
		var head := ceili(keep * 0.5)
		var cut := text.left(head).strip_edges(false, true) + "\u2026" + text.right(keep - head)
		if font.get_string_size(cut, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= wide:
			best = cut
			low = keep + 1
		else:
			high = keep - 1
	return best

func set_state(new_state: String, at_once := false) -> void:
	state = new_state
	if at_once or not is_inside_tree():
		if _turn:
			_turn.kill()
		_flap.rotation.x = 0.0
		_paint()
	elif _shown != state and not (_turn and _turn.is_running()):
		_start_turn()

func _start_turn() -> void:
	Sfx.play_at("relay", self, -4.0)
	_turn = create_tween()
	_turn.tween_property(_flap, "rotation:x", -PI / 2, 0.10).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_turn.tween_callback(func() -> void:
		_paint()
		_flap.rotation.x = PI / 2)
	_turn.tween_property(_flap, "rotation:x", 0.0, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
	# It may have changed again meanwhile.
	_turn.tween_callback(func() -> void: if _shown != state: _start_turn.call_deferred())

func _paint() -> void:
	_shown = state
	var own: Array = PANE_WORDS.get(state, [Palette.state_label(state), Palette.state_color(state)])
	var colour: Color = own[1]
	var quiet := PANE_WORDS.has(state) or state in ["idle", "unknown"]
	_card.set_shader_parameter("colour", colour)
	_card.set_shader_parameter("shape", SHAPES.get(state, SHAPES["unknown"]))
	_card.set_shader_parameter("dim", 0.42 if quiet else 1.0)
	_word.text = own[0]
	_word.modulate = colour.lerp(Color.WHITE, 0.25) * (0.62 if quiet else 1.0)
	_word.modulate.a = 1.0
	StationKit.fit(_word, 0.134, 0.031)
