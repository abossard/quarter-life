class_name CoreShaft
extends Node3D
## The well in the middle of the keep and what turns in it: the ¼ in its containment beam, rings on chains, the glass crown.
## One light runs up the beam for every agent that works, in the colour of its room.

const S := KeepParts.STOREY
const RAIL_R := 3.75       ## the fence round the emitter
const BEAM := Color(0.36, 0.78, 1.0)
const MAX_PULSES := 48

var storeys := 0

var _turn := Node3D.new()      ## the numeral and its ring
var _numeral: Node3D
var _gimbal := Node3D.new()
var _beam := MeshInstance3D.new()
var _thread := MeshInstance3D.new()
var _rings: Array[Node3D] = []
var _ring_lights: Array[OmniLight3D] = []
var _crown := Node3D.new()
var _fan := Node3D.new()
var _moon := SpotLight3D.new()
var _heart := OmniLight3D.new()
var _pulses := MultiMeshInstance3D.new()
var _pulse_list: Array = []     ## [colour, phase, speed]
var _motes: GPUParticles3D
var _face: StandardMaterial3D
var _clock := 0.0
var _surge := 0.0
var _surge_color := Palette.ORANGE

func build(count: int) -> void:
	name = "Core"
	set_process(false)
	for part: Callable in [_atrium, _emitter, _sculpture, _beams, add_child.bind(_crown), _build_crown, _lights, _particles, set_storeys.bind(count, false), refresh_pulses]:
		part.call()
		await Breath.take()
	set_process(true)

# --- floor of the well ------------------------------------------------------------------------------------------------

