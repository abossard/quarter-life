extends RoomTheme
## Under a painted sky a brass orrery keeps the hours. It has one planet for every window of the session,
## and its sun is the lamp of the room, so the shadows of the planets go round the walls.

const WORLDS := [
	[0.075, "#B9A48C", "#7C6A58", "#DAD2C4", 0.0], [0.12, "#D9B36A", "#B9863E", "#F2E2B8", 1.0], [0.13, "#2E5E9E", "#4F8A4A", "#F1F4F6", 0.0],
	[0.10, "#B5522E", "#7E331C", "#E8D8C8", 0.0], [0.23, "#C9A27A", "#8E5A3C", "#F0DFC4", 1.0], [0.19, "#D8C28A", "#A88C54", "#F3E8C6", 1.0],
	[0.15, "#7FC4C9", "#4F9AA8", "#D6F0F0", 1.0], [0.15, "#3E5FC4", "#28408E", "#A8BEF4", 1.0]]

var _arms: Array = []       ## [node, turns per second]
var _rings: Array[Node3D] = []
var _gears: Array = []
var _sun: OmniLight3D
var _sun_mat: ShaderMaterial
var _sky: ShaderMaterial
var _inlay: ShaderMaterial
var _links: StandardMaterial3D
var _scope := Node3D.new()
var _centre := Vector3.ZERO
var _level := 0.3
var _t := 0.0

func shell() -> Dictionary:
	_sky = RoomKit.shader("star_vault")
	return {
		"wall": Mats.get_mat("concrete_wall_006", 3.2, Color("#4A68D8")),
		"floor": Mats.get_mat("large_grey_tiles", 2.2, Color("#4A5266"), 0.42),
		"ceiling": _sky, "trim": Mats.get_mat("concrete_wall_006", 1.6, Color("#8E94A6")), "rib": RoomKit.old_brass(),
		"ceiling_kind": "dome", "height": 5.6, "windows": 2, "sill": 1.5, "window_energy": 0.8, "window_tint": Color("#C9D8FF"), "shaft": 0.12,
		"layout": "nave", "caption": "NOW SHOWING: THE NIGHT", "rule": "Planets have right of way.",
	}

func mood() -> Dictionary:
	return {"ambient": Color("#2A3F78"), "ambient_energy": 1.25, "fog": Color("#6D82B8"), "fog_density": 0.014, "fog_emission": Color("#070B18"), "exposure": 1.05}

func dress(focal: AABB, strips: Array[AABB]) -> void:
	_centre = Vector3(0, 0, focal.position.z + 2.45)
	var b := MeshBatch.new()
	_orrery(b)
	await Breath.take()
	_constellations()
	await Breath.take()
	_floor()
	await Breath.take()
	_telescope(b, focal)
	await Breath.take()
	_walls(b, strips)
	await Breath.take()
	_front(b)
	await Breath.take()
	_moonlight()
	await Breath.take()
	_lanterns(b)
	await Breath.take()
	_moons(b)
	await Breath.take()
	b.commit(self, "Joinery")
	await Breath.take()
	RoomKit.dust(self, AABB(Vector3(-4, 0.4, room.size.z * -0.92), Vector3(8, 4.2, room.size.z * 0.85)), 120, Color(0.75, 0.85, 1.0, 0.5))
	set_activity(_level)

func set_activity(level: float) -> void:
	_level = level
	_sky.set_shader_parameter("activity", level)
	_sun_mat.set_shader_parameter("heat", 0.6 + 0.8 * level)
	_sun.light_energy = 4.5 + 4.0 * level
	_links.emission_energy_multiplier = Mats.energy(0.5 + 1.8 * level)
	_inlay.set_shader_parameter("glow", maxf(0.0, level - 0.4) * 1.2)

func idle_spots() -> Array:
	return [
		{"transform": Transform3D(Basis(Vector3.UP, 0.5), _centre + Vector3(1.6, 0, 2.6)), "anim": "look"},
		{"transform": Transform3D(Basis(Vector3.UP, 0.75), _scope.position + Vector3(0.85, 0, 0.75)), "anim": "look"},
	]

