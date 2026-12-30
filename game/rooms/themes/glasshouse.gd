extends RoomTheme
## A greenhouse that won. A tree has grown through the old mainframe, light bulbs are its fruit, and the moon looks in
## through the roof. The session's activity is the weather: wind in the leaves, more fruit, brighter grow lights.

const Kit := preload("res://rooms/kit_tech.gd")
const GROW := Color("#FF3FC8")
const MOSS := Color("#5FE8C0")
const WARM := Color("#FFC98A")
const FLOOR := "cobblestone_floor_04"
const FLOOR_TILE := 2.6

var _pulse := Kit.Pulse.new()
var _faces: Kit.Cards
var _lamps: Kit.Cards
var _dials: Kit.Cards
var _leaves: Kit.Cards
var _bulbs: Kit.Cards
var _caps: Kit.Cards
var _sky := _pulse.shader(SKY_ROOF)
var _grow: Array[OmniLight3D] = []
var _tubes: ShaderMaterial
var _moon: SpotLight3D
var _shroom_light: OmniLight3D
var _crown: OmniLight3D
var _drips: Array[GPUParticles3D] = []
var _mist: Array[GPUParticles3D] = []
var _flies: GPUParticles3D
var _gale: GPUParticles3D
var _rat: Node3D
var _rat_way := PackedVector3Array()
var _jaws: Array[Node3D] = []
var _head: Node3D
var _tips := PackedVector3Array()
var _fruit := PackedVector3Array()
var _tube_lines: Array[Vector4] = []     ## middle of each grow light and half its length, for the water that mirrors them
var _time := 0.0
var _half := 6.0
var _roof := 5.6
var _back := -16.0
var _tree := Vector3.ZERO
var _bite := 0.0
var _rng := RandomNumberGenerator.new()


func shell() -> Dictionary:
	return {
		"wall": Mats.get_mat("mossy_stone_wall", 2.2, Color("#A9B3A2")), "floor": Mats.get_mat(FLOOR, FLOOR_TILE, Color("#7F8A7C"), 0.7),
		"ceiling": _sky, "trim": Kit.paint(Color("#3F5F55"), 0.65, 0.1, 0.55),
		"ceiling_kind": "glass", "height": 5.6, "windows": 3, "sill": 1.5, "window_tint": Color("#7FD8E8"), "layout": "nave", "rule": "Do not water the servers."}

func mood() -> Dictionary:
	return {"ambient": Color("#2C4A58"), "ambient_energy": 0.62, "fog": Color("#8FB8B4"), "fog_density": 0.034, "fog_emission": Color("#050E12"), "exposure": 1.25}

func idle_spots() -> Array:
	return [
		{"transform": Transform3D(Basis(Vector3.UP, 0.35), Vector3(1.3, 0, _tree.z + 2.7)), "anim": "look"},
		{"transform": Transform3D(Basis(Vector3.UP, -0.6), Vector3(-1.7, 0, _tree.z + 2.6)), "anim": "stand"},
	]

func set_activity(level: float) -> void:
	_pulse.aim(level)


func dress(focal: AABB, strips: Array[AABB]) -> void:
	_rng.seed = 12
	_pulse.jump(0.3)
	_half = focal.size.x * 0.5
	_roof = focal.size.y
	_back = focal.position.z
	_tree = Vector3(0, 0, _back + 1.95)
	# The panes of the shell: bars every 0.8 m or so, from the inside of the front wall, and three panes up each slope.
	var depth := -_back - 0.3
	_sky.set_shader_parameter("pane", Vector2(depth / int(depth / 0.8), _half / 3.0))
	_faces = Kit.Cards.new(_pulse.shader(Kit.RACK))
	_lamps = Kit.Cards.new(_pulse.shader(Kit.LAMP))
	_dials = Kit.Cards.new(_pulse.shader(Kit.DIAL))
	_leaves = Kit.Cards.new(_pulse.shader(LEAF), _leaf_mesh())
	_bulbs = Kit.Cards.new(_pulse.shader(BULB), _bulb_mesh())
	_caps = Kit.Cards.new(_pulse.shader(CAP), _cap_mesh())
	_tubes = _pulse.shader(TUBE, {"tint": GROW})
	var b := Kit.Build.new()
	_mainframe(b)
	await Breath.take()
	_grow_tree(b)
	await Breath.take()
	_pond(b, Vector3(-_half + 1.75, 0, _back + 2.5))
	await Breath.take()
	_reaper(b, Vector3(_half - 1.75, 0, _back + 2.0))
	await Breath.take()
	_climbers(b, strips)
	await Breath.take()
	_left(b, Kit.Strip.new(strips[0]))
	await Breath.take()
	_right(b, Kit.Strip.new(strips[1]))
	await Breath.take()
	_ground(strips)
	await Breath.take()
	_lights(focal, strips)
	await Breath.take()
	Kit.light_box(b, self, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3.54, strips[0].end.z + 1.18)), 1.1, 0.36, "EXIT 0", Color("#3BE07A"))
	b.commit(self, "Works")
	await Breath.take()
	_faces.commit(self, "Faces")
	_lamps.commit(self, "Lamps")
	_dials.commit(self, "Dials")
	_leaves.commit(self, "Leaves", true)
	var bulbs := _bulbs.commit(self, "Bulbs").multimesh
	# Every other one is in the colour of the room.
	dye(func(c: Color) -> void:
		for i in range(0, bulbs.instance_count, 2):
			bulbs.set_instance_color(i, c.srgb_to_linear()))
	_caps.commit(self, "Mushrooms")


#region shapes

## A leaf one unit long, along +Y from its stalk, folded a little along the rib.
func _leaf_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var widths := [0.03, 0.30, 0.40, 0.30, 0.0]
	var rows: Array[PackedVector3Array] = []
	for i in 5:
		var y := i / 4.0
		var w: float = widths[i]
		var droop := -0.28 * y * y
		rows.append(PackedVector3Array([Vector3(-w, y, droop + w * 0.28), Vector3(0, y, droop), Vector3(w, y, droop + w * 0.28)]))
	for i in 4:
		for s in 2:
			var p := [rows[i][s], rows[i][s + 1], rows[i + 1][s + 1], rows[i + 1][s]]
			var uv := [Vector2(s * 0.5, i / 4.0), Vector2(s * 0.5 + 0.5, i / 4.0), Vector2(s * 0.5 + 0.5, (i + 1) / 4.0), Vector2(s * 0.5, (i + 1) / 4.0)]
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_uv(uv[k])
				st.add_vertex(p[k])
	st.generate_normals()
	return st.commit()

func _turned(profile: PackedVector2Array, sides: int) -> Mesh:
	var b := Kit.Build.new()
	b.lathe(null, Transform3D.IDENTITY, profile, sides)
	var holder := Node3D.new()
	var mesh := b.commit(holder, "x").mesh
	holder.free()
	return mesh

## A bulb that hangs from its origin, one unit long. The brass cap is the top quarter.
func _bulb_mesh() -> Mesh:
	return _turned(PackedVector2Array([Vector2(0, -1.0), Vector2(0.16, -0.97), Vector2(0.29, -0.86), Vector2(0.34, -0.70), Vector2(0.29, -0.52), Vector2(0.18, -0.36), Vector2(0.14, -0.26), Vector2(0.15, -0.25), Vector2(0.15, -0.04), Vector2(0.06, 0.0), Vector2(0, 0.0)]), 14)

func _cap_mesh() -> Mesh:
	return _turned(PackedVector2Array([Vector2(0, 0), Vector2(0.10, 0), Vector2(0.07, 0.3), Vector2(0.07, 0.62), Vector2(0.44, 0.56), Vector2(0.5, 0.60), Vector2(0.42, 0.80), Vector2(0.24, 0.95), Vector2(0, 1.0)]), 14)

func _leaf(p: Vector3, tip: Vector3, face: Vector3, size: float, tone := 0.0, lit := 0.0) -> void:
	var y := tip.normalized()
	var x := y.cross(face).normalized()
	if x.length() < 0.5:
		x = y.cross(Vector3(0.3, 0.2, 0.9)).normalized()
	var c := Color("#3F7A34").lerp(Color("#7FA838"), clampf(_rng.randf() * 0.8 + tone, 0.0, 1.0))
	if _rng.randf() < 0.06:
		c = Color("#B98A2E")
	_leaves.add(Transform3D(Basis(x, y, x.cross(y)), p), Vector2(size, size), c, Color(_rng.randf(), _rng.randf(), lit, 0))

func _wild(spread: float) -> Vector3:
	return Vector3(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread))

#endregion


#region the tree

## Three cabinets of the old mainframe. The tree came up through the middle and pushed the others aside.
func _mainframe(b: Kit.Build) -> void:
	for k in 3:
		var s := k - 1
		var lean := Transform3D(Basis(Vector3.UP, -s * 0.22) * Basis(Vector3.BACK, -s * 0.085), _tree + Vector3(s * 1.04, -0.02 + absf(s) * 0.03, 0.02 - absf(s) * 0.1))
		if s == 0:
			# What is left of the middle one: the lower half, cut open.
			Kit.rack(b, _faces, _lamps, lean.translated_local(Vector3(0, 0, -0.36)), 0.86, 1.02, 0.72, Color("#46564A"), _rng)
		else:
			Kit.rack(b, _faces, _lamps, lean.translated_local(Vector3(0, 0, -0.36)), 0.86, 2.15, 0.74, Color("#46564A"), _rng)
	Kit.solid(self, Kit.at(0, 1.0, _tree.z), Vector3(3.1, 2.0, 0.95))
	Kit.sign_plate(b, self, Transform3D(Basis(Vector3.UP, -0.22) * Basis(Vector3.BACK, -0.085), _tree + Vector3(1.0, 1.62, 0.315)), 0.62, 0.36, "danger", "", "ROOT ACCESS ONLY")

