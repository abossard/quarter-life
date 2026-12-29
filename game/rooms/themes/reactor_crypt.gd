extends RoomTheme
## A reactor in a crypt. A small sun hangs in a gothic cage over a very deep pool; the room's activity feeds it.
## Cyan from the core, sodium orange from the lamps, black stone between.

const Kit := preload("res://rooms/kit_tech.gd")
const CYAN := Color("#46D8FF")
const DEEP := Color("#0A7BE0")
const SODIUM := Color("#FF9A45")

var _pulse := Kit.Pulse.new()
var _core := Vector3.ZERO
var _rings: Array[Node3D] = []
var _rods: Array[Node3D] = []
var _duck: Node3D
var _fan: Node3D
var _beacon: Node3D
var _beacon_light: SpotLight3D
var _core_light: OmniLight3D
var _pool_light: OmniLight3D
var _candle_light: OmniLight3D
var _steam: Array[GPUParticles3D] = []
var _motes: GPUParticles3D
var _time := 0.0
var _screens: Kit.Cards
var _dials: Kit.Cards
var _lamps: Kit.Cards
var _faces: Kit.Cards
var _rng := RandomNumberGenerator.new()


func shell() -> Dictionary:
	return {
		"wall": Mats.get_mat("medieval_blocks_05", 2.6, Color("#7C828C")), "floor": Mats.get_mat("patterned_slate_tiles", 2.2, Color("#B9C0CC")),
		"ceiling": Mats.get_mat("medieval_wall_02", 2.4, Color("#6E747E")), "trim": Mats.get_mat("concrete_wall_006", 1.6, Color("#8E949E")),
		"ceiling_kind": "rib", "height": 5.4, "windows": 0, "caption": "REACTOR 4¼", "rule": "The duck stays in the pool."}

func mood() -> Dictionary:
	return {"ambient": Color("#2A4C6B"), "ambient_energy": 0.75, "fog": Color("#6FA6C8"), "fog_density": 0.026, "fog_emission": Color("#03101A"), "exposure": 1.3}

func idle_spots() -> Array:
	return [
		{"transform": Transform3D(Basis(Vector3.UP, 0.75), _core + Vector3(1.9, 0, 2.0)), "anim": "look"},
		{"transform": Transform3D(Basis(Vector3.UP, -0.75), _core + Vector3(-1.9, 0, 2.0)), "anim": "stand"},
		{"transform": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-_core.x - 4.4, 0, _core.z + 1.6)), "anim": "lean"},
	]

func set_activity(level: float) -> void:
	_pulse.aim(level)


func dress(focal: AABB, strips: Array[AABB]) -> void:
	_rng.seed = 41
	_pulse.jump(0.3)
	_screens = Kit.Cards.new(_pulse.shader(Kit.SCREEN))
	_dials = Kit.Cards.new(_pulse.shader(Kit.DIAL))
	_lamps = Kit.Cards.new(_pulse.shader(Kit.LAMP))
	_faces = Kit.Cards.new(_pulse.shader(Kit.RACK))
	_core = Vector3(0, 0, focal.end.z - 2.55)
	var b := Kit.Build.new()
	_back_wall(b, focal)
	await Breath.take()
	_pool(b)
	await Breath.take()
	_cage(b, focal.size.y)
	await Breath.take()
	_trench(b, strips)
	await Breath.take()
	_plumbing(b, focal, strips)
	await Breath.take()
	_left(b, Kit.Strip.new(strips[0]))
	await Breath.take()
	_right(b, Kit.Strip.new(strips[1]))
	await Breath.take()
	_lights(b, focal, strips)
	await Breath.take()
	Kit.light_box(b, self, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3.54, strips[0].end.z + 1.18)), 1.3, 0.36, "EXIT 137", Color("#FF5A2A"))
	b.commit(self, "Works")
	await Breath.take()
	_sun(focal.size.y)
	await Breath.take()
	_screens.commit(self, "Screens")
	_dials.commit(self, "Dials")
	_lamps.commit(self, "Lamps")
	_faces.commit(self, "Faces")


#region the core

## A stone basin, half a metre high. The water shows a shaft that is not really there.
func _pool(b: Kit.Build) -> void:
	var stone := Mats.get_mat("large_grey_tiles", 1.6, Color("#6F7682"))
	var t := Transform3D(Basis.IDENTITY, _core)
	b.lathe(stone, t, PackedVector2Array([Vector2(2.50, 0), Vector2(2.50, 0.10), Vector2(2.46, 0.14), Vector2(2.0, 0.14)]), 8, PI / 8)
	b.lathe(stone, t, PackedVector2Array([Vector2(2.12, 0.13), Vector2(2.12, 0.18), Vector2(2.07, 0.20), Vector2(2.07, 0.42)]), 48)
	b.lathe(accent_glow(1.3), t, PackedVector2Array([Vector2(2.07, 0.42), Vector2(2.08, 0.42), Vector2(2.08, 0.45), Vector2(2.07, 0.45)]), 48)
	b.lathe(Kit.iron(), t, PackedVector2Array([Vector2(2.07, 0.45), Vector2(2.18, 0.47), Vector2(2.2, 0.49), Vector2(2.2, 0.55), Vector2(2.16, 0.58), Vector2(1.80, 0.58), Vector2(1.76, 0.54), Vector2(1.76, 0.2)]), 48)
	b.lathe(_pulse.shader(POOL, {"centre": _core}), t, PackedVector2Array([Vector2(1.77, 0.40), Vector2(0, 0.40)]), 48)
	# Ladder down into the shaft, and a rail for the towel nobody should need.
	for s: float in [-0.2, 0.2]:
		b.tube(Kit.steel(), Kit.fillet(PackedVector3Array([_core + Vector3(s + 1.1, 0.1, 1.36), _core + Vector3(s + 1.1, 1.05, 1.36), _core + Vector3(s + 1.1, 1.05, 1.95), _core + Vector3(s + 1.1, 0.14, 2.08)]), 0.18), 0.022, 8)
	Kit.solid_round(self, _core, 2.2, 1.6)
	_duck = Kit.prop(self, "rubber_duck_toy", Kit.at(0, 0, 0), 1.0)
	Kit.sign_plate(b, self, Transform3D(Basis(Vector3.RIGHT, -0.12), _core + Vector3(0, 0.74, 2.19)), 0.92, 0.2, "danger", "", "COOLING WATER IS NOT A BATH. AGAIN.")