func _process(delta: float) -> void:
	_t += delta
	var speed := delta * (0.5 + 2.2 * _level)
	for a: Array in _arms:
		(a[0] as Node3D).rotate_y(TAU * (a[1] as float) * speed)
	for g: Array in _gears:
		(g[0] as Node3D).rotate_object_local(Vector3.BACK, TAU * (g[1] as float) * speed)
	for i in _rings.size():
		_rings[i].rotate_object_local(Vector3.UP, speed * (0.07 if i == 0 else -0.05))
	_sky.set_shader_parameter("turn", _t * 0.012)

# --- the orrery --------------------------------------------------------------

func _orrery(b: MeshBatch) -> void:
	var brass := RoomKit.brass()
	var old := RoomKit.old_brass()
	var dark := Mats.get_mat("concrete_wall_006", 1.4, Color("#3C4458"))
	var o := _centre
	# A stepped drum with a brass rail in front of it.
	b.lathe_at(dark, o, PackedVector2Array([Vector2(2.1, 0), Vector2(2.1, 0.12), Vector2(1.72, 0.12), Vector2(1.72, 0.26), Vector2(0, 0.26)]), 48)
	b.ring(old, o + Vector3(0, 0.12, 0), 2.1, 0.018, Vector3.UP, 72, 6)
	b.ring(old, o + Vector3(0, 0.26, 0), 1.72, 0.018, Vector3.UP, 64, 6)
	RoomKit.collider(self, o + Vector3(0, 0.6, 0), Vector3(3.6, 1.2, 3.6))
	b.lathe_at(old, o + Vector3(0, 0.26, 0), PackedVector2Array([Vector2(0.62, 0), Vector2(0.6, 0.08), Vector2(0.4, 0.14), Vector2(0.34, 0.24), Vector2(0.3, 0.5), Vector2(0.38, 0.6), Vector2(0.4, 0.66), Vector2(0.2, 0.74), Vector2(0.1, 0.84), Vector2(0.085, 1.5), Vector2(0.16, 1.6), Vector2(0.17, 1.68), Vector2(0.06, 1.74), Vector2(0.05, 2.0), Vector2(0, 2.0)]), 32)
	# The wheels that drive it lie on the drum.
	for g: Array in [[Vector3(0, 0.36, 0), 0.98, 60, 0.02, brass], [Vector3(1.2, 0.36, 0.28), 0.24, 15, -0.08, RoomKit.copper()], [Vector3(-0.95, 0.36, 0.76), 0.24, 15, -0.08, old], [Vector3(0.36, 0.36, -1.16), 0.24, 15, -0.08, old]]:
		var node := Node3D.new()
		add_child(node)
		node.position = o + (g[0] as Vector3)
		node.rotation.x = -PI / 2
		var gb := MeshBatch.new()
		RoomKit.gear(gb, g[4], Vector3.ZERO, g[1], g[2], 0.05, 6)
		gb.commit(node, "Gear")
		_gears.append([node, g[3]])
	# Sun.
	var height := 2.5
	_sun_mat = RoomKit.shader("sun")
	var sun := MeshBatch.new()
	sun.sphere(_sun_mat, o + Vector3(0, height, 0), 0.3, 32)
	sun.commit(self, "Sun", false)
	RoomKit.halo(self, o + Vector3(0, height, 0), Vector2(2.1, 2.1), Color("#FFB04A") * 0.55)
	b.ring(brass, o + Vector3(0, height, 0), 0.36, 0.012, Vector3(0.3, 1, 0.1), 40, 6)
	b.ring(brass, o + Vector3(0, height, 0), 0.38, 0.012, Vector3(1, 0.1, 0.4), 40, 6)
	_sun = RoomKit.omni(self, o + Vector3(0, height, 0), Color("#FFC98A"), 6.0, 15.0, true)
	_sun.omni_attenuation = 1.0
	_sun.light_volumetric_fog_energy = 0.8
	# One arm for each window; at least five, or it is not a solar system.
	var windows: Array = room.session.get("windows", [])
	var count := clampi(windows.size(), 5, WORLDS.size())
	for i in count:
		_planet(i, 0.62 + 1.55 * float(i) / (count - 1), height, i == count - 1)
	# Two great hoops of the armillary, with degree marks.
	for i in 2:
		var hoop := Node3D.new()
		add_child(hoop)
		hoop.position = o + Vector3(0, height, 0)
		hoop.rotation = Vector3(0.42, 0.3, 0.2) if i == 0 else Vector3(-0.3, 0.9, 1.15)
		var hb := MeshBatch.new()
		var r := 2.02 if i == 0 else 1.86
		hb.lathe(brass if i == 0 else old, PackedVector2Array([Vector2(r, -0.05), Vector2(r + 0.025, -0.05), Vector2(r + 0.025, 0.05), Vector2(r, 0.05), Vector2(r, -0.05)]), 96)
		for k in 36:
			var turn := Basis(Vector3.UP, TAU * k / 36.0)
			hb.box(RoomKit.iron(), turn * Vector3(0, 0, r + 0.028), Vector3(0.008, 0.09 if k % 3 == 0 else 0.045, 0.004), 0.0, turn)
		hb.commit(hoop, "Hoop")
		_rings.append(hoop)
	for s: float in [-1.0, 1.0]:
		b.sweep(old, _bow(o + Vector3(s * 1.55, 0.26, -0.4), o + Vector3(s * 2.25, 1.4, -0.5), o + Vector3(s * 1.98, height + 0.1, -0.2)), PackedVector2Array([Vector2(-0.03, -0.04), Vector2(0.03, -0.04), Vector2(0.03, 0.04), Vector2(-0.03, 0.04)]), Vector3.BACK)
	# Rail in front, so that nobody walks into Saturn.
	var posts := PackedVector3Array()
	for i in 13:
		var a := lerpf(-1.15, 1.15, i / 12.0)
		posts.append(o + Vector3(sin(a) * 2.42, 0, cos(a) * 2.42))
	for i in posts.size():
		if i % 3 == 0:
			b.lathe_at(old, posts[i], PackedVector2Array([Vector2(0.09, 0), Vector2(0.08, 0.03), Vector2(0.022, 0.08), Vector2(0.022, 0.82), Vector2(0.045, 0.88), Vector2(0.03, 0.94), Vector2(0, 0.95)]), 12)
	var rope := PackedVector3Array()
	for i in 41:
		var a := lerpf(-1.15, 1.15, i / 40.0)
		rope.append(o + Vector3(sin(a) * 2.42, 0.85 - 0.17 * sin(PI * fposmod(i / 10.0, 1.0)), cos(a) * 2.42))
	var velvet := StandardMaterial3D.new()
	velvet.roughness = 0.85
	dye(func(c: Color) -> void: velvet.albedo_color = RoomSigns.dye(c))
	b.tube(velvet, rope, 0.026, 8)
	RoomKit.collider(self, o + Vector3(0, 0.5, 2.35), Vector3(2.8, 1.0, 0.15))
	var plate := RoomKit.sign(self, o + Vector3(0, 0.62, 2.46), Vector2(0.66, 0.24), Color("#4A3513"), [["ORRERY No. 4", 0.055, Color("#F0D79A"), RoomKit.CINZEL], ["ONE WORLD PER WINDOW", 0.034, Color("#D9BE84")], ["%d IN ORBIT TONIGHT" % windows.size(), 0.034, Color("#D9BE84")]])
	plate.rotation.x = -0.5

