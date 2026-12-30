class_name CharacterTag
extends Node3D
## Name and state above the head. Comes up as you walk closer, and goes away when you are face to face.

const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")
const FULL := 5.5
const GONE := 9.0
const FACE_TO_FACE := 1.3
const ASLEEP := Color("#9FB4D8")
const ON_TOP := 20          ## after moonbeams, mist and steam, which would wash the letters out

static var _quad: QuadMesh

var _c: Character
var _name := Label3D.new()
var _state := Label3D.new()
var _icon := MeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _alpha := -1.0
var _color := Color.WHITE

func setup(c: Character) -> void:
	_c = c
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(0.11, 0.11)
	for l: Label3D in [_name, _state]:
		l.font = FONT
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.pixel_size = 0.0016
		l.outline_size = 12
		l.outline_modulate = Color(0.02, 0.025, 0.035, 0.85)
		l.double_sided = false
		l.shaded = false
		l.render_priority = ON_TOP
		l.outline_render_priority = ON_TOP - 1
		add_child(l)
	_name.font_size = 56
	_name.modulate = Palette.BONE
	_state.font_size = 38
	_mat.shader = preload("shaders/state_icon.gdshader")
	_mat.render_priority = ON_TOP
	_icon.mesh = _quad
	_icon.material_override = _mat
	_icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_icon)
	_name.offset = Vector2(0, 26)
	_state.offset = Vector2(0, -17)
	_icon.position.y = 0.17
	top_level = true
	visible = false

func refresh() -> void:
	var a := _c.agent
	_name.text = str(a.get("name", "")).left(28)
	_color = ASLEEP if _c.asleep else Palette.state_color(_c.state)
	_state.text = "ASLEEP" if _c.asleep else Palette.state_label(_c.state) if _c.state != "unknown" else ""
	_mat.set_shader_parameter("kind", 7 if _c.asleep else ["working", "needs_input", "idle", "done", "errored", "limit_reached", "unknown"].find(_c.state))
	_mat.set_shader_parameter("color", _color)
	_alpha = -1.0
	# The name that was given goes first, and the one that TUIOS knows stays beside it.
	var given := str(a.get("display_name", ""))
	if given != "" and given.to_lower() != _name.text.to_lower():
		_state.text += ("  ·  " if _state.text != "" else "") + _name.text
		_name.text = given.left(28)

func fade(cam: Camera3D, far: float) -> void:
	var a := 0.0
	if cam:
		a = (1.0 - smoothstep(FULL, GONE, far)) * smoothstep(FACE_TO_FACE * 0.75, FACE_TO_FACE, far)
	if _c.state in ["needs_input", "errored"] and cam:
		a = maxf(a, 1.0 - smoothstep(12.0, 18.0, far))   # these are meant to be seen across the room
	if a > 0.01:
		global_position = _c.head_position() + Vector3(0, 0.36, 0)
		scale = Vector3.ONE * clampf(far / 5.0, 0.42, 2.2)
		# A name that the upper edge of the picture would cut in two goes away before.
		var top := cam.to_local(global_position + Vector3(0, 0.23 * scale.y, 0))
		a *= smoothstep(0.0, 0.05, 1.0 - top.y / maxf(-top.z * tan(deg_to_rad(cam.fov) * 0.5), 0.01))
	visible = a > 0.01
	if not visible:
		return
	if absf(a - _alpha) > 0.01:
		_alpha = a
		_name.modulate.a = a
		_name.outline_modulate.a = a * 0.85
		_state.modulate = Color(_color, a)
		_state.outline_modulate.a = a * 0.85
		_mat.set_shader_parameter("alpha", a)
