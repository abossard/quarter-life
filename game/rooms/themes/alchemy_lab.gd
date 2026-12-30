extends RoomTheme
## A vaulted cellar where five tanks glow. The tenant of the big one is a young daemon; it looks at whoever comes in.

const ACID := Color("#7DFF3C")
const TEAL := Color("#2FE6B0")

var _liquids: Array[ShaderMaterial] = []   ## everything that takes `phase`
var _glows: Array[ShaderMaterial] = []     ## everything that takes `glow`
var _jelly := Node3D.new()
var _jelly_mat: ShaderMaterial
var _eyes: Array[Node3D] = []
var _drifters: Array[Node3D] = []
var _helix := Node3D.new()
var _main: OmniLight3D
var _low: OmniLight3D
var _pot: OmniLight3D
var _burner := RoomKit.flame_mat(2.6, 1.6, 0.9)
var _fire := RoomKit.flame_mat(3.0, 1.2, 1.8)
var _phase := 0.0
var _level := 0.3
var _t := 0.0
var _rng := RandomNumberGenerator.new()

func shell() -> Dictionary:
	return {
		"wall": Mats.get_mat("castle_wall_slates", 2.6, Color("#7E8A78")),
		"floor": Mats.get_mat("checkered_pavement_tiles", 2.4, Color("#8A9488"), 0.38),
		"ceiling": Mats.get_mat("red_brick", 1.9, Color("#8E7E70")), "trim": Mats.get_mat("concrete_wall_006", 1.5, Color("#87907E")),
		"ceiling_kind": "rib", "height": 5.3, "windows": 1, "sill": 1.9, "window_tint": Color("#8CFF5A"), "window_energy": 0.7,
		"layout": "rows", "caption": "DEPT. OF TRANSMUTATION", "rule": "Label it before you drink it.",
	}

func mood() -> Dictionary:
	# Its many lamps shine into each other's mist. In a browser that adds up to milk, see Haze.
	var clear := Moods.plain()
	return {"ambient": Color("#47605E"), "ambient_energy": 0.82 if clear else 1.15, "fog": Color("#86B890"), "fog_density": 0.013 if clear else 0.022, "fog_emission": Color("#06120C"), "exposure": 1.0}

func dress(focal: AABB, strips: Array[AABB]) -> void:
	_rng.seed = Palette.hash_of(str(room.session.get("name", "")))
	_burner.set_shader_parameter("core", Color("#BFE4FF"))
	_burner.set_shader_parameter("body", Color("#3C7DFF"))
	_burner.set_shader_parameter("tip", Color("#5A2CD0"))
	var b := MeshBatch.new()
	_tanks(b, focal)
	await Breath.take()
	_cauldron(b, focal)
	await Breath.take()
	_still(b, focal)
	await Breath.take()
	_pipes(b, focal)
	await Breath.take()
	_walls(b, strips)
	await Breath.take()
	_lamps(b)
	await Breath.take()
	_front(b)
	await Breath.take()
	b.commit(self, "Joinery")
	await Breath.take()
	if Settings.quality >= 1:
		_ground_mist(focal)
	RoomKit.dust(self, AABB(Vector3(-5, 0.3, room.size.z * -0.92), Vector3(10, 4.0, room.size.z * 0.85)), 120, Color(0.7, 1.0, 0.6, 0.45))
	set_activity(_level)

func set_activity(level: float) -> void:
	_level = level
	for m in _glows:
		m.set_shader_parameter("glow", 0.75 + 0.85 * level)
	_main.light_energy = 3.0 + 3.4 * level
	_low.light_energy = 2.0 + 2.0 * level
	_burner.set_shader_parameter("heat", 0.7 + 0.5 * level)
	_fire.set_shader_parameter("heat", 0.45 + 0.7 * level)

func idle_spots() -> Array:
	var f := room.layout.aabb_focal()
	return [
		{"transform": Transform3D(Basis(Vector3.UP, 0.15), Vector3(0.5, 0, f.position.z + 2.9)), "anim": "look"},
		{"transform": Transform3D(Basis(Vector3.UP, 0.7), Vector3(-room.layout.inner_x + 2.9, 0, f.position.z + 3.5)), "anim": "stand"},
	]

func _process(delta: float) -> void:
	_t += delta
	_phase += delta * (0.35 + 1.5 * _level)
	for m in _liquids:
		m.set_shader_parameter("phase", _phase)
	_jelly.position.y = 1.95 + sin(_t * 0.6) * 0.13
	_look_at_visitor(delta)
	for i in _drifters.size():
		var d := _drifters[i]
		d.rotate_y(delta * (0.16 + 0.05 * i))
		d.position.y = d.get_meta("home") + sin(_t * 0.45 + i * 1.7) * 0.12
	_helix.rotate_y(delta * (0.4 + 1.2 * _level))
	_pot.light_energy = (1.4 + 1.2 * _level) * (0.85 + 0.15 * sin(_t * 8.0) * sin(_t * 5.1))
	_main.light_volumetric_fog_energy = 1.0 + 0.2 * sin(_t * 1.3)