func _bow(a: Vector3, control: Vector3, c: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 13:
		var t := i / 12.0
		out.append(a.lerp(control, t).lerp(control.lerp(c, t), t))
	return out

func _planet(i: int, orbit: float, height: float, last: bool) -> void:
	var world: Array = WORLDS[i]
	var arm := Node3D.new()
	arm.name = "Arm%d" % i
	add_child(arm)
	var low := 1.94 - 0.055 * i
	arm.position = _centre
	arm.rotation.y = i * 2.4 + 0.5
	_arms.append([arm, 0.085 / pow(orbit, 1.5)])
	var b := MeshBatch.new()
	var brass := RoomKit.brass()
	var r: float = world[0]
	b.beam(brass, Vector3(0, low, 0), Vector3(0, low, orbit), 0.02, 0.028, 0.004)
	b.beam(brass, Vector3(0, low, 0), Vector3(0, low, -orbit * 0.28), 0.02, 0.028, 0.004)
	b.sphere(RoomKit.old_brass(), Vector3(0, low, -orbit * 0.28), 0.045, 10)
	b.cylinder(brass, Vector3(0, low, 0), 0.075, 0.04, 16, 0.008)
	b.beam(brass, Vector3(0, low, orbit), Vector3(0, height - r, orbit), 0.014, 0.014)
	b.lathe_at(brass, Vector3(0, height - r - 0.03, orbit), PackedVector2Array([Vector2(0.008, 0), Vector2(0.03, 0.02), Vector2(0.035, 0.04), Vector2(0, 0.04)]), 12)
	b.commit(arm, "Rod")
	if last:
		# The outermost world was donated by the debugging team.
		RoomKit.put(arm, "rubber_duck_toy", Vector3(0, height - 0.12, orbit), 90.0, "", 1.0)
		return
	var mat := RoomKit.shader("planet", {"a": Color(world[1]), "b": Color(world[2]), "c": Color(world[3]), "bands": world[4]})
	var p := MeshBatch.new()
	p.sphere(mat, Vector3.ZERO, r, 24)
	var ball := p.commit(arm, "World")
	ball.position = Vector3(0, height, orbit)
	if i == 5:
		var hb := MeshBatch.new()
		hb.lathe(RoomKit.metal(Color("#D9BE8A"), 0.4, 0.6), PackedVector2Array([Vector2(r * 1.35, 0), Vector2(r * 2.0, 0), Vector2(r * 2.0, 0.006), Vector2(r * 1.35, 0.006), Vector2(r * 1.35, 0)]), 40)
		hb.commit(ball, "Saturn").rotation = Vector3(0.45, 0, 0.2)
	if i == 2 or i == 4:
		var moon := MeshBatch.new()
		moon.sphere(Mats.plain(Color("#C9C4BA"), 0.6), Vector3(r * 2.0, r * 0.5, 0), r * 0.24, 12)
		moon.beam(brass, Vector3(0, -r * 0.98, 0), Vector3(r * 2.0, -r * 0.7, 0), 0.007, 0.007)
		moon.beam(brass, Vector3(r * 2.0, -r * 0.7, 0), Vector3(r * 2.0, r * 0.4, 0), 0.007, 0.007)
		moon.commit(ball, "Moon")

# --- the sky -----------------------------------------------------------------

## Gilded figures on the vault: the house's own constellations. [x, z] run from -1 to 1 over the room.
const FIGURES := [
	[[-0.62, -0.55], [-0.45, -0.62], [-0.3, -0.5], [-0.32, -0.32], [-0.5, -0.28], [-0.62, -0.38], [-0.62, -0.55], [-0.5, -0.28], [-0.42, -0.12]],
	[[0.3, -0.62], [0.42, -0.5], [0.55, -0.58], [0.68, -0.44], [0.55, -0.3], [0.42, -0.5]],
	[[-0.18, 0.02], [0.02, -0.08], [0.2, 0.03], [0.14, 0.18], [-0.06, 0.2], [-0.18, 0.02]],
	[[0.45, 0.02], [0.62, 0.12], [0.5, 0.24], [0.66, 0.36], [0.5, 0.24], [0.36, 0.3]],
	[[-0.66, 0.2], [-0.5, 0.12], [-0.38, 0.24], [-0.46, 0.4], [-0.62, 0.42], [-0.66, 0.2]],
	[[-0.12, 0.5], [0.04, 0.42], [0.2, 0.52], [0.34, 0.62], [0.24, 0.74], [0.04, 0.42], [-0.04, 0.68]],
]

func _constellations() -> void:
	_links = StandardMaterial3D.new()
	_links.albedo_color = Color("#8A6A30")
	_links.metallic = 0.7
	_links.roughness = 0.4
	_links.emission_enabled = true
	_links.emission = Color("#E8B45C")
	var x := room.layout.inner_x
	var hz := (room.size.z - RoomLayout.WALL * 2.0) * 0.5
	var zc := -room.size.z * 0.5
	_sky.set_shader_parameter("centre", to_global(Vector3(0, 0.6, zc)))
	var b := MeshBatch.new()
	for figure: Array in FIGURES:
		var last := Vector3.INF
		for p: Array in figure:
			var at := Vector3(p[0] * x * 0.92, 0, zc + p[1] * hz * 0.88)
			at.y = room.shell.vault_height(at.x, at.z) - 0.05
			if last != Vector3.INF:
				# Follow the vault, or the line would cut through it.
				var path := PackedVector3Array()
				for i in 7:
					var q := last.lerp(at, i / 6.0)
					q.y = room.shell.vault_height(q.x, q.z) - 0.045
					path.append(q)
				b.tube(_links, path, 0.007, 5)
			b.sphere(_links, at, 0.04, 8)
			last = at
	b.commit(self, "Figures", false)

func _floor() -> void:
	_inlay = RoomKit.shader("star_floor")
	var free := room.layout.inner_x - RoomLayout.PILASTER - RoomLayout.STRIP - RoomLayout.DESK - 1.05
	var d := minf(free * 2.0, 5.2)
	var mi := MeshInstance3D.new()
	mi.name = "Inlay"
	var q := PlaneMesh.new()
	q.size = Vector2(d, d)
	mi.mesh = q
	mi.material_override = _inlay
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = Vector3(0, 0.005, minf(-d * 0.5 - 1.0, room.layout.aabb_focal().end.z * 0.5))

## Pierced brass stars on long chains, two for each side.
func _lanterns(b: MeshBatch) -> void:
	var old := RoomKit.old_brass()
	var pane := Mats.glow(Color("#FFCF8A"), 2.6)
	var x := room.layout.inner_x - 1.95
	var last := room.layout.aabb_focal().end.z
	for s: float in [-1.0, 1.0]:
		for k: float in [0.26, 0.74]:
			var at := Vector3(s * x, 2.95, last * k - 0.3)
			# Eight spikes on a glowing ball.
			b.sphere(pane, at, 0.115, 14)
			for i in 14:
				var dir := (Vector3(sin(i * 2.4) * sqrt(1.0 - pow(1.0 - (i + 0.5) / 7.0, 2.0)), 1.0 - (i + 0.5) / 7.0, cos(i * 2.4) * sqrt(1.0 - pow(1.0 - (i + 0.5) / 7.0, 2.0)))).normalized()
				b.lathe_at(old, at + dir * 0.095, PackedVector2Array([Vector2(0.045, 0), Vector2(0, 0.15)]), 4, Basis(Quaternion(Vector3.UP, dir)))
			RoomKit.chain(b, old, at + Vector3(0, 0.22, 0), Vector3(at.x, room.shell.vault_height(at.x, at.z), at.z), 0.07)
			RoomKit.halo(self, at, Vector2(1.1, 1.1), Color("#FFB860") * 0.22)
			var l := RoomKit.omni(self, at - Vector3(0, 0.25, 0), Color("#FFC78C"), 2.6, 5.5)
			l.light_volumetric_fog_energy = 0.4
	# A quiet lamp in the vault for the front of the orrery, which is dark against its own sun.
	var key := RoomKit.spot(self, Vector3(0.8, 4.4, _centre.z + 5.2), _centre + Vector3(0, 1.6, 0), Color("#C4D2FF"), 9.0, 9.5, 34.0)
	key.light_volumetric_fog_energy = 0.1

## A brass rail along the walls, and on every pilaster a moon: new by the door, full at the back.
func _moons(b: MeshBatch) -> void:
	var brass := RoomKit.old_brass()
	var lit := Mats.glow(Color("#F3E6C4"), 0.9)
	var night := Mats.plain(Color("#0E1530"), 0.6)
	var edges := room.shell.bay_edges
	var face := room.layout.inner_x - RoomLayout.PILASTER * 0.8
	for s: float in [-1.0, 1.0]:
		for i in edges.size() - 1:
			b.beam(brass, Vector3(s * (face + 0.1), 1.24, edges[i] - 0.2), Vector3(s * (face + 0.1), 1.24, edges[i + 1] + 0.2), 0.05, 0.035, 0.006)
		for i in range(1, edges.size() - 1):
			b.xf = Transform3D(Basis(Vector3.UP, -s * PI / 2), Vector3(s * (face - 0.005), 2.55, edges[i]))
			b.cylinder(night, Vector3.ZERO, 0.15, 0.02, 32, 0.0, Basis(Vector3.RIGHT, PI / 2))
			b.ring(brass, Vector3(0, 0, 0.012), 0.155, 0.011, Vector3.BACK, 36, 6)
			var edge := cos(PI * float(i) / (edges.size() - 2))
			var lune := PackedVector2Array()
			for k in 17:
				lune.append(Vector2.from_angle(PI * (0.5 - k / 16.0)) * 0.142)
			for k in range(15, 0, -1):
				lune.append(Vector2.from_angle(PI * (0.5 - k / 16.0)) * Vector2(0.142 * edge, 0.142))
			b.extrude(lit, lune, 0.014)
			b.home()

func _moonlight() -> void:
	var first := true
	for w in room.shell.windows:
		if w["moon"]:
			var p: Vector3 = w["pos"]
			var l := RoomKit.spot(self, p + Vector3(0.45, 0.3, 0), p + Vector3(5.6, -p.y - 0.6, -0.7), Color("#9DBBFF"), 26.0 if first else 9.0, 13.0, 26.0, first)
			if first:
				l.light_projector = RoomKit.window_gobo()
			l.light_volumetric_fog_energy = 0.5
			first = false

# --- instruments -------------------------------------------------------------

## Two and a half metres of refractor on a tripod, aimed at the best window.
func _telescope(b: MeshBatch, focal: AABB) -> void:
	var ix := room.layout.inner_x
	_scope.name = "Telescope"
	add_child(_scope)
	_scope.position = Vector3(ix - 1.45, 0, focal.end.z - 0.7)
	var wood := RoomKit.oak(Color("#7A5236"))
	var brass := RoomKit.brass()
	var old := RoomKit.old_brass()
	var pivot := Vector3(0, 1.42, 0)
	var tb := MeshBatch.new()
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var foot := Vector3(cos(a) * 0.62, 0.02, sin(a) * 0.62)
		tb.beam(wood, foot, Vector3(cos(a) * 0.08, 1.28, sin(a) * 0.08), 0.05, 0.07, 0.01)
		tb.beam(old, foot.lerp(Vector3(cos(a) * 0.08, 1.28, sin(a) * 0.08), 0.42), Vector3(0, 0.56, 0), 0.016, 0.016)
		tb.sphere(old, foot + Vector3(0, 0.02, 0), 0.04, 8)
	tb.lathe_at(old, Vector3(0, 1.22, 0), PackedVector2Array([Vector2(0.1, 0), Vector2(0.12, 0.06), Vector2(0.06, 0.12), Vector2(0.06, 0.18), Vector2(0, 0.2)]), 18)
	# Eyepiece low and towards the room, glass high and towards the sky.
	var aim := Vector3(0.62, 0.62, -0.42).normalized()
	var turn := Basis(Quaternion(Vector3.UP, aim))
	tb.lathe_at(brass, pivot, PackedVector2Array([Vector2(0.0, -1.05), Vector2(0.03, -1.05), Vector2(0.035, -0.98), Vector2(0.026, -0.96), Vector2(0.026, -0.84), Vector2(0.05, -0.82), Vector2(0.05, -0.62), Vector2(0.075, -0.6), Vector2(0.08, -0.56), Vector2(0.08, 0.3), Vector2(0.09, 0.32), Vector2(0.09, 0.38), Vector2(0.1, 0.4), Vector2(0.115, 1.18), Vector2(0.13, 1.2), Vector2(0.13, 1.36), Vector2(0.118, 1.36), Vector2(0.115, 1.26)]), 28, turn)
	tb.lathe_at(RoomKit.glass(Color(0.4, 0.55, 0.9, 0.5)), pivot, PackedVector2Array([Vector2(0.115, 1.27), Vector2(0.06, 1.3), Vector2(0, 1.31)]), 24, turn)
	tb.lathe_at(old, pivot + turn * Vector3(0.12, 0, 0), PackedVector2Array([Vector2(0, -0.5), Vector2(0.016, -0.5), Vector2(0.016, 0.1), Vector2(0.026, 0.12), Vector2(0.026, 0.2), Vector2(0, 0.2)]), 12, turn)
	tb.commit(_scope, "Refractor")
	RoomKit.collider(self, _scope.position + Vector3(0, 0.7, 0), Vector3(0.9, 1.4, 0.9))
	RoomKit.put(self, "wooden_ladder", Vector3(ix - 0.75, 0, focal.position.z + 0.9), -70.0, "box")
	RoomKit.put(self, "standing_chalkboard_01", Vector3(-ix + 1.15, 0, focal.end.z - 0.9), 62.0, "box", 1.05)
	var board := RoomSigns.stencil(self, "", Vector3.ZERO, 0.075, Color("#E4E2D6"), RoomKit.VT323, 0.75)
	board.text = "T^2 ~ a^3\nT(mail) ~ ?\n\nunread decays\nin 2 half-lives\n(see: the duck)"
	board.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(62.0)) * Basis(Vector3.RIGHT, -0.26), Vector3(-ix + 1.15, 0.98, focal.end.z - 0.9) + Basis(Vector3.UP, deg_to_rad(62.0)) * Vector3(0, 0, 0.215))
	RoomKit.put(self, "drawer_cabinet", Vector3(-ix + 0.4, 0, focal.position.z + 1.2), 90.0, "box")
	RoomKit.put(self, "vintage_spacecraft_instrument", Vector3(-ix + 0.4, 1.03, focal.position.z + 1.25), 90.0)
	RoomKit.put(self, "vintage_microscope", Vector3(-ix + 0.42, 1.03, focal.position.z + 0.85), 110.0)
	var lamp := RoomKit.omni(self, Vector3(-ix + 1.0, 2.1, focal.end.z - 1.7), Color("#FFC07A"), 2.2, 4.5)
	lamp.light_volumetric_fog_energy = 0.5
	_sconce(b, Vector3(-ix, 2.1, focal.end.z - 1.7), -1.0)

