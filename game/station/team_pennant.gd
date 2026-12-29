class_name TeamPennant
extends DeskThing
## Shows who belongs together: a parent and its children fly a pennant in one colour over their desks, and a thread runs from each
## child's mast to the parent's, over everybody's head. A child in another room has only a tag with the parent's name.
## Origin: that of the beacon's pole. Self-contained: put it anywhere, call fly() and tag().

const HOIST := Vector3(0, 1.62, -0.094)
const TOP := Vector3(0, 1.878, -0.094)
const REACH := 11.0                 ## metres; a longer thread would only be in the way
const SAG := 0.05

static var _flying := {}            ## window id -> pennant, of those that are up

var window_id := ""
var parent_id := ""                 ## window of the parent when it is in the same room
var leads := false

var _cloth := MeshInstance3D.new()
var _dye := ShaderMaterial.new()
var _thread := MeshInstance3D.new()
var _yarn: StandardMaterial3D
var _tag := Node3D.new()
var _tag_text: Label3D
var _linked: TeamPennant
var _colour := Color.WHITE
static var _shapes := {}

func _init() -> void:
	super()
	var mast := StationKit.make("mast")
	# So near to the lamp its shadow would be a black bar across the room.
	(mast.get_child(0) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mast)
	_dye.shader = preload("res://station/pennant.gdshader")
	_cloth.position = HOIST
	_cloth.material_override = _dye
	_cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloth.custom_aabb = AABB(Vector3(-0.1, -0.1, -0.2), Vector3(0.6, 0.4, 0.4))
	body.add_child(_cloth)
	_thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_thread)
	_tag.position = Vector3(0, 0.66, 0.012)
	_tag.rotation = Vector3(0, -0.12, 0.05)
	_tag.visible = false
	_tag.add_child(StationKit.make("tag"))
	add_child(_tag)
	_tag_text = StationKit.label(StationKit.SIGN, 48, Color("#FFDCA4"), 0.013)
	_tag_text.position = Vector3(0, -0.0505, 0.0020)
	_tag_text.line_spacing = -8.0
	_tag.add_child(_tag_text)

func _enter_tree() -> void:
	add_to_group(&"team_pennants")
	if shown:
		_flying[window_id] = self
		_tell_others()

func _exit_tree() -> void:
	_strike()

## One colour for a parent and all its children, wherever it is asked for.
static func colour_of(parent_window: String) -> Color:
	var h := Palette.hash_of("team " + parent_window)
	return Color.from_hsv([0.0, 0.07, 0.14, 0.30, 0.46, 0.56, 0.66, 0.78, 0.90][h % 9], 0.72, 0.80 if h / 9 % 2 else 0.62)

## of: the window of the team's parent, "" takes the pennant down. leader: this desk is the parent's.
func fly(of: String, leader: bool) -> void:
	leads = leader
	parent_id = "" if leader else of
	if of == "":
		reveal(false)
		_strike()
		return
	_colour = colour_of(of)
	_dye.set_shader_parameter("colour", _colour)
	_dye.set_shader_parameter("leader", 1.0 if leader else 0.0)
	_cloth.mesh = _flag(leader)
	reveal(true)
	if is_inside_tree():
		_flying[window_id] = self
		_tell_others()

## A small brass tag on the pole. "" takes it off.
func tag(text: String) -> void:
	if (text != "") != _tag.visible:
		stirred.emit()
	_tag_text.text = text
	StationKit.fit(_tag_text, 0.094, 0.036)
	_tag.visible = text != ""

func has_thread() -> bool:
	return _thread.visible and _thread.mesh != null

## Somebody's pennant went up or down: is the parent's among them?
func match_thread() -> void:
	var other: TeamPennant = _flying.get(parent_id) if parent_id != "" and shown else null
	if other == _linked and (other == null or has_thread()):
		return
	_linked = other
	_thread.visible = other != null
	if other == null:
		return
	var to := to_local(other.to_global(TOP))
	if to.distance_to(TOP) > REACH:
		_thread.visible = false
		return
	_thread.mesh = _spin(TOP, to)
	_yarn = Mats.glow(_colour, 0.55)
	_thread.material_override = _yarn
	if moves():
		_thread.scale = Vector3.ONE * 0.02
		_thread.position = TOP * 0.98
		var t := create_tween().set_parallel()
		t.tween_property(_thread, "scale", Vector3.ONE, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_property(_thread, "position", Vector3.ZERO, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _strike() -> void:
	if _flying.get(window_id) == self:
		_flying.erase(window_id)
	_linked = null
	_thread.visible = false
	_tell_others()

func _tell_others() -> void:
	var tree := get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	if tree:
		tree.call_group_flags(SceneTree.GROUP_CALL_DEFERRED, &"team_pennants", &"match_thread")

func _arrive(t: float) -> void:
	_here = t
	body.visible = t > AWAY
	body.scale = Vector3(1, maxf(t, AWAY), 1)

## A thread with a little slack and a few small flags on it, as at a fair.
static func _spin(a: Vector3, b: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := a.distance_to(b)
	var steps := clampi(int(length * 5.0), 4, 48)
	var at := func(t: float) -> Vector3: return a.lerp(b, t) + Vector3(0, -SAG * 4.0 * t * (1.0 - t), 0)
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP).normalized() * 0.0022
	for i in steps:
		var p: Vector3 = at.call(i / float(steps))
		var q: Vector3 = at.call((i + 1) / float(steps))
		for w: Vector3 in [side, Vector3(0, 0.0022, 0)]:
			_quad(st, p - w, q - w, q + w, p + w)
	var flags := int(length / 0.62)
	for i in range(1, flags):
		var p: Vector3 = at.call(i / float(flags))
		st.add_vertex(p + along * 0.028)
		st.add_vertex(p - along * 0.028)
		st.add_vertex(p + Vector3(0, -0.062, 0))
		st.add_vertex(p - along * 0.028)
		st.add_vertex(p + along * 0.028)
		st.add_vertex(p + Vector3(0, -0.062, 0))
	st.generate_normals()
	return st.commit()

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p: Vector3 in [a, b, c, a, c, d, a, c, b, a, d, c]:
		st.add_vertex(p)

## The parent's is longer and has two tails; the others are plain wedges. UV.x runs from the mast to the tip.
static func _flag(leader: bool) -> ArrayMesh:
	if _shapes.has(leader):
		return _shapes[leader]
	const N := 14
	var size := Vector2(0.40, 0.19) if leader else Vector2(0.27, 0.135)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in N + 1:
		var u := i / float(N)
		var half := size.y * 0.5 * (lerpf(1.0, 0.62, u) if leader else lerpf(1.0, 0.03, u))
		for v: float in [0.0, 0.5, 1.0]:
			# The middle ends before the tails do.
			var x := size.x * (u if not leader or v != 0.5 else u * 0.74)
			st.set_uv(Vector2(x / 0.40, v))
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(x, size.y * 0.5 + half * (1.0 - 2.0 * v), 0))
	for i in N:
		for k in 2:
			var a := i * 3 + k
			for j: int in [a, a + 3, a + 1, a + 1, a + 3, a + 4]:
				st.add_index(j)
	_shapes[leader] = st.commit()
	return _shapes[leader]