## The daemon turns to the camera, slowly, and blinks like a cursor.
func _look_at_visitor(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var to := to_local(cam.global_position) - _jelly.position
		_jelly.rotation.y = lerp_angle(_jelly.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 1.5))
	var shut := fposmod(_t, 4.6) > 4.42
	for e in _eyes:
		e.scale.y = 0.08 if shut else 1.0

# --- tanks -------------------------------------------------------------------

func _tanks(b: MeshBatch, focal: AABB) -> void:
	var back := focal.position.z
	var wide := focal.end.x > 5.5
	var x1 := 1.85 if wide else 1.6
	var x2 := 3.3 if wide else 2.85
	_tank(b, Vector3(0, 0, back + 1.25), 0.82, 3.0, ACID, 34)
	_tank(b, Vector3(-x1, 0, back + 1.0), 0.5, 2.5, TEAL, 16)
	_tank(b, Vector3(x1, 0, back + 1.0), 0.5, 2.5, Color("#8A5CFF"), 16)
	_tank(b, Vector3(-x2, 0, back + 0.85), 0.42, 2.1, Color("#2C9BE8"), 14)
	_tank(b, Vector3(x2, 0, back + 0.85), 0.42, 2.1, Color("#FF9420"), 14)
	_daemon(Vector3(0, 1.95, back + 1.25))
	_float(RoomKit.put(self, "garden_gnome", Vector3.ZERO, 0.0, "", 1.45), Vector3(-x1, 1.05, back + 1.0), 0.3)
	var cat := RoomKit.put(self, "concrete_cat_statue", Vector3.ZERO, 0.0, "", 2.1)
	RoomKit.tint(cat, Color("#FFF2DC"), 0.6, 0.0)
	_float(cat, Vector3(-x2, 1.05, back + 0.85), -0.2)
	_float(RoomKit.put(self, "rubber_duck_toy", Vector3.ZERO, 0.0, "", 1.7), Vector3(x2, 1.15, back + 0.85), 0.25)
	_spiral(Vector3(x1, 1.55, back + 1.0))
	var labels := [["SPECIMEN 0", "daemon, juvenile", 0.0, 0.92], ["SPECIMEN 1", "shop steward", -x1, 0.6], ["SPECIMEN 2", "source of truth", x1, 0.6], ["SPECIMEN 3", "both states", -x2, 0.52], ["SPECIMEN 4", "senior debugger", x2, 0.52]]
	for l: Array in labels:
		var z: float = back + (1.25 if l[2] == 0.0 else (1.0 if absf(l[2]) == x1 else 0.85)) + (l[3] as float) + 0.05
		var plate := RoomKit.sign(self, Vector3(l[2], 0.42, z), Vector2(0.52, 0.2), Color("#E6DFC8"), [[l[0], 0.062, Color("#1B2320")], [l[1], 0.05, Color("#5A3A28")]])
		plate.rotation.x = -0.2
	# Two lights stand for all five tanks.
	_main = RoomKit.omni(self, Vector3(0, 2.2, back + 2.6), Color("#A8FF78"), 4.0, 10.0, true)
	_low = RoomKit.omni(self, Vector3(-x1 * 0.8, 1.3, back + 2.2), Color("#3CFFC0"), 2.4, 5.0)