func _atrium() -> void:
	var k := MeshKit.new()
	var tile := LevelMats.paving()
	var dark := LevelMats.paving_dark()
	KeepParts.ring_plate(k, tile, KeepParts.rect_rim(Rect2(-5.25, -7.95, 13.2, 15.9)), Vector2.ZERO, 5.6 - 0.36, 0.0, false)
	for z: float in [-7.95, 1.45]:
		KeepParts.floor_rect(k, tile, Rect2(-7.95, z, 2.7, 6.5))
	_disc(k, dark, 5.25, 4.62, 0.0)
	_disc(k, LevelMats.brass(), 4.62, 4.54, 0.004)
	_disc(k, LevelMats.stone("marble_mosaic_tiles", 1.5, Color(0.42, 0.40, 0.44), {"damp": 0.8, "bump": 0.6}), 4.54, 4.0, 0.0)
	_disc(k, LevelMats.brass(), 4.0, 3.94, 0.004)
	_disc(k, LevelMats.hazard(0.3), 3.94, 3.5, 0.004)
	# Rim and wall of the pit.
	k.lathe(LevelMats.steel(), PackedVector2Array([Vector2(3.5, 0.0), Vector2(3.5, 0.1), Vector2(3.3, 0.1), Vector2(3.26, 0.04)]), 48)
	k.push(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	var pit: Array[PackedVector3Array] = []
	for i in 49:
		var a := TAU * i / 48.0
		pit.append(PackedVector3Array([Vector3(cos(a) * 3.3, -1.9, sin(a) * 3.3), Vector3(cos(a) * 3.3, 0.08, sin(a) * 3.3)]))
	k.grid(LevelMats.concrete(), pit, true)
	k.pop()
	_disc(k, LevelMats.grate(), 3.3, 0.0, -1.9)
	# Cable trenches from the pit to the piers, under gratings.
	for i in 8:
		var a := PI * 0.25 * i + PI * 0.125
		k.push(Transform3D(Basis(Vector3.UP, a), Vector3.ZERO))
		k.box(LevelMats.grate(), Vector3(0, 0.006, 5.75), Vector3(0.42, 0.012, 2.2), 0.0)
		for x: float in [-0.23, 0.23]:
			k.box(LevelMats.steel(), Vector3(x, 0.008, 5.75), Vector3(0.05, 0.02, 2.2), 0.005)
		k.pop()
	# Fence.
	for i in 24:
		var a := TAU * i / 24.0
		k.cylinder(LevelMats.steel(), Vector3(cos(a) * RAIL_R, 0, sin(a) * RAIL_R), 0.022, 1.06, 8)
		k.cylinder(LevelMats.steel(), Vector3(cos(a) * RAIL_R, 0, sin(a) * RAIL_R), 0.05, 0.03, 8)
	for y: float in [0.55, 1.06]:
		k.push(Transform3D(Basis.IDENTITY, Vector3(0, y, 0)))
		k.torus(LevelMats.steel() if y < 1.0 else LevelMats.painted(Color(0.95, 0.42, 0.08)), RAIL_R, 0.02 if y < 1.0 else 0.032, 64, 8)
		k.pop()
	# The pit under the lift.
	k.block(LevelMats.grate(), Vector3(-7.95, -0.5, -1.45), Vector3(-5.25, -0.4, 1.45), 0.0)
	k.quad(LevelMats.hazard(0.16), Vector3(-7.95, -0.4, -1.45), Vector3(-5.25, -0.4, -1.45), Vector3(-5.25, 0, -1.45), Vector3(-7.95, 0, -1.45))
	k.quad(LevelMats.hazard(0.16), Vector3(-5.25, -0.4, 1.45), Vector3(-7.95, -0.4, 1.45), Vector3(-7.95, 0, 1.45), Vector3(-5.25, 0, 1.45))
	k.quad(LevelMats.hazard(0.16), Vector3(-5.25, -0.4, -1.45), Vector3(-5.25, -0.4, 1.45), Vector3(-5.25, 0, 1.45), Vector3(-5.25, 0, -1.45))
	k.quad(LevelMats.hazard(0.16), Vector3(-7.95, -0.4, 1.45), Vector3(-7.95, -0.4, -1.45), Vector3(-7.95, 0, -1.45), Vector3(-7.95, 0, 1.45))
	add_child(k.instance("Atrium"))
	var body := StaticBody3D.new()
	body.set_meta("surface", "tile")
	body.collision_mask = 0
	add_child(body)
	for r: Array in [[Vector3(1.375, -0.25, 0), Vector3(13.25, 0.5, 16.2)], [Vector3(-6.65, -0.25, -4.75), Vector3(2.8, 0.5, 6.6)], [Vector3(-6.65, -0.25, 4.75), Vector3(2.8, 0.5, 6.6)], [Vector3(-6.65, -0.65, 0), Vector3(2.8, 0.5, 3.0)]]:
		KeepParts.collide_box(body, r[0], r[1])
	var fence := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = RAIL_R + 0.05
	cyl.height = 3.0
	fence.shape = cyl
	fence.position.y = 1.5
	body.add_child(fence)
	for i in 4:
		var s := KeepSigns.letters("MIND THE QUARTER", "sign", 0.26, LevelMats.paint(Color(0.95, 0.80, 0.55), 0.42), 0.0)
		s.basis = Basis(Vector3.UP, PI * 0.5 * i) * Basis(Vector3.RIGHT, -PI * 0.5)
		s.position = Basis(Vector3.UP, PI * 0.5 * i) * Vector3(0, 0.008, 4.96)
		add_child(s)

static func _disc(k: MeshKit, mat: Material, outer: float, inner: float, y: float) -> void:
	k.lathe(mat, PackedVector2Array([Vector2(outer, y), Vector2(inner, y)]), 64)

func _emitter() -> void:
	var k := MeshKit.new()
	var steel := LevelMats.steel()
	var iron := LevelMats.iron()
	var copper := LevelMats.copper()
	k.lathe(iron, PackedVector2Array([Vector2(2.5, -1.9), Vector2(2.5, -1.5), Vector2(2.2, -1.35), Vector2(1.9, -1.3), Vector2(1.75, -0.2), Vector2(1.95, 0.0), Vector2(1.95, 0.16), Vector2(1.55, 0.3), Vector2(1.25, 0.3), Vector2(1.1, 0.05), Vector2(0.0, -0.1)]), 40)
	for i in 6:
		k.push(Transform3D(Basis.IDENTITY, Vector3(0, -1.12 + i * 0.17, 0)))
		k.torus(copper, 1.86, 0.085, 48, 8)
		k.pop()
	k.lathe(Mats.glow(BEAM, 5.0), PackedVector2Array([Vector2(1.12, 0.1), Vector2(0.9, 0.12), Vector2(0.0, 0.14)]), 32)
	k.lathe(Mats.glow(Palette.ORANGE, 3.0), PackedVector2Array([Vector2(1.97, 0.05), Vector2(1.97, 0.1)]), 48)
	# Eight claws hold the beam.
	for i in 8:
		k.push(Transform3D(Basis(Vector3.UP, TAU * i / 8.0), Vector3.ZERO))
		var arm := PackedVector2Array([Vector2(2.1, -1.5), Vector2(2.75, -1.1), Vector2(3.02, -0.2), Vector2(2.95, 0.7), Vector2(2.55, 1.45), Vector2(1.95, 1.95), Vector2(1.72, 1.98), Vector2(1.80, 1.78), Vector2(2.2, 1.32), Vector2(2.5, 0.62), Vector2(2.55, -0.1), Vector2(2.38, -0.85), Vector2(1.9, -1.2)])
		k.prism(iron, arm, -0.13, 0.13, 0.02)
		var inlay := PackedVector2Array([Vector2(2.86, -0.1), Vector2(2.8, 0.66), Vector2(2.44, 1.36), Vector2(2.36, 1.28), Vector2(2.66, 0.62), Vector2(2.72, -0.1)])
		k.prism(LevelMats.hazard(0.14) if i % 2 == 0 else steel, inlay, -0.142, 0.142)
		k.tube(copper, PackedVector3Array([Vector3(2.98, -0.9, 0.0), Vector3(3.12, 0.1, 0.0), Vector3(3.02, 0.8, 0.0), Vector3(2.62, 1.56, 0.0), Vector3(2.0, 2.06, 0.0)]), 0.035, 6, 0.3)
		k.push(Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(1.76, 1.9, 0)))
		k.sphere(Mats.glow(BEAM, 6.0), Vector3.ZERO, 0.1, 10)
		k.pop()
		k.pop()
	add_child(k.instance("Emitter"))