func _grow_tree(b: Kit.Build) -> void:
	var bark := Mats.get_mat("medieval_wood", 0.9, Color("#8A7258"))
	var top := _tree + Vector3(0, 2.75, -0.05)
	# A plait of stems instead of one trunk: it shows every turn that it took.
	for k in 7:
		var a := TAU * k / 7.0
		var pts := PackedVector3Array()
		for i in 12:
			var t := i / 11.0
			var turn := a + t * 2.2
			var r := lerpf(0.36, 0.18, sin(t * PI * 0.5)) + 0.05 * sin(t * 9.0 + k)
			pts.append(_tree + Vector3(cos(turn) * r, lerpf(0.75, 2.8, t), sin(turn) * r - 0.02))
		b.tube(bark, pts, 0.155, 8, false, 0.115)
	# Roots go over the cabinet and out on the stones.
	var front := 0.46
	for k in 15:
		var a := lerpf(-0.35, PI + 0.35, k / 14.0) + _rng.randf_range(-0.12, 0.12)
		var out := Vector3(cos(a), 0, sin(a))
		var reach := _rng.randf_range(1.1, 2.3)
		var pts := PackedVector3Array([_tree + out * 0.18 + Vector3(0, 1.45, 0), _tree + out * 0.36 + Vector3(0, 1.12, 0)])
		pts.append(_tree + Vector3(out.x * 0.9, 1.06 - absf(out.x) * 0.2, front))
		pts.append(_tree + Vector3(out.x, 0.5, front + 0.08))
		pts.append(_tree + Vector3(out.x * 1.12, 0.07, front + 0.24))
		var p := pts[pts.size() - 1]
		var dir := Vector3(out.x, 0, maxf(0.35, out.z)).normalized()
		for i in 5:
			dir = (dir + Vector3(_rng.randf_range(-0.55, 0.55), 0, _rng.randf_range(-0.3, 0.4))).normalized()
			p += dir * reach / 5.0
			pts.append(Vector3(p.x, 0.035 - i * 0.012, p.z))
		b.tube(bark, Kit.fillet(pts, 0.22, 3), _rng.randf_range(0.055, 0.10), 7, false, 0.012)
	for k in 9:
		var a := TAU * k / 9.0 + _rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), _rng.randf_range(0.35, 0.75), sin(a) * (0.9 if sin(a) > 0.0 else 0.35)).normalized()
		_limb(b, bark, top + Vector3(cos(a) * 0.12, _rng.randf_range(-0.35, 0.1), sin(a) * 0.12), dir, _rng.randf_range(1.5, 2.1), 0.115, 2)
	# The fruit
	for i in mini(30, _tips.size()):
		var tip := _tips[(i * 7 + 3) % _tips.size()]
		var hang := _rng.randf_range(0.14, 0.5)
		if tip.y - hang - 0.26 < 2.5 and tip.z > _back + 3.4:
			continue
		b.rod(Kit.rubber(), tip, tip + Vector3(0, -hang, 0), 0.005, 4)
		_fruit.append(tip + Vector3(0, -hang - 0.15, 0))
		_bulbs.add(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), tip + Vector3(0, -hang, 0)), Vector2.ONE * _rng.randf_range(0.17, 0.25), [room.accent, WARM, room.accent, GROW][_bulbs.count() % 4], Color(_rng.randf(), float(i) / 30.0, 0, 0))
	# Patch cables have gone wild as well.
	var own := StandardMaterial3D.new()
	own.roughness = 0.55
	dye(func(c: Color) -> void: own.albedo_color = c.darkened(0.35))
	for k in 9:
		var tip := _tips[(k * 11 + 5) % _tips.size()]
		var skin: StandardMaterial3D = [Mats.plain(Color("#D8A21A"), 0.55), Mats.plain(Color("#24506E"), 0.55), own, Mats.plain(Color("#1A1B1E"), 0.55)][k % 4]
		var foot := Vector3(tip.x + _rng.randf_range(-0.5, 0.5), 0.02, minf(tip.z + _rng.randf_range(0.0, 0.5), _back + 3.4))
		var end := foot if tip.z < _back + 3.3 else tip + Vector3(0, -minf(0.9, tip.y - 2.55), 0)
		var pts := PackedVector3Array()
		for i in 14:
			var t := i / 13.0
			pts.append(tip.lerp(end, t) + Vector3(sin(t * 5.0 + k) * 0.10 * sin(t * PI), 0, cos(t * 4.0 + k) * 0.10 * sin(t * PI)))
		if end == foot:
			# The rest of it lies in a loose coil.
			for i in range(1, 15):
				var a := i * 0.5 + k
				pts.append(foot + Vector3(cos(a) - cos(k), 0, sin(a) - sin(k)) * (0.16 + 0.004 * i) + Vector3(0, 0.0015 * i, 0))
		b.tube(skin, pts, 0.011, 6)
		if end != foot:
			b.box(Mats.plain(Color("#B9C4C8"), 0.2), Transform3D(Basis.IDENTITY, end + Vector3(0, -0.02, 0)), Vector3(0.016, 0.034, 0.012), 0.002)

## How high something may reach at x: just under the slope of the glass.
func _under_glass(x: float) -> float:
	return lerpf(_roof, _roof - 1.35, clampf(absf(x) / _half, 0.0, 1.0)) - 0.28

func _limb(b: Kit.Build, bark: Material, from: Vector3, dir: Vector3, length: float, r: float, depth: int) -> void:
	var pts := PackedVector3Array([from])
	var p := from
	var d := dir
	for i in 5:
		# Up towards the light, then flat below the glass.
		d = (d + _wild(0.28) + Vector3(0, 0.10 if p.y < _under_glass(p.x) - 0.6 else -0.35, 0)).normalized()
		p += d * length / 5.0
		p.y = minf(p.y, _under_glass(p.x))
		p.z = maxf(p.z, _back + 0.3)
		p.x = clampf(p.x, -_half + 0.5, _half - 0.5)
		if p.z > _back + 3.4:
			p.y = maxf(p.y, 3.0)
		pts.append(p)
	b.tube(bark, pts, r, 6 if depth > 0 else 5, false, r * 0.55)
	if depth <= 1:
		for i in range(1, pts.size()):
			for k in (9 if depth == 0 else 3):
				var out := (_wild(1.0) + Vector3(0, 0.1, 0)).normalized()
				_leaf(pts[i] + out * _rng.randf_range(0.03, 0.12), out + Vector3(0, -0.35, 0), Vector3.UP + _wild(0.5), _rng.randf_range(0.17, 0.33), clampf((pts[i].y - 3.2) * 0.25, 0.0, 0.4))
	if depth == 0:
		_tips.append(p)
		return
	var n := 3
	for k in n:
		var a := TAU * k / n + _rng.randf()
		var side := d.cross(Vector3.UP).normalized() * cos(a) + d.cross(d.cross(Vector3.UP)).normalized() * sin(a)
		_limb(b, bark, pts[3 + k % 3], (d + side * 0.85).normalized(), length * _rng.randf_range(0.55, 0.75), r * 0.52, depth - 1)

#endregion


#region the back corners

func _pond(b: Kit.Build, c: Vector3) -> void:
	var stone := Mats.get_mat("mossy_stone_wall", 1.2, Color("#B4BEB0"))
	b.lathe(stone, Transform3D(Basis.IDENTITY, c), PackedVector2Array([Vector2(1.28, 0), Vector2(1.26, 0.36), Vector2(1.30, 0.40), Vector2(1.30, 0.48), Vector2(1.02, 0.50), Vector2(1.0, 0.46), Vector2(1.0, 0.2)]), 22)
	b.lathe(_pulse.shader(POND, {"centre": c}), Transform3D(Basis.IDENTITY, c), PackedVector2Array([Vector2(1.01, 0.40), Vector2(0, 0.40)]), 36)
	Kit.solid_round(self, c, 1.3, 0.6)
	# Lily pads
	for k in 9:
		var a := k * 2.4
		var r := 0.28 + 0.075 * k
		var p := c + Vector3(cos(a) * r, 0.408 + 0.001 * k, sin(a) * r)
		b.lathe(Mats.plain(Color("#3C6B33").lerp(Color("#6E8F3A"), _rng.randf()), 0.4), Transform3D(Basis(Vector3.UP, a), p), PackedVector2Array([Vector2(0.10 + 0.05 * (k % 3), 0.004), Vector2(0.0, 0.0)]), 14, 0.25, TAU - 0.5)
	# A tap that nobody ever closed: a copper pipe over the pond.
	Kit.pipe(b, Kit.copper(), Kit.brass(), PackedVector3Array([c + Vector3(-1.4, 0.1, -1.6), c + Vector3(-1.4, 2.1, -1.6), c + Vector3(-0.2, 2.1, -1.2), c + Vector3(-0.2, 2.1, -0.1), c + Vector3(-0.2, 1.86, -0.1)]), 0.04, 1.4, 10)
	Kit.valve(b, Kit.paint(Color("#B3231A"), 0.5), Kit.brass(), Transform3D(Basis.IDENTITY, c + Vector3(-0.2, 2.13, -0.5)), 0.10)
	_drips.append(_drip(c + Vector3(-0.2, 1.84, -0.1), 1.44, 5))
	Kit.prop(self, "concrete_cat_statue", Transform3D(Basis(Vector3.UP, 2.5), c + Vector3(1.0, 0.49, 0.45)), 1.5)
	Kit.prop(self, "garden_gnome", Transform3D(Basis(Vector3.UP, 0.4), c + Vector3(-0.75, 0.48, 0.78)), 0.85)
	b.rod(Mats.get_mat("medieval_wood", 0.6, Color("#C9A072")), c + Vector3(-0.60, 0.72, 0.86), c + Vector3(0.05, 1.35, 0.42), 0.008, 6)
	b.rod(Mats.plain(Color("#D8D8D0"), 0.5), c + Vector3(0.05, 1.35, 0.42), c + Vector3(0.07, 0.41, 0.40), 0.0015, 4)
	Kit.sign_plate(b, self, Transform3D(Basis(Vector3.RIGHT, -0.1), c + Vector3(0.1, 0.22, 1.29)), 0.74, 0.2, "slate", "", "NIGHT SHIFT: PHISHING")
	_ring_of_caps(c + Vector3(0.2, 0, 0), 1.38, 13)
	for k in 5:
		var a := 2.4 + k * 0.45
		Kit.prop(self, "fern_02", Transform3D(Basis(Vector3.UP, k * 1.9), c + Vector3(cos(a) * 1.28, 0.0, -absf(sin(a)) * 1.4 - 0.1)), 1.1 + 0.08 * k, "", ["fern_02_b", "fern_02_c", "fern_02_a"][k % 3])