func _tank(b: MeshBatch, at: Vector3, r: float, height: float, color: Color, bubbles: int) -> void:
	var iron := RoomKit.metal(Color("#3A403C"), 0.45, 0.75)
	var brass := RoomKit.old_brass()
	var y0 := 0.72
	var y1 := y0 + height
	# Foot: a drum with rivets, a hoop light and a gauge.
	b.lathe_at(iron, at, PackedVector2Array([Vector2(r + 0.2, 0), Vector2(r + 0.2, 0.12), Vector2(r + 0.1, 0.17), Vector2(r + 0.08, 0.56), Vector2(r + 0.14, 0.6), Vector2(r + 0.14, 0.68), Vector2(r + 0.05, y0), Vector2(r - 0.03, y0), Vector2(r - 0.03, y0 - 0.03), Vector2(0, y0 - 0.03)]), 40)
	var rivets := int(r * 22.0)
	for i in rivets:
		var a := TAU * i / rivets
		b.sphere(brass, at + Vector3(sin(a) * (r + 0.165), 0.145, cos(a) * (r + 0.165)), 0.014, 6)
	b.lathe_at(iron, at + Vector3(0, y1, 0), PackedVector2Array([Vector2(0, 0.02), Vector2(r - 0.03, 0.02), Vector2(r - 0.03, 0), Vector2(r + 0.05, 0), Vector2(r + 0.12, 0.05), Vector2(r + 0.12, 0.13), Vector2(r + 0.04, 0.17), Vector2(r * 0.72, 0.3), Vector2(r * 0.4, 0.38), Vector2(r * 0.3, 0.44), Vector2(r * 0.3, 0.52), Vector2(0, 0.52)]), 40)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var p := at + Vector3(sin(a) * (r + 0.045), 0, cos(a) * (r + 0.045))
		b.tube(brass, PackedVector3Array([p + Vector3(0, y0 - 0.02, 0), p + Vector3(0, y1 + 0.04, 0)]), 0.016, 8)
	b.ring(brass, at + Vector3(0, y0 + height * 0.5, 0), r + 0.03, 0.014, Vector3.UP, 48, 6)
	RoomKit.collider(self, at + Vector3(0, 1.2, 0), Vector3(r * 2.0 + 0.3, 2.4, r * 2.0 + 0.3))
	# Back wall of the liquid, glass in front, bubbles between them.
	var back := RoomKit.shader("liquid_back", {"color": color})
	var front := RoomKit.shader("tank_glass", {"color": color})
	front.render_priority = 2
	for part: Array in [["Liquid", r - 0.03, back], ["Glass", r, front]]:
		var mi := MeshInstance3D.new()
		mi.name = part[0]
		var c := CylinderMesh.new()
		c.top_radius = part[1]
		c.bottom_radius = part[1]
		c.height = height
		c.cap_top = false
		c.cap_bottom = false
		c.radial_segments = 48
		c.rings = 1
		mi.mesh = c
		mi.material_override = part[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = at + Vector3(0, y0 + height * 0.5, 0)
	_liquids.append(back)
	_glows.append_array([back, front])
	RoomKit.halo(self, at + Vector3(0, y0 + height * 0.45, 0.1), Vector2(r * 5.5, height * 1.6), color * 0.12)
	_bubbles(at + Vector3(0, y0, 0), r - 0.12, height, bubbles, color)

func _bubbles(foot: Vector3, r: float, height: float, count: int, color: Color, size := 0.03) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 10
	ball.rings = 5
	mm.mesh = ball
	mm.instance_count = count
	for i in count:
		var a := _rng.randf() * TAU
		var d := sqrt(_rng.randf()) * r
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(1, height, 1)), Vector3(cos(a) * d, 0, sin(a) * d)))
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf_range(0.10, 0.32), _rng.randf(), size * _rng.randf_range(0.35, 1.3)))
	var mat := RoomKit.shader("bubbles", {"color": color.lerp(Color.WHITE, 0.55)})
	mat.render_priority = 1
	_liquids.append(mat)
	var mi := MultiMeshInstance3D.new()
	mi.name = "Bubbles"
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, height, 2))
	add_child(mi)
	mi.position = foot

func _float(thing: Node3D, at: Vector3, tilt: float) -> void:
	thing.position = at
	thing.rotation = Vector3(tilt * 0.6, 0, tilt)
	thing.set_meta("home", at.y)
	_drifters.append(thing)

