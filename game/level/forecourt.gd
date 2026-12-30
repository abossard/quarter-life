class_name Forecourt
extends Node3D
## Outside: the south front of the keep, its towers, the bridge over the ravine, the square where one arrives, the moor and the moon.
## Drawn only while the person is out here or the castle door is open.

const S := KeepParts.STOREY
const FRONT := 34.4
const BRIDGE := Vector2(35.4, 56.0)      ## from the gate to the square, in z
const BRIDGE_HALF := 3.1
const SQUARE := Vector2(0, 66.0)
const SQUARE_R := 11.5
const OUTDOORS := 1 << 9                 ## render layer that the moon lights
const KEEP_OUT := 1 << 10                ## render layer of the plain walls that keep the moon out of the keep
const MOOD := {"ambient": Color("#2C3D61"), "ambient_energy": 0.75, "fog": Color("#7E96C0"), "fog_density": 0.007, "fog_emission": Color("#0A1322"), "exposure": 1.15}

var _front := Node3D.new()
var _windows := {}          ## "1_S1" -> StandardMaterial3D-like glow of a room behind the front
var _flames: Array = []     ## [light, energy, phase]
var _blink: StandardMaterial3D
var _clock := 0.0
var _storeys := 0

func build(storeys: int) -> void:
	name = "Forecourt"
	_moonlight()
	_bridge()
	await Breath.take()
	_square()
	await Breath.take()
	_land()
	await Breath.take()
	_mist()
	await Breath.take()
	await set_storeys(storeys)

## The front is as high as the keep.
func set_storeys(count: int) -> void:
	if count == _storeys:
		return
	_storeys = count
	# It takes some frames. Until then the old front stands there.
	var old := _front
	_front = Node3D.new()
	_front.hide()
	add_child(_front)
	_windows.clear()
	_flames = _flames.filter(func(f: Array) -> bool: return f[3] == "square")
	_facade()
	await Breath.take()
	_towers()
	await Breath.take()
	_sign()
	_gate_dressing()
	await Breath.take()
	_paint_outdoors(self)
	var wall := BoxMesh.new()
	wall.size = Vector3(28.4, _storeys * S + 13.8, 47.4)
	var block := MeshInstance3D.new()
	block.name = "KeepOut"
	block.mesh = wall
	block.position = Vector3(0, _storeys * S * 0.5 - 7.1, 9.6)
	block.layers = KEEP_OUT
	block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_front.add_child(block)
	_front.show()
	old.queue_free()

func _paint_outdoors(n: Node) -> void:
	for g: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
		g.layers = 1 | OUTDOORS

func _add(k: MeshKit, node_name: String, to: Node3D = self) -> MeshInstance3D:
	var mi := k.instance(node_name)
	to.add_child(mi)
	return mi

func _light(at: Vector3, color: Color, energy: float, reach: float, to: Node3D = self) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.2
	to.add_child(l)
	return l

## Where the moon stands, seen from anywhere.
static func moon_direction() -> Vector3:
	var az := deg_to_rad(39.0)
	var el := deg_to_rad(24.0)
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))

func _moonlight() -> void:
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Palette.MOON
	moon.light_energy = 1.5
	# From behind the keep on the right, where the sky has its moon.
	moon.basis = Basis.looking_at(-moon_direction())
	moon.light_cull_mask = OUTDOORS
	moon.shadow_caster_mask = OUTDOORS | KEEP_OUT
	Shades.wish(moon, 1, 1)
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 90.0
	moon.light_volumetric_fog_energy = 0.6
	add_child(moon)
	# A cold bounce from the sky on the side that the moon does not reach.
	var sky := DirectionalLight3D.new()
	sky.light_color = Color("#6C8CC8")
	sky.light_energy = 0.28
	sky.basis = Basis.looking_at(Vector3(0.35, -0.75, -1.0))
	sky.light_cull_mask = OUTDOORS
	sky.light_volumetric_fog_energy = 0.0
	sky.light_specular = 0.0
	add_child(sky)

# --- the front ------------------------------------------------------------------------------------------------------------