## A brass wall lamp with a blue glass, as on ships.
func _sconce(b: MeshBatch, at: Vector3, s: float) -> void:
	var old := RoomKit.old_brass()
	var tip := at + Vector3(-s * 0.24, 0.06, 0)
	b.cylinder(old, at + Vector3(-s * 0.015, 0, 0), 0.075, 0.03, 18, 0.008, Basis(Vector3.BACK, PI / 2))
	b.tube(old, PackedVector3Array([at, at + Vector3(-s * 0.12, -0.05, 0), at + Vector3(-s * 0.22, -0.04, 0), tip]), 0.012, 8)
	b.lathe_at(old, tip, PackedVector2Array([Vector2(0.05, 0), Vector2(0.06, 0.02), Vector2(0.02, 0.035), Vector2(0, 0.035)]), 14)
	b.sphere(Mats.glow(Color("#FFD9A0"), 4.0), tip + Vector3(0, 0.09, 0), 0.045, 12, 1.25)

func _walls(b: MeshBatch, strips: Array[AABB]) -> void:
	var sets: Array[Callable] = [_charts, _globes, _instruments, _clocks]
	var k := Palette.hash_of(str(room.session.get("name", ""))) % sets.size()
	for s in 2:
		var side := -1.0 if s == 0 else 1.0
		for i in room.shell.bay_edges.size() - 1:
			var z := (room.shell.bay_edges[i] + room.shell.bay_edges[i + 1]) * 0.5
			if z - 1.0 < strips[s].position.z or z > -1.2:
				continue
			sets[k % sets.size()].call(b, side, Vector3(side * room.layout.inner_x, 0, z))
			k += 1