## Bell, eight arms and two eyes that are text cursors.
func _daemon(at: Vector3) -> void:
	_jelly.name = "Daemon"
	add_child(_jelly)
	_jelly.position = at
	_jelly_mat = RoomKit.shader("jelly", {"color": Color("#C8FF7A"), "inner": Color("#FF7AB8")})
	_liquids.append(_jelly_mat)
	_glows.append(_jelly_mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 12
	var parts := 28
	var bell := func(i: int, k: int) -> Dictionary:
		var t := float(i) / rings
		var a := PI * 0.62 * t
		var r := sin(a) * 0.46 * (1.0 + 0.06 * sin(TAU * 8.0 * k / parts) * t)
		var w := TAU * k / parts
		return {"p": Vector3(sin(w) * r, cos(a) * 0.42, cos(w) * r), "c": Color(t, 0, 0)}
	for i in rings:
		for k in parts:
			var q := [bell.call(i, k), bell.call(i, k + 1), bell.call(i + 1, k + 1), bell.call(i + 1, k)]
			for j: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(q[j]["c"])
				st.set_normal((q[j]["p"] as Vector3).normalized())
				st.add_vertex(q[j]["p"])
	for arm in 9:
		var w := TAU * arm / 9.0
		var foot := Vector3(sin(w), 0, cos(w)) * (0.27 if arm % 2 == 0 else 0.15)
		var long := 1.05 if arm % 2 == 0 else 0.75
		var fat := 0.034 if arm % 2 == 0 else 0.055
		for i in 16:
			for k in 6:
				var pts: Array = []
				for c: Vector2i in [Vector2i(i, k), Vector2i(i, k + 1), Vector2i(i + 1, k + 1), Vector2i(i + 1, k)]:
					var t := c.x / 16.0
					var u := TAU * c.y / 6.0
					var n := Vector3(sin(u), 0, cos(u))
					pts.append({"p": foot + n * fat * (1.0 - t * 0.85) + Vector3(0, -0.02 - t * long, 0), "n": n, "c": Color(t, 1.0, arm / 9.0)})
				for j: int in [0, 1, 2, 0, 2, 3]:
					st.set_color(pts[j]["c"])
					st.set_normal(pts[j]["n"])
					st.add_vertex(pts[j]["p"])
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = st.commit()
	mi.material_override = _jelly_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_jelly.add_child(mi)
	var ink := Mats.plain(Color("#03120A"), 0.3)
	for s: float in [-1.0, 1.0]:
		var eye := Node3D.new()
		_jelly.add_child(eye)
		eye.position = Vector3(s * 0.135, 0.09, 0.435)
		eye.rotation.y = s * 0.3
		var e := MeshBatch.new()
		e.box(ink, Vector3.ZERO, Vector3(0.115, 0.2, 0.03), 0.012)
		e.box(Mats.glow(Color("#F4FFE0"), 4.0), Vector3(0, 0, 0.016), Vector3(0.062, 0.135, 0.012), 0.003)
		e.commit(eye, "Eye", false)
		_eyes.append(eye)

## Two strands of glowing beads with rungs.
func _spiral(at: Vector3) -> void:
	_helix.name = "Helix"
	add_child(_helix)
	_helix.position = at
	var b := MeshBatch.new()
	var one := Mats.glow(Color("#CFFFE8"), 1.6)
	var two := accent_glow(1.8)
	var rod := Mats.plain(Color("#0C2A22"), 0.4)
	for i in 22:
		var t := i / 21.0
		var a := t * TAU * 1.6
		var p := Vector3(cos(a) * 0.2, (t - 0.5) * 1.55, sin(a) * 0.2)
		var q := Vector3(-p.x, p.y, -p.z)
		b.sphere(one, p, 0.036, 8)
		b.sphere(two, q, 0.036, 8)
		if i % 2 == 0:
			b.tube(rod, PackedVector3Array([p, q]), 0.009, 5)
	b.commit(_helix, "Beads", false)

func _ground_mist(focal: AABB) -> void:
	if Moods.plain():
		add_child(Haze.bank(Vector3(0, 0.3, focal.position.z + 2.8), Vector3(focal.size.x, 1.0, 6.5), Color("#4FB03F"), 0.3))
		return
	var v := FogVolume.new()
	v.name = "Mist"
	v.size = Vector3(focal.size.x, 1.0, 6.5)
	var m := FogMaterial.new()
	m.density = 0.2
	m.albedo = Color("#B8FFB0")
	m.height_falloff = 3.0
	m.edge_fade = 0.4
	v.material = m
	add_child(v)
	v.position = Vector3(0, 0.3, focal.position.z + 2.8)

# --- cauldron, still, pipes --------------------------------------------------

func _cauldron(b: MeshBatch, focal: AABB) -> void:
	var at := Vector3(focal.end.x - 1.75, 0, focal.end.z - 1.35)
	var iron := RoomKit.metal(Color("#1E211F"), 0.6, 0.6)
	b.lathe_at(iron, at + Vector3(0, 0.34, 0), PackedVector2Array([Vector2(0, 0), Vector2(0.22, 0.02), Vector2(0.42, 0.14), Vector2(0.52, 0.34), Vector2(0.5, 0.52), Vector2(0.44, 0.62), Vector2(0.5, 0.68), Vector2(0.53, 0.7), Vector2(0.53, 0.74), Vector2(0.44, 0.74), Vector2(0.41, 0.62)]), 32)
	var brew := RoomKit.shader("liquid_top", {"color": ACID})
	_liquids.append(brew)
	_glows.append(brew)
	b.lathe_at(brew, at + Vector3(0, 0.97, 0), PackedVector2Array([Vector2(0.45, 0), Vector2(0.2, 0.012), Vector2(0, 0.016)]), 28)
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		b.beam(iron, at + Vector3(sin(a) * 0.36, 0.5, cos(a) * 0.36), at + Vector3(sin(a) * 0.5, 0, cos(a) * 0.5), 0.06, 0.06, 0.01)
	b.ring(iron, at + Vector3(0, 0.8, 0), 0.54, 0.02, Vector3.UP, 32, 6)
	var tongues: Array = []
	for i in 6:
		tongues.append([at + Vector3(cos(i * 1.05) * 0.14, 0.02, sin(i * 1.05) * 0.14), 0.24, 0.4])
	RoomKit.flames(self, tongues, _fire)
	b.cylinder(Mats.plain(Color("#15100C"), 0.95), at + Vector3(0.05, 0.05, 0.05), 0.05, 0.6, 8, 0.0, Basis(Vector3.RIGHT, PI / 2))
	b.cylinder(Mats.plain(Color("#15100C"), 0.95), at + Vector3(-0.05, 0.07, 0.0), 0.05, 0.62, 8, 0.0, Basis(Vector3.BACK, PI / 2))
	_bubbles(at + Vector3(0, 0.96, 0), 0.34, 0.5, 12, ACID, 0.035)
	_pot = RoomKit.omni(self, at + Vector3(0, 1.45, 0), Color("#A6FF5C"), 1.6, 3.8)
	# Vapour.
	var p := GPUParticles3D.new()
	p.name = "Vapour"
	p.amount = 18
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.visibility_aabb = AABB(Vector3(-1.5, 0, -1.5), Vector3(3, 4, 3))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.25
	m.direction = Vector3.UP
	m.spread = 12.0
	m.initial_velocity_min = 0.25
	m.initial_velocity_max = 0.45
	m.gravity = Vector3.ZERO
	m.scale_min = 0.5
	m.scale_max = 1.3
	m.scale_curve = _grow()
	m.angle_max = 360.0
	m.color_ramp = RoomKit.fade_ramp()
	p.process_material = m
	var puff := QuadMesh.new()
	puff.size = Vector2(0.9, 0.9)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	pm.albedo_texture = RoomKit.dot()
	pm.albedo_color = Color(0.45, 0.8, 0.35, 0.05)
	puff.material = pm
	p.draw_pass_1 = puff
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.position = at + Vector3(0, 1.05, 0)
	RoomKit.collider(self, at + Vector3(0, 0.6, 0), Vector3(1.1, 1.2, 1.1))
	RoomKit.put(self, "wetfloorsign_01", at + Vector3(-1.0, 0, 0.35), -25.0)

static func _grow() -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0, 0.3))
	c.add_point(Vector2(1, 1.0))
	var t := CurveTexture.new()
	t.curve = c
	return t