func _cage(b: Kit.Build, h: float) -> void:
	var iron := Kit.iron()
	var brass := Kit.steel()
	var spring := h * 0.52
	var crown := h - 0.62
	var foot := 1.96
	var inlay := accent_glow(1.6)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		var path := PackedVector3Array([_core + out * foot + Vector3(0, 0.58, 0), _core + out * foot + Vector3(0, spring, 0)])
		for k in range(1, 11):
			var q := k / 10.0
			# The two centres of a pointed arch lie outside it; that gives the steep crown.
			path.append(_core + out * lerpf(foot, 0.40, 1.0 - cos(q * PI * 0.5)) + Vector3(0, lerpf(spring, crown, sin(q * PI * 0.5) * 0.82 + q * 0.18), 0))
		b.sweep(iron, path, PackedVector2Array([Vector2(-0.05, -0.06), Vector2(0.05, -0.06), Vector2(0.05, 0.03), Vector2(0.02, 0.07), Vector2(-0.02, 0.07), Vector2(-0.05, 0.03)]), side)
		# Foot, collar and pinnacle.
		var base := _core + out * foot
		var facing := Basis(Vector3.UP, -a + PI / 2)
		b.box(iron, Transform3D(facing, base + Vector3(0, 0.66, 0)), Vector3(0.24, 0.18, 0.26), 0.03)
		b.box(brass, Transform3D(facing, base + Vector3(0, 0.77, 0)), Vector3(0.18, 0.04, 0.2), 0.012)
		b.box(inlay, Transform3D(facing, base + out * 0.131 + Vector3(0, 0.66, 0)), Vector3(0.09, 0.035, 0.004))
		var spire := Transform3D(Basis.IDENTITY, base + out * 0.13 + Vector3(0, spring - 0.12, 0))
		b.lathe(iron, spire, PackedVector2Array([Vector2(0, -0.22), Vector2(0.05, -0.12), Vector2(0.075, 0), Vector2(0.075, 0.14), Vector2(0.1, 0.16), Vector2(0.1, 0.2), Vector2(0.06, 0.22), Vector2(0.012, 0.68), Vector2(0.035, 0.71), Vector2(0.012, 0.74), Vector2(0, 0.80)]), 8)
		# Tracery between this rib and the next: a pointed arch with a ring in its head.
		var a1 := a + TAU / 8.0
		var p0 := _core + out * foot
		var p1 := _core + Vector3(cos(a1), 0, sin(a1)) * foot
		var mid := (p0 + p1) * 0.5
		var plane := (p1 - p0).normalized().cross(Vector3.UP)
		var half := p0.distance_to(p1) * 0.5
		var dir := (p1 - p0).normalized()
		for s: float in [-1.0, 1.0]:
			var curve := PackedVector3Array()
			for k in 9:
				var q := k / 8.0
				curve.append(mid + dir * s * half * cos(q * PI * 0.5) + Vector3(0, spring - 0.75 + 0.85 * (sin(q * PI * 0.5) * 0.75 + q * 0.25), 0))
			b.sweep(iron, curve, PackedVector2Array([Vector2(-0.025, -0.02), Vector2(0.025, -0.02), Vector2(0.025, 0.02), Vector2(-0.025, 0.02)]), plane)
			for bar in 2:
				var x := s * half * (0.30 + 0.36 * bar)
				b.rod(iron, mid + dir * x + Vector3(0, 0.58, 0), mid + dir * x + Vector3(0, 1.62, 0), 0.012, 6)
				b.lathe(iron, Transform3D(Basis.IDENTITY, mid + dir * x + Vector3(0, 1.62, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.024, 0.02), Vector2(0.01, 0.06), Vector2(0, 0.14)]), 6)
		b.ring(iron, Transform3D(Basis(dir, plane, dir.cross(plane)), mid + Vector3(0, spring - 0.24, 0)), 0.17, 0.018, 20, 6)
	for y: float in [1.02, 1.42]:
		b.ring(iron, Transform3D(Basis(Vector3.UP, PI / 8), _core + Vector3(0, y, 0)), foot, 0.026, 8, 6)
	b.ring(brass, Transform3D(Basis(Vector3.UP, PI / 8), _core + Vector3(0, spring + 0.12, 0)), foot, 0.034, 8, 8)
	# The crown carries the upper electrode and the feed from the ceiling.
	b.lathe(iron, Transform3D(Basis.IDENTITY, _core + Vector3(0, crown - 0.1, 0)), PackedVector2Array([Vector2(0.2, 0), Vector2(0.46, 0), Vector2(0.5, 0.05), Vector2(0.5, 0.2), Vector2(0.4, 0.26), Vector2(0.34, 0.26), Vector2(0.3, 0.72)]), 24)
	b.lathe(brass, Transform3D(Basis.IDENTITY, _core + Vector3(0, crown - 0.04, 0)), PackedVector2Array([Vector2(0.505, 0), Vector2(0.53, 0.03), Vector2(0.53, 0.07), Vector2(0.505, 0.1)]), 24)
	var orb := _orb_height(h)
	_electrode(b, Transform3D(Basis.IDENTITY, _core + Vector3(0, 0.3, 0)), orb - 0.3 - 0.62)
	_electrode(b, Transform3D(Basis(Vector3.RIGHT, PI), _core + Vector3(0, crown - 0.06, 0)), crown - 0.06 - orb - 0.62)

func _orb_height(h: float) -> float:
	return 0.58 + (h - 0.62 - 0.58) * 0.5

## A stack of ceramic discs with a copper tip.
func _electrode(b: Kit.Build, t: Transform3D, length: float) -> void:
	var glaze := Mats.plain(Color("#5B2A1A"), 0.18)
	var p := PackedVector2Array([Vector2(0, 0), Vector2(0.16, 0)])
	var n := int((length - 0.25) / 0.11)
	for k in n:
		var y := k * 0.11
		var r := lerpf(0.19, 0.11, float(k) / n)
		p.append_array([Vector2(r * 0.6, y + 0.02), Vector2(r, y + 0.05), Vector2(r, y + 0.07), Vector2(r * 0.6, y + 0.10)])
	b.lathe(glaze, t, p, 20)
	var top := n * 0.11
	b.lathe(Kit.copper(), t, PackedVector2Array([Vector2(0.07, top - 0.02), Vector2(0.09, top + 0.03), Vector2(0.09, top + 0.09), Vector2(0.03, length - 0.05), Vector2(0, length)]), 16)

func _sun(h: float) -> void:
	var orb := _core + Vector3(0, _orb_height(h), 0)
	var ball := Kit.Build.new()
	ball.ball(_pulse.shader(ORB, {"hot": Color("#EFFFFF"), "cool": CYAN, "deep": DEEP}), Vector3.ZERO, 0.52, 44)
	ball.commit(self, "Sun", false).position = orb
	var halo := QuadMesh.new()
	halo.size = Vector2(4.2, 4.2)
	var hm := MeshInstance3D.new()
	hm.name = "Corona"
	hm.mesh = halo
	hm.material_override = _pulse.shader(CORONA, {"cool": CYAN, "deep": DEEP})
	hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hm.position = orb
	add_child(hm)
	# Three hoops turn around it. Their shadows cross the whole crypt.
	for i in 3:
		var r := 0.84 + i * 0.2
		var g := Kit.Build.new()
		var metal := Kit.brass(true) if i == 1 else Kit.steel(true)
		g.lathe(metal, Transform3D.IDENTITY, PackedVector2Array([Vector2(r - 0.018, -0.045), Vector2(r + 0.018, -0.045), Vector2(r + 0.026, 0), Vector2(r + 0.018, 0.045), Vector2(r - 0.018, 0.045), Vector2(r - 0.018, -0.045)]), 56)
		for k in 6 + i * 2:
			var a := TAU * k / (6 + i * 2)
			g.box(Kit.iron(true), Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * r, 0, sin(a) * r)), Vector3(0.09, 0.13, 0.12), 0.012)
			g.box(Mats.glow(CYAN, 2.4), Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * (r + 0.046), 0, sin(a) * (r + 0.046))), Vector3(0.004, 0.05, 0.05))
		var ring := g.commit(self, "Hoop%d" % i)
		ring.position = orb
		_rings.append(ring)
	var arcs := Kit.Build.new()
	var bolt := _pulse.shader(BOLT, {"cool": CYAN})
	for i in 7:
		var dir := Vector3(cos(i * 2.4), sin(i * 1.7) * 0.75, sin(i * 2.4)).normalized()
		var pts := PackedVector3Array()
		for k in 22:
			pts.append(orb + dir * lerpf(0.38, 1.85, k / 21.0))
		arcs.frame = Transform3D.IDENTITY
		arcs.tube(bolt, pts, 0.011 + i * 0.0001, 4)
	var am := arcs.commit(self, "Arcs", false)
	am.extra_cull_margin = 1.0
	# Control rods slide in the crown.
	for i in 6:
		var a := TAU * i / 6.0
		var g := Kit.Build.new()
		g.cylinder(Kit.steel(true), Transform3D.IDENTITY, 0.022, 0.9, 10)
		g.cylinder(Kit.paint(Color("#D8591A"), 0.3, 0.0, 0.5, true), Kit.at(0, -0.12, 0), 0.034, 0.14, 10, 0.006)
		var rod := g.commit(self, "Rod%d" % i)
		rod.position = _core + Vector3(cos(a) * 0.38, h - 1.0, sin(a) * 0.38)
		rod.set_meta("home", rod.position.y)
		_rods.append(rod)

