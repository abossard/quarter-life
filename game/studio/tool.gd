extends Node3D
## The surveyor's board in the left hand: oak, a sheet with the plan of the room, a wax seal, and a brass lantern no larger
## than an egg cup that throws the panel and the things on the air.

const Plan := preload("res://studio/plan.gd")
const VIEW_FOV := 58.0
const VIEW_LAYER := 1 << 19
const REST := [Vector3(-0.315, -0.150, -0.56), Vector3(-30, 19, 4)]
const WORK := [Vector3(-0.415, -0.225, -0.56), Vector3(-42, 24, 8)]     ## while a thing is placed: out of the way
const AWAY := [Vector3(-0.42, -0.72, -0.40), Vector3(-80, 10, 20)]
const BOARD := Vector2(0.23, 0.31)
const OAK := "medieval_wood"
const LANTERN := Vector3(0.178, 0.148, 0.012)   ## its foot on the board

var studio: Studio
var _raise := 0.0
var _aside := 0.0
var _leaving := false
var _lag := Vector2.ZERO
var _last_look := Vector2.ZERO
var _glow: OmniLight3D
var _flame: StandardMaterial3D
var _time := 0.0
var _lens := Vector3.ZERO

func _ready() -> void:
	name = "Lantern"
	_make_board()
	_make_lantern()
	_make_arm()
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.layers = 1 | VIEW_LAYER
		mi.lod_bias = 100.0
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _view_material(mi.get_active_material(i)))
	_glow = OmniLight3D.new()
	_glow.light_cull_mask = VIEW_LAYER
	_glow.position = Vector3(0.05, 0.24, 0.30)
	_glow.omni_range = 1.4
	_glow.light_color = Color("#FFCB8A")
	_glow.light_volumetric_fog_energy = 0.0
	add_child(_glow)
	_place()

func put_away() -> void:
	_leaving = true

## Where the light comes out, on a screen of this size. The board has a field of view of its own.
func lens_on_screen(screen: Vector2) -> Vector2:
	var p := transform * _lens
	var f := 1.0 / tan(deg_to_rad(VIEW_FOV) * 0.5)
	return Vector2(0.5 + p.x / -p.z * f * screen.y / screen.x * 0.5, 0.5 - p.y / -p.z * f * 0.5) * screen

func _process(delta: float) -> void:
	_time += delta
	_raise = move_toward(_raise, 0.0 if _leaving else 1.0, delta * 3.2)
	_aside = move_toward(_aside, 1.0 if studio.is_placing() else 0.0, delta * 3.0)
	if _leaving and _raise <= 0.0:
		queue_free()
		return
	var p := studio.player
	var look := Vector2(p.yaw, p.pitch)
	var turn := Vector2(wrapf(look.x - _last_look.x, -PI, PI), look.y - _last_look.y) / maxf(delta, 0.001)
	_last_look = look
	_lag = _lag.lerp(turn.limit_length(5.0), 1.0 - exp(-11.0 * delta))
	var flicker := 0.0 if Settings.calm else sin(_time * 11.0) * 0.04 + sin(_time * 27.0) * 0.03
	_glow.light_energy = (0.62 + flicker * 2.0) * _raise
	_flame.emission_energy_multiplier = Mats.energy((5.0 + flicker * 14.0) * _raise)
	_place()

func _place() -> void:
	var up := smoothstep(0.0, 1.0, _raise)
	var a := smoothstep(0.0, 1.0, _aside)
	var where: Vector3 = (AWAY[0] as Vector3).lerp((REST[0] as Vector3).lerp(WORK[0], a), up)
	var turned: Vector3 = (AWAY[1] as Vector3).lerp((REST[1] as Vector3).lerp(WORK[1], a), up)
	var phase := studio.player.stride * PI
	var step := Vector3(cos(phase) * 0.010, -absf(cos(phase)) * 0.013, 0) * studio.player.bob
	position = where + step + Vector3(_lag.x * 0.010, -_lag.y * 0.010 + sin(_time * 1.4) * 0.002, 0)
	rotation_degrees = turned + Vector3(_lag.y * 1.2, _lag.x * 1.8, _lag.x)