func _ring_of_caps(c: Vector3, r: float, n: int) -> void:
	for k in n:
		var a := _rng.randf_range(-0.6, PI + 0.6)
		var p := c + Vector3(cos(a) * (r + _rng.randf() * 0.25), 0, sin(a) * (r + _rng.randf() * 0.25))
		_caps.add(Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, _rng.randf_range(-0.2, 0.2)), p), Vector2.ONE * _rng.randf_range(0.08, 0.24), MOSS, Color(_rng.randf(), 0, 0, 0))

## The process reaper. It eats zombies, and flies when there are none.
func _reaper(b: Kit.Build, c: Vector3) -> void:
	var tub := Kit.paint(Color("#B9A27C"), 0.5, 0.1)
	b.lathe(tub, Transform3D(Basis.IDENTITY, c), PackedVector2Array([Vector2(0, 0), Vector2(0.60, 0), Vector2(0.70, 0.52), Vector2(0.76, 0.54), Vector2(0.76, 0.62), Vector2(0.66, 0.62), Vector2(0.64, 0.50)]), 28)
	b.lathe(Mats.get_mat("medieval_wall_02", 0.9, Color("#4A3A2A")), Transform3D(Basis.IDENTITY, c), PackedVector2Array([Vector2(0.66, 0.52), Vector2(0, 0.58)]), 24)
	Kit.solid_round(self, c, 0.78, 1.6)
	Kit.sign_plate(b, self, Transform3D(Basis(Vector3.UP, -0.35) * Basis(Vector3.RIGHT, 0.18), c + Vector3(-0.23, 0.32, 0.625)), 0.8, 0.34, "caution", "PROCESS REAPER", "Feeds on zombies. Keep fingers in user space.")
	var green := Mats.plain(Color("#4E7A34"), 0.5)
	# Low leaves, wide as oars
	for k in 11:
		var a := TAU * k / 11.0
		var out := Vector3(cos(a), 0, sin(a))
		_leaf(c + out * 0.12 + Vector3(0, 0.58, 0), out + Vector3(0, 0.75, 0), Vector3.UP - out * 0.6, _rng.randf_range(0.7, 0.95), 0.25)
	var ahead := Vector3(-0.52, 0, 0.85)
	var neck := PackedVector3Array()
	for i in 14:
		var t := i / 13.0
		# An S that comes up behind the head, so that the jaw can drop without hitting the throat.
		neck.append(c + ahead * (0.34 * t * t - 0.34 * sin(t * PI)) + Vector3(0, 0.55 + 1.55 * t, 0))
	b.tube(green, neck, 0.085, 10, false, 0.05)
	for i in 4:
		_leaf(neck[3 + i * 2], Vector3(0.6 if i % 2 else -0.6, 0.5, 0.4), Vector3.UP, 0.34, 0.3)
	_head = Node3D.new()
	_head.name = "Reaper"
	add_child(_head)
	_head.position = neck[13] + ahead * 0.07
	_head.rotation = Vector3(0.12, -0.55, 0)
	for s: float in [1.0, -1.0]:
		var g := Kit.Build.new()
		# A shell: outside green, inside red, with a rim of spikes. It opens at the front (+Z), hinged at the back.
		var out := PackedVector2Array()
		var inside := PackedVector2Array()
		for i in 8:
			var a := PI / 2 * i / 7.0
			out.append(Vector2(cos(a) * 0.40, sin(a) * 0.24))
			inside.append(Vector2(sin(a) * 0.375, cos(a) * 0.20))
		var turn := Transform3D(Basis.IDENTITY if s > 0.0 else Basis(Vector3.BACK, PI), Vector3(0, 0, 0.36)) * Transform3D(Basis.from_scale(Vector3(0.85, 1, 1.0)), Vector3.ZERO)
		g.lathe(_pulse.shader(FLESH, {"tint": Color("#5D8A3A"), "spots": Color("#8A3A3A")}), turn, out, 26)
		g.lathe(_pulse.shader(FLESH, {"tint": Color("#C4283C"), "spots": Color("#F08A6A")}), turn, inside, 26)
		for k in 17:
			var a := lerpf(-0.45, PI + 0.45, k / 16.0)
			var root := turn * Vector3(cos(a) * 0.385, 0.0, sin(a) * 0.385)
			g.lathe(Mats.plain(Color("#D9E0A8"), 0.4), Kit.along(root, Vector3(cos(a) * 0.55, -s * 0.9, sin(a) * 0.55)), PackedVector2Array([Vector2(0.014, 0), Vector2(0.010, 0.07), Vector2(0, 0.17)]), 6)
		var jaw := g.commit(_head, "Jaw")
		jaw.set_meta("side", s)
		_jaws.append(jaw)