#endregion


#region architecture

## Three blind arches. The middle one has the extractor fan behind the core, the outer ones are tombs.
func _back_wall(b: Kit.Build, focal: AABB) -> void:
	var stone := Mats.get_mat("concrete_wall_006", 1.4, Color("#8A92A0"))
	var dark := Mats.get_mat("mossy_stone_wall", 2.0, Color("#6C7684"))
	var z := focal.position.z
	var w := focal.size.x
	var bay := w / 3.0
	var spring := focal.size.y * 0.42
	var profile := PackedVector2Array([Vector2(0, -0.02), Vector2(0.30, -0.02), Vector2(0.30, 0.08), Vector2(0.22, 0.13), Vector2(0.22, 0.2), Vector2(0.12, 0.26), Vector2(0, 0.26)])
	for i in 3:
		var x := (i - 1) * bay
		var half := bay * 0.5 - 0.26
		var rise := half * 1.12
		b.box(dark, Kit.at(x, spring * 0.5 + 0.4, z + 0.02), Vector3(half * 2.0, spring + 1.2, 0.04))
		for s: float in [-1.0, 1.0]:
			var curve := PackedVector3Array([Vector3(x + s * half, 0.3, z)])
			for k in 11:
				var q := k / 10.0
				curve.append(Vector3(x + s * half * cos(q * PI * 0.5), spring + rise * (sin(q * PI * 0.5) * 0.7 + q * 0.3), z))
			var mirrored := PackedVector2Array()
			for p in profile:
				mirrored.append(Vector2(p.x, -p.y * s))
			b.sweep(stone, curve, mirrored, Vector3.BACK)
	for i in 4:
		var x := (i - 1.5) * bay
		b.box(stone, Kit.at(x, 0.2, z + 0.24), Vector3(0.6, 0.4, 0.5), 0.03)
		b.cylinder(stone, Kit.at(x, 0.4, z + 0.26), 0.17, spring - 0.52, 16)
		b.lathe(stone, Kit.at(x, spring - 0.14, z + 0.26), PackedVector2Array([Vector2(0.17, 0), Vector2(0.2, 0.03), Vector2(0.17, 0.06), Vector2(0.28, 0.2), Vector2(0.3, 0.2), Vector2(0.3, 0.27), Vector2(0, 0.27)]), 16)
	# Fan
	var c := Vector3(0, focal.size.y * 0.5 - 0.15, z + 0.1)
	var flat := Basis(Vector3.RIGHT, PI / 2)
	b.lathe(Kit.iron(), Transform3D(flat, c), PackedVector2Array([Vector2(0.98, -0.05), Vector2(1.12, -0.05), Vector2(1.12, 0.22), Vector2(1.06, 0.27), Vector2(0.98, 0.27), Vector2(0.94, 0.2), Vector2(0.94, -0.05)]), 40)
	b.cylinder(_pulse.shader(VENT, {"tint": SODIUM, "centre": c}), Transform3D(flat, c + Vector3(0, 0, -0.07)), 0.95, 0.02, 40)
	for r: float in [0.3, 0.62]:
		b.ring(Kit.iron(), Transform3D(flat, c + Vector3(0, 0, 0.25)), r, 0.011, 32, 5)
	for k in 6:
		var a := TAU * k / 6.0
		b.rod(Kit.iron(), c + Vector3(0, 0, 0.25), c + Vector3(cos(a), sin(a), 0.25), 0.012, 5)
	var fan := Kit.Build.new()
	for k in 5:
		var turn := Basis(Vector3.BACK, TAU * k / 5.0)
		var blade := PackedVector2Array([Vector2(0.1, -0.1), Vector2(0.5, -0.26), Vector2(0.86, -0.22), Vector2(0.9, 0.06), Vector2(0.5, 0.1), Vector2(0.1, 0.08)])
		fan.extrude(Kit.iron(true), Transform3D(turn * Basis(Vector3.RIGHT, 0.42), Vector3.ZERO), blade, 0.02)
	fan.cylinder(Kit.iron(true), Transform3D(flat, Vector3(0, 0, -0.08)), 0.15, 0.18, 16, 0.03)
	_fan = fan.commit(self, "Fan")
	_fan.position = c + Vector3(0, 0, 0.1)
	# Tombs
	for s: float in [-1.0, 1.0]:
		var length := minf(2.9, bay - 0.55)
		_tomb(b, Transform3D(Basis.IDENTITY, Vector3(s * (w * 0.5 - length * 0.5 - 0.2), 0, z + 0.75)), s, length)

func _tomb(b: Kit.Build, t: Transform3D, s: float, length: float) -> void:
	var stone := Mats.get_mat("large_grey_tiles", 1.3, Color("#8D94A0"))
	b.box(stone, t.translated_local(Vector3(0, 0.09, 0)), Vector3(length, 0.18, 1.2), 0.03)
	b.box(stone, t.translated_local(Vector3(0, 0.5, 0)), Vector3(length - 0.4, 0.66, 0.86), 0.02)
	b.box(stone, t.translated_local(Vector3(0, 0.9, 0)), Vector3(length - 0.18, 0.16, 1.04), 0.05)
	for k in 5:
		var x := (k - 2) * (length - 0.9) * 0.25
		var arch := PackedVector2Array([Vector2(-0.16, -0.22), Vector2(0.16, -0.22), Vector2(0.16, 0.08), Vector2(0.1, 0.18), Vector2(0, 0.25), Vector2(-0.1, 0.18), Vector2(-0.16, 0.08)])
		b.extrude(Mats.get_mat("mossy_stone_wall", 1.6, Color("#4E5662")), t.translated_local(Vector3(x, 0.5, 0.432)), arch, 0.006)
	Kit.solid(self, t.translated_local(Vector3(0, 0.5, 0)), Vector3(length, 1.0, 1.2))
	if s < 0.0:
		# A bishop of the old faith, and what he looks at.
		Kit.prop(self, "gothic_statue", t.translated_local(Vector3(0.1, 0.98, 0.28)) * Transform3D(Basis(Vector3.UP, 0.25), Vector3.ZERO), 1.12)
		Kit.sign_plate(b, self, t.translated_local(Vector3(0, 0.5, 0.437)), 0.94, 0.34, "brass", "", "HERE LIES VERSION 1\nIT WORKED ON HIS MACHINE")
		for k in 3:
			_candle(b, t * Vector3([-1.0, -0.86, 0.95][k] * length * 0.42, 0.98, [0.3, 0.12, 0.28][k]), [0.13, 0.2, 0.09][k])
	else:
		# The second tomb is in use as a heat exchanger.
		var pipe := Kit.paint(Color("#2F5C6B"), 0.45, 0.2)
		for k in 3:
			var x := -0.7 + k * 0.7
			Kit.pipe(b, pipe, Kit.iron(), PackedVector3Array([t * Vector3(x, 0.9, 0), t * Vector3(x, 1.7 + k * 0.28, 0), t * Vector3(x, 1.7 + k * 0.28, -0.55)]), 0.1, 3.0)
			Kit.gauge(b, _dials, t.translated_local(Vector3(x + 0.24, 1.18, 0.1)) * Transform3D(Basis(Vector3.RIGHT, -0.4), Vector3.ZERO), 0.11, Kit.dial_data(0.15 + k * 0.1, 0.6, 0.12, k * 0.31))
			b.rod(Kit.steel(), t * Vector3(x + 0.24, 0.98, 0.08), t * Vector3(x + 0.24, 1.12, 0.09), 0.012, 6)
		Kit.sign_plate(b, self, t.translated_local(Vector3(0, 0.5, 0.437)), 0.94, 0.34, "brass", "", "RESERVED FOR VERSION 2\nDATE TO BE CONFIRMED")