## Against a wall: `at` is on the wall at the floor, `s` is -1 on the left and 1 on the right.
func _charts(b: MeshBatch, s: float, at: Vector3) -> void:
	# Rolled charts in a rack, and a long low chest for the flat ones.
	var wood := RoomKit.oak(Color("#6A4630"))
	b.box(wood, at + Vector3(-s * 0.42, 0.42, 0), Vector3(0.7, 0.84, 1.9), 0.02)
	for i in 5:
		b.box(RoomKit.oak(Color("#80573A")), at + Vector3(-s * 0.775, 0.14 + i * 0.145, 0), Vector3(0.02, 0.125, 1.8), 0.006)
		for z: float in [-0.5, 0.5]:
			b.box(RoomKit.brass(), at + Vector3(-s * 0.795, 0.14 + i * 0.145, z), Vector3(0.02, 0.02, 0.14), 0.005)
	RoomKit.collider(self, at + Vector3(-s * 0.42, 0.42, 0), Vector3(0.72, 0.84, 1.9))
	var paper := Mats.plain(Color("#D8CBA6"), 0.9)
	for i in 6:
		b.cylinder(paper, at + Vector3(-s * (0.2 + 0.09 * (i % 3)), 0.885 + 0.08 * int(i / 3.0), 0.35 + 0.04 * i), 0.042, 0.95 + 0.06 * i, 10, 0.004, Basis(Vector3.RIGHT, PI / 2) * Basis(Vector3.BACK, 0.03 * (i - 2)))
	RoomKit.put(self, "wooden_lantern_01", at + Vector3(-s * 0.4, 0.84, -0.65), 20.0)