func _sculpture() -> void:
	_turn.position.y = 5.0
	add_child(_turn)
	_face = LevelMats.neon(Palette.ORANGE, 2.6)
	var k := MeshKit.new()
	KeepSigns.quarter(k, LevelMats.iron(true), 3.5, 0.6, _face)
	_numeral = k.instance("Numeral")
	_turn.add_child(_numeral)
	k = MeshKit.new()
	# The ring: iron outside, a bright groove, brass studs.
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	k.lathe(LevelMats.brass(true), PackedVector2Array([Vector2(2.38, -0.2), Vector2(2.56, -0.2), Vector2(2.6, -0.12), Vector2(2.6, 0.12), Vector2(2.56, 0.2), Vector2(2.38, 0.2), Vector2(2.34, 0.12), Vector2(2.34, -0.12), Vector2(2.38, -0.2)]), 72)
	k.lathe(_face, PackedVector2Array([Vector2(2.612, -0.04), Vector2(2.612, 0.04)]), 72)
	k.lathe(_face, PackedVector2Array([Vector2(2.33, 0.04), Vector2(2.33, -0.04)]), 72)
	for i in 24:
		k.push(Transform3D(Basis(Vector3.UP, TAU * i / 24.0), Vector3.ZERO))
		k.box(LevelMats.iron(true), Vector3(2.47, 0.205, 0), Vector3(0.07, 0.03, 0.07), 0.01)
		k.box(LevelMats.iron(true), Vector3(2.47, -0.205, 0), Vector3(0.07, 0.03, 0.07), 0.01)
		k.pop()
	k.pop()
	# Stays between ring and numeral.
	for a: float in [0.7, 2.44, 3.84, 5.58]:
		var d := Vector3(cos(a), sin(a), 0)
		k.tube(LevelMats.steel(true), PackedVector3Array([d * 1.55, d * 2.36]), 0.035, 6)
	_turn.add_child(k.instance("NumeralRing"))
	add_child(_gimbal)
	_gimbal.position.y = 5.0
	var g := MeshKit.new()
	g.torus(LevelMats.steel(true), 3.05, 0.055, 72, 8)
	g.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	g.torus(LevelMats.copper(), 3.25, 0.04, 72, 8)
	g.pop()
	for i in 12:
		g.push(Transform3D(Basis(Vector3.UP, TAU * i / 12.0), Vector3.ZERO))
		g.box(LevelMats.brass(true), Vector3(3.05, 0, 0), Vector3(0.16, 0.2, 0.12), 0.02)
		g.pop()
	_gimbal.add_child(g.instance("Gimbal"))

