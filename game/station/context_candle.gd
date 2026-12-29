class_name ContextCandle
extends DeskThing
## How much of its memory an agent has used: a candle clock. It burns down past ten marks on a brass scale, and at the end there is
## a stub in a pool of wax and a flame that gutters. Origin: underside of the dish.

const TALL := 0.21                  ## metres from the first mark to the last
const DISH := 0.024
const LOW := 0.007                  ## what is left at the very end

var percent := -1.0                 ## as asked for
var burning := true

var _now := 0.0                     ## as shown
var _wax := ShaderMaterial.new()
var _flame := MeshInstance3D.new()
var _fire := ShaderMaterial.new()
var _burn: Tween
static var _shape: ArrayMesh

func _init() -> void:
	super()
	body.add_child(StationKit.make("candle_holder"))
	_wax.shader = preload("res://station/wax.gdshader")
	var candle := MeshInstance3D.new()
	candle.mesh = _candle()
	candle.material_override = _wax
	candle.position.y = DISH
	candle.custom_aabb = AABB(Vector3(-0.07, -0.02, -0.07), Vector3(0.14, 0.28, 0.14))
	candle.visibility_range_end = 22.0
	body.add_child(candle)
	var q := QuadMesh.new()
	q.size = Vector2(0.034, 0.066)
	q.center_offset = Vector3(0, 0.028, 0)
	_flame.mesh = q
	_fire.shader = preload("res://station/flame.gdshader")
	_flame.material_override = _fire
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(_flame)
	_melt(0.0)

func _ready() -> void:
	Settings.changed.connect(func(key: String) -> void: if key == "calm": _melt(_now))

func set_percent(p: float) -> void:
	if p == percent:
		return
	var fresh := percent < 0.0
	percent = p
	if p < 0.0:
		reveal(false)
		return
	if _burn:
		_burn.kill()
	reveal(true)
	if fresh or not moves():
		_melt(p)
		return
	# A candle does not grow: when there is room again, somebody puts up a new one.
	if p < _now - 15.0:
		_sound("prop_place", -8.0)
	_burn = create_tween()
	_burn.tween_method(_melt, _now, p, clampf(absf(p - _now) * 0.06, 0.4, 2.0)).set_trans(Tween.TRANS_SINE)

## Snuffs it while the agent sleeps.
func set_burning(on: bool) -> void:
	burning = on
	_wax.set_shader_parameter("lit", 1.0 if on else 0.0)
	_flame.visible = on

## Metres of wax over the dish.
static func height_of(p: float) -> float:
	return maxf(TALL * (1.0 - clampf(p, 0.0, 100.0) / 100.0), LOW)

func _melt(p: float) -> void:
	_now = p
	var h := height_of(p)
	_wax.set_shader_parameter("height", h)
	_wax.set_shader_parameter("pool", smoothstep(20.0, 95.0, p))
	_flame.position.y = DISH + h + 0.004
	var end := smoothstep(80.0, 94.0, p)
	_fire.set_shader_parameter("nervous", end * (0.0 if Settings.calm else 1.0))
	_flame.scale = Vector3.ONE * lerpf(1.0, 0.78, end)

## Rings of (radius, height over the shaft's place, how far up, part). See wax.gdshader.
static func _candle() -> ArrayMesh:
	if _shape:
		return _shape
	const SIDES := 26
	var rings: Array[Vector4] = [Vector4(0.0, 0.0042, 0, 0), Vector4(0.030, 0.0044, 0, 0), Vector4(0.050, 0.0030, 0, 0), Vector4(0.060, -0.004, 0, 0), Vector4(0.061, -0.014, 0, 0)]
	for i in 9:
		rings.append(Vector4(0.0140, 0.0, i / 8.0, 1))
	rings.append_array([Vector4(0.0128, 0.0022, 1, 1), Vector4(0.0108, 0.0012, 1, 1), Vector4(0.0060, -0.0024, 1, 1), Vector4(0.0, -0.0030, 1, 1)] as Array[Vector4])
	rings.append_array([Vector4(0.0011, -0.003, 1, 2), Vector4(0.0012, 0.009, 1, 2), Vector4(0.0, 0.0105, 1, 2)] as Array[Vector4])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings:
		for k in SIDES + 1:
			var a := TAU * k / SIDES
			st.set_uv(Vector2(r.z, r.w))
			st.add_vertex(Vector3(cos(a) * maxf(r.x, 1e-5), r.y + r.z * (0.1 if r.w == 1.0 else 0.0), sin(a) * maxf(r.x, 1e-5)))
	for i in rings.size() - 1:
		if rings[i].w != rings[i + 1].w:
			continue
		for k in SIDES:
			var v := i * (SIDES + 1) + k
			var flip := rings[i].w == 0.0
			for j: int in ([v, v + 1, v + SIDES + 1, v + 1, v + SIDES + 2, v + SIDES + 1] if flip else [v, v + SIDES + 1, v + 1, v + 1, v + SIDES + 1, v + SIDES + 2]):
				st.add_index(j)
	st.generate_normals()
	# The normals wanted a height to work with; the shader gives the real one.
	var a := st.commit_to_arrays()
	var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	for i in at.size():
		if uv[i].y == 1.0:
			at[i].y -= uv[i].x * 0.1
	a[Mesh.ARRAY_VERTEX] = at
	_shape = ArrayMesh.new()
	_shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return _shape