func _globes(b: MeshBatch, s: float, at: Vector3) -> void:
	var brass := RoomKit.old_brass()
	RoomKit.put(self, "classicconsole_01", at + Vector3(-s * 0.36, 0, 0), 90.0 * -s, "box")
	for z: float in [-0.42, 0.4]:
		var c := at + Vector3(-s * 0.36, 1.27, z)
		var mat := RoomKit.shader("planet", {"a": Color("#23335E"), "b": Color("#2F4478"), "c": Color("#D9B56A"), "bands": 0.0} if z < 0.0 else {"a": Color("#9C8A62"), "b": Color("#6E7F5A"), "c": Color("#E8DEC0"), "bands": 0.0})
		b.sphere(mat, c, 0.2, 24)
		b.ring(brass, c, 0.23, 0.01, Vector3(0.35, 0, 1), 40, 6)
		b.lathe_at(brass, c + Vector3(0, -0.32, 0), PackedVector2Array([Vector2(0.12, 0), Vector2(0.11, 0.02), Vector2(0.03, 0.05), Vector2(0.02, 0.1), Vector2(0, 0.1)]), 18)

func _instruments(_b: MeshBatch, s: float, at: Vector3) -> void:
	var face := 90.0 * -s
	RoomKit.put(self, "worn_metal_rack", at + Vector3(-s * 0.35, 0, -0.2), face, "box")
	RoomKit.put(self, "vintage_radio_transceiver", at + Vector3(-s * 0.35, 1.04, -0.2), face, "", 0.85)
	RoomKit.put(self, "vintage_spacecraft_instrument", at + Vector3(-s * 0.35, 1.46, -0.35), face)
	RoomKit.put(self, "vintage_spacecraft_instrument", at + Vector3(-s * 0.35, 1.46, 0.08), face + 5.0)
	RoomKit.put(self, "filmstrip_projector_8mm", at + Vector3(-s * 0.35, 0.6, -0.1), face)
	RoomKit.put(self, "wooden_military_crate", at + Vector3(-s * 0.4, 0, 0.85), 90.0, "box", 0.8)