func _candle(b: Kit.Build, foot: Vector3, tall: float) -> void:
	b.lathe(Mats.plain(Color("#D9CDA8"), 0.6), Transform3D(Basis.IDENTITY, foot), PackedVector2Array([Vector2(0, 0), Vector2(0.055, 0), Vector2(0.04, 0.012), Vector2(0.03, 0.02), Vector2(0.028, tall), Vector2(0.018, tall - 0.006), Vector2(0, tall - 0.01)]), 12)
	b.lathe(Mats.glow(Color("#FFB45A"), 9.0), Transform3D(Basis.IDENTITY, foot + Vector3(0, tall + 0.008, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.008, 0.012), Vector2(0.006, 0.026), Vector2(0, 0.05)]), 8)

## Glowing water runs under a grate from the door to the pool, so that the floor leads the eye to the core.
func _trench(b: Kit.Build, strips: Array[AABB]) -> void:
	var z0 := strips[0].end.z - 0.9
	var z1 := _core.z + 2.44
	var w := 0.84
	b.face(_pulse.shader(GRATE, {"half_width": w * 0.5}), PackedVector3Array([Vector3(-w / 2, 0.012, z0), Vector3(w / 2, 0.012, z0), Vector3(w / 2, 0.012, z1), Vector3(-w / 2, 0.012, z1)]), Vector3.UP)
	for s: float in [-1.0, 1.0]:
		b.box(Kit.iron(), Kit.at(s * (w / 2 + 0.03), 0.008, (z0 + z1) / 2), Vector3(0.07, 0.018, z0 - z1), 0.004)
	b.box(Kit.iron(), Kit.at(0, 0.008, z0 + 0.03), Vector3(w + 0.13, 0.018, 0.07), 0.004)
	b.box(Kit.hazard(), Kit.at(0, 0.003, z0 + 0.2), Vector3(w + 0.6, 0.008, 0.24))

#endregion


#region the walls

func _plumbing(b: Kit.Build, focal: AABB, strips: Array[AABB]) -> void:
	var teal := Kit.paint(Color("#1F6E78"), 0.45, 0.2)
	var orange := Kit.paint(Color("#C2601B"), 0.45, 0.2)
	var bare := Kit.steel()
	for s: float in [-1.0, 1.0]:
		var strip := strips[0] if s < 0.0 else strips[1]
		var wall := focal.size.x * 0.5
		var door := strip.end.z + 0.1
		# The two big coolant mains go from the basin to the wall and along it.
		Kit.pipe(b, teal, Kit.iron(), PackedVector3Array([_core + Vector3(s * 2.0, 0.32, 0.35), Vector3(s * (wall - 0.42), 0.32, _core.z + 0.35), Vector3(s * (wall - 0.42), 2.72, _core.z + 0.35), Vector3(s * (wall - 0.42), 2.72, door), Vector3(s * (wall - 0.42), 5.6, door)]), 0.17, 2.4, 18)
		Kit.pipe(b, orange, Kit.iron(), PackedVector3Array([_core + Vector3(s * 1.9, 0.30, 0.85), Vector3(s * (wall - 0.3), 0.30, _core.z + 0.85), Vector3(s * (wall - 0.3), 3.04, _core.z + 0.85), Vector3(s * (wall - 0.3), 3.04, door - 0.4), Vector3(s * (wall - 0.3), 5.6, door - 0.4)]), 0.09, 2.1, 14)
		b.tube(bare, PackedVector3Array([Vector3(s * (wall - 0.2), 2.4, _core.z), Vector3(s * (wall - 0.2), 2.4, door)]), 0.028, 8)
		b.tube(Kit.copper(), PackedVector3Array([Vector3(s * (wall - 0.2), 2.32, _core.z), Vector3(s * (wall - 0.2), 2.32, door)]), 0.02, 8)
		var n := int((door - _core.z) / 2.0)
		for k in n:
			var z := _core.z + 1.6 + k * 2.0
			var turn := Basis(Vector3.UP, -s * PI / 2)
			b.box(Kit.iron(), Transform3D(turn, Vector3(s * (wall - 0.3), 2.46, z)), Vector3(0.07, 0.05, 0.6), 0.008)
			b.box(Kit.iron(), Transform3D(turn * Basis(Vector3.RIGHT, 0.8), Vector3(s * (wall - 0.26), 2.26, z)), Vector3(0.05, 0.04, 0.62), 0.008)
			Kit.clamp_to_wall(b, Kit.iron(), Transform3D(turn, Vector3(s * (wall - 0.3), 3.04, z)), 0.09, 0.3)
		var valve_at := Kit.at(s * 3.4, 0.46, _core.z + 0.35)
		Kit.valve(b, Kit.paint(Color("#B3231A"), 0.4), Kit.iron(), valve_at, 0.26)
		b.lathe(Kit.iron(), Kit.at(s * 3.4, 0.32, _core.z + 0.35), PackedVector2Array([Vector2(0, -0.3), Vector2(0.2, -0.3), Vector2(0.24, -0.15), Vector2(0.24, 0.1), Vector2(0.12, 0.2), Vector2(0, 0.2)]), 16)
		Kit.solid(self, Kit.at(s * 4.2, 0.25, _core.z + 0.6), Vector3(4.0, 0.5, 0.8))