## Copper still with a swan neck, a worm tub and a flask at the end.
func _still(b: MeshBatch, focal: AABB) -> void:
	var at := Vector3(focal.position.x + 1.3, 0, focal.end.z - 1.6)
	var copper := RoomKit.copper()
	var brick := Mats.get_mat("red_brick", 1.2, Color("#8A7464"))
	b.lathe_at(brick, at, PackedVector2Array([Vector2(0.56, 0), Vector2(0.56, 0.5), Vector2(0.5, 0.54), Vector2(0, 0.54)]), 28)
	b.box(Mats.plain(Color("#0C0806"), 0.95), at + Vector3(0.2, 0.2, 0.44), Vector3(0.3, 0.28, 0.3), 0.02, Basis(Vector3.UP, 0.4))
	RoomKit.flames(self, [[at + Vector3(0.26, 0.08, 0.6), 0.2, 0.22], [at + Vector3(0.2, 0.08, 0.61), 0.15, 0.17]], _fire)
	b.lathe_at(copper, at + Vector3(0, 0.54, 0), PackedVector2Array([Vector2(0.4, 0), Vector2(0.5, 0.12), Vector2(0.52, 0.32), Vector2(0.44, 0.56), Vector2(0.24, 0.72), Vector2(0.16, 0.8), Vector2(0.16, 0.86), Vector2(0.22, 0.96), Vector2(0.23, 1.08), Vector2(0.14, 1.22), Vector2(0.06, 1.3)]), 36)
	for y: float in [0.12, 0.5, 0.84]:
		b.ring(RoomKit.old_brass(), at + Vector3(0, 0.54 + y, 0), [0.5, 0.47, 0.17][[0.12, 0.5, 0.84].find(y)], 0.014, Vector3.UP, 36, 6)
	var tub := at + Vector3(0.15, 0, -1.25)
	var neck := PackedVector3Array()
	for i in 19:
		var t := i / 18.0
		var a := at + Vector3(0, 1.8, 0)
		var c := tub + Vector3(0, 1.0, 0)
		neck.append(a.lerp(a + Vector3(0, 0.55, -0.1), t).lerp(a.lerp(c, 0.6) + Vector3(0, 0.55, 0), t).lerp((a + Vector3(0, 0.6, -0.5)).lerp(c, t), t))
	b.tube(copper, neck, 0.045, 12)
	b.lathe_at(RoomKit.oak(Color("#6B4A30")), tub, PackedVector2Array([Vector2(0.42, 0), Vector2(0.47, 0.5), Vector2(0.45, 1.0), Vector2(0.41, 1.0), Vector2(0.41, 0.92), Vector2(0, 0.92)]), 28)
	for y: float in [0.15, 0.8]:
		b.ring(RoomKit.iron(), tub + Vector3(0, y, 0), 0.455, 0.014, Vector3.UP, 28, 6)
	var worm := PackedVector3Array()
	for i in 61:
		var a := TAU * i / 12.0
		worm.append(tub + Vector3(cos(a) * 0.27, 1.32 - i * 0.0055, sin(a) * 0.27))
	b.tube(copper, worm, 0.022, 8)
	RoomKit.collider(self, at + Vector3(0, 0.8, 0), Vector3(1.1, 1.6, 1.1))
	RoomKit.collider(self, tub + Vector3(0, 0.6, 0), Vector3(0.95, 1.2, 0.95))
	_flask(b, at + Vector3(0.72, 0, -0.6), 0.2, Color("#FF9A2E"))

## A round flask on the floor or a table with something that shines in it.
func _flask(b: MeshBatch, at: Vector3, r: float, color: Color) -> void:
	b.lathe_at(Mats.glow(color, 0.9), at, PackedVector2Array([Vector2(0, 0.004), Vector2(r * 0.6, r * 0.12), Vector2(r * 0.93, r * 0.6), Vector2(r * 0.95, r * 1.0), Vector2(r * 0.86, r * 1.35), Vector2(0, r * 1.35)]), 20)
	b.lathe_at(RoomKit.glass(Color(0.8, 0.95, 0.9, 0.16)), at, PackedVector2Array([Vector2(0, 0), Vector2(r * 0.62, r * 0.1), Vector2(r * 0.98, r * 0.6), Vector2(r, r * 1.0), Vector2(r * 0.8, r * 1.55), Vector2(r * 0.3, r * 1.95), Vector2(r * 0.24, r * 2.7), Vector2(r * 0.34, r * 2.78)]), 20)