func _facade() -> void:
	var k := MeshKit.new()
	var wall := LevelMats.stone("castle_brick_01", 3.0, Color(0.68, 0.67, 0.72), {"recolor": 0.55, "grime": 0.6, "bump": 1.3, "macro_amount": 0.5})
	var ashlar := LevelMats.stone("medieval_blocks_05", 3.4, Color(0.63, 0.62, 0.66), {"recolor": 0.55, "grime": 0.5, "bump": 1.3, "macro_amount": 0.5})
	var trim := LevelMats.trim()
	var top := _storeys * S
	k.push(Transform3D(Basis.IDENTITY, Vector3(0, 0, FRONT)))
	# Ground floor with the gate; the wall above it in one piece with its windows let in as frames.
	var ground := PackedVector2Array([Vector2(-14.4, -14)])
	ground.append_array(MeshKit.opening(Gatehouse.GATE_HALF, Gatehouse.GATE_SPRING, Gatehouse.GATE_RISE, -14.0))
	ground.append_array([Vector2(14.4, -14), Vector2(14.4, 7.0), Vector2(-14.4, 7.0)])
	k.prism(ashlar, ground, -0.5, 0.0, 0.0, trim, false)
	k.block(wall, Vector3(-14.4, 7.0, -0.8), Vector3(14.4, top + 0.2, -0.1), 0.0)
	# Four orders round the gate.
	for i in 4:
		var o := i * 0.3
		k.moulding(trim, MeshKit.opening(Gatehouse.GATE_HALF + o, Gatehouse.GATE_SPRING, Gatehouse.GATE_RISE + o * 1.1), PackedVector2Array([Vector2(0, 0), Vector2(0.1 + i * 0.11, 0.0), Vector2(0.1 + i * 0.11, 0.16), Vector2(0.03 + i * 0.1, 0.26), Vector2(0, 0.3)]), 0.0)
	# Battered foot.
	for s: float in [-1.0, 1.0]:
		var foot: Array[PackedVector3Array] = [PackedVector3Array([Vector3(s * 3.9, -14, 3.0), Vector3(s * 14.4, -14, 3.0)]), PackedVector3Array([Vector3(s * 3.9, -0.6, 1.0), Vector3(s * 14.4, -0.6, 1.0)]), PackedVector3Array([Vector3(s * 3.9, 1.6, 0.0), Vector3(s * 14.4, 1.6, 0.0)])]
		k.grid(ashlar, foot, s < 0.0)
		k.block(trim, Vector3(s * 3.9, 1.55, -0.1), Vector3(s * 14.4, 1.78, 0.14), 0.04)
	# Buttresses that step back as they climb.
	for x: float in [-10.9, -4.6, 4.6, 10.9]:
		var y := -14.0
		for step: Array in [[4.6, 1.25, 1.3], [9.5, 1.05, 0.95], [top - 2.4, 0.85, 0.6]]:
			var d: float = step[2]
			var w: float = step[1]
			k.block(ashlar, Vector3(x - w * 0.5, y, -0.1), Vector3(x + w * 0.5, step[0], d), 0.04)
			# Weathering: a slope on each set-off.
			var yy: float = step[0]
			var slope: Array[PackedVector3Array] = [PackedVector3Array([Vector3(x - w * 0.5, yy, d), Vector3(x + w * 0.5, yy, d)]), PackedVector3Array([Vector3(x - w * 0.5, yy + 0.75, d - 0.45), Vector3(x + w * 0.5, yy + 0.75, d - 0.45)])]
			k.grid(trim, slope)
			for e: float in [-1.0, 1.0]:
				var a := Vector3(x + e * w * 0.5, yy, d)
				var b := Vector3(x + e * w * 0.5, yy + 0.75, d - 0.45)
				var c := Vector3(x + e * w * 0.5, yy, d - 0.45)
				if e > 0.0:
					k.tri(trim, c, a, b)
				else:
					k.tri(trim, a, c, b)
			y = yy
	# String courses.
	for i in range(1, _storeys + 1):
		k.block(trim, Vector3(-14.4, i * S - 0.12, -0.2), Vector3(14.4, i * S + 0.16, 0.16), 0.05)
	# Windows of the south rooms, two lancets each, lit by who lives there.
	for i in range(1, _storeys):
		for s: float in [-1.0, 1.0]:
			var slot := "S1" if s > 0.0 else "S2"
			var glow := LevelMats.neon(Color(0.05, 0.07, 0.1), 0.35)
			glow.roughness = 0.12
			glow.metallic = 0.5
			_windows["%d_%s" % [i, slot]] = glow
			for q: float in [-1.0, 1.0]:
				_lancet(k, Vector3(s * 7.75 + q * 0.95, i * S + 1.3, -0.1), 0.6, 2.2, 1.0, glow)
			_lancet(k, Vector3(s * 12.65, i * S + 1.7, -0.1), 0.32, 1.6, 0.6, Mats.glow(Color("#FFAE5A"), 0.7 if (i + int(s)) % 2 == 0 else 0.15))
	for s: float in [-1.0, 1.0]:
		for x: float in [6.6, 8.8, 12.6]:
			_lancet(k, Vector3(s * x, 3.0, 0.0), 0.26, 1.3, 0.45, Mats.glow(Color("#FFAE5A"), 0.8 if x == 8.8 else 0.35))
	# The rose over the sign.
	_rose(k, Vector3(0, S + 5.0, -0.1))
	for i in range(2, _storeys):
		for q in 3:
			_lancet(k, Vector3((q - 1) * 2.1, i * S + 1.2, -0.1), 0.72, 2.6 + (0.5 if q == 1 else 0.0), 1.25, Mats.glow(Color("#6FA8E8"), 0.8))
	# Machicolation and battlements.
	for i in 25:
		var x := -14.4 + i * 1.2
		k.box(trim, Vector3(x, top - 0.55, 0.2), Vector3(0.34, 0.8, 0.7), 0.08)
		k.box(trim, Vector3(x, top - 0.15, 0.36), Vector3(0.4, 0.3, 1.0), 0.06)
	k.block(ashlar, Vector3(-14.8, top, -0.6), Vector3(14.8, top + 0.9, 0.9), 0.03)
	k.block(trim, Vector3(-14.9, top + 0.86, -0.7), Vector3(14.9, top + 1.02, 1.0), 0.04)
	for i in 15:
		var x := -14.0 + i * 2.0
		k.block(ashlar, Vector3(x - 0.62, top + 1.0, 0.2), Vector3(x + 0.62, top + 2.1, 0.9), 0.03)
		k.block(trim, Vector3(x - 0.7, top + 2.08, 0.12), Vector3(x + 0.7, top + 2.24, 0.98), 0.05)
	_bolted_on(k, top)
	k.pop()
	_add(k, "Front", _front)
	_donjon(top)

func _lancet(k: MeshKit, at: Vector3, half: float, spring: float, rise: float, glow: Material) -> void:
	var trim := LevelMats.trim()
	var line := MeshKit.opening(half, spring, rise, 0.0, 0.0, 6)
	k.push(Transform3D(Basis.IDENTITY, at))
	k.prism(glow, line, -0.02, 0.03, 0.0, null, false)
	k.moulding(trim, line, PackedVector2Array([Vector2(0, -0.06), Vector2(0.16, -0.06), Vector2(0.22, 0.1), Vector2(0.12, 0.2), Vector2(0, 0.24)]), 0.0)
	k.block(trim, Vector3(-half - 0.26, -0.22, -0.02), Vector3(half + 0.26, 0.0, 0.34), 0.04)
	var iron := LevelMats.iron()
	k.box(iron, Vector3(0, (spring + rise) * 0.5, 0.05), Vector3(0.05, spring + rise, 0.05), 0.0)
	var y := 0.45
	while y < spring + 0.1:
		k.box(iron, Vector3(0, y, 0.05), Vector3(half * 2.0, 0.035, 0.04), 0.0)
		y += 0.5
	k.pop()

func _rose(k: MeshKit, at: Vector3) -> void:
	var trim := LevelMats.trim()
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at))
	k.lathe(Mats.glow(Color("#FF8A1E"), 0.55), PackedVector2Array([Vector2(1.5, 0.02), Vector2(0.0, 0.021)]), 40)
	k.torus(trim, 1.62, 0.17, 48, 8)
	k.torus(trim, 1.95, 0.1, 48, 6)
	k.torus(trim, 0.86, 0.07, 32, 6)
	for i in 12:
		k.push(Transform3D(Basis(Vector3.UP, TAU * i / 12.0), Vector3.ZERO))
		k.box(trim, Vector3(1.2, 0.06, 0), Vector3(0.72, 0.1, 0.07), 0.02)
		k.push(Transform3D(Basis.IDENTITY, Vector3(1.24, 0.06, 0).rotated(Vector3.UP, PI / 12.0)))
		k.torus(trim, 0.2, 0.035, 14, 5)
		k.pop()
		k.pop()
	k.pop()
	k.push(Transform3D(Basis.IDENTITY, at + Vector3(0, 0, 0.12)))
	KeepSigns.quarter(k, LevelMats.iron(), 1.15, 0.1, Mats.glow(Palette.ORANGE, 5.0))
	k.pop()