## A drop falls, once in a while, from here down.
func _drip(from: Vector3, fall: float, amount: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = sqrt(2.0 * fall / 9.8)
	p.randomness = 1.0
	p.explosiveness = 0.0
	p.position = from
	p.visibility_aabb = AABB(Vector3(-0.3, -fall, -0.3), Vector3(0.6, fall, 0.6))
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.DOWN
	m.spread = 0.0
	m.initial_velocity_min = 0.0
	m.initial_velocity_max = 0.05
	m.gravity = Vector3(0, -9.8, 0)
	p.process_material = m
	var q := SphereMesh.new()
	q.radius = 0.009
	q.height = 0.045
	q.radial_segments = 8
	q.rings = 4
	q.material = Mats.glow(Color("#BFE6FF"), 0.7)
	p.draw_pass_1 = q
	add_child(p)
	return p

#endregion


#region the walls

func _climbers(b: Kit.Build, strips: Array[AABB]) -> void:
	var stem := Mats.plain(Color("#3B3322"), 0.9)
	var z0 := strips[0].end.z
	# Ivy on the walls
	for k in 26:
		var s := -1.0 if k % 2 else 1.0
		var z := lerpf(z0, _back + 0.6, (k + _rng.randf()) / 26.0)
		_ivy(b, stem, Vector3(s * (_half - 0.03), _rng.randf_range(0.2, 1.4), z), Vector3(-s, 0, 0), _rng.randf_range(2.2, 4.0))
	for k in 14:
		var x := lerpf(-_half + 0.4, _half - 0.4, (k + 0.5) / 14.0)
		_ivy(b, stem, Vector3(x, _rng.randf_range(0.1, 1.2), _back + 0.03), Vector3.BACK, _rng.randf_range(2.6, 4.6))
	for k in 8:
		# Round the door, but not over it, and not over the house rules beside it.
		var x := lerpf(2.7, _half - 0.4, (k >> 1) / 3.0) * (-1.0 if k % 2 else 1.0)
		_ivy(b, stem, Vector3(x, _rng.randf_range(0.1, 1.0), z0 + 1.17), Vector3.FORWARD, _rng.randf_range(2.6, 4.4))
	# Tendrils from the glazing bars, never lower than a tall person with a hat
	var name_z := _back + RoomLayout.FOCAL
	for k in 30:
		# The bars run along the room, at the ridge and at each third of the slope.
		var x := float([-2, 1, 0, 2, -1][k % 5]) * _half / 3.0
		var z := lerpf(z0 + 0.4, _back + 3.8, (k + _rng.randf()) / 30.0)
		var from := Vector3(x, _under_glass(x) + 0.17, z)
		for i in 14:
			var a := _rng.randf() * TAU
			_leaf(from + Vector3(_rng.randf_range(-0.05, 0.05), 0.02, _rng.randf_range(-0.55, 0.55)), Vector3(cos(a), -0.5, sin(a)), Vector3.UP + _wild(0.4), _rng.randf_range(0.11, 0.20), 0.2)
		var low := 2.62
		if absf(x) < 1.2 and z > name_z:
			# Nothing hangs into the look from the door to the name of the room.
			low = maxf(low, lerpf(1.7, 4.4, (z + 1.0) / (name_z + 1.0)))
		var long := minf(_rng.randf_range(0.5, 2.2), from.y - low)
		var pts := PackedVector3Array()
		var n := maxi(4, int(long / 0.12))
		for i in n + 1:
			var t := float(i) / n
			pts.append(from + Vector3(sin(t * 4.0 + k) * 0.07, -long * t, cos(t * 3.3 + k) * 0.07))
		b.tube(stem, pts, 0.009, 5, false, 0.003)
		for i in range(1, pts.size()):
			for j in 2:
				var a := i * 2.4 + k + j * PI
				var out := Vector3(cos(a), -0.6, sin(a))
				_leaf(pts[i], out, Vector3(cos(a), 0.9, sin(a)), _rng.randf_range(0.11, 0.19) * lerpf(1.25, 0.7, float(i) / n), 0.3)

func _ivy(b: Kit.Build, stem: Material, from: Vector3, normal: Vector3, length: float) -> void:
	var side := normal.cross(Vector3.UP).normalized()
	var p := from
	var drift := _rng.randf_range(-0.5, 0.5)
	var pts := PackedVector3Array([p])
	for i in int(length / 0.10):
		drift = clampf(drift + _rng.randf_range(-0.35, 0.35), -0.9, 0.9)
		p += (Vector3.UP + side * drift).normalized() * 0.10
		if normal.z < -0.5 and absf(p.x) < 2.62:
			# The house rules hang between it and the door.
			p.x = signf(from.x) * 2.62
			drift = 0.0
		if p.y > 4.3 and absf(normal.x) > 0.5 or p.y > _under_glass(p.x) or absf(p.x) > _half - 0.02 and absf(normal.x) < 0.5:
			break
		pts.append(p + normal * (0.015 + 0.02 * _rng.randf()))
		for k in 2:
			var out := (side * _rng.randf_range(-1.0, 1.0) + Vector3(0, _rng.randf_range(-0.9, 0.5), 0) + normal * 0.35).normalized()
			_leaf(p + normal * 0.04 + side * _rng.randf_range(-0.05, 0.05), out, normal + _wild(0.35), _rng.randf_range(0.11, 0.22))
	b.tube(stem, pts, 0.014, 5, false, 0.004)

func _left(b: Kit.Build, strip: Kit.Strip) -> void:
	strip.fill([
		[2.1, func(t: Transform3D) -> void: _bed(b, t, 2.0, ["pachira_aquatica_01", "calathea_orbifolia_01", "fern_02"], "CLOUD NATIVE", "Needs mist.")],
		[2.3, func(t: Transform3D) -> void: _potting_bench(b, t)],
		[2.1, func(t: Transform3D) -> void: _bed(b, t, 2.0, ["anthurium_botany_01", "fern_02", "calathea_orbifolia_01"], "FORK", "Do not prune main.")],
		[1.3, func(t: Transform3D) -> void:
			Kit.prop(self, "metal_trash_can", t.translated_local(Vector3(-0.45, 0, 0.42)), 1.0)
			Kit.solid(self, t.translated_local(Vector3(0, 0.45, 0.42)), Vector3(1.2, 0.9, 0.6))
			Kit.sign_plate(b, self, t.translated_local(Vector3(0, 1.5, 0)), 0.9, 0.5, "notice", "GARBAGE COLLECTION", "Generational. Compost on top.")],
		[1.6, func(t: Transform3D) -> void:
			Kit.prop(self, "wine_barrel_01", t.translated_local(Vector3(-0.3, 0, 0.45)), 1.0, "box")
			Kit.prop(self, "wooden_bucket_01", t.translated_local(Vector3(0.42, 0, 0.4)), 0.9)],
	])

func _right(b: Kit.Build, strip: Kit.Strip) -> void:
	strip.fill([
		[2.2, func(t: Transform3D) -> void: _nursery(b, t)],
		[2.1, func(t: Transform3D) -> void: _bed(b, t, 2.0, ["fern_02", "anthurium_botany_01", "pachira_aquatica_01"], "DEPENDENCY TREE", "Vendored. Older than the wall.")],
		[2.2, func(t: Transform3D) -> void: _pump(b, t)],
		[2.1, func(t: Transform3D) -> void: _bed(b, t, 2.0, ["calathea_orbifolia_01", "fern_02", "anthurium_botany_01"], "CHERRIES", "Picked onto release branch.")],
		[1.4, func(t: Transform3D) -> void:
			Kit.prop(self, "potted_plant_01", t.translated_local(Vector3(0, 0, 0.45)), 1.1, "box")
			Kit.prop(self, "wooden_ladder", t * Transform3D(Basis(Vector3.UP, 0.3), Vector3(0.45, 0, 0.5)), 1.1)],
	])

## The scans come as sets of three plants; these are their names.
const PARTS := {
	"fern_02": ["fern_02_b", "fern_02_c", "fern_02_a"], "calathea_orbifolia_01": ["calathea_orbifolia_01_a", "calathea_orbifolia_01_c", "calathea_orbifolia_01_b"],
	"anthurium_botany_01": ["anthurium_botany_01_b", "anthurium_botany_01_c", "anthurium_botany_01_a"]}

## A raised bed of planks, full of plants, with a grow light on chains and a copper line that drips.
func _bed(b: Kit.Build, t: Transform3D, w: float, plants: Array, head: String, body: String) -> void:
	var wood := Mats.get_mat("dark_wooden_planks", 1.1, Color("#A98C6C"))
	for k in 3:
		b.box(wood, t.translated_local(Vector3(0, 0.09 + k * 0.175, 0.80)), Vector3(w, 0.165, 0.045), 0.01)
		for s: float in [-1.0, 1.0]:
			b.box(wood, t.translated_local(Vector3(s * (w * 0.5 - 0.02), 0.09 + k * 0.175, 0.42)), Vector3(0.045, 0.165, 0.76), 0.01)
	for s: float in [-1.0, 1.0]:
		b.box(Kit.iron(), t.translated_local(Vector3(s * (w * 0.5 - 0.03), 0.27, 0.80)), Vector3(0.08, 0.54, 0.075), 0.006)
	b.box(Mats.get_mat("medieval_wall_02", 0.8, Color("#46382A")), t.translated_local(Vector3(0, 0.44, 0.41)), Vector3(w - 0.08, 0.06, 0.76))
	Kit.solid(self, t.translated_local(Vector3(0, 0.45, 0.42)), Vector3(w, 0.9, 0.8))
	for k in 6:
		var id: String = plants[k % plants.size()]
		var p := t * Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(-w * 0.40 + k * w * 0.16, 0.46, 0.36 + 0.24 * (k % 2)))
		if id == "pachira_aquatica_01":
			if k > 2:
				continue
			_sapling(p, ["a", "b", "c"][k % 3], 1.05)
		else:
			Kit.prop(self, id, p, _rng.randf_range(0.8, 1.0) if id == "fern_02" else _rng.randf_range(1.0, 1.25), "", PARTS[id][k % 3])
	for k in 60:
		var a := _rng.randf() * TAU
		_leaf(t * Vector3(_rng.randf_range(-w, w) * 0.46, 0.46, _rng.randf_range(0.1, 0.78)), Vector3(cos(a) * 0.7, 1, sin(a) * 0.7), Vector3(cos(a), 0.5, sin(a)), _rng.randf_range(0.12, 0.34), 0.35, 0.3)
	for k in 3:
		_caps.add(t * Transform3D(Basis(Vector3.UP, k), Vector3(_rng.randf_range(-w, w) * 0.45, 0.46, _rng.randf_range(0.55, 0.74))), Vector2.ONE * _rng.randf_range(0.06, 0.13), MOSS, Color(_rng.randf(), 0, 0, 0))
	# Label on a stake
	b.rod(Mats.get_mat("medieval_wood", 0.6, Color("#C9A072")), t * Vector3(w * 0.22, 0.40, 0.72), t * Vector3(w * 0.22, 0.80, 0.74), 0.012, 6)
	Kit.sign_plate(b, self, t * Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(w * 0.22, 0.86, 0.75)), 0.52, 0.22, "slate", head, body)
	# Grow light
	var lamp := t.translated_local(Vector3(0, 2.02, 0.42))
	b.box(Kit.steel(), lamp.translated_local(Vector3(0, 0.05, 0)), Vector3(w * 0.84, 0.035, 0.32), 0.008)
	_tube_lines.append(_middle(lamp.origin, w * 0.40))
	for z: float in [-0.09, 0.09]:
		b.rod(_tubes, lamp * Vector3(-w * 0.40, 0.0, z), lamp * Vector3(w * 0.40, 0.0, z), 0.018, 8)
	for s: float in [-1.0, 1.0]:
		Kit.chain_into(b, Kit.steel(), lamp * Vector3(s * w * 0.36, 1.35, 0), 1.29, 0.05)
	# Copper line with drippers
	b.tube(Kit.copper(), PackedVector3Array([t * Vector3(-w * 0.5, 1.45, 0.10), t * Vector3(w * 0.5, 1.45, 0.10)]), 0.016, 8)
	for k in 3:
		var x := (k - 1) * w * 0.3
		b.rod(Kit.copper(), t * Vector3(x, 1.45, 0.10), t * Vector3(x, 1.38, 0.24), 0.009, 6)
		if k == 1:
			_drips.append(_drip(t * Vector3(x, 1.37, 0.245), 0.86, 3))

static func _middle(p: Vector3, half: float) -> Vector4:
	return Vector4(p.x, p.y, p.z, half)

func _sapling(t: Transform3D, which: String, scale_: float) -> void:
	var p := Props.make("pachira_aquatica_01")
	var origin := {"a": Vector3(-1.97, 0, 0), "b": Vector3(0.06, 0, 0.08), "c": Vector3(2.05, 0, -0.12)}[which] as Vector3
	for c in p.get_children():
		if not str(c.name).ends_with("_" + which):
			c.free()
		else:
			(c as Node3D).position -= origin
	p.transform = Transform3D(t.basis * Basis.from_scale(Vector3.ONE * scale_), t.origin)
	add_child(p)