# --- how it is made --------------------------------------------------------------------------------------------------

## x to the right, y along the board, z to the eye. The hand holds the left edge, low.
func _make_board() -> void:
	var b := MeshBatch.new()
	var oak := Mats.get_mat(OAK, 0.35, Color(1.0, 0.86, 0.7)).duplicate() as ORMMaterial3D
	oak.uv1_world_triplanar = false   # the grain moves with the board
	var brass := _brass()
	var x := BOARD.x * 0.5
	b.box(oak, Vector3(x, 0.02, 0), Vector3(BOARD.x, BOARD.y, 0.012), 0.004)
	b.box(brass, Vector3(x, BOARD.y * 0.5 + 0.004, 0.010), Vector3(0.085, 0.030, 0.010), 0.004)
	b.cylinder(brass, Vector3(x, BOARD.y * 0.5 + 0.018, 0.016), 0.006, 0.085, 12, 0.001, Basis(Vector3.BACK, PI / 2))
	for c: Vector2 in [Vector2(0.006, -0.129), Vector2(BOARD.x - 0.006, -0.129), Vector2(0.006, 0.169), Vector2(BOARD.x - 0.006, 0.169)]:
		b.box(brass, Vector3(c.x, c.y, 0), Vector3(0.018, 0.018, 0.0165), 0.003)
	# A blob of red wax holds the sheet at its foot. The quarter was pressed into it with a coin.
	var wax := Mats.plain(Color("#9E1220"), 0.28)
	b.lathe_at(wax, Vector3(x + 0.068, -0.098, 0.0085), PackedVector2Array([Vector2(0.0245, 0), Vector2(0.0245, 0.003), Vector2(0.0210, 0.0058), Vector2(0.0155, 0.0062), Vector2(0.0140, 0.0045), Vector2(0, 0.0045)]), 26, Basis(Vector3.RIGHT, PI / 2))
	var ribbon := Mats.plain(Color("#6E0D18"), 0.75)
	b.box(ribbon, Vector3(x + 0.060, -0.130, 0.0082), Vector3(0.010, 0.050, 0.0012), 0.0, Basis(Vector3.BACK, -0.16))
	b.box(ribbon, Vector3(x + 0.077, -0.130, 0.0080), Vector3(0.010, 0.046, 0.0012), 0.0, Basis(Vector3.BACK, 0.20))
	b.commit(self, "Board", false)
	var quarter := MeshInstance3D.new()
	var t := TextMesh.new()
	t.font = preload("res://assets/fonts/Rajdhani-Bold.ttf")
	t.text = "¼"
	t.font_size = 24
	t.pixel_size = 0.0009
	t.depth = 0.0012
	quarter.mesh = t
	t.material = Mats.plain(Color("#D8414C"), 0.35)
	quarter.position = Vector3(x + 0.068, -0.098, 0.0132)
	add_child(quarter)
	var sheet := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(BOARD.x - 0.022, BOARD.y - 0.035)
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = _plan()
	paper.roughness = 0.9
	paper.albedo_color = Color(0.72, 0.70, 0.66)   # the lantern stands right over it
	q.material = paper
	sheet.mesh = q
	sheet.position = Vector3(x, 0.008, 0.0072)
	add_child(sheet)

func _plan() -> Texture2D:
	var view := SubViewport.new()
	view.size = Vector2i(512, 678)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.disable_3d = true
	add_child(view)
	var plan := Plan.new()
	plan.studio = studio
	plan.size = view.size
	view.add_child(plan)
	return view.get_texture()