## Thirty years of research, screwed to a monument.
func _bolted_on(k: MeshKit, top: float) -> void:
	var steel := LevelMats.steel()
	var iron := LevelMats.iron()
	var paint := LevelMats.painted(Color(0.30, 0.36, 0.36))
	# Pipes up the left, cables down the right.
	for i in 3:
		var x := -13.5 + i * 0.32
		k.tube([paint, LevelMats.copper(), paint][i], PackedVector3Array([Vector3(x, -2.0, 0.42), Vector3(x, 5.2, 0.42), Vector3(x + 0.6, 6.3, 0.42), Vector3(x + 0.6, top - 1.6, 0.42), Vector3(x + 0.6, top - 1.2, -0.3)]), 0.12 - i * 0.02, 10, 0.4)
	for y: float in [2.4, 4.6, 9.0, 12.0]:
		k.box(iron, Vector3(-13.0 if y > 6.0 else -13.2, y, 0.3), Vector3(1.3, 0.08, 0.35), 0.01)
	for i in 5:
		var path := PackedVector3Array()
		for j in 16:
			var t := j / 15.0
			path.append(Vector3(9.9 + i * 0.09 + 0.12 * sin(t * 5.0 + i), lerpf(top - 0.6, 2.4, t), 0.1 + 0.04 * (i % 2) + 0.05 * sin(t * 9.0 + i * 2.0)))
		k.tube(LevelMats.rubber() if i % 2 == 0 else LevelMats.painted(Color(0.7, 0.26, 0.05)), path, 0.035, 5, 0.0, false)
	k.box(paint, Vector3(10.05, 1.75, 0.35), Vector3(1.0, 1.4, 0.55), 0.04)
	k.box(LevelMats.hazard(0.16), Vector3(10.05, 1.2, 0.635), Vector3(0.94, 0.2, 0.012), 0.0)
	# Vents and fans.
	for v: Array in [[Vector3(-7.7, 5.9, 0.35), 1.0], [Vector3(7.4, 5.9, 0.35), 0.9]]:
		k.push(Transform3D(Basis.IDENTITY, v[0]))
		k.box(steel, Vector3.ZERO, Vector3(1.5, 1.0, 0.7) * v[1], 0.04)
		k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.36 * v[1])))
		k.torus(iron, 0.38, 0.05, 24, 6)
		for i in 4:
			k.push(Transform3D(Basis(Vector3.UP, PI * 0.25 * i), Vector3.ZERO))
			k.box(iron, Vector3.ZERO, Vector3(0.74, 0.02, 0.03), 0.0)
			k.pop()
		k.pop()
		k.pop()
	# On the roof: dish, mast, tanks.
	k.push(Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, 0.75), Vector3(-8.8, top + 3.9, -1.6)))
	k.lathe(steel, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.9, 0.14), Vector2(1.7, 0.55), Vector2(1.95, 0.8), Vector2(1.95, 0.86), Vector2(1.6, 0.62), Vector2(0.8, 0.22), Vector2(0.0, 0.1)]), 32)
	k.tube(iron, PackedVector3Array([Vector3(1.8, 0.75, 0), Vector3(0, 1.7, 0), Vector3(-1.8, 0.75, 0)]), 0.035, 6)
	k.cylinder(iron, Vector3(0, 1.5, 0), 0.14, 0.36, 10, 0.02)
	k.pop()
	k.cylinder(iron, Vector3(-8.8, top + 0.8, -1.6), 0.14, 3.2, 10)
	var mast := Vector3(8.6, top + 0.8, -2.0)
	for i in 3:
		var a := TAU * i / 3.0
		k.cylinder(iron, mast + Vector3(cos(a), 0, sin(a)) * 0.45, 0.04, 15.0, 6)
	for i in 14:
		for j in 3:
			var a := TAU * j / 3.0
			var b := TAU * (j + 1) / 3.0
			k.tube(iron, PackedVector3Array([mast + Vector3(cos(a) * 0.45, i * 1.05, sin(a) * 0.45), mast + Vector3(cos(b) * 0.45, (i + 1) * 1.05, sin(b) * 0.45)]), 0.02, 4, 0.0, false)
	_blink = LevelMats.neon(Color("#FF2A1A"), 6.0)
	for y: float in [7.4, 15.1]:
		k.sphere(_blink, mast + Vector3(0, y, 0), 0.16, 10)
	k.cylinder(steel, Vector3(4.4, top + 0.6, -3.0), 1.2, 2.8, 20, 0.15)