func _potting_bench(b: Kit.Build, t: Transform3D) -> void:
	Kit.prop(self, "wooden_table_02", t * Transform3D(Basis.from_scale(Vector3(1.75, 1.08, 1.0)), Vector3(0, 0, 0.42)))
	Kit.solid(self, t.translated_local(Vector3(0, 0.45, 0.42)), Vector3(2.0, 0.9, 0.75))
	var y := 0.865
	Kit.prop(self, "watering_can_metal_01", t * Transform3D(Basis(Vector3.UP, 1.9), Vector3(-0.66, y, 0.45)), 1.25)
	Kit.prop(self, "potted_plant_02", t.translated_local(Vector3(0.66, y, 0.34)), 0.85)
	Kit.prop(self, "potted_plant_04", t.translated_local(Vector3(0.18, y, 0.26)), 1.1)
	Kit.prop(self, "seeding_tray_01", t * Transform3D(Basis(Vector3.UP, 0.2), Vector3(-0.12, y, 0.55)), 1.4)
	Kit.prop(self, "classic_laptop", t * Transform3D(Basis(Vector3.UP, 0.25), Vector3(-0.28, y, 0.24)), 0.55)
	Kit.prop(self, "portable_searchlight", t * Transform3D(Basis(Vector3.UP, -2.4), Vector3(0.36, y, 0.56)), 0.9)
	Kit.prop(self, "wooden_crate_01", t * Transform3D(Basis(Vector3.UP, 0.1), Vector3(-0.4, 0, 0.42)), 1.0)
	Kit.prop(self, "planter_box_01", t.translated_local(Vector3(0.5, 0, 0.42)), 0.85)
	Kit.hanging_lamp(b, self, t * Vector3(0, 2.15, 0.45), 4.2, WARM, 0.75)
	Kit.omni(self, t * Vector3(0, 1.85, 0.5), WARM, 2.4, 3.8)
	Kit.sign_plate(b, self, t.translated_local(Vector3(0.05, 1.52, 0)), 0.86, 0.46, "caution", "", "PLEASE DO NOT WATER THE SERVERS")

## Seedlings on three shelves, each with its own strip of light.
func _nursery(b: Kit.Build, t: Transform3D) -> void:
	for s: float in [-1.0, 1.0]:
		for d: float in [0.08, 0.66]:
			b.box(Kit.steel(), t.translated_local(Vector3(s * 0.98, 1.0, d)), Vector3(0.045, 2.0, 0.045), 0.005)
	for row in 3:
		var y := 0.38 + row * 0.6
		b.box(Kit.paint(Color("#8FA39A"), 0.4, 0.2), t.translated_local(Vector3(0, y, 0.37)), Vector3(1.98, 0.035, 0.62), 0.006)
		b.box(Kit.steel(), t.translated_local(Vector3(0, y + 0.53, 0.37)), Vector3(1.9, 0.025, 0.2), 0.005)
		_tube_lines.append(_middle(t * Vector3(0, y + 0.505, 0.37), 0.9))
		b.rod(_tubes, t * Vector3(-0.9, y + 0.505, 0.37), t * Vector3(0.9, y + 0.505, 0.37), 0.014, 8)
		for k in 7:
			var p := t.translated_local(Vector3(-0.81 + k * 0.27, y + 0.02, 0.37))
			b.box(Mats.plain(Color("#15171A"), 0.6), p.translated_local(Vector3(0, 0.03, 0)), Vector3(0.23, 0.06, 0.46), 0.008)
			b.box(Mats.get_mat("medieval_wall_02", 0.6, Color("#46382A")), p.translated_local(Vector3(0, 0.058, 0)), Vector3(0.21, 0.01, 0.44))
			for j in 5 + row * 2:
				var a := _rng.randf() * TAU
				_leaf(p * Vector3(_rng.randf_range(-0.08, 0.08), 0.06, _rng.randf_range(-0.18, 0.18)), Vector3(cos(a) * 0.6, 1, sin(a) * 0.6), Vector3(cos(a), 0.7, sin(a)), _rng.randf_range(0.09, 0.15) * (1.4 if row == 0 else 1.0), 0.6, 1.0)
	Kit.sign_plate(b, self, t.translated_local(Vector3(0, 0.27, 0.69)), 0.9, 0.16, "slate", "", "SPAWN POOL")
	Kit.solid(self, t.translated_local(Vector3(0, 1.0, 0.37)), Vector3(2.05, 2.0, 0.66))

## The pump that keeps it all wet. Ivy has the controls.
func _pump(b: Kit.Build, t: Transform3D) -> void:
	var blue := Kit.paint(Color("#4A7280"), 0.65, 0.2)
	b.box(Kit.iron(), t.translated_local(Vector3(0, 0.06, 0.46)), Vector3(1.9, 0.12, 0.66), 0.015)
	b.lathe(blue, t * Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(-0.72, 0.46, 0.46)), PackedVector2Array([Vector2(0, 0), Vector2(0.24, 0.0), Vector2(0.28, 0.05), Vector2(0.28, 0.5), Vector2(0.24, 0.55), Vector2(0.12, 0.58), Vector2(0.12, 0.7), Vector2(0, 0.7)]), 24)
	for k in 9:
		var a := TAU * k / 9.0
		b.box(blue, t * Transform3D(Basis(Vector3.RIGHT, a), Vector3(-0.44, 0.46, 0.46)) * Transform3D(Basis.IDENTITY, Vector3(0, 0.29, 0)), Vector3(0.44, 0.05, 0.02))
	b.lathe(blue, t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.28, 0.5, 0.34)), PackedVector2Array([Vector2(0, 0), Vector2(0.30, 0), Vector2(0.34, 0.05), Vector2(0.34, 0.2), Vector2(0.28, 0.26), Vector2(0, 0.28)]), 28)
	Kit.pipe(b, Kit.copper(), Kit.brass(), PackedVector3Array([t * Vector3(0.28, 0.8, 0.46), t * Vector3(0.28, 1.45, 0.46), t * Vector3(0.28, 1.45, 0.10), t * Vector3(1.05, 1.45, 0.10)]), 0.05, 1.0, 12)
	Kit.pipe(b, Kit.copper(), Kit.brass(), PackedVector3Array([t * Vector3(0.6, 0.5, 0.46), t * Vector3(0.86, 0.5, 0.46), t * Vector3(0.86, 2.6, 0.12)]), 0.05, 1.0, 12)
	Kit.valve(b, Kit.paint(Color("#B3231A"), 0.5), Kit.iron(), t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.28, 1.12, 0.52)), 0.13)
	for k in 2:
		Kit.gauge(b, _dials, t.translated_local(Vector3(-0.62 + k * 0.32, 1.05, 0.42)), 0.12, Kit.dial_data(0.15 + 0.2 * k, 0.5, 0.2, 0.3 + k * 0.4))
	b.box(Kit.iron(), t.translated_local(Vector3(-0.46, 0.95, 0.38)), Vector3(0.72, 0.46, 0.06), 0.01)
	for k in 5:
		Kit.lamp(b, _lamps, t.translated_local(Vector3(-0.7 + k * 0.12, 0.82, 0.41)), 0.014, [Color("#3BE07A"), Palette.AMBER, Color("#3BE07A"), Color("#FF3B24"), Color("#3BE07A")][k], Kit.lamp_data(Kit.Lamp.CHATTER, _rng.randf(), 0.4))
	for k in 34:
		var a := _rng.randf() * TAU
		_leaf(t * Vector3(_rng.randf_range(-0.8, 0.2), 0.72 + _rng.randf() * 0.5, 0.30 + _rng.randf() * 0.35), Vector3(cos(a), -0.3, absf(sin(a))), Vector3(0, 0.6, 1), _rng.randf_range(0.08, 0.16))
	Kit.solid(self, t.translated_local(Vector3(0, 0.6, 0.45)), Vector3(1.9, 1.2, 0.7))
	_mist.append(Kit.steam(self, t * Vector3(0.86, 2.5, 0.2), (t.basis * Vector3(0, -0.2, 1)).normalized(), 12, 0.6, 1.0, 3.2, Color(0.65, 0.85, 0.85, 0.07)))

#endregion


## Puddles on the way in, and the rat.
func _ground(strips: Array[AABB]) -> void:
	var z0 := strips[0].end.z + 0.6
	var z1 := _back + 4.6
	var wet := Kit.Build.new()
	var water := _pulse.shader(PUDDLE, {"ends": Vector2(z1, z0), "box": Vector3(_half, _under_glass(_half * 0.5), _back), "pane": _sky.get_shader_parameter("pane"), "tree": _tree,
		"stones": load("res://assets/materials/%s/disp.webp" % FLOOR), "bumps": load("res://assets/materials/%s/nor.webp" % FLOOR), "tile": FLOOR_TILE})
	_reflect(water)
	wet.face(water, PackedVector3Array([Vector3(-2.2, 0.006, z0), Vector3(2.2, 0.006, z0), Vector3(2.2, 0.006, z1), Vector3(-2.2, 0.006, z1)]), Vector3.UP)
	wet.commit(self, "Puddles", false)
	_rat = Kit.prop(self, "street_rat", Transform3D.IDENTITY, 2.0)
	_rat_way = PackedVector3Array([Vector3(-_half + 3.4, 0, _back + 3.55), Vector3(-1.2, 0, _back + 4.35), Vector3(0.4, 0, _back + 4.15), Vector3(1.7, 0, _back + 4.45), Vector3(_half - 1.3, 0, _back + 3.7), Vector3(_half - 0.75, 0, _back + 3.2)])