## Copper mains under the vault and two glass lines with something green in a hurry.
func _pipes(b: MeshBatch, focal: AABB) -> void:
	var copper := RoomKit.copper()
	var iron := RoomKit.iron()
	var back := focal.position.z
	var x1 := 1.85 if focal.end.x > 5.5 else 1.6
	var x2 := 3.3 if focal.end.x > 5.5 else 2.85
	var y := 4.32
	# Manifold: every tank has a riser that joins the pipe along the back wall.
	b.tube(copper, PackedVector3Array([Vector3(-x2, y, back + 0.5), Vector3(x2, y, back + 0.5)]), 0.075, 12)
	for t: Array in [[0.0, 1.25, 4.24], [-x1, 1.0, 3.74], [x1, 1.0, 3.74], [-x2, 0.85, 3.34], [x2, 0.85, 3.34]]:
		var top := Vector3(t[0], t[2], back + (t[1] as float))
		b.tube(copper, _bend([top, Vector3(top.x, y, top.z), Vector3(top.x, y, back + 0.5)], 0.12), 0.055, 10)
		b.ring(RoomKit.old_brass(), Vector3(top.x, y, back + 0.62), 0.066, 0.014, Vector3.BACK, 16, 6)
	var flow := RoomKit.shader("flow", {"color": ACID})
	_liquids.append(flow)
	_glows.append(flow)
	for s: float in [-1.0, 1.0]:
		var x := s * minf(2.95, focal.end.x - 2.2)
		var line := _bend([Vector3(s * x2, y, back + 0.5), Vector3(x, y - 0.08, back + 1.3), Vector3(x, y - 0.08, -1.1), Vector3(x, 3.4, -0.55), Vector3(x, 1.5, -0.42)], 0.22)
		line.reverse()
		b.tube(flow, line, 0.034, 10)
		# Where it leaves the manifold and where it enters the box.
		b.lathe_at(RoomKit.old_brass(), Vector3(s * x2, y - 0.1, back + 0.5), PackedVector2Array([Vector2(0, 0), Vector2(0.1, 0.0), Vector2(0.1, 0.2), Vector2(0, 0.2)]), 8)
		b.cylinder(RoomKit.old_brass(), Vector3(x, 1.56, -0.42), 0.05, 0.08, 8, 0.008)
		b.tube(copper, _bend([Vector3(x + s * 0.13, y - 0.02, back + 0.6), Vector3(x + s * 0.13, y - 0.02, -0.95), Vector3(x + s * 0.13, 3.3, -0.42), Vector3(x + s * 0.13, 1.5, -0.42)], 0.2), 0.045, 10)
		for z in room.shell.bay_edges:
			if z < -1.4 and z > back + 1.5:
				b.box(iron, Vector3(x + s * 0.06, y - 0.12, z), Vector3(0.34, 0.03, 0.05), 0.006)
				b.beam(iron, Vector3(x + s * 0.06, y - 0.1, z), Vector3(x + s * 0.06, room.shell.height, z), 0.014, 0.014)
		# It ends in a box with a dial, by the door.
		b.box(Mats.plain(Color("#4C5A4C"), 0.5, 0.4), Vector3(x + s * 0.06, 1.32, -0.42), Vector3(0.36, 0.42, 0.2), 0.02)
		RoomKit.put(self, "retro_multimeter", Vector3(x + s * 0.06, 1.53, -0.42), 180.0, "", 0.6)

## Rounds the corners of a pipe run.
func _bend(points: Array, r: float) -> PackedVector3Array:
	var out := PackedVector3Array([points[0]])
	for i in range(1, points.size() - 1):
		var p: Vector3 = points[i]
		var a := p + ((points[i - 1] as Vector3) - p).limit_length(r)
		var c := p + ((points[i + 1] as Vector3) - p).limit_length(r)
		for k in 6:
			var t := k / 5.0
			out.append(a.lerp(p, t).lerp(p.lerp(c, t), t))
	out.append(points[-1])
	return out

# --- along the walls ---------------------------------------------------------

func _walls(b: MeshBatch, strips: Array[AABB]) -> void:
	var sets: Array[Callable] = [_bench, _jars, _spill, _hoods]
	var k := _rng.randi() % sets.size()
	for s in 2:
		var side := -1.0 if s == 0 else 1.0
		for i in room.shell.bay_edges.size() - 1:
			var z := (room.shell.bay_edges[i] + room.shell.bay_edges[i + 1]) * 0.5
			if z - 1.0 < strips[s].position.z or z > -1.2:
				continue
			sets[k % sets.size()].call(b, side, Vector3(side * room.layout.inner_x, 0, z))
			k += 1
		# One lamp for the whole wall, warm on one side and cold on the other.
		var lamp := Vector3(side * (room.layout.inner_x - 1.1), 2.5, strips[s].get_center().z)
		RoomKit.omni(self, lamp, Color("#FFB163") if s == 0 else Color("#58E8C8"), 2.6, 7.0).light_volumetric_fog_energy = 0.3