## It stands on the upper right corner and looks to the right, where the panel is.
func _make_lantern() -> void:
	var b := MeshBatch.new()
	var brass := _brass()
	var dark := Mats.plain(Color("#1B1410"), 0.5, 0.6)
	var foot := LANTERN
	b.lathe_at(brass, foot, PackedVector2Array([Vector2(0.024, 0), Vector2(0.024, 0.006), Vector2(0.012, 0.010), Vector2(0.008, 0.020), Vector2(0, 0.020)]), 24, Basis(Vector3.RIGHT, PI / 2))
	var turn := Basis(Quaternion(Vector3.UP, (Vector3(0.80, 0.50, 0.32)).normalized()))
	var body := foot + Vector3(-0.004, 0.006, 0.034)
	# Housing with cooling rings, chimney, lens tube.
	b.lathe_at(brass, body, PackedVector2Array([Vector2(0, -0.028), Vector2(0.015, -0.028), Vector2(0.021, -0.020), Vector2(0.021, 0.008), Vector2(0.0235, 0.009), Vector2(0.0235, 0.013), Vector2(0.021, 0.014),
		Vector2(0.017, 0.022), Vector2(0.0165, 0.040), Vector2(0.0195, 0.041), Vector2(0.0195, 0.047), Vector2(0.0145, 0.047), Vector2(0.0145, 0.043)]), 28, turn)
	for i in 3:
		b.lathe_at(dark, body + turn * Vector3(0, -0.016 + i * 0.008, 0), PackedVector2Array([Vector2(0.0212, 0), Vector2(0.0222, 0.001), Vector2(0.0222, 0.003), Vector2(0.0212, 0.004)]), 24, turn)
	b.cylinder(brass, body + Vector3(0.012, 0.004, 0.022), 0.006, 0.022, 14, 0.001)
	b.cylinder(dark, body + Vector3(0.012, 0.016, 0.022), 0.008, 0.004, 14, 0.001)
	b.commit(self, "LanternBody", false)
	_flame = Mats.glow(Color("#FFD9A0"), 5.0).duplicate()
	var glass := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.0142
	s.height = 0.012
	s.material = _flame
	glass.mesh = s
	_lens = body + turn * Vector3(0, 0.044, 0)
	glass.transform = Transform3D(turn, _lens)
	add_child(glass)

static func _brass() -> StandardMaterial3D:
	var m := Mats.plain(Color("#C79A4B"), 0.3, 0.9).duplicate() as StandardMaterial3D
	# There is no sky in this hand's light to mirror.
	m.emission_enabled = true
	m.emission = Color("#5A3A12")
	m.emission_energy_multiplier = Mats.energy(0.35)
	return m

## The person's own arm, as with the crowbar, but the left one.
func _make_arm() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://player/assets/arm_diff.webp")
	m.albedo_color = Color(0.88, 0.87, 0.85)
	m.normal_enabled = true
	m.normal_texture = preload("res://player/assets/arm_nor.webp")
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var left := Node3D.new()
	left.scale = Vector3(-1, 1, 1)
	left.position = Vector3(-0.004, -0.075, 0)
	add_child(left)
	var parts: Node3D = (preload("res://player/assets/arm.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in parts.find_children("*", "MeshInstance3D", true, false):
		mi.get_parent().remove_child(mi)
		mi.owner = null
		mi.set_surface_override_material(0, m)
		left.add_child(mi)
		if mi.name.begins_with("sleeve"):
			var wrist := Vector3(0.013, -0.038, 0.049)
			var z := Vector3(0.10, -0.55, 0.62).normalized()
			var x := Vector3.UP.cross(z).normalized()
			mi.transform = Transform3D(Basis(x, z.cross(x), z * 1.8), wrist - z * 0.012)
	parts.free()

func _view_material(from: Material) -> Material:
	var m := from.duplicate() as BaseMaterial3D
	m.use_z_clip_scale = true
	m.z_clip_scale = 0.12
	m.use_fov_override = true
	m.fov_override = VIEW_FOV
	if from == _flame:
		_flame = m
	return m