## Tells the water where the lights and the windows of this room are.
func _reflect(water: ShaderMaterial) -> void:
	var lines := _tube_lines.duplicate()
	# The lowest ones first: they are what somebody who stands sees in it.
	lines.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.y < b.y)
	lines.resize(6)
	water.set_shader_parameter("tubes", PackedVector4Array(lines))
	var fruit := PackedVector4Array()
	for i in mini(8, _fruit.size()):
		var p := _fruit[i * _fruit.size() / 8 if _fruit.size() > 8 else i]
		fruit.append(Vector4(p.x, p.y, p.z, i % 2))
	fruit.resize(8)
	water.set_shader_parameter("fruit", fruit)
	var there := room.shell.windows.filter(func(w: Dictionary) -> bool: return w["side"] < 0)
	if not there.is_empty():
		var pos: Array = there.map(func(w: Dictionary) -> float: return (w["pos"] as Vector3).z)
		var size: Vector2 = there[0]["size"]
		var y: float = there[0]["pos"].y
		water.set_shader_parameter("windows", Vector4(pos[0], pos[1 % pos.size()], pos[2 % pos.size()], pos.size()))
		water.set_shader_parameter("opening", Vector3(y - size.y * 0.5, y + size.y * 0.5, size.x * 0.5))
	dye(func(c: Color) -> void: water.set_shader_parameter("dye", c))

func _lights(focal: AABB, strips: Array[AABB]) -> void:
	# The moon comes down through the crown of the tree, so its leaves lie on the floor.
	_moon = Kit.spot(self, Vector3(-0.9, _roof - 0.35, _back + 0.9), Vector3(0.5, 0, _back + 5.6), Color("#A9D0FF"), 26.0, 52.0, true)
	_moon.spot_range = 13.0
	_moon.light_volumetric_fog_energy = 2.0
	if Moods.plain():
		# No shadows of leaves there, so this is what the leaves would leave of it, and hardly any of the air below them shines.
		_moon.light_energy *= 0.35
		_moon.light_volumetric_fog_energy = 0.4
	var strip := strips[0]
	for s: float in [-1.0, 1.0]:
		var l := Kit.omni(self, Vector3(s * (_half - 0.75), 1.72, strip.end.z - strip.size.z * (0.34 if s > 0.0 else 0.2)), Color("#FF66CC"), 3.0, 5.5)
		l.light_volumetric_fog_energy = 1.5
		_grow.append(l)
	# Night sky between the desks, or the stones there go black.
	var sky := Kit.omni(self, Vector3(0, 3.4, lerpf(strip.end.z, _back, 0.42)), Color("#7FA8DC"), 1.5, 7.5)
	sky.light_specular = 0.0
	sky.light_volumetric_fog_energy = 0.0
	# White light on the crown: under magenta alone its leaves would be black.
	_crown = Kit.omni(self, _tree + Vector3(0.2, 2.75, 1.9), Color("#FFEBC4"), 3.0, 6.0)
	_crown.light_volumetric_fog_energy = 0.8
	_shroom_light = Kit.omni(self, Vector3(-_half + 1.95, 0.5, _back + 4.0), MOSS, 1.4, 4.2)
	_flies = Kit.motes(self, AABB(Vector3(-_half + 0.8, 0.5, _back + 0.8), Vector3(_half * 2 - 1.6, 3.6, 6.5)), 70, Color(0.75, 1.0, 0.45, 0.95), 0.026, 0.25, 7.0)
	Kit.motes(self, AABB(Vector3(-_half + 0.8, 0.4, _back + 1.0), Vector3(_half * 2 - 1.6, 4.0, -_back - 2.0)), 80, Color(0.7, 0.85, 1.0, 0.25), 0.011, 0.05)
	_gale = _wind_leaves(AABB(Vector3(-_half + 1.0, 2.4, _back + 1.0), Vector3(_half * 2.0 - 2.0, 2.2, 5.0)))
	for k in 3:
		var z := lerpf(strip.end.z - 1.0, _back + 3.4, k / 2.0)
		var p := Kit.steam(self, Vector3((k - 1) * 2.6, 0.16, z), Vector3(0.4 - 0.4 * k, 0.05, 0.1), 9, 0.22, 2.6, 9.0, Color(0.55, 0.78, 0.80, 0.055))
		_mist.append(p)

## When everybody works at once, the draught tears leaves from the crown and carries them to the door.
func _wind_leaves(box: AABB) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Gale"
	p.amount = 46
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.position = box.get_center()
	p.visibility_aabb = AABB(Vector3(-7, -5, -6), Vector3(14, 8, 20))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = box.size * 0.5
	m.direction = Vector3(0.15, 0.1, 1.0)
	m.spread = 25.0
	m.initial_velocity_min = 0.5
	m.initial_velocity_max = 1.6
	m.gravity = Vector3(0, -0.16, 0)
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.angular_velocity_min = -160.0
	m.angular_velocity_max = 160.0
	m.scale_min = 0.10
	m.scale_max = 0.18
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.4
	m.turbulence_noise_scale = 2.2
	m.particle_flag_rotate_y = true
	var colors := Gradient.new()
	colors.set_color(0, Color("#4E8A3A"))
	colors.set_color(1, Color("#C08A2E"))
	var ramp := GradientTexture1D.new()
	ramp.gradient = colors
	m.color_initial_ramp = ramp
	p.process_material = m
	p.draw_pass_1 = _leaf_mesh()
	p.material_override = _pulse.shader(LEAF)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_pulse.step(delta)
	var act := _pulse.act
	var p := _pulse.phase
	for i in _grow.size():
		# Old ballasts: one of them hesitates.
		var hum := 1.0 if i != 1 or fposmod(_time * 0.29, 1.0) > 0.08 else 0.35
		_grow[i].light_energy = lerpf(0.5, 6.0, act) * hum * (0.97 + 0.03 * sin(_time * 40.0 + i))
	_crown.light_energy = lerpf(1.6, 6.5, act)
	_shroom_light.light_energy = lerpf(1.9, 1.1, act) * (0.9 + 0.1 * sin(_time * 0.9))
	for d in _drips:
		d.amount_ratio = lerpf(0.35, 1.0, act)
	for m in _mist:
		m.amount_ratio = lerpf(0.5, 1.0, act)
	_gale.emitting = act > 0.45
	_gale.amount_ratio = smoothstep(0.45, 1.0, act)
	_flies.amount_ratio = lerpf(0.35, 1.0, act)
	_run_rat()
	_chew(delta, act, p)

## Along the way in bursts, with stops to smell the air; then out of sight for a while.
func _run_rat() -> void:
	var u := fposmod(_time / 26.0, 1.0)
	var there := u < 0.5
	var k := (u if there else u - 0.5) * 2.0
	_rat.visible = k < 0.62
	if not _rat.visible:
		return
	var s := k / 0.62 * (_rat_way.size() - 1)
	var i := int(s)
	var f := smoothstep(0.0, 0.62, s - i)
	var a := _rat_way[i if there else _rat_way.size() - 1 - i]
	var b := _rat_way[i + 1 if there else _rat_way.size() - 2 - i]
	_rat.position = a.lerp(b, f)
	var run := f > 0.0 and f < 1.0
	_rat.position.y = absf(sin(_time * 22.0)) * 0.012 if run else 0.0
	var dir := b - a
	_rat.rotation = Vector3(0.0 if run else -0.10 - 0.05 * sin(_time * 9.0), atan2(dir.x, dir.z), sin(_time * 22.0) * 0.05 if run else 0.0)

## The reaper gapes wide, waits, and snaps. A busy room keeps it hungry.
func _chew(delta: float, act: float, p: float) -> void:
	var beat := fposmod(p * 0.16, 1.0)
	var wide := smoothstep(0.0, 0.45, beat) if beat < 0.9 else 0.0
	_bite = lerpf(_bite, wide, 1.0 - exp(-delta * (18.0 if wide < _bite else 3.0)))
	for j in _jaws:
		j.rotation.x = -float(j.get_meta("side")) * (0.06 + _bite * 0.52)
	_head.rotation = Vector3(0.12 + sin(_time * 0.6) * 0.06, -0.55 + sin(_time * 0.37) * 0.22, sin(_time * 0.8) * 0.05)


## Night sky by direction, with a moon that is far enough away to follow you, but not for ever.
const SKY := KitTech.NOISE + """
const vec3 MOON_AT = vec3(-6.5, 19.0, -33.0);
vec3 night(vec3 from_, vec3 d, float t) {
	float up = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(vec3(0.030, 0.075, 0.125), vec3(0.010, 0.022, 0.055), up);
	vec2 q = d.xz / (d.y + 0.35);
	vec2 cell = floor(q * 46.0);
	vec2 f = fract(q * 46.0) - 0.5;
	float seed = hash2(cell);
	vec2 off = vec2(hash2(cell + 3.1), hash2(cell + 7.7)) - 0.5;
	c += vec3(0.75, 0.85, 1.0) * smoothstep(0.10, 0.0, length(f - off * 0.6)) * step(0.86, seed) * (0.5 + 0.5 * sin(t * (1.0 + seed * 3.0) + seed * 40.0)) * 0.9;
	vec3 m = normalize(MOON_AT - from_);
	float away = acos(clamp(dot(d, m), -1.0, 1.0));
	float size = 0.066;
	vec3 side = normalize(cross(m, vec3(0.0, 1.0, 0.0)));
	vec2 disc = vec2(dot(d, side), dot(d, cross(side, m))) / size;
	float ball = smoothstep(1.0, 0.95, length(disc));
	float seas = fbm2(disc * 1.8 + 4.0);
	float shade = smoothstep(1.15, -0.55, disc.x * 0.8 - disc.y * 0.35);
	c = mix(c, vec3(1.0, 0.95, 0.82) * mix(0.8, 1.7, smoothstep(0.35, 0.62, seas)) * (0.35 + 2.4 * shade), ball);
	c += vec3(0.45, 0.62, 0.85) * (exp(-away * 9.0) * 0.45 + exp(-away * 2.2) * 0.10) * (1.0 - ball);
	float cloud = smoothstep(0.42, 0.85, fbm2(q * 2.6 + vec2(t * 0.012, 0.0)));
	c = mix(c, vec3(0.030, 0.050, 0.085) + vec3(0.5, 0.6, 0.75) * exp(-away * 5.0) * 0.7, cloud * 0.7);
	return c;
}
"""