## The tower over the well, with the beam that leaves it.
func _donjon(top: float) -> void:
	var k := MeshKit.new()
	var ashlar := LevelMats.stone("medieval_blocks_05", 3.4, Color(0.63, 0.62, 0.66), {"recolor": 0.55, "grime": 0.0, "bump": 1.3, "macro_amount": 0.5})
	var trim := LevelMats.trim()
	k.push(Transform3D(Basis(Vector3.UP, PI / 8.0), Vector3(0, top, 2.0)))
	var h := 24.0
	for i in 8:
		k.push(Transform3D(Basis(Vector3.UP, TAU * i / 8.0), Vector3.ZERO))
		k.block(ashlar, Vector3(-3.4, 0, 7.4), Vector3(3.4, h, 8.2), 0.0)
		k.block(trim, Vector3(-3.6, h, 7.2), Vector3(3.6, h + 0.7, 8.7), 0.06)
		for q: float in [-2.4, 0.0, 2.4]:
			k.block(ashlar, Vector3(q - 0.7, h + 0.7, 8.0), Vector3(q + 0.7, h + 2.2, 8.6), 0.03)
		k.pop()
		k.push(Transform3D(Basis(Vector3.UP, TAU * i / 8.0), Vector3(0, 0, 0)))
		_lancet(k, Vector3(0, 9.0, 8.2), 1.1, 8.0, 2.4, Mats.glow(Color("#5FB8F0"), 1.1))
		k.block(trim, Vector3(3.0, 0, 7.4), Vector3(4.0, h + 3.6, 8.9), 0.05)
		k.pop()
	k.pop()
	_add(k, "Donjon", _front)
	var beam := MeshInstance3D.new()
	var b := MeshKit.new()
	b.lathe(null, PackedVector2Array([Vector2(3.0, 0.0), Vector2(3.4, 40.0), Vector2(4.6, 130.0)]), 32)
	beam.mesh = b.bake()
	var m := ShaderMaterial.new()
	m.shader = preload("res://level/shaders/beam.gdshader")
	m.set_shader_parameter("macro_tex", LevelMats.macro())
	m.set_shader_parameter("color", CoreShaft.BEAM)
	m.set_shader_parameter("energy", 0.75)
	m.set_shader_parameter("top", 135.0)
	m.set_shader_parameter("speed", 0.5)
	beam.material_override = m
	beam.position = Vector3(0, top + 20.0, 2.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_front.add_child(beam)

func _towers() -> void:
	var top := _storeys * S
	var k := MeshKit.new()
	var wall := LevelMats.stone("medieval_blocks_05", 3.4, Color(0.63, 0.62, 0.66), {"recolor": 0.55, "grime": 0.0, "bump": 1.3, "macro_amount": 0.5})
	var trim := LevelMats.trim()
	for s: float in [-1.0, 1.0]:
		var r := 3.4
		var high := top + (4.0 if s < 0.0 else 7.0)
		k.push(Transform3D(Basis.IDENTITY, Vector3(s * 16.4, 0, FRONT - 1.0)))
		k.lathe(wall, PackedVector2Array([Vector2(r + 1.8, -14), Vector2(r + 0.5, -1.0), Vector2(r, 1.6), Vector2(r, high)]), 40)
		for y: float in [1.6, S, high - 3.2]:
			k.push(Transform3D(Basis.IDENTITY, Vector3(0, y, 0)))
			k.lathe(trim, PackedVector2Array([Vector2(r, -0.16), Vector2(r + 0.14, -0.1), Vector2(r + 0.18, 0.08), Vector2(r, 0.18)]), 40)
			k.pop()
		# Overhanging head on corbels.
		for i in 24:
			k.push(Transform3D(Basis(Vector3.UP, TAU * i / 24.0), Vector3(0, high, 0)))
			k.box(trim, Vector3(0, -0.45, r + 0.18), Vector3(0.3, 0.9, 0.5), 0.07)
			if i % 2 == 0:
				k.box(wall, Vector3(0, 2.1, r + 0.44), Vector3(0.95, 1.1, 0.4), 0.03)
			k.pop()
		k.push(Transform3D(Basis.IDENTITY, Vector3(0, high, 0)))
		k.lathe(wall, PackedVector2Array([Vector2(r, -0.05), Vector2(r + 0.6, 0.0), Vector2(r + 0.6, 1.6), Vector2(r + 0.3, 1.6), Vector2(r + 0.2, 1.0)]), 40)
		k.lathe(trim, PackedVector2Array([Vector2(r + 0.6, -0.02), Vector2(r + 0.7, 0.05), Vector2(r + 0.7, 0.22), Vector2(r + 0.6, 0.28)]), 40)
		# Slate cone with a lamp under its eaves.
		k.lathe(LevelMats.roof(), PackedVector2Array([Vector2(r + 0.35, 2.55), Vector2(r * 0.62, 5.6), Vector2(r * 0.3, 8.6), Vector2(0.05, 11.6)]), 28)
		k.lathe(LevelMats.wood(), PackedVector2Array([Vector2(0.0, 2.7), Vector2(r + 0.35, 2.55)]), 28)
		for i in 8:
			k.push(Transform3D(Basis(Vector3.UP, TAU * (i + 0.5) / 8.0), Vector3.ZERO))
			k.box(LevelMats.wood(), Vector3(0, 1.8, r - 0.1), Vector3(0.2, 1.7, 0.2), 0.02)
			k.pop()
		k.cylinder(LevelMats.brass(), Vector3(0, 11.4, 0), 0.05, 1.6, 6)
		k.sphere(LevelMats.brass(), Vector3(0, 11.7, 0), 0.18, 10)
		k.pop()
		# Slits with light, winding up as the stair does.
		var y := 3.0
		var n := 0
		while y < high - 2.0:
			var a := -0.9 + fposmod(n * 0.62, 1.8)
			k.push(Transform3D(Basis(Vector3.UP, a), Vector3.ZERO))
			_lancet(k, Vector3(0, y, r - 0.02), 0.16, 1.1, 0.3, Mats.glow(Color("#FFB45E"), 1.5 if n % 3 != 1 else 0.2))
			k.pop()
			y += 2.6
			n += 1
		k.pop()
		_light(Vector3(s * 16.4, high + 1.4, FRONT - 1.0), Color("#FFB45E"), 3.0, 8.0, _front)
	_add(k, "Towers", _front)

func _sign() -> void:
	var y := S + 1.15
	var k := MeshKit.new()
	var iron := LevelMats.iron()
	var steel := LevelMats.steel()
	var z := FRONT + 1.2
	# A truss that carries the letters.
	for q: float in [-0.95, 0.35, 1.45]:
		k.box(iron, Vector3(0, y + q, z - 0.12), Vector3(10.6, 0.07, 0.07), 0.01)
	for i in 10:
		var x := -5.2 + i * 1.1555
		k.box(iron, Vector3(x, y + 0.25, z - 0.12), Vector3(0.05, 2.45, 0.05), 0.01)
		if i < 9:
			k.tube(iron, PackedVector3Array([Vector3(x, y - 0.95, z - 0.14), Vector3(x + 1.1555, y + 0.35, z - 0.14)]), 0.016, 4, 0.0, false)
	for x: float in [-3.6, -1.3, 1.3, 3.6]:
		k.tube(steel, PackedVector3Array([Vector3(x, y + 1.45, z - 0.12), Vector3(x, y + 1.9, FRONT - 0.1)]), 0.03, 5)
		k.tube(steel, PackedVector3Array([Vector3(x, y - 0.95, z - 0.12), Vector3(x, y - 1.0, FRONT - 0.1)]), 0.03, 5)
	_add(k, "Truss", _front)
	var hot := LevelMats.neon(Color("#FFB45A"), 3.4)
	var orange := LevelMats.neon(Palette.ORANGE, 3.6)
	for l: Array in [["THE MULTIPLEX", "stone", 1.65, hot, 0.98, 10.4], ["RESEARCH KEEP", "sign", 1.25, orange, -0.42, 9.6]]:
		var back := KeepSigns.letters(l[0], l[1], l[2], iron, 0.22, l[5])
		back.position = Vector3(0, y + float(l[4]), z)
		_front.add_child(back)
		var face := KeepSigns.letters(l[0], l[1], l[2], l[3], 0.04, l[5])
		face.position = Vector3(0, y + float(l[4]), z + 0.13)
		_front.add_child(face)
	_light(Vector3(-2.4, y + 0.3, z + 1.7), Color("#FF9A3C"), 2.4, 6.5, _front)
	_light(Vector3(2.4, y + 0.3, z + 1.7), Color("#FF9A3C"), 2.4, 6.5, _front)

## Braziers, statues, lamps that light the front from below.
func _gate_dressing() -> void:
	for s: float in [-1.0, 1.0]:
		_brazier(Vector3(s * 4.0, 0.0, FRONT + 2.6), _front, "front")
		var spot := SpotLight3D.new()
		spot.position = Vector3(s * 7.8, -1.5, FRONT + 5.5)
		spot.basis = Basis.looking_at(Vector3(s * 0.12, 1.0, -0.42))
		spot.light_color = Color("#FF9F50")
		spot.light_energy = 26.0
		spot.spot_range = 34.0
		spot.spot_angle = 36.0
		spot.spot_attenuation = 0.8
		spot.light_volumetric_fog_energy = 1.2
		_front.add_child(spot)
		var tower := SpotLight3D.new()
		tower.position = Vector3(s * 19.0, -4.0, FRONT + 7.0)
		tower.basis = Basis.looking_at(Vector3(-s * 0.22, 1.0, -0.5))
		tower.light_color = Color("#6FA0E8")
		tower.light_energy = 18.0
		tower.spot_range = 38.0
		tower.spot_angle = 26.0
		tower.spot_attenuation = 0.8
		_front.add_child(tower)
		var k := MeshKit.new()
		var trim := LevelMats.trim()
		k.box(LevelMats.ashlar(), Vector3(s * 4.0, 0.25, FRONT + 1.25), Vector3(1.0, 1.7, 1.0), 0.05)
		k.box(trim, Vector3(s * 4.0, 1.14, FRONT + 1.25), Vector3(1.16, 0.16, 1.16), 0.05)
		_add(k, "Pedestal", _front)
		var lion := Props.make("lion_head")
		lion.position = Vector3(s * 4.0, 1.22, FRONT + 1.25)
		lion.scale = Vector3.ONE * 2.6
		lion.rotation.y = -s * 0.2
		_front.add_child(lion)

func _brazier(at: Vector3, to: Node3D, tag: String) -> void:
	var k := MeshKit.new()
	var iron := LevelMats.iron()
	k.push(Transform3D(Basis.IDENTITY, at))
	k.lathe(iron, PackedVector2Array([Vector2(0.12, 0.98), Vector2(0.34, 1.05), Vector2(0.44, 1.32), Vector2(0.47, 1.34), Vector2(0.47, 1.28), Vector2(0.40, 1.24), Vector2(0.0, 1.2)]), 16)
	k.lathe(Mats.glow(Color("#FF5A14"), 2.0), PackedVector2Array([Vector2(0.40, 1.25), Vector2(0.2, 1.31), Vector2(0.0, 1.33)]), 12)
	for i in 3:
		var a := TAU * i / 3.0
		var d := Vector3(cos(a), 0, sin(a))
		k.tube(iron, PackedVector3Array([d * 0.46, d * 0.16 + Vector3(0, 0.6, 0), d * 0.36 + Vector3(0, 1.3, 0)]), 0.028, 6, 0.3)
	k.push(Transform3D(Basis.IDENTITY, Vector3(0, 0.55, 0)))
	k.torus(iron, 0.19, 0.015, 16, 5)
	k.pop()
	k.pop()
	_add(k, "Brazier", to)
	flame(at + Vector3(0, 1.22, 0), 0.95, to)
	var l := _light(at + Vector3(0, 1.9, 0), Color("#FF8A35"), 5.5, 10.0, to)
	l.light_volumetric_fog_energy = 1.6
	_flames.append([l, 5.5, at.x * 1.7 + at.z, tag])
	var sparks := GPUParticles3D.new()
	sparks.amount = 14
	sparks.lifetime = 2.4
	sparks.position = at + Vector3(0, 1.4, 0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.2
	m.direction = Vector3.UP
	m.spread = 18.0
	m.initial_velocity_min = 0.8
	m.initial_velocity_max = 1.8
	m.gravity = Vector3(0.15, 0.3, 0)
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.2
	m.color_ramp = SoftSprite.fade(Color(1.0, 0.55, 0.2, 1.0))
	sparks.process_material = m
	sparks.draw_pass_1 = SoftSprite.quad(0.035, 5.0)
	to.add_child(sparks)

## Fire that always turns to the camera. Size is its height.
static func flame(at: Vector3, size: float, to: Node3D) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.35)
	q.center_offset = Vector3(0, 0.6, 0)
	var m := ShaderMaterial.new()
	m.shader = LevelMats.FLAME
	m.set_shader_parameter("macro_tex", LevelMats.macro())
	m.set_shader_parameter("seed", fposmod(at.x * 0.37 + at.z * 0.73, 1.0))
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = at
	mi.scale = Vector3.ONE * size
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 1.0
	to.add_child(mi)
	return mi

# --- bridge and square ------------------------------------------------------------------------------------------------------

func _bridge() -> void:
	var k := MeshKit.new()
	var stone := LevelMats.stone("medieval_blocks_05", 2.6, Color(0.62, 0.61, 0.66), {"recolor": 0.55, "grime": 0.0, "bump": 1.3, "macro_amount": 0.5})
	var trim := LevelMats.trim()
	var cobble := LevelMats.stone("cobblestone_floor_08", 2.6, Color(0.50, 0.51, 0.56), {"damp": 1.0, "bump": 1.4})
	KeepParts.floor_rect(k, cobble, Rect2(-BRIDGE_HALF - 0.1, 34.4, BRIDGE_HALF * 2.0 + 0.2, 23.0))
	# Two wheel tracks of slabs.
	for s: float in [-1.0, 1.0]:
		for i in 19:
			k.block(LevelMats.stone("large_grey_tiles", 2.0, Color(0.36, 0.37, 0.41), {"damp": 1.0}), Vector3(s * 0.95 - 0.3, -0.05, 34.8 + i * 1.18), Vector3(s * 0.95 + 0.3, 0.014, 35.9 + i * 1.18), 0.012)
	for s: float in [-1.0, 1.0]:
		k.push(Transform3D(Basis(Vector3.UP, PI * 0.5 * s), Vector3(s * (BRIDGE_HALF + 0.45), 0, 0)))
		# Side seen from the ravine: three arches. x runs along the bridge.
		var a := -56.6 if s > 0.0 else 34.0
		var b := -34.0 if s > 0.0 else 56.6
		var side := PackedVector2Array([Vector2(a, -20)])
		for i in 3:
			side.append_array(MeshKit.opening(2.7, -6.2, 3.6, -20.0, a + 4.4 + i * 6.9))
		side.append_array([Vector2(b, -20), Vector2(b, 0.0), Vector2(a, 0.0)])
		k.prism(stone, side, -0.5, 0.0, 0.0, trim)
		k.block(trim, Vector3(a + 1.2, -0.08, -0.5), Vector3(b - 0.2, 0.12, 0.12), 0.03)
		k.pop()
		# Parapet: wall with a coping, broken by posts.
		k.block(stone, Vector3(s * BRIDGE_HALF, 0.0, 36.6), Vector3(s * (BRIDGE_HALF + 0.42), 0.86, 56.2), 0.0)
		k.block(trim, Vector3(s * (BRIDGE_HALF - 0.05), 0.84, 36.6), Vector3(s * (BRIDGE_HALF + 0.47), 0.99, 56.2), 0.04)
		for i in 5:
			var z := 37.4 + i * 4.6
			k.box(stone, Vector3(s * (BRIDGE_HALF + 0.21), 0.6, z), Vector3(0.66, 1.2, 0.66), 0.03)
			k.box(trim, Vector3(s * (BRIDGE_HALF + 0.21), 1.24, z), Vector3(0.8, 0.12, 0.8), 0.04)
			if i % 2 == 0:
				_lamp_post(k, Vector3(s * (BRIDGE_HALF + 0.21), 1.3, z))
	_add(k, "Bridge")

func _lamp_post(k: MeshKit, at: Vector3) -> void:
	var iron := LevelMats.iron()
	k.lathe_at(iron, at, PackedVector2Array([Vector2(0.16, 0), Vector2(0.16, 0.06), Vector2(0.07, 0.2), Vector2(0.045, 0.4), Vector2(0.045, 1.5), Vector2(0.09, 1.55), Vector2(0.05, 1.62)]), 10)
	var y := at + Vector3(0, 1.62, 0)
	k.box(iron, y + Vector3(0, 0.02, 0), Vector3(0.3, 0.04, 0.3), 0.01)
	k.box(iron, y + Vector3(0, 0.46, 0), Vector3(0.36, 0.05, 0.36), 0.015)
	k.lathe_at(iron, y + Vector3(0, 0.48, 0), PackedVector2Array([Vector2(0.2, 0), Vector2(0.06, 0.18), Vector2(0.03, 0.3), Vector2(0, 0.32)]), 4)
	for a in 4:
		var d := Vector3(cos(a * PI * 0.5 + PI * 0.25), 0, sin(a * PI * 0.5 + PI * 0.25)) * 0.18
		k.box(iron, y + d + Vector3(0, 0.24, 0), Vector3(0.022, 0.42, 0.022), 0.0)
	k.sphere(Mats.glow(Color("#FFC27A"), 7.0), y + Vector3(0, 0.22, 0), 0.075, 10)
	_light(y + Vector3(0, 0.3, 0), Color("#FFB066"), 2.6, 7.0)

func _square() -> void:
	var k := MeshKit.new()
	var cobble := LevelMats.stone("cobblestone_floor_08", 2.6, Color(0.50, 0.51, 0.56), {"damp": 1.0, "bump": 1.4})
	var stone := LevelMats.stone("medieval_blocks_05", 2.6, Color(0.62, 0.61, 0.66), {"recolor": 0.55, "grime": 0.0, "bump": 1.3, "macro_amount": 0.5})
	var trim := LevelMats.trim()
	k.push(Transform3D(Basis.IDENTITY, Vector3(SQUARE.x, 0, SQUARE.y)))
	k.lathe(cobble, PackedVector2Array([Vector2(SQUARE_R + 0.4, 0.0), Vector2(2.6, 0.0)]), 48)
	k.lathe(LevelMats.paving_dark(), PackedVector2Array([Vector2(2.6, 0.0), Vector2(0.0, 0.001)]), 40)
	k.lathe(LevelMats.brass(), PackedVector2Array([Vector2(2.62, 0.006), Vector2(2.5, 0.006)]), 48)
	# Wall round the square, open to the bridge (north) and to the road, which has a gate (south).
	for part: Array in [[0.24, PI - 0.3], [PI + 0.3, TAU - 0.24]]:
		var from: float = part[0]
		var to: float = part[1]
		k.lathe(stone, PackedVector2Array([Vector2(SQUARE_R + 0.4, -1.5), Vector2(SQUARE_R + 0.4, 1.0), Vector2(SQUARE_R, 1.0), Vector2(SQUARE_R, 0.0)]), 30, from, to)
		k.lathe(trim, PackedVector2Array([Vector2(SQUARE_R - 0.08, 0.98), Vector2(SQUARE_R + 0.48, 0.98), Vector2(SQUARE_R + 0.48, 1.1), Vector2(SQUARE_R + 0.2, 1.18), Vector2(SQUARE_R - 0.08, 1.1), Vector2(SQUARE_R - 0.08, 0.98)]), 30, from, to)
	k.pop()
	# Gate piers to the road.
	for s: float in [-1.0, 1.0]:
		k.box(stone, Vector3(s * 2.3, 1.4, 77.2), Vector3(1.1, 3.4, 1.1), 0.05)
		k.box(trim, Vector3(s * 2.3, 3.16, 77.2), Vector3(1.4, 0.2, 1.4), 0.06)
		k.sphere(trim, Vector3(s * 2.3, 3.62, 77.2), 0.38, 16)
	_add(k, "Square")
	var gate := Props.make("large_iron_gate")
	gate.position = Vector3(0, 0, 77.2)
	gate.scale = Vector3(1.2, 1.05, 1.2)
	add_child(gate)
	_brazier(Vector3(-5.2, 0, 57.8), self, "square")
	_brazier(Vector3(5.2, 0, 57.8), self, "square")
	for s: float in [-1.0, 1.0]:
		var c := Props.make("cannon_01")
		c.position = Vector3(s * 7.4, 0, 58.9)
		c.rotation.y = PI + s * -0.25
		add_child(c)
	_bus_stop(Vector3(8.2, 0, 69.4), -2.3)
	for p: Array in [["wooden_military_crate", Vector3(-8.6, 0, 70.0), 0.7], ["wooden_military_crate", Vector3(-8.5, 0.465, 70.1), 0.9], ["wooden_crate_02", Vector3(-7.6, 0, 71.0), 0.2], ["barrel_03", Vector3(-9.2, 0, 68.6), 0.0], ["barrel_01", Vector3(-9.0, 0, 67.8), 1.0], ["portable_generator", Vector3(-8.2, 0, 66.9), 1.4]]:
		var n := Props.make(p[0])
		n.position = p[1]
		n.rotation.y = p[2]
		add_child(n)
	var board := Props.make("standing_chalkboard_01")
	board.position = Vector3(2.5, 0, 59.6)
	board.rotation.y = -0.35
	board.scale = Vector3.ONE * 1.15
	add_child(board)
	var chalk := KeepSigns.label("WELCOME.\nYOU ARE\nEARLY, OR\nVERY LATE.\n- - -\nTODAY:\nMORE OF\nTHE SAME", "crt", 0.14, Color("#D9DDD2") * 0.9, true, 0.6)
	chalk.position = Vector3(0.014, 0.86, 0.235)
	chalk.rotation.x = -0.21
	board.add_child(chalk)
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_mask = 0
	body.set_meta("surface", "stone")
	add_child(body)
	KeepParts.collide_box(body, Vector3(0, -0.5, 58.0), Vector3(30.0, 1.0, 47.2))
	# Higher than anyone jumps: nobody ends in the ravine.
	for s: float in [-1.0, 1.0]:
		KeepParts.collide_box(body, Vector3(s * (BRIDGE_HALF + 0.3), 2.0, 45.8), Vector3(0.6, 4.0, 22.0))
		KeepParts.collide_box(body, Vector3(s * 4.0, 1.0, FRONT + 1.25), Vector3(1.2, 4.0, 1.2))
	for i in 36:
		var a := TAU * i / 36.0
		if absf(wrapf(a, -PI, PI)) > PI - 0.24:
			continue
		var d := Vector3(sin(a), 0, cos(a))
		KeepParts.collide_box(body, Vector3(0, 2.0, SQUARE.y) + d * (SQUARE_R + 0.2), Vector3(2.2, 4.0, 0.5), Basis(Vector3.UP, a))
	for c: Array in [[Vector3(-7.4, 0.5, 58.9), Vector3(1.4, 1.0, 2.2)], [Vector3(7.4, 0.5, 58.9), Vector3(1.4, 1.0, 2.2)], [Vector3(-8.6, 0.6, 69.3), Vector3(2.4, 1.2, 4.6)], [Vector3(-5.2, 0.7, 57.8), Vector3(0.9, 1.4, 0.9)], [Vector3(5.2, 0.7, 57.8), Vector3(0.9, 1.4, 0.9)], [Vector3(-4.0, 0.7, 37.0), Vector3(0.9, 1.4, 0.9)], [Vector3(4.0, 0.7, 37.0), Vector3(0.9, 1.4, 0.9)], [Vector3(2.5, 0.7, 59.6), Vector3(0.9, 1.5, 0.7)]]:
		KeepParts.collide_box(body, c[0], c[1])

func _bus_stop(at: Vector3, turn: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = turn
	add_child(n)
	var k := MeshKit.new()
	var steel := LevelMats.painted(Color(0.24, 0.30, 0.31))
	for x: float in [-1.5, 1.5]:
		for z: float in [-0.6, 0.5]:
			k.box(steel, Vector3(x, 1.25, z), Vector3(0.09, 2.5, 0.09), 0.012)
	k.box(steel, Vector3(0, 2.55, -0.05), Vector3(3.5, 0.12, 1.6), 0.03)
	k.box(Mats.glow(Color("#CFE4FF"), 3.5), Vector3(0, 2.47, -0.05), Vector3(1.6, 0.03, 0.12), 0.0)
	k.box(LevelMats.stone("green_metal_rust", 1.5, Color(0.5, 0.52, 0.5), {}), Vector3(0, 1.3, -0.62), Vector3(3.0, 2.2, 0.03), 0.0)
	k.box(LevelMats.wood(), Vector3(0, 0.46, -0.3), Vector3(2.6, 0.06, 0.42), 0.015)
	for x: float in [-1.0, 1.0]:
		k.box(steel, Vector3(x, 0.22, -0.3), Vector3(0.08, 0.44, 0.36), 0.01)
	k.cylinder(steel, Vector3(2.2, 0, 0.6), 0.04, 2.9, 8)
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(2.2, 2.75, 0.62)))
	k.cylinder(LevelMats.painted(Color(0.85, 0.36, 0.05)), Vector3.ZERO, 0.33, 0.04, 28, 0.01)
	k.pop()
	k.box(Mats.plain(Color("#E6DDC4"), 0.9), Vector3(-0.7, 1.55, -0.595), Vector3(0.7, 0.95, 0.01), 0.0)
	_add(k, "Shelter", n)
	var disc := KeepSigns.label("NIGHT\nBUS ¼", "crt", 0.2, Color("#160F08"))
	disc.position = Vector3(2.2, 2.75, 0.665)
	n.add_child(disc)
	var table := KeepSigns.label("DEPARTURES\n\n00:15  DELAYED\n01:15  DELAYED\n02:15  IN SPIRIT\n03:15  NO\n\nSERVICE RESUMES\nWHEN IT IS WORTH IT", "crt", 0.072, Color("#1D1A16"))
	table.position = Vector3(-0.7, 1.55, -0.585)
	n.add_child(table)
	var l := _light(Vector3(0, 2.2, 0.1), Color("#CFE4FF"), 2.6, 5.5, n)
	l.light_volumetric_fog_energy = 1.5
	var body := StaticBody3D.new()
	body.collision_mask = 0
	KeepParts.collide_box(body, Vector3(0, 1.3, -0.45), Vector3(3.2, 2.6, 0.5))
	KeepParts.collide_box(body, Vector3(-1.5, 1.3, 0.5), Vector3(0.15, 2.6, 0.15))
	KeepParts.collide_box(body, Vector3(1.5, 1.3, 0.5), Vector3(0.15, 2.6, 0.15))
	n.add_child(body)