func _beams() -> void:
	for b: Array in [[_beam, 1.45, BEAM, 1.5, 1.6], [_thread, 0.36, Color(0.75, 0.93, 1.0), 2.4, 1.2]]:
		var m := ShaderMaterial.new()
		m.shader = preload("res://level/shaders/beam.gdshader")
		m.set_shader_parameter("macro_tex", LevelMats.macro())
		m.set_shader_parameter("color", b[2])
		m.set_shader_parameter("energy", b[3])
		m.set_shader_parameter("edge_power", b[4])
		var mi: MeshInstance3D = b[0]
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("radius", b[1])
		add_child(mi)
	var torus := MeshKit.new()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.albedo_color = Moods.added(Color(3.2, 3.2, 3.2))
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	torus.torus(glow, 1.42, 0.03, 40, 6)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = torus.bake()
	mm.instance_count = MAX_PULSES
	mm.visible_instance_count = 0
	_pulses.multimesh = mm
	_pulses.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pulses)

func _resize_beams() -> void:
	var top := storeys * S + 4.4
	for mi: MeshInstance3D in [_beam, _thread]:
		var k := MeshKit.new()
		var r: float = mi.get_meta("radius")
		k.lathe(null, PackedVector2Array([Vector2(r * 0.9, 0.12), Vector2(r, 1.5), Vector2(r, top)]), 32)
		mi.mesh = k.bake()
		(mi.material_override as ShaderMaterial).set_shader_parameter("top", top * 1.25)
	_pulses.custom_aabb = AABB(Vector3(-2, 0, -2), Vector3(4, top, 4))

# --- rings and crown --------------------------------------------------------------------------------------------------

## A ring at the eye level of a gallery, on four chains.
func _add_ring(i: int) -> void:
	var holder := Node3D.new()
	holder.position.y = i * S + 1.2
	add_child(holder)
	var ring := Node3D.new()
	holder.add_child(ring)
	var k := MeshKit.new()
	var brass := LevelMats.brass(true)
	k.lathe(brass, PackedVector2Array([Vector2(2.7, -0.06), Vector2(3.3, -0.06), Vector2(3.34, -0.02), Vector2(3.34, 0.06), Vector2(3.3, 0.1), Vector2(2.7, 0.1), Vector2(2.66, 0.06), Vector2(2.66, -0.02), Vector2(2.7, -0.06)]), 72)
	k.lathe(Mats.glow(BEAM, 3.0), PackedVector2Array([Vector2(2.655, 0.04), Vector2(2.655, 0.0)]), 72)
	k.lathe(Mats.glow(Palette.ORANGE, 2.2), PackedVector2Array([Vector2(3.35, 0.0), Vector2(3.35, 0.04)]), 72)
	for t in 60:
		k.push(Transform3D(Basis(Vector3.UP, TAU * t / 60.0), Vector3.ZERO))
		var long := t % 5 == 0
		k.box(LevelMats.iron(true), Vector3(3.12 if long else 3.2, 0.105, 0), Vector3(0.3 if long else 0.14, 0.02, 0.025), 0.0)
		if t % 15 == 0:
			k.box(LevelMats.iron(true), Vector3(3.36, 0.02, 0), Vector3(0.22, 0.26, 0.34), 0.03)
		k.pop()
	ring.add_child(k.instance("Ring"))
	for q in 12:
		var a := TAU * q / 12.0
		var l := KeepSigns.letters(["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"][q], "stone", 0.24, LevelMats.iron(true), 0.012)
		l.basis = Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -PI * 0.5)
		l.position = Basis(Vector3.UP, a) * Vector3(0, 0.108, 2.84)
		ring.add_child(l)
	StationPack.weld(ring)
	# Chains up to the frieze of this storey.
	for c in 4:
		var a := PI * 0.25 + PI * 0.5 * c
		var dir := Vector3(sin(a), 0, cos(a))
		holder.add_child(chain(dir * 3.3 + Vector3(0, 0.1, 0), dir * 10.9 + Vector3(0, 5.2, 0), 0.9))
	var light := OmniLight3D.new()
	light.position.y = 0.6
	light.light_color = BEAM.lerp(Color.WHITE, 0.2)
	light.light_energy = 2.4
	light.omni_range = 13.0
	light.omni_attenuation = 1.1
	light.light_volumetric_fog_energy = 0.6
	holder.add_child(light)
	_rings.append(ring)
	_ring_lights.append(light)