const SKY_ROOF := """
shader_type spatial;
render_mode cull_disabled;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying vec3 lp;
varying vec3 eye;
uniform vec2 pane = vec2(0.8, 2.0);
""" + SKY + """
void vertex() {
	lp = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	vec3 d = normalize(lp - eye);
	// Each pane sits a little differently in its putty.
	vec2 g = vec2((lp.z + 0.3) / pane.x, lp.x / pane.y);
	vec2 id = floor(g);
	d = normalize(d + (vec3(hash2(id), hash2(id + 5.0), hash2(id + 9.0)) - 0.5) * 0.030);
	vec3 c = night(eye, d, TIME);
	// Moss and rain streaks down the slope, thickest at the bars
	vec2 f = (0.5 - abs(fract(g) - 0.5)) * pane;
	float edge = smoothstep(0.26, 0.04, min(f.x, f.y));
	float dirt = fbm2(vec2(lp.z * 5.0, lp.x * 1.1)) * 0.6 + fbm2(lp.xz * 1.3) * 0.5;
	float grime = clamp(smoothstep(0.42, 0.85, dirt + edge * 0.35), 0.0, 1.0);
	c = mix(c, vec3(0.012, 0.024, 0.018), grime * 0.85);
	ALBEDO = to_screen(mix(vec3(0.004), vec3(0.05, 0.08, 0.045), grime));
	EMISSION = to_screen(c * 1.15 * (0.85 + 0.3 * hash2(id + 2.0)));
	ROUGHNESS = mix(0.10, 0.75, grime);
}
"""

const RIPPLES := """
// Rings where drops fall: x and y of the slope.
vec2 rings(vec2 q, float t) {
	vec2 s = vec2(0.0);
	for (int k = 0; k < 5; k++) {
		float f = float(k);
		float life = fract(t * (0.35 + 0.1 * hash1(f)) + hash1(f * 3.3));
		float n = floor(t * (0.35 + 0.1 * hash1(f)) + hash1(f * 3.3));
		vec2 c = (vec2(hash1(n * 1.7 + f), hash1(n * 2.9 + f * 5.0)) - 0.5) * 3.6;
		vec2 v = mod(q - c + 1.8, 3.6) - 1.8;
		float r = length(v);
		float w = sin((r - life * 0.75) * 60.0) * exp(-abs(r - life * 0.75) * 22.0) * (1.0 - life) * smoothstep(0.0, 0.15, life);
		s += v / max(r, 0.01) * w;
	}
	return s;
}
"""

const POND := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform vec3 centre;
uniform float act = 0.5;
uniform float phase = 0.0;
varying vec3 lp;
varying vec3 eye;
""" + SKY + RIPPLES + """
void vertex() {
	lp = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	vec2 q = lp.xz - centre.xz;
	float r = length(q - vec2(-0.2, -0.1));
	float ring = sin((r - fract(phase * 0.7 + TIME * 0.4) * 0.9) * 55.0) * exp(-abs(r - fract(phase * 0.7 + TIME * 0.4) * 0.9) * 16.0);
	vec2 slope = rings(q * 1.6, TIME * 0.7 + phase) * 0.05 + (q - vec2(-0.2, -0.1)) / max(r, 0.01) * ring * 0.09;
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 d = normalize(lp - eye);
	float mirror = 0.04 + 0.96 * pow(1.0 - clamp(dot(-d, n), 0.0, 1.0), 4.0);
	vec3 deep = mix(vec3(0.004, 0.030, 0.028), vec3(0.02, 0.16, 0.13), fbm2(q * 3.0 + phase * 0.1) * smoothstep(1.0, 0.3, length(q)));
	EMISSION = to_screen(deep * 0.7 + night(lp, reflect(d, n), TIME) * clamp(mirror * 2.4, 0.0, 1.0));
	ALBEDO = to_screen(vec3(0.004, 0.012, 0.010));
	ROUGHNESS = 0.05;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
}
"""

## Wet stone. The water lies in the joints first and covers the stones where it is deep, and it shows this room: the glass roof with
## the moon, the tall windows, the tree with its fruit and the grow lights. A reflection of the screen would lose all that is not in the
## picture, and a second camera costs a browser too much, so every ray looks these few things up by itself.
const PUDDLE := """
shader_type spatial;
render_mode depth_draw_never;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
uniform vec2 ends = vec2(-12.0, 0.0);
uniform vec3 box = vec3(6.0, 4.9, -16.0);        // half the width, the glass, the back wall
uniform vec2 pane = vec2(0.8, 2.0);
uniform vec3 tree = vec3(0.0, 0.0, -14.0);
uniform vec4 tubes[6];                           // middle of each grow light and half its length, along the wall
uniform vec4 fruit[8];                           // bulbs in the tree; w: 1 in the colour of the room
uniform vec4 windows = vec4(0.0);                // z of the three on each side, and how many there are
uniform vec3 opening = vec3(1.5, 4.0, 0.57);     // of a window: sill, point, half the width
uniform vec3 dye : source_color = vec3(1.0, 0.5, 0.1);
uniform float tile = 2.6;                        // metres of floor in one picture
uniform sampler2D stones : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;   // how high they are
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 lp;
varying vec3 eye;
varying vec2 at_floor;
""" + SKY + RIPPLES + """
const vec3 PINK = vec3(1.0, 0.05, 0.58);
void vertex() {
	lp = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	at_floor = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / tile;      // as the floor lays its own picture, see Mats
}

vec3 mirrored(vec3 o, vec3 r, float t) {
	r.y = max(r.y, 0.004);
	r.x += r.x < 0.0 ? -0.001 : 0.001;
	r.z += r.z < 0.0 ? -0.001 : 0.001;
	vec3 to = (vec3(r.x > 0.0 ? box.x : -box.x, box.y, r.z > 0.0 ? -0.3 : box.z) - o) / r;
	float end = min(to.x, min(to.y, to.z));
	vec3 h = o + r * end;
	vec3 c;
	if (end == to.y) {
		vec2 f = abs(fract(vec2((h.z + 0.3) / pane.x, h.x / pane.y)) - 0.5);
		c = night(o, r, t);
		c /= 1.0 + 1.6 * c.b;       // a scrap of the moon between two stones is no lamp
		c *= 1.0 - 0.85 * smoothstep(0.40, 0.48, max(f.x, f.y));
	} else {
		bool side = end == to.x;
		float along = side ? h.z : h.x;
		c = vec3(0.034, 0.033, 0.028) * (0.4 + 1.2 * noise2(vec2(along * 1.7, h.y * 3.5)));
		c = mix(c, vec3(0.050, 0.085, 0.022), smoothstep(0.55, 0.75, noise2(vec2(along * 1.1 + 3.0, h.y * 0.5)) * 0.6 + noise2(vec2(along * 7.0, h.y * 7.0)) * 0.5));      // ivy
		if (side) {
			c += PINK * 0.05 * act * exp(-abs(h.y - 1.5) * 1.3);
			float u = min(abs(along - windows.x), min(abs(along - windows.y), abs(along - windows.z)));
			float spring = opening.y - opening.z * 1.732;
			float arch = h.y < spring ? opening.z - u : opening.z * 2.0 - length(vec2(u + opening.z, h.y - spring));
			// Water that moves has no hard edges, and far away no single panes.
			float open = smoothstep(-0.05, 0.12, arch) * smoothstep(-0.08, 0.08, h.y - opening.x) * step(0.5, windows.w);
			float fine = 0.7 * smoothstep(9.0, 3.5, end);
			vec2 lead = abs(fract(vec2(along / 0.17 + h.y / 0.24, along / 0.17 - h.y / 0.24)) - 0.5);
			vec3 sky = mix(vec3(0.012, 0.03, 0.10), vec3(0.10, 0.26, 0.62), clamp((h.y - opening.x) / (opening.y - opening.x), 0.0, 1.0));
			c = mix(c, sky * 1.15 * (1.0 - fine * smoothstep(0.38, 0.48, max(lead.x, lead.y))) * smoothstep(0.015, 0.05, abs(u)), open);
		}
	}
	// The old mainframe with its lamps, and the tree that came up through it.
	float s = (tree.z + 0.35 - o.z) / r.z;
	vec3 q = o + r * s;
	if (s > 0.0 && abs(q.x) < 1.5 && q.y < 2.15) {
		vec2 at = q.xy * vec2(12.0, 7.0);
		vec2 cell = floor(at);
		vec2 off = fract(at) - 0.5;
		float on = step(0.66, hash2(vec2(cell.y, 4.0))) * step(0.3, hash2(cell)) * (0.6 + 0.4 * sin(phase * (2.0 + hash2(cell + 5.0) * 6.0) + cell.x));
		c = vec3(0.022, 0.027, 0.025) + mix(vec3(0.45, 1.0, 0.60), vec3(1.0, 0.80, 0.45), step(0.7, hash2(vec2(cell.y, 9.0)))) * on * exp(-dot(off, off) * 11.0) * 0.55;
	}
	s = dot(tree.xz - o.xz, r.xz) / max(dot(r.xz, r.xz), 0.0001);
	if (s > 0.0 && s < end + 1.0) {
		q = o + r * s;
		float off = length(q.xz - tree.xz) * ((q.x - tree.x) < 0.0 ? -1.0 : 1.0);
		float body = 0.33 + 1.1 * exp(-q.y * 1.9);
		float bark = 1.0 - smoothstep(body - 0.10, body + 0.05, abs(off));
		c = mix(c, vec3(0.170, 0.110, 0.070) * (0.35 + 0.9 * noise2(vec2(off * 14.0, q.y * 2.0))) * (0.6 + 0.6 * act), bark * step(q.y, 3.4));
		float leaves = noise2(vec2(off * 3.0 + 7.0, q.y * 3.0));
		float crown = 1.0 - smoothstep(0.80, 1.05, length(vec2(off / 2.3, (q.y - 3.9) / 1.35)) + 0.5 * leaves - 0.2);
		float lit = noise2(vec2(off * 6.0, q.y * 6.0)) * smoothstep(0.05, 0.95, noise2(vec2(off * 17.0 + q.y * 9.0, q.y * 17.0 - off * 9.0)));
		c = mix(c, vec3(0.150, 0.250, 0.055) * (0.12 + 1.4 * lit) * (0.5 + act), crown);
	}
	// Lights last: water draws each of them out into a streak.
	for (int k = 0; k < 6; k++) {
		vec4 l = tubes[k];
		if (l.w <= 0.0) { continue; }
		s = clamp(dot(l.xy - o.xy, r.xy) / dot(r.xy, r.xy), 0.0, end);
		vec3 miss = o + r * s - l.xyz;
		miss.z = max(abs(miss.z) - l.w, 0.0);
		miss.y *= 0.45;
		float d = length(miss);
		c += PINK * mix(0.25, 1.0, act) * (exp(-d * d * 420.0) * 7.0 + exp(-d * 5.5) * 0.35) + vec3(1.0) * exp(-d * d * 1200.0) * act * 3.0;
	}
	for (int k = 0; k < 8; k++) {
		vec3 v = fruit[k].xyz - o;
		s = clamp(dot(v, r), 0.0, end + 2.0);
		vec3 miss = r * s - v;
		miss.y *= 0.4;
		float d2 = dot(miss, miss);
		c += mix(vec3(1.0, 0.58, 0.25), dye, fruit[k].w) * (exp(-d2 * 260.0) * 4.5 + exp(-d2 * 14.0) * 0.16) * (0.35 + 0.65 * act) * step(0.1, fruit[k].y);
	}
	return c;
}