# --- land -------------------------------------------------------------------------------------------------------------------

static func _ground_height(noise: FastNoiseLite, x: float, z: float) -> float:
	# Distance to the rock that carries the keep.
	var dx := maxf(absf(x) - 21.0, 0.0)
	var dz := maxf(maxf(-41.0 - z, z - 35.0), 0.0)
	var d := Vector2(dx, dz).length()
	var rock := lerpf(-0.6, -20.0, smoothstep(0.0, 4.5, d + noise.get_noise_2d(x * 3.0, z * 3.0) * 2.0))
	var far := smoothstep(15.0, 22.5, d + noise.get_noise_2d(x * 2.0, z * 2.0) * 3.0)
	var to_square := Vector2(x, z - SQUARE.y).length()
	var hills := maxf(d - 26.0, 0.0)
	var land := -1.3 + noise.get_noise_2d(x * 0.8, z * 0.8) * 2.2 + hills * 0.16 * (0.6 + noise.get_noise_2d(x * 0.35 + 90.0, z * 0.35)) + pow(hills * 0.02, 2.0) * 6.0
	land = lerpf(-0.35, land, smoothstep(SQUARE_R + 1.0, SQUARE_R + 9.0, to_square))
	return lerpf(rock, land, far)

func _land() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.03
	noise.fractal_octaves = 3
	var k := MeshKit.new()
	var moor := LevelMats.stone("mossy_stone_wall", 7.0, Color(0.22, 0.26, 0.24), {"recolor": 0.6, "macro_amount": 0.8, "bump": 1.6})
	var rows: Array[PackedVector3Array] = []
	const N := 110
	for i in N:
		var row := PackedVector3Array()
		# Finer near the keep and the bridge.
		var u := i / float(N - 1) * 2.0 - 1.0
		var z := 30.0 + signf(u) * (absf(u) * 55.0 + pow(absf(u), 3.0) * 115.0)
		for j in N:
			var v := j / float(N - 1) * 2.0 - 1.0
			var x := signf(v) * (absf(v) * 50.0 + pow(absf(v), 3.0) * 120.0)
			row.append(Vector3(x, _ground_height(noise, x, z), z))
		rows.append(row)
	k.grid(moor, rows, true)
	_add(k, "Moor")
	# Pines, black against the sky.
	var pine := MeshKit.new()
	var needles := LevelMats.stone("mossy_stone_wall", 1.6, Color(0.07, 0.10, 0.09), {"recolor": 0.8, "bump": 1.5})
	pine.lathe(LevelMats.wood(), PackedVector2Array([Vector2(0.16, -0.5), Vector2(0.12, 1.4)]), 6)
	for t in 5:
		var y := 0.9 + t * 1.05
		var r := 1.55 - t * 0.27
		pine.push(Transform3D(Basis(Vector3.UP, t * 1.3), Vector3.ZERO))
		pine.lathe(needles, PackedVector2Array([Vector2(r, y - 0.25), Vector2(r * 0.5, y + 0.6), Vector2(0.05, y + 1.7)]), 7)
		pine.lathe(needles, PackedVector2Array([Vector2(0.1, y + 0.1), Vector2(r, y - 0.25)]), 7)
		pine.pop()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = pine.bake()
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var places: Array[Transform3D] = []
	while places.size() < 420:
		var a := rng.randf() * TAU
		var r := rng.randf_range(16.0, 95.0)
		var x := sin(a) * r
		var z := SQUARE.y + cos(a) * r
		var h := _ground_height(noise, x, z)
		if h < -3.5 or (absf(x) < 26.0 and z < 40.0) or (absf(x) < 5.0 and z > 60.0 and z < 96.0) or noise.get_noise_2d(x * 1.4, z * 1.4 + 40.0) < -0.05:
			continue
		var s := rng.randf_range(0.9, 2.1)
		places.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.4), s)), Vector3(x, h, z)))
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
	var trees := MultiMeshInstance3D.new()
	trees.name = "Pines"
	trees.multimesh = mm
	add_child(trees)