## Lab bench: `at` is on the wall at the floor, `s` is -1 on the left and 1 on the right.
func _bench(b: MeshBatch, s: float, at: Vector3) -> void:
	var wood := RoomKit.oak(Color("#5E4632"))
	var top := Mats.plain(Color("#1C2422"), 0.25, 0.1)
	b.box(top, at + Vector3(-s * 0.48, 0.92, 0), Vector3(0.8, 0.05, 2.1), 0.01)
	b.box(wood, at + Vector3(-s * 0.46, 0.82, 0), Vector3(0.7, 0.14, 2.0), 0.01)
	for z: float in [-0.72, 0.72]:
		b.box(wood, at + Vector3(-s * 0.46, 0.38, z), Vector3(0.66, 0.76, 0.52), 0.015)
		for k in 3:
			b.box(RoomKit.old_brass(), at + Vector3(-s * 0.8, 0.18 + 0.22 * k, z), Vector3(0.02, 0.02, 0.14), 0.005)
	b.box(wood, at + Vector3(-s * 0.14, 1.5, 0), Vector3(0.24, 0.03, 2.0), 0.006)
	for z: float in [-0.9, 0.9]:
		b.box(wood, at + Vector3(-s * 0.14, 1.22, z), Vector3(0.2, 0.55, 0.03), 0.006)
	RoomKit.collider(self, at + Vector3(-s * 0.46, 0.47, 0), Vector3(0.78, 0.94, 2.05))
	var y := 0.945
	var face := 90.0 * -s
	RoomKit.no_shadow(RoomKit.put(self, "chemistry_set", at + Vector3(-s * 0.42, y, -0.3), face, "", 1.25))
	RoomKit.put(self, "bunsen_burner", at + Vector3(-s * 0.55, y, 0.42), 30.0, "", 1.2)
	RoomKit.flames(self, [[at + Vector3(-s * 0.55, y + 0.13, 0.42), 0.055, 0.15]], _burner)
	_flask(b, at + Vector3(-s * 0.55, y + 0.2, 0.42), 0.075, ACID)
	RoomKit.put(self, "vintage_microscope", at + Vector3(-s * 0.45, y, 0.82), face + 30.0)
	_flask(b, at + Vector3(-s * 0.6, y, -0.85), 0.1, Color("#3FA8FF"))
	for i in 7:
		_jar(b, at + Vector3(-s * 0.14, 1.515, -0.78 + i * 0.26), 0.055, 0.17, i)

const BREWS := ["#7DFF3C", "#2FE6B0", "#FF9A2E", "#C05CFF", "#3FA8FF", "#FF5A7A"]

func _jar(b: MeshBatch, at: Vector3, r: float, h: float, i: int) -> void:
	b.lathe_at(Mats.glow(Color(BREWS[i % BREWS.size()]).darkened(0.25), 0.7), at, PackedVector2Array([Vector2(0, 0.006), Vector2(r * 0.86, 0.006), Vector2(r * 0.88, h * (0.5 + 0.07 * (i % 4))), Vector2(0, h * (0.5 + 0.07 * (i % 4)))]), 12)
	b.lathe_at(RoomKit.glass(Color(0.8, 0.95, 0.9, 0.16)), at, PackedVector2Array([Vector2(r * 0.96, 0), Vector2(r, 0.01), Vector2(r, h * 0.82), Vector2(r * 0.72, h * 0.92), Vector2(r * 0.72, h)]), 14)
	b.cylinder(RoomKit.old_brass() if i % 3 else Mats.plain(Color("#6A4A30"), 0.9), at + Vector3(0, h * 1.03, 0), r * 0.78, h * 0.12, 12, 0.004)

## A tall rack of preserves.
func _jars(b: MeshBatch, s: float, at: Vector3) -> void:
	var wood := RoomKit.oak(Color("#4F3A29"))
	for z: float in [-1.0, 0.0, 1.0]:
		b.box(wood, at + Vector3(-s * 0.21, 1.1, z), Vector3(0.38, 2.2, 0.045), 0.008)
	for k in 5:
		var y := 0.18 + 0.46 * k
		b.box(wood, at + Vector3(-s * 0.21, y, 0), Vector3(0.38, 0.035, 2.0), 0.006)
		if k == 4:
			break
		for i in 9:
			var z := -0.88 + i * 0.22 + (0.0 if i < 4 else 0.02)
			if absf(z) < 0.08 or (i * 7 + k * 3) % 8 == 0:
				continue
			_jar(b, at + Vector3(-s * (0.2 + 0.05 * (i % 2)), y + 0.018, z), 0.075, 0.2 + 0.05 * ((i + k) % 3), i * 3 + k)
	RoomKit.collider(self, at + Vector3(-s * 0.21, 1.1, 0), Vector3(0.42, 2.2, 2.05))
	RoomKit.halo(self, at + Vector3(-s * 0.45, 1.1, 0), Vector2(2.6, 2.2), Color("#6CFF8C") * 0.05, false).rotation.y = -s * PI / 2
	RoomKit.put(self, "marble_bust_01", at + Vector3(-s * 0.22, 2.04, -0.55), 90.0 * -s)