void fragment() {
	float side = smoothstep(2.2, 1.1, abs(lp.x)) * smoothstep(ends.x, ends.x + 1.2, lp.z) * smoothstep(ends.y, ends.y - 1.2, lp.z);
	float stone = texture(stones, at_floor).r;
	float level = (fbm2(lp.xz * 0.9 + 2.0) * (0.72 + 0.28 * side) - 0.47) * 3.4;
	float depth = level - (stone - 0.48) * 0.95;
	float water = smoothstep(0.0, 0.10, depth) * side;
	float damp = smoothstep(-0.55, 0.05, level - (stone - 0.48) * 0.3) * side;
	float deep = smoothstep(0.05, 0.55, depth);
	// Drops from the leaves make rings, and the draught never lets the water rest.
	vec2 slope = rings(lp.xz * 1.2, TIME * 0.6 + phase * 0.5) * 0.045 * water;
	slope += (vec2(noise2(lp.xz * 7.0 + TIME * 0.35), noise2(lp.zx * 7.0 - TIME * 0.31)) - 0.5) * 0.028 * (0.4 + deep);
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 d = normalize(lp - eye);
	float mirror = clamp(0.10 + 1.9 * pow(1.0 - clamp(dot(-d, n), 0.0, 1.0), 3.0), 0.0, 1.0);
	// Where the film is thin the stones break the picture up.
	vec2 rough = texture(bumps, at_floor).rg * 2.0 - 1.0;
	vec3 wet = normalize(vec3(rough.x, 1.0, -rough.y));
	if (water > 0.003) {
		EMISSION = to_screen(mirrored(lp, reflect(d, n), TIME) * mirror * water * (0.55 + 0.45 * deep));
	}
	ALBEDO = to_screen(vec3(0.010, 0.014, 0.011));
	ROUGHNESS = mix(0.30, 0.06, water);
	SPECULAR = mix(0.55, 0.7, water);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(mix(wet, n, water), 0.0)).xyz);
	ALPHA = max(damp * 0.44, water * mix(0.62, 0.90, deep));
}
"""

const LEAF := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying flat vec3 d;
varying flat vec3 ink;
void vertex() {
	// Two dice, and how close the leaf is under a grow light.
	d = INSTANCE_CUSTOM.xyz;
	ink = COLOR.rgb;
	vec3 at = MODEL_MATRIX[3].xyz;
	// Gusts run through the room; each leaf also trembles by itself. The stalk stays where it is.
	float gust = sin(dot(at, vec3(0.7, 0.3, 0.9)) - phase * 1.3) * 0.5 + 0.5;
	float bend = VERTEX.y * VERTEX.y * (0.05 + 0.22 * act * gust);
	float shake = sin(TIME * (2.0 + d.x * 3.0) + d.y * 40.0) * 0.05 + sin(phase * 7.0 + d.x * 30.0) * 0.10 * act * gust;
	VERTEX.z += (shake + bend * sin(phase * 2.1 + d.y * 6.0)) * VERTEX.y;
	VERTEX.x += shake * 0.6 * VERTEX.y;
}
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float rib = smoothstep(0.07, 0.02, x);
	float veins = smoothstep(0.16, 0.02, abs(fract(UV.y * 7.0 - x * 1.1) - 0.5)) * 0.35;
	vec3 c = ink * (0.72 + 0.5 * d.y) * (1.0 - 0.35 * x * x);
	c = mix(c, ink * 1.7 + vec3(0.03, 0.04, 0.0), clamp(rib + veins * 0.5, 0.0, 1.0) * 0.6);
	// Brown edge on some of them
	c = mix(c, vec3(0.16, 0.085, 0.03), step(0.82, d.x) * smoothstep(0.55, 0.95, x + UV.y * 0.25));
	ALBEDO = to_screen(FRONT_FACING ? c : c * 0.8);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.42;
	SPECULAR = 0.4;
	BACKLIGHT = ink * 0.85;
	EMISSION = to_screen(c * vec3(1.0, 0.62, 0.9) * d.z * mix(0.08, 0.9, act));
}
"""

const BULB := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying flat vec2 d;
varying flat vec3 ink;
varying float h;
float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void vertex() { d = INSTANCE_CUSTOM.xy; ink = COLOR.rgb; h = VERTEX.y; }
void fragment() {
	// More of them ripen when there is more to do. Each breathes at its own pace.
	float ripe = smoothstep(d.y - 0.10, d.y + 0.02, act * 0.95 + 0.12);
	float breath = 0.72 + 0.28 * sin(phase * (1.1 + d.x) + d.x * 40.0);
	float cap = smoothstep(-0.27, -0.25, h);
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 light = mix(ink, vec3(1.0), 0.35 * pow(face, 3.0)) * mix(0.05, 5.5, ripe * breath) * (0.45 + 0.9 * pow(face, 1.5));
	ALBEDO = to_screen(mix(ink * 0.15, vec3(0.32, 0.24, 0.12) * (0.6 + 0.4 * step(0.5, fract(h * 26.0))), cap));
	EMISSION = to_screen(light * (1.0 - cap));
	METALLIC = cap * 0.5;
	ROUGHNESS = mix(0.08, 0.4, cap);
}
"""

const CAP := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying flat float seed;
varying flat vec3 ink;
varying float h;
varying float r;
void vertex() { seed = INSTANCE_CUSTOM.x; ink = COLOR.rgb; h = VERTEX.y; r = length(VERTEX.xz); }
void fragment() {
	float cap = smoothstep(0.55, 0.62, h);
	float breath = 0.75 + 0.25 * sin(TIME * (0.6 + seed) + seed * 30.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = to_screen(mix(vec3(0.35, 0.40, 0.36), ink * 0.35, cap));
	EMISSION = to_screen(ink * breath * mix(0.35 * smoothstep(0.1, 0.6, h), 0.35 + 1.5 * rim + 0.8 * smoothstep(0.30, 0.5, r), cap));
	ROUGHNESS = 0.35;
}
"""

const TUBE := """
shader_type spatial;
render_mode unshaded;
#include "res://core/plain.gdshaderinc"
uniform vec3 tint : source_color;
uniform float act = 0.5;
uniform float phase = 0.0;
void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = to_screen(mix(to_light(tint), vec3(1.0, 0.75, 0.95), pow(face, 2.0) * 0.6) * mix(0.8, 5.0, act) * (0.96 + 0.04 * sin(TIME * 60.0)));
}
"""

const FLESH := """
shader_type spatial;
render_mode cull_disabled;
#include "res://core/plain.gdshaderinc"
uniform vec3 tint : source_color;
uniform vec3 spots : source_color;
uniform float act = 0.5;
uniform float phase = 0.0;
varying vec3 lp;
""" + KitTech.NOISE + """
void vertex() { lp = VERTEX; }
void fragment() {
	float n = fbm3(lp * 14.0);
	float s = smoothstep(0.58, 0.70, noise3(lp * 34.0));
	vec3 c = to_light(tint) * (0.7 + 0.7 * n);
	ALBEDO = to_screen(mix(c, to_light(spots), s * 0.7));
	ROUGHNESS = 0.28;
	SPECULAR = 0.6;
	BACKLIGHT = to_light(tint) * 0.5;
}
"""