## Mist that lies in the ravine and drifts past the arches of the bridge.
func _mist() -> void:
	var p := GPUParticles3D.new()
	p.name = "Mist"
	p.amount = 46
	p.lifetime = 26.0
	p.preprocess = 26.0
	p.position = Vector3(0, -7.5, 47.0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(42, 2.6, 8)
	m.direction = Vector3(1, 0, 0)
	m.spread = 20.0
	m.initial_velocity_min = 0.2
	m.initial_velocity_max = 0.7
	m.gravity = Vector3.ZERO
	m.scale_min = 0.7
	m.scale_max = 1.5
	m.color_ramp = SoftSprite.fade(Color(0.42, 0.54, 0.78, 0.17))
	p.process_material = m
	var q: QuadMesh = SoftSprite.quad(17.0).duplicate()
	var mat: StandardMaterial3D = (q.material as StandardMaterial3D).duplicate()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.proximity_fade_distance = 5.0
	q.material = mat
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-60, -14, -20), Vector3(120, 26, 40))
	add_child(p)

# --- life -------------------------------------------------------------------------------------------------------------------

## Lights a south window in the colour of the session behind it.
func set_window(storey: int, slot: String, color: Color, lit: bool) -> void:
	var m: StandardMaterial3D = _windows.get("%d_%s" % [storey, slot])
	if m:
		m.emission = color.lerp(Color("#FFC27A"), 0.35) if lit else Color(0.05, 0.07, 0.1)
		m.emission_energy_multiplier = Mats.energy(1.5 if lit else 0.35)

func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	for f: Array in _flames:
		var n := sin(_clock * 11.0 + f[2]) * 0.5 + sin(_clock * 17.3 + f[2] * 2.0) * 0.3 + sin(_clock * 5.1 + f[2]) * 0.4
		(f[0] as OmniLight3D).light_energy = float(f[1]) * (1.0 + 0.16 * n)
	if _blink:
		_blink.emission_energy_multiplier = Mats.energy(7.0 if fmod(_clock, 1.8) < 0.35 else 0.2)