func _left(b: Kit.Build, strip: Kit.Strip) -> void:
	strip.fill([
		[1.9, func(t: Transform3D) -> void:
			# Coolant for the week
			for k in 3:
				var p := t.translated_local(Vector3((k - 1) * 0.62, 0, 0.46 + (k % 2) * 0.1))
				Kit.prop(self, "barrel_01" if k != 1 else "barrel_03", p * Transform3D(Basis(Vector3.UP, k * 1.9), Vector3.ZERO), 1.0, "box")
			Kit.prop(self, "barrel_01", t * Transform3D(Basis(Vector3.UP, 0.6), Vector3(-0.2, 0.93, 0.42)))
			Kit.sign_plate(b, self, t.translated_local(Vector3(0.55, 1.72, 0)), 0.8, 0.5, "caution", "CAUTION", "Contents under pressure. So are we.")],
		[2.6, func(t: Transform3D) -> void: _heat_tank(b, t)],
		[1.6, func(t: Transform3D) -> void:
			Kit.prop(self, "utility_box_02", t.translated_local(Vector3(0, 0, 0.26)), 1.0, "box")
			Kit.prop(self, "old_gas_mask", t.translated_local(Vector3(0.62, 1.95, 0.16)))
			Kit.sign_plate(b, self, t.translated_local(Vector3(-0.1, 1.78, 0)), 0.9, 0.62, "notice", "SCRAM PROCEDURE", "1. Hammer\n2. Rope\n3. Apologise in writing")
			Kit.prop(self, "ornate_war_hammer", t * Transform3D(Basis(Vector3.BACK, 0.5), Vector3(0.18, 1.2, 0.34)), 1.0)],
		[1.5, func(t: Transform3D) -> void:
			Kit.rack(b, _faces, _lamps, t.translated_local(Vector3(-0.36, 0, 0.08)), 0.66, 2.05, 0.7, Color("#3F5A63"), _rng)
			Kit.rack(b, _faces, _lamps, t.translated_local(Vector3(0.36, 0, 0.08)), 0.66, 2.05, 0.7, Color("#3F5A63"), _rng)
			Kit.solid(self, t.translated_local(Vector3(0, 1.0, 0.4)), Vector3(1.4, 2.0, 0.75))],
		[1.2, func(t: Transform3D) -> void:
			Kit.prop(self, "propane_tank", t.translated_local(Vector3(-0.2, 0, 0.4)), 1.1, "box")
			Kit.prop(self, "korean_fire_extinguisher_01", t.translated_local(Vector3(0.3, 0, 0.35)), 1.0, "box")],
	])

## The pressure vessel: a ribbed tank on saddles with a manhole that somebody signed.
func _heat_tank(b: Kit.Build, t: Transform3D) -> void:
	var body := Kit.paint(Color("#B9B29C"), 0.55, 0.1)
	var lie := Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(-1.05, 1.0, 0.52))
	b.lathe(body, t * lie, PackedVector2Array([Vector2(0, -0.12), Vector2(0.2, -0.1), Vector2(0.36, 0), Vector2(0.42, 0.14), Vector2(0.42, 1.96), Vector2(0.36, 2.1), Vector2(0.2, 2.2), Vector2(0, 2.22)]), 28)
	for k in 5:
		b.lathe(Kit.iron(), t * lie.translated_local(Vector3(0, 0.22 + k * 0.415, 0)), PackedVector2Array([Vector2(0.42, 0), Vector2(0.45, 0), Vector2(0.45, 0.05), Vector2(0.42, 0.05)]), 28)
	for s: float in [-1.0, 1.0]:
		b.box(Kit.iron(), t.translated_local(Vector3(s * 0.7, 0.3, 0.52)), Vector3(0.14, 0.62, 0.7), 0.015)
		b.box(Kit.iron(), t.translated_local(Vector3(s * 0.7, 0.03, 0.52)), Vector3(0.3, 0.06, 0.82), 0.01)
	var hatch := t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-0.35, 1.0, 0.93))
	b.cylinder(Kit.iron(), hatch, 0.25, 0.05, 24, 0.012)
	for k in 10:
		var a := TAU * k / 10.0
		b.cylinder(Kit.steel(), hatch.translated_local(Vector3(cos(a) * 0.21, 0.05, sin(a) * 0.21)), 0.016, 0.02, 6)
	Kit.text(self, t.translated_local(Vector3(-0.35, 1.0, 0.985)), "WASH\nME", "note", 0.26, 0.2, Color("#8D949C"))
	for k in 3:
		Kit.gauge(b, _dials, t.translated_local(Vector3(0.28 + k * 0.29, 1.12, 0.93)), 0.115, Kit.dial_data(0.12 + 0.1 * k, 0.62, 0.15, 0.17 + k * 0.23))
	Kit.pipe(b, Kit.paint(Color("#1F6E78"), 0.45, 0.2), Kit.iron(), PackedVector3Array([t * Vector3(0.1, 1.4, 0.5), t * Vector3(0.1, 2.72, 0.44)]), 0.07)
	Kit.valve(b, Kit.paint(Color("#B3231A"), 0.4), Kit.iron(), t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.1, 1.95, 0.52)), 0.15)
	Kit.solid(self, t.translated_local(Vector3(0, 0.7, 0.52)), Vector3(2.4, 1.4, 0.9))
	var puff := Kit.steam(self, t * Vector3(0.86, 1.46, 0.5), Vector3(0.1, 1, 0), 10, 0.7, 0.55, 2.6, Color(0.75, 0.88, 0.95, 0.10))
	_steam.append(puff)

func _right(b: Kit.Build, strip: Kit.Strip) -> void:
	strip.fill([
		[1.3, func(t: Transform3D) -> void:
			_beacon_post(b, t)
			Kit.sign_plate(b, self, t.translated_local(Vector3(0.0, 1.62, 0)), 0.84, 0.74, "slate", "DAYS WITHOUT\nA MELTDOWN", "¼")],
		[3.0, func(t: Transform3D) -> void: _control_desk(b, t)],
		[2.0, func(t: Transform3D) -> void: _manifold(b, t)],
		[1.5, func(t: Transform3D) -> void:
			Kit.rack(b, _faces, _lamps, t.translated_local(Vector3(-0.36, 0, 0.08)), 0.66, 2.05, 0.7, Color("#6B5B3C"), _rng)
			Kit.rack(b, _faces, _lamps, t.translated_local(Vector3(0.36, 0, 0.08)), 0.66, 1.7, 0.7, Color("#3F5A63"), _rng)
			Kit.prop(self, "concrete_cat_statue", t * Transform3D(Basis(Vector3.UP, -0.4), Vector3(0.36, 1.7, 0.4)), 1.1)
			Kit.solid(self, t.translated_local(Vector3(0, 1.0, 0.4)), Vector3(1.4, 2.0, 0.75))],
		[1.2, func(t: Transform3D) -> void:
			Kit.prop(self, "power_box_01", t.translated_local(Vector3(0, 1.5, 0.05)), 1.3)
			Kit.prop(self, "wetfloorsign_01", t * Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.1, 0, 0.6)))],
	])