## Drums, one of which has let go.
func _spill(b: MeshBatch, s: float, at: Vector3) -> void:
	RoomKit.put(self, "barrel_03", at + Vector3(-s * 0.42, 0, -0.75), 40.0, "box")
	RoomKit.put(self, "barrel_01", at + Vector3(-s * 0.4, 0, -0.1), 160.0 if s < 0 else -20.0, "box")
	var tipped := RoomKit.put(self, "barrel_01", at + Vector3(-s * 0.42, 0.28, 0.55), 0.0)
	tipped.rotation = Vector3(PI / 2, 0.3, 0)
	var goo := RoomKit.shader("liquid_top", {"color": ACID})
	_liquids.append(goo)
	_glows.append(goo)
	var rim := PackedVector2Array()
	for i in 26:
		var a := TAU * i / 26.0
		rim.append(Vector2(cos(a), sin(a)) * (0.34 + 0.09 * sin(a * 3.0 + s) + 0.05 * sin(a * 5.0)))
	b.xf = Transform3D(Basis(Vector3.RIGHT, -PI / 2), at + Vector3(-s * 0.62, 0.002, 1.35))
	b.extrude(goo, rim, 0.012)
	b.home()
	RoomKit.collider(self, at + Vector3(-s * 0.45, 0.4, 0.9), Vector3(0.8, 0.8, 1.2))
	var plate := RoomKit.sign(self, at + Vector3(-s * 0.03, 1.65, -0.2), Vector2(0.66, 0.34), Color("#E8B21C"), [["BIOHAZARD-ISH", 0.075, Color("#17130C")], ["PROBABLY FINE. DO NOT LICK.", 0.036, Color("#17130C")]])
	plate.rotation.y = -s * PI / 2

func _hoods(b: MeshBatch, s: float, at: Vector3) -> void:
	var face := 90.0 * -s
	RoomKit.put(self, "gothiccabinet_01", at + Vector3(-s * 0.4, 0, -0.35), face, "box", 0.82)
	RoomKit.put(self, "propane_tank", at + Vector3(-s * 0.3, 0, 0.72), 20.0, "box")
	RoomKit.put(self, "propane_tank", at + Vector3(-s * 0.32, 0, 1.1), 140.0, "box")
	RoomKit.put(self, "old_gas_mask", at + Vector3(-s * 0.09, 1.0, 0.85), face)
	RoomKit.conduit(b, PackedVector3Array([at + Vector3(-s * 0.04, 0.5, 0.72), at + Vector3(-s * 0.04, 2.6, 0.72)]), 0.018, RoomKit.copper())

func _lamps(b: MeshBatch) -> void:
	var last := room.layout.aabb_focal().end.z + 1.0
	var spots: Array[Vector3] = []
	var z := -2.7
	while z > last:
		spots.append(Vector3(-2.6, 3.0, z))
		spots.append(Vector3(2.6, 3.0, z))
		z -= 3.9
	for i in spots.size():
		var at := spots[i]
		RoomKit.put(self, "hanging_industrial_lamp", at, 0.0)
		b.beam(RoomKit.iron(), at + Vector3(0, 1.3, 0), Vector3(at.x, room.shell.height, at.z), 0.014, 0.014)
		b.sphere(Mats.glow(Color("#FFD9A0"), 5.0), at + Vector3(0, 0.08, 0), 0.075, 12)
		RoomKit.light_cone(self, at + Vector3(0, 0.02, 0), 0.22, 1.9, 3.2, Color("#FFC98A"), 0.16)
		var l := RoomKit.spot(self, at, at + Vector3(0, -1, 0), Color("#FFC78A"), 7.0, 6.5, 66.0, i == 0)
		l.light_volumetric_fog_energy = 0.8

func _front(b: MeshBatch) -> void:
	var x := (room.layout.inner_x + 2.3) * 0.5 + 0.35
	var z := -RoomLayout.WALL
	RoomKit.put(self, "standing_chalkboard_01", Vector3(-x, 0, z - 0.7), 168.0, "box")
	var chalk := RoomSigns.stencil(self, "Pb + sudo = Au\n\n  2 H2O + coffee\n  -> release\n\nDO NOT ERASE", Vector3.ZERO, 0.07, Color("#D8EBD0"), RoomKit.VT323, 0.72)
	chalk.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(168.0)) * Basis(Vector3.RIGHT, -0.26), Vector3(-x, 0.94, z - 0.7) + Basis(Vector3.UP, deg_to_rad(168.0)) * Vector3(0, 0, 0.205))
	RoomKit.put(self, "korean_fire_extinguisher_01", Vector3(x, 0, z - 0.25), 180.0, "box")
	RoomKit.put(self, "fire_alarm", Vector3(x, 1.4, z - 0.02), 180.0, "", 1.6)
	RoomKit.sign(self, Vector3(x, 2.0, z - 0.02), Vector2(0.9, 0.42), Color("#1D3A2A"), [["EMERGENCY SHOWER", 0.09, Color("#E8F5DC")], ["OUT OF ORDER SINCE THE EMERGENCY", 0.04, Color("#BFD8B0")]]).rotation.y = PI
	b.box(RoomKit.metal(Color("#5A5F5C"), 0.4), Vector3(0, 0.006, z - 1.2), Vector3(1.0, 0.012, 0.6), 0.003)