## A hanging chain between two points, as one multimesh.
static func chain(from: Vector3, to: Vector3, sag: float) -> MultiMeshInstance3D:
	var link := KeepParts.shared("chain_link", func(k: MeshKit) -> void:
		var path := PackedVector3Array()
		var turns := 8 if Moods.plain() else 12
		for i in turns + 1:
			var a := TAU * i / turns
			path.append(Vector3(cos(a) * 0.052, sin(a) * 0.052 + signf(sin(a)) * 0.045 * absf(sin(a)), 0))
		k.tube(LevelMats.iron(true), path, 0.017, 4 if Moods.plain() else 6, 0.0, false))
	var steps := int(from.distance_to(to) * 1.08 / 0.145)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = link
	mm.instance_count = steps
	var point := func(t: float) -> Vector3: return from.lerp(to, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
	for i in steps:
		var t := (i + 0.5) / steps
		var d: Vector3 = ((point.call(t + 0.01) as Vector3) - (point.call(t - 0.01) as Vector3)).normalized()
		var side := d.cross(Vector3.UP).normalized()
		if side.length() < 0.5:
			side = Vector3.RIGHT
		var b := Basis(side, d, side.cross(d)) * Basis(Vector3.UP, PI * 0.5 * (i % 2))
		mm.set_instance_transform(i, Transform3D(b, point.call(t)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	return mi

## Above the last gallery: a storey of windows, a fan in the glass roof, and the moon.
func _build_crown() -> void:
	var k := MeshKit.new()
	var ashlar := LevelMats.ashlar()
	var trim := LevelMats.trim()
	var iron := LevelMats.iron()
	for side in 4:
		k.push(Transform3D(KeepParts.side_basis(side), Vector3(0, 0, -KeepParts.WELL)))
		# Sill wall and arches in one comb, then the band above.
		k.block(ashlar, Vector3(-8.3, 0, -0.5), Vector3(8.3, 1.2, 0), 0.0)
		var comb := PackedVector2Array([Vector2(-8.3, 1.2)])
		for i in 3:
			comb.append_array(MeshKit.opening(1.5, 3.0, 2.0, 1.2, (i - 1) * 5.2))
		comb.append_array([Vector2(8.3, 1.2), Vector2(8.3, 6.0), Vector2(-8.3, 6.0)])
		k.prism(ashlar, comb, -0.5, 0.0, 0.0, trim)
		for i in 3:
			var x := (i - 1) * 5.2
			k.push(Transform3D(Basis.IDENTITY, Vector3(x, 0, -0.36)))
			k.prism(LevelMats.window(Palette.AMBER, Color(0.32, 0.5, 0.85), 1.3), MeshKit.opening(1.5, 3.0, 2.0, 1.2), -0.02, 0.0, 0.0, null, false)
			k.box(trim, Vector3(0, 2.9, 0.06), Vector3(0.1, 3.6, 0.1), 0.02)
			k.pop()
			k.moulding(trim, MeshKit.opening(1.5, 3.0, 2.0, 1.2, x), PackedVector2Array([Vector2(0, 0), Vector2(0.1, 0), Vector2(0.1, 0.12), Vector2(0, 0.24)]), 0.0)
		k.block(trim, Vector3(-8.3, 1.1, -0.1), Vector3(8.3, 1.25, 0.14), 0.03)
		k.block(trim, Vector3(-8.3, 5.75, -0.1), Vector3(8.3, 6.05, 0.22), 0.04)
		# Rafters of the glass pyramid.
		for i in 7:
			var x := (i - 3) * 2.6
			var reach := 8.0 - absf(x)
			k.tube(iron, PackedVector3Array([Vector3(x, 6.0, 0.0), Vector3(x, 6.0 + reach * 0.5, reach)]), 0.07, 6)
		for h: float in [2.7, 5.4]:
			k.tube(iron, PackedVector3Array([Vector3(-8.0 + h, 6.0 + h * 0.5, h), Vector3(8.0 - h, 6.0 + h * 0.5, h)]), 0.05, 6)
		k.pop()
	# Beams that carry the fan.
	for s: float in [-1.0, 1.0]:
		k.box(iron, Vector3(s * 3.3, 4.6, 0), Vector3(0.3, 0.4, 16.0), 0.03)
		k.box(iron, Vector3(0, 4.6, s * 3.3), Vector3(16.0, 0.4, 0.3), 0.03)
		k.box(LevelMats.hazard(0.2), Vector3(s * 3.3, 4.38, 0), Vector3(0.32, 0.05, 5.0), 0.0)
	k.push(Transform3D(Basis.IDENTITY, Vector3(0, 4.45, 0)))
	k.lathe(LevelMats.steel(), PackedVector2Array([Vector2(3.0, 0.0), Vector2(3.18, -0.08), Vector2(3.18, 0.5), Vector2(3.0, 0.5), Vector2(3.0, 0.0)]), 48)
	k.pop()
	_crown.add_child(k.instance("Crown"))
	var f := MeshKit.new()
	f.lathe(LevelMats.steel(true), PackedVector2Array([Vector2(0.0, -0.3), Vector2(0.4, -0.25), Vector2(0.55, 0.0), Vector2(0.55, 0.3), Vector2(0.0, 0.35)]), 24)
	f.lathe(Mats.glow(BEAM, 5.0), PackedVector2Array([Vector2(0.0, -0.32), Vector2(0.3, -0.29)]), 24)
	for i in 6:
		f.push(Transform3D(Basis(Vector3.UP, TAU * i / 6.0) * Basis(Vector3.RIGHT, 0.42), Vector3(0, 0.05, 0)))
		f.prism(LevelMats.steel(true), PackedVector2Array([Vector2(0.45, -0.16), Vector2(2.92, -0.5), Vector2(2.95, 0.42), Vector2(0.45, 0.2)]), -0.02, 0.02, 0.008)
		f.pop()
	var blades := f.instance("Fan")
	_fan.position.y = 4.68
	_fan.add_child(blades)
	_crown.add_child(_fan)
	_moon.position = Vector3(0, 12.5, 0)
	_moon.rotation.x = -PI * 0.5
	_moon.light_color = Palette.MOON
	_moon.light_energy = 16.0
	_moon.spot_angle = 30.0
	_moon.spot_attenuation = 0.6
	_moon.light_volumetric_fog_energy = 2.2
	Shades.wish(_moon, 1)
	_moon.shadow_caster_mask = 1
	_moon.light_specular = 1.0
	_crown.add_child(_moon)

func _lights() -> void:
	_heart.position.y = 5.0
	_heart.light_color = Color("#FF9A45")
	_heart.light_energy = 5.0
	_heart.omni_range = 19.0
	_heart.omni_attenuation = 1.2
	_heart.light_volumetric_fog_energy = 0.9
	Shades.wish(_heart, 2, Shades.NEVER)
	add_child(_heart)
	var low := OmniLight3D.new()
	low.position.y = 0.9
	low.light_color = BEAM
	low.light_energy = 3.0
	low.omni_range = 9.0
	low.light_volumetric_fog_energy = 1.4
	add_child(low)

func _particles() -> void:
	_motes = GPUParticles3D.new()
	_motes.amount = 220
	_motes.lifetime = 9.0
	_motes.preprocess = 9.0
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	m.emission_ring_axis = Vector3.UP
	m.emission_ring_height = 1.0
	m.emission_ring_radius = 5.5
	m.emission_ring_inner_radius = 0.4
	m.direction = Vector3.UP
	m.spread = 12.0
	m.initial_velocity_min = 0.5
	m.initial_velocity_max = 1.7
	m.gravity = Vector3(0, 0.1, 0)
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.6
	m.turbulence_noise_scale = 3.0
	m.scale_min = 0.4
	m.scale_max = 1.3
	m.color_ramp = SoftSprite.fade(Color(1.0, 0.62, 0.3, 0.9))
	_motes.process_material = m
	_motes.draw_pass_1 = SoftSprite.quad(0.05, 2.5)
	_motes.visibility_aabb = AABB(Vector3(-7, 0, -7), Vector3(14, 20, 14))
	add_child(_motes)

# --- life -------------------------------------------------------------------------------------------------------------

## The well is as high as the keep. With `ceremony` the crown rises where one can see it.
func set_storeys(count: int, ceremony := true) -> void:
	storeys = count
	while _rings.size() < count:
		_add_ring(_rings.size())
	# No ring where the numeral hangs.
	_rings[0].get_parent().visible = false
	_resize_beams()
	_moon.spot_range = count * S + 14.0
	if ceremony:
		create_tween().tween_property(_crown, "position:y", count * S, 6.0).set_trans(Tween.TRANS_QUAD)
	else:
		_crown.position.y = count * S

## One light for every agent that works.
func refresh_pulses() -> void:
	var old := {}
	for p: Array in _pulse_list:
		old[p[3]] = p
	_pulse_list.clear()
	for w in Store.agents():
		if (w["agent"] as Dictionary).get("state", "") != "working" or _pulse_list.size() >= MAX_PULSES:
			continue
		if old.has(w["id"]):
			_pulse_list.append(old[w["id"]])
			continue
		var h := Palette.hash_of(w["id"])
		_pulse_list.append([Looks.accent_of(Store.session(w.get("session", ""))), (h % 1000) / 1000.0, 0.05 + (h % 7) * 0.006, w["id"]])
	_pulses.multimesh.visible_instance_count = _pulse_list.size()

## A wave through the numeral: something happened that everyone should know.
func surge(color: Color) -> void:
	_surge = 1.0
	_surge_color = color

## Which galleries get the light of their ring.
func light_storeys(near: int) -> void:
	for i in _ring_lights.size():
		_ring_lights[i].visible = absi(i - near) <= 1
	_heart.visible = near <= 2

## Nobody sees the numeral from behind, as mirror writing. It turns round in its ring while it stands edge on, where both sides look alike.
func _face_the_eye() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		_numeral.rotation.y = 0.0 if _turn.global_basis.z.dot(cam.global_position - _turn.global_position) >= 0.0 else PI

func _process(delta: float) -> void:
	_clock += delta
	_turn.rotation.y += delta * 0.32
	_face_the_eye()
	_gimbal.rotation = Vector3(sin(_clock * 0.31) * 0.35, _clock * -0.21, cos(_clock * 0.23) * 0.3)
	_fan.rotation.y -= delta * 1.15
	for i in range(1, _rings.size()):
		_rings[i].rotation.y += delta * (0.12 if i % 2 == 0 else -0.09)
	var top := storeys * S + 4.0
	var mm := _pulses.multimesh
	for i in _pulse_list.size():
		var p: Array = _pulse_list[i]
		var t := fposmod(_clock * float(p[2]) * 21.0 / top + float(p[1]), 1.0)
		var s := 1.0 + 0.08 * sin(_clock * 3.0 + i)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(s, 1.0, s)), Vector3(0, 0.6 + t * top, 0)))
		mm.set_instance_color(i, (p[0] as Color) * minf(1.0, sin(t * PI) * 3.0))
	_surge = move_toward(_surge, 0.0, delta * 0.45)
	var breath := 0.9 + 0.1 * sin(_clock * 1.7)
	_face.emission = Palette.ORANGE.lerp(_surge_color, _surge)
	_face.emission_energy_multiplier = Mats.energy(2.6 * breath + _surge * 5.0)
	_heart.light_energy = 5.0 * breath + _surge * 6.0
	_heart.light_color = Color("#FF9A45").lerp(_surge_color, _surge)