## Where the operator sits: a sloped steel desk with dials, scopes and one button that is worn from use.
func _control_desk(b: Kit.Build, t: Transform3D) -> void:
	var body := Kit.paint(Color("#5E7F78"), 0.32, 0.1)
	var dark := Kit.paint(Color("#202428"), 0.2, 0.2)
	var side := PackedVector2Array([Vector2(0.05, 0), Vector2(0.62, 0), Vector2(0.62, 0.68), Vector2(0.92, 0.74), Vector2(0.92, 0.80), Vector2(0.52, 0.94), Vector2(0.36, 1.62), Vector2(0.05, 1.70)])
	var turn := t * Transform3D(Basis(Vector3.UP, -PI / 2), Vector3.ZERO)
	b.extrude(body, turn, side, 2.7)
	for s: float in [-1.0, 1.0]:
		b.extrude(dark, turn.translated_local(Vector3(0, 0, s * 1.37)), side, 0.05)
	# Upright panel: leans back by the slope of the side view.
	var up := t * Transform3D(Basis(Vector3.RIGHT, -0.232), Vector3(0, 1.28, 0.446))
	b.box(dark, up, Vector3(2.62, 0.62, 0.012), 0.004)
	for k in 3:
		var p := up.translated_local(Vector3(-0.95 + k * 0.46, 0.08, 0.012))
		b.box(Kit.iron(), p, Vector3(0.42, 0.34, 0.03), 0.01)
		_screens.add(p.translated_local(Vector3(0, 0, 0.017)), Vector2(0.37, 0.29), [CYAN, Color("#59E08B"), Palette.AMBER][k], Kit.screen_data([Kit.Tube.SCOPE, Kit.Tube.SPECTRUM, Kit.Tube.TEXT][k] as Kit.Tube, 0.13 + k * 0.21, 1.28))
	for k in 8:
		Kit.gauge(b, _dials, up.translated_local(Vector3(0.46 + (k % 4) * 0.235, 0.19 - int(k / 4.0) * 0.245, 0.006)), 0.096, Kit.dial_data(0.08 + _rng.randf() * 0.25, 0.55, 0.12, _rng.randf()))
	for k in 14:
		Kit.lamp(b, _lamps, up.translated_local(Vector3(-1.2 + k * 0.105, -0.2, 0.008)), 0.017, [Color("#FF3B24"), Palette.AMBER, Color("#3BE07A"), CYAN][_rng.randi() % 4], Kit.lamp_data(Kit.Lamp.CHATTER, _rng.randf(), _rng.randf()))
	# Desk top
	var top := t * Transform3D(Basis(Vector3.RIGHT, 0.336), Vector3(0, 0.872, 0.72))
	b.box(dark, top, Vector3(2.62, 0.012, 0.34), 0.004)
	for k in 22:
		var x := -1.2 + (k % 11) * 0.1
		var z := -0.08 + int(k / 11.0) * 0.11
		b.box(Mats.plain([Color("#D8D0B8"), Color("#C2601B"), Color("#D8D0B8"), Color("#2C6F86")][_rng.randi() % 4], 0.45), top.translated_local(Vector3(x, 0.018, z)), Vector3(0.05, 0.028, 0.05), 0.008)
	for k in 5:
		var x := 0.14 + k * 0.17
		b.box(Mats.plain(Color("#07080A"), 0.8), top.translated_local(Vector3(x, 0.008, 0)), Vector3(0.022, 0.006, 0.26))
		b.box(Kit.steel(), top.translated_local(Vector3(x, 0.03, lerpf(-0.09, 0.1, _rng.randf()))), Vector3(0.07, 0.045, 0.035), 0.01)
	var red := top.translated_local(Vector3(1.13, 0.0, 0))
	b.box(Kit.hazard(Color("#E2A21A"), Color("#15130F"), 0.05), red.translated_local(Vector3(0, 0.008, 0)), Vector3(0.26, 0.012, 0.26))
	b.cylinder(Kit.iron(), red, 0.085, 0.04, 20, 0.008)
	b.lathe(Mats.plain(Color("#C41E12"), 0.35), red, PackedVector2Array([Vector2(0.062, 0.03), Vector2(0.066, 0.07), Vector2(0.05, 0.088), Vector2(0, 0.094)]), 20)
	Kit.sign_plate(b, self, up.translated_local(Vector3(1.05, -0.248, 0.004)), 0.4, 0.1, "paper", "", "NOT THIS ONE")
	Kit.prop(self, "metal_stool_01", t.translated_local(Vector3(-0.5, 0, 1.12)), 0.82)
	Kit.prop(self, "modified_thermos", t * Transform3D(Basis(Vector3.UP, 0.7), Vector3(-1.25, 1.68, 0.2)))
	Kit.prop(self, "rubber_duck_toy", t * Transform3D(Basis(Vector3.UP, 0.3), Vector3(-0.98, 1.67, 0.2)), 0.5)
	Kit.prop(self, "clipboard", t * Transform3D(Basis(Vector3.UP, 0.3) * Basis(Vector3.RIGHT, 0.336), Vector3(-0.55, 0.9, 0.73)))
	Kit.solid(self, t.translated_local(Vector3(0, 0.8, 0.45)), Vector3(2.75, 1.6, 0.9))
	Kit.sign_plate(b, self, t.translated_local(Vector3(0.35, 2.06, 0)), 1.7, 0.42, "danger", "", "IN CASE OF CHAIN REACTION, REPLY ONLY TO SENDER")

## Five valves on a manifold. Four are labelled.
func _manifold(b: Kit.Build, t: Transform3D) -> void:
	var teal := Kit.paint(Color("#1F6E78"), 0.45, 0.2)
	var orange := Kit.paint(Color("#C2601B"), 0.45, 0.2)
	Kit.pipe(b, teal, Kit.iron(), PackedVector3Array([t * Vector3(-0.95, 0.5, 0.3), t * Vector3(0.95, 0.5, 0.3)]), 0.12, 0.9)
	Kit.pipe(b, orange, Kit.iron(), PackedVector3Array([t * Vector3(-0.95, 1.9, 0.26), t * Vector3(0.95, 1.9, 0.26)]), 0.08, 0.9)
	var names := ["HOT", "COLD", "TEA", "?", "SOUP"]
	for k in 5:
		var x := -0.76 + k * 0.38
		Kit.pipe(b, Kit.steel(), Kit.iron(), PackedVector3Array([t * Vector3(x, 0.6, 0.28), t * Vector3(x, 1.84, 0.26)]), 0.045, 1.2, 10)
		Kit.valve(b, Kit.paint([Color("#B3231A"), Color("#1F4E86"), Color("#3E7A3A"), Color("#E2A21A"), Color("#D8D0B8")][k], 0.35), Kit.iron(), t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 1.12, 0.31)), 0.13)
		Kit.sign_plate(b, self, t.translated_local(Vector3(x, 0.86, 0.325)), 0.22, 0.09, "brass", "", names[k])
		if k % 2 == 0:
			Kit.gauge(b, _dials, t.translated_local(Vector3(x, 1.52, 0.31)), 0.1, Kit.dial_data(0.2, 0.55, 0.2, 0.4 + k * 0.13))
	Kit.solid(self, t.translated_local(Vector3(0, 1.0, 0.28)), Vector3(2.0, 2.0, 0.5))
	_steam.append(Kit.steam(self, t * Vector3(0.95, 1.9, 0.3), Vector3(0.6, 0.6, 0.4), 8, 0.5, 0.4, 1.8, Color(0.75, 0.88, 0.95, 0.10)))

func _beacon_post(b: Kit.Build, t: Transform3D) -> void:
	var p := t.translated_local(Vector3(0, 2.24, 0.16))
	b.box(Kit.iron(), t.translated_local(Vector3(0, 2.2, 0.1)), Vector3(0.2, 0.06, 0.22), 0.01)
	b.cylinder(Kit.iron(), p, 0.09, 0.05, 16, 0.01)
	b.lathe(Mats.glow(SODIUM, 0.9), p, PackedVector2Array([Vector2(0.07, 0.05), Vector2(0.07, 0.15), Vector2(0.045, 0.2), Vector2(0, 0.21)]), 16)
	_beacon = Node3D.new()
	add_child(_beacon)
	_beacon.position = p.origin + Vector3(0, 0.12, 0)
	_beacon_light = Kit.spot(_beacon, Vector3.ZERO, Vector3(5, -1.6, 0), SODIUM, 0.0, 24.0)

#endregion


