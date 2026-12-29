class_name GuideTrail
extends MultiMeshInstance3D
## Small arrows of light on the floor, from your feet to the drone and a little beyond, so that the way can be seen
## where the drone is behind a corner. They stay where they are; only the light runs along them.

const STEP := 0.85
const COUNT := 14
const FROM := 1.3               ## metres ahead of you where the first one lies

var _shown := -1
var _time := 0.0
var _path := PackedVector3Array()
var _places: Array[Transform3D] = []
var _in: Array[float] = []       ## how much of each is there, 0 to 1

func _init() -> void:
	name = "GuideTrail"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _arrow()
	multimesh.instance_count = COUNT
	for i in COUNT:
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_places.append(Transform3D.IDENTITY)
		_in.append(0.0)

static func _arrow() -> ArrayMesh:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(m)
	# A bent bar, open to the back. -Z is forward.
	for s: float in [-1.0, 1.0]:
		var q := [Vector3(0, 0, -0.11), Vector3(s * 0.15, 0, 0.05), Vector3(s * 0.15, 0, 0.12), Vector3(0, 0, -0.04)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color.WHITE)
			st.set_normal(Vector3.UP)
			st.add_vertex(q[i])
	return st.commit()

## Lays the arrows along what is left of a path. along: how far the person is.
func lay(path: PackedVector3Array, along: float, length: float) -> void:
	var first := ceili((along + FROM) / STEP)
	if first == _shown and _path == path:
		return
	_shown = first
	_path = path
	for i in COUNT:
		var n := first + i
		var slot := posmod(n, COUNT)
		var at := n * STEP
		if at > length - 0.6:
			_places[slot] = Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
			continue
		var here := Guide.point_at(path, at)
		var on := Guide.point_at(path, minf(at + 0.3, length)) - here
		var t := Transform3D(Basis.looking_at(on) if Vector2(on.x, on.z).length() > 0.02 else Basis.IDENTITY, here + Vector3(0, 0.045, 0))
		if not t.origin.is_equal_approx(_places[slot].origin):
			_in[slot] = 0.0
		_places[slot] = t

func _process(delta: float) -> void:
	_time += delta
	for i in COUNT:
		_in[i] = move_toward(_in[i], 1.0, delta * 2.5)
		var order := posmod(i - _shown, COUNT)
		# The light runs ahead; in calm mode all of them glow evenly.
		var run := 0.75 if Settings.calm else 0.30 + 0.70 * pow(maxf(cos((order * 0.16 - _time * 0.75) * TAU), 0.0), 3.0)
		var far := 1.0 - smoothstep(0.55, 1.0, order / float(COUNT))
		multimesh.set_instance_transform(i, _places[i])
		multimesh.set_instance_color(i, Color(1.0, 0.62, 0.22) * (1.5 * run) * Color(1, 1, 1, _in[i] * far))