func _clocks(b: MeshBatch, s: float, at: Vector3) -> void:
	RoomKit.put(self, "vintage_grandfather_clock_01", at + Vector3(-s * 0.24, 0, -0.5), 90.0 * -s, "box")
	RoomKit.put(self, "gothiccommode_01", at + Vector3(-s * 0.32, 0, 0.55), 90.0 * -s, "box", 0.8)
	RoomKit.put(self, "vintage_binocular", at + Vector3(-s * 0.34, 0.97, 0.7), 40.0)
	RoomKit.put(self, "book_encyclopedia_set_01", at + Vector3(-s * 0.3, 0.97, 0.45), 90.0 * -s, "", 0.8)

## Three clocks by the door: they agree about nothing.
func _front(_b: MeshBatch) -> void:
	var z := -RoomLayout.WALL - 0.01
	var x := (room.layout.inner_x + 2.1) * 0.5
	for i in 3:
		var at := Vector3(x + (i - 1) * 0.62, 2.35, z)
		var clock := RoomKit.put(self, "wall_clock", at - Vector3(0, 0.24, 0), 180.0, "", 1.5)
		clock.name = "Clock%d" % i
		RoomKit.sign(self, at + Vector3(0, -0.38, 0), Vector2(0.44, 0.1), Color("#4A3513"), [[["KEEP", "UTC", "DAEMON"][i], 0.055, Color("#F0D79A")]]).rotation.y = PI
	RoomKit.put(self, "industrial_storage_cart", Vector3(x, 0, -0.95), 0.0, "box", 0.8)
	RoomKit.put(self, "brass_candleholders", Vector3(x - 0.05, 1.1, -0.95), 0.0, "", 0.6)