func _lights(b: Kit.Build, focal: AABB, strips: Array[AABB]) -> void:
	var orb := _core + Vector3(0, _orb_height(focal.size.y), 0)
	_core_light = Kit.omni(self, orb, Color("#62DDFF"), 5.0, 15.0, true)
	_core_light.light_size = 0.12
	_core_light.light_volumetric_fog_energy = 1.7
	_pool_light = Kit.omni(self, _core + Vector3(0, 0.75, 0), Color("#1C8CFF"), 2.4, 5.0)
	# Sodium lamps over the desks at the walls.
	for s: float in [-1.0, 1.0]:
		var strip := strips[0] if s < 0.0 else strips[1]
		var x := s * (focal.size.x * 0.5 - 0.9)
		for k in 2:
			var z := strip.end.z - strip.size.z * (0.22 + 0.5 * k)
			var lamp_at := Vector3(x, 3.75, z)
			Kit.hanging_lamp(b, self, lamp_at, focal.size.y - 0.4, SODIUM, 0.9)
			var l := Kit.omni(self, lamp_at + Vector3(-s * 0.2, -0.45, 0), SODIUM, 4.2, 6.5)
			l.light_volumetric_fog_energy = 2.5
	# The candles on the tomb have to hold their own against a reactor.
	_candle_light = Kit.omni(self, Vector3(-focal.size.x * 0.5 + 1.1, 1.5, focal.position.z + 1.35), Color("#FFAE5A"), 1.6, 3.2)
	_motes = Kit.motes(self, AABB(_core + Vector3(-2, 0.5, -2), Vector3(4, 3.6, 4)), 90, Color(0.35, 0.85, 1.0, 0.7), 0.022, 0.5, 5.0)
	_steam.append(Kit.steam(self, _core + Vector3(0, 0.45, 0), Vector3.UP, 16, 0.35, 1.5, 6.0, Color(0.35, 0.75, 1.0, 0.045)))

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_pulse.step(delta)
	var act := _pulse.act
	var p := _pulse.phase
	for i in _rings.size():
		var dir := 1.0 if i % 2 == 0 else -1.0
		_rings[i].basis = Basis(Vector3.UP, dir * p * (0.55 - i * 0.12)) * Basis(Vector3.RIGHT, 0.5 + i * 0.75 + p * (0.35 + i * 0.09) * dir)
	for i in _rods.size():
		_rods[i].position.y = float(_rods[i].get_meta("home")) + 0.24 * act + 0.09 * sin(p * 1.3 + i * 1.05)
	_fan.rotation.z = -p * 1.6
	# A heartbeat: two beats, then a pause. Under load it becomes a hum.
	var beat := fposmod(p * 0.55, 1.0)
	var thump := exp(-beat * 9.0) + 0.6 * exp(-absf(beat - 0.28) * 14.0)
	_core_light.light_energy = lerpf(1.6, 22.0, act) * (0.82 + 0.35 * thump) * (1.0 + 0.10 * act * sin(p * 23.0))
	_pool_light.light_energy = lerpf(0.8, 4.2, act) * (0.9 + 0.2 * thump)
	_candle_light.light_energy = 1.7 + 0.25 * sin(_time * 9.1) * sin(_time * 5.3)
	var drift := _time * 0.13
	_duck.position = _core + Vector3(cos(drift) * 1.35, 0.355 + sin(_time * 1.7) * 0.012, sin(drift) * 1.35)
	_duck.rotation = Vector3(sin(_time * 1.3) * 0.05, -drift + sin(_time * 0.4) * 0.6, sin(_time * 1.9) * 0.05)
	_beacon.rotation.y = _time * 4.0
	_beacon_light.light_energy = 18.0 * smoothstep(0.78, 0.92, act)
	for s in _steam:
		s.amount_ratio = lerpf(0.25, 1.0, act)
	_motes.amount_ratio = lerpf(0.15, 1.0, act)
	_motes.speed_scale = lerpf(0.5, 1.6, act)


const ORB := """
shader_type spatial;
render_mode unshaded;
#include "res://core/plain.gdshaderinc"
uniform vec3 hot : source_color;
uniform vec3 cool : source_color;
uniform vec3 deep : source_color;
uniform float act = 0.5;
uniform float phase = 0.0;
varying vec3 lp;
""" + KitTech.NOISE + """
void vertex() {
	lp = normalize(VERTEX);
	VERTEX += lp * 0.05 * (0.4 + act) * (noise3(lp * 4.0 + vec3(0.0, phase * 1.4, 0.0)) - 0.5) * 2.0;
}
void fragment() {
	vec3 w = lp * 2.6 + vec3(fbm3(lp * 2.2 + phase * 0.35), fbm3(lp * 2.2 + 9.0 - phase * 0.28), phase * 0.22) * 2.4;
	float n = fbm3(w);
	float cells = smoothstep(0.30, 0.72, n);
	float veins = pow(1.0 - abs(fbm3(w * 1.6 + 5.0) * 2.0 - 1.0), 7.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 c = mix(to_light(deep) * 0.28, to_light(cool) * 0.95, cells);
	c = mix(c, to_light(hot) * 1.9, clamp(smoothstep(0.60, 0.92, n + act * 0.16) + veins * 0.7, 0.0, 1.0));
	c += to_light(cool) * rim * 0.8;
	ALBEDO = to_screen(c * mix(0.20, 1.35, act));
}
"""

const CORONA := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"
uniform vec3 cool : source_color;
uniform vec3 deep : source_color;
uniform float act = 0.5;
uniform float phase = 0.0;
""" + KitTech.NOISE + """
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 q = (UV * 2.0 - 1.0) * 2.1;
	float r = length(q);
	vec2 dir = q / max(r, 0.001);
	// Streamers: noise on a circle that flows outward.
	float n = fbm3(vec3(dir * 2.6, r * 1.6 - phase * 0.9));
	float rays = pow(fbm3(vec3(dir * 6.0, phase * 0.25)), 2.0) * 2.4;
	float reach = mix(1.9, 1.1, act);
	float body = exp(-max(r - 0.50, 0.0) * reach * 3.0) * (0.35 + n * 1.1 + rays * 0.7);
	float tight = exp(-max(r - 0.52, 0.0) * 14.0) * 0.8;
	float fade = smoothstep(2.1, 1.0, r);
	// Little in front of the ball itself, or its surface drowns.
	float open = mix(0.12, 1.0, smoothstep(0.42, 0.56, r));
	ALBEDO = added((mix(to_light(deep), to_light(cool), body) * body * mix(0.18, 1.0, act) + to_light(cool) * tight * 0.8) * fade * open, FRAGCOORD.xy);
	ALPHA = 1.0;
}
"""

const BOLT := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
#include "res://core/plain.gdshaderinc"
uniform vec3 cool : source_color;
uniform float act = 0.5;
uniform float phase = 0.0;
varying float shine;
float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
void vertex() {
	// UV.x is a * radius; the radius tells the bolts apart. UV.y runs outwards.
	float id = floor(float(VERTEX_ID) / 118.0);
	float t = clamp(UV.y / 1.47, 0.0, 1.0);
	float step_ = floor(phase * 9.0 + id * 3.7);
	float k = floor(t * 21.0 + 0.5);
	vec3 off = vec3(hash1(k + step_ * 7.1 + id), hash1(k * 1.7 + step_ * 3.3 + id), hash1(k * 2.3 + step_ * 5.7 + id)) - 0.5;
	VERTEX += off * 0.34 * sin(t * 3.14159) + (vec3(hash1(step_ + id * 1.1), hash1(step_ * 1.9 + id), hash1(step_ * 2.7 + id)) - 0.5) * 1.1 * t;
	shine = step(hash1(step_ * 1.31 + id * 9.7), smoothstep(0.25, 1.1, act)) * (1.0 - t * 0.6);
}
void fragment() {
	ALBEDO = added((to_light(cool) * 2.0 + vec3(0.8)) * shine * 2.6, FRAGCOORD.xy);
}
"""

const POOL := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying vec3 lp;
varying vec3 eye;
""" + KitTech.NOISE + """
void vertex() {
	lp = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
float waves(vec2 q, float t) {
	return noise2(q * 3.1 + vec2(t * 0.5, t * 0.3)) * 0.6 + noise2(q * 7.3 - vec2(t * 0.6, -t * 0.4)) * 0.3;
}
uniform vec3 centre = vec3(0.0);
void fragment() {
	vec2 q = lp.xz - centre.xz;
	float t = phase * 0.8 + TIME * 0.25;
	float e = 0.03;
	float h0 = waves(q, t);
	vec2 slope = vec2(waves(q + vec2(e, 0.0), t) - h0, waves(q + vec2(0.0, e), t) - h0) / e * (0.022 + 0.035 * act);
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 d = normalize(lp - eye);
	vec3 into = refract(d, n, 0.75);
	// Look down a round shaft, 3.8 m deep.
	float depth = 3.8;
	float ty = depth / max(-into.y, 0.05);
	float a = dot(into.xz, into.xz);
	float b = dot(q, into.xz);
	float c = dot(q, q) - 3.13;
	float tw = (-b + sqrt(max(b * b - a * c, 0.0))) / max(a, 0.0001);
	float s = min(ty, tw);
	vec3 hit = vec3(q.x, 0.0, q.y) + into * s;
	vec3 wall;
	if (tw < ty) {
		vec2 tile = vec2(atan(hit.z, hit.x) * 1.77 * 2.25, hit.y * 2.25);
		vec2 f = abs(fract(tile) - 0.5);
		float line = smoothstep(0.42, 0.48, max(f.x, f.y));
		wall = mix(vec3(0.10, 0.34, 0.48), vec3(0.01, 0.04, 0.08), line) * (0.55 + 0.6 * hash2(floor(tile)));
		float mark = step(0.94, fract(-hit.y / 1.0)) * step(abs(fract(tile.x / 6.0) - 0.5), 0.12);
		wall += vec3(1.0, 0.5, 0.1) * mark * 0.7;
	} else {
		vec2 g = hit.xz * 3.2;
		vec2 f = abs(fract(g) - 0.5);
		float rod = smoothstep(0.40, 0.30, max(f.x, f.y)) * step(length(hit.xz), 1.45);
		float lit = 0.45 + 0.75 * noise1(hash2(floor(g)) * 40.0 + phase * 2.0);
		wall = vec3(0.02, 0.10, 0.20) + vec3(0.10, 0.65, 1.0) * rod * lit * 3.2;
	}
	// Light goes up from the fuel; water swallows red.
	float rise = exp((hit.y + 0.4) * 0.8);
	float web = pow(1.0 - abs(noise2(hit.xz * 3.0 + hit.y * 2.0 + t) * 2.0 - 1.0), 4.0) + pow(1.0 - abs(noise2(hit.xz * 4.0 - t * 1.3 + hit.y) * 2.0 - 1.0), 6.0);
	float power = mix(0.30, 1.25, act);
	vec3 haze = mix(vec3(0.0, 0.02, 0.07), vec3(0.01, 0.24, 0.62), clamp(-hit.y / 3.8, 0.0, 1.0));
	vec3 col = wall * (0.35 + web * 0.5) * (0.25 + 1.1 * (1.0 - clamp(rise, 0.0, 1.0))) * vec3(0.4, 0.95, 1.2);
	col = mix(col, haze, 1.0 - exp(-s * 0.20));
	col *= power * 0.75;
	// The core and its cage are overhead; a glint of it runs over the waves.
	vec3 up = reflect(d, n);
	vec3 orb = vec3(-q.x, 2.1, -q.y);
	float near = length(cross(orb, up));
	float mirror = 0.04 + 0.96 * pow(1.0 - clamp(dot(-d, n), 0.0, 1.0), 5.0);
	col += vec3(0.55, 0.95, 1.0) * (exp(-near * 4.0) * 5.0 + exp(-near * 1.2) * 0.5) * (mirror + 0.06) * power;
	ALBEDO = to_screen(vec3(0.004, 0.02, 0.03));
	EMISSION = to_screen(col);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.05;
	SPECULAR = 0.6;
}
"""

const GRATE := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
uniform float half_width = 0.42;
varying vec3 lp;
varying vec3 eye;
""" + KitTech.NOISE + """
void vertex() {
	lp = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	vec3 d = normalize(lp - eye);
	float pitch = 0.052;
	float bar = abs(fract(lp.z / pitch) - 0.5) * 2.0;
	float cross_ = abs(fract(lp.x / 0.21) - 0.5) * 2.0;
	float e = fwidth(lp.z / pitch) * 2.0;
	float ex = fwidth(lp.x / 0.21) * 2.0;
	float top = max(smoothstep(0.66 - e, 0.66 + e, bar), smoothstep(0.93 - ex, 0.93 + ex, cross_));
	// The bars are 3 cm high: slanted looks see their sides.
	vec3 low = lp + d * (0.03 / max(-d.y, 0.05));
	float side = max(step(0.66, abs(fract(low.z / pitch) - 0.5) * 2.0), step(floor(lp.z / pitch + 0.5), floor(low.z / pitch + 0.5) - 0.5) + step(floor(low.z / pitch + 0.5), floor(lp.z / pitch + 0.5) - 0.5));
	side = mix(side, 0.6, clamp(e * 1.5, 0.0, 1.0));
	float ty = 0.42 / max(-d.y, 0.02);
	float tx = (half_width * sign(d.x) - lp.x) / (abs(d.x) > 0.0001 ? d.x : 0.0001);
	float power = mix(0.22, 1.0, act);
	vec3 col;
	if (ty < tx) {
		vec3 h = lp + d * ty;
		vec2 q = vec2(h.x * 3.0, h.z * 1.1 + phase * 1.1);
		float n = fbm2(q + fbm2(q * 1.7) * 1.2);
		float foam = pow(1.0 - abs(n * 2.0 - 1.0), 8.0);
		float mid = 1.0 - abs(h.x) / half_width;
		col = mix(vec3(0.0, 0.10, 0.30), vec3(0.02, 0.42, 0.95), n) * (0.35 + mid) + vec3(0.5, 0.95, 1.0) * foam * 0.55;
		col *= power * (0.75 + 0.35 * sin(h.z * 1.4 + phase * 3.0));
	} else {
		float y = d.y * tx;
		col = vec3(0.01, 0.16, 0.26) * exp(y * -2.4) * 0.35 * power;
	}
	vec3 below = mix(col, vec3(0.0, 0.03, 0.05) * power, side * 0.85);
	ALBEDO = to_screen(mix(vec3(0.004), vec3(0.075, 0.072, 0.07), top));
	METALLIC = top * 0.7;
	ROUGHNESS = 0.42;
	EMISSION = to_screen(below * (1.0 - top) * 1.05);
}
"""

const VENT := """
shader_type spatial;
render_mode unshaded;
#include "res://core/plain.gdshaderinc"
uniform vec3 tint : source_color;
uniform vec3 centre;
uniform float act = 0.5;
uniform float phase = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	// A round duct that runs back into the wall, lit from somewhere round the bend.
	float r = length(lp.xy - centre.xy) / 0.95;
	float ribs = 0.6 + 0.4 * step(0.35, fract(1.6 / max(r, 0.12)));
	float well = mix(0.10, 1.0, pow(r, 1.6)) * ribs;
	float side = 0.55 + 0.45 * dot(normalize(lp.xy - centre.xy), vec2(0.5, 0.85));
	ALBEDO = to_screen(to_light(tint) * mix(0.25, 1.0, act) * well * side * (0.93 + 0.07 * sin(phase * 40.0)));
}
"""
