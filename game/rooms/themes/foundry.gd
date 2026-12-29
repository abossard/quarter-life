extends RoomTheme
## A foundry in an old brick hall. The furnace has a face, the crane carries the name of the room, and it casts quarters.
##
## The crane runs one long loop: tap the furnace, pour the mould, tour the hall, come back. The room's activity sets the pace.

const Kit := preload("res://rooms/kit_tech.gd")
const EMBER := Color("#FF7E30")
const STEEL := Color("#A9C6EE")
const LOOP := 60.0
## Lowest point of the ladle while it is over people's heads.
const CLEAR := 2.6
## The furnace is modelled at man height and then enlarged.
const BIG := 1.36

var _pulse := Kit.Pulse.new()
var _dials: Kit.Cards
var _lamps: Kit.Cards
var _bridge: Node3D
var _trolley: Node3D
var _ropes: Node3D
var _hook: Node3D
var _bucket: Node3D
var _pour: MeshInstance3D
var _tap: MeshInstance3D
var _ladle_light: OmniLight3D
var _melt: ShaderMaterial
var _emblem: ShaderMaterial
var _ladle_melt: ShaderMaterial
var _wheel: Node3D
var _chuck: Node3D
var _ram: Node3D
var _hit: GPUParticles3D
var _hit_light: OmniLight3D
var _splash: GPUParticles3D
var _coal: ShaderMaterial
var _grind: GPUParticles3D
var _turnings: GPUParticles3D
var _embers: GPUParticles3D
var _steam: GPUParticles3D
var _fire_light: OmniLight3D
var _chains: Array[Node3D] = []
var _names: Array[Array] = []   ## for each side of the crane [name, small line, middle of the board]
var _name_wide := 0.0
var _load := Load.new()
var _time := 0.0
var _rail := 4.35
var _half := 6.0
var _z_tap := 0.0
var _z_bed := 0.0
var _z_front := 0.0
var _swing := 0.0
var _last_z := 0.0
var _was_down := false
var _heat_bed := 0.0
var _rng := RandomNumberGenerator.new()


func shell() -> Dictionary:
	return {
		"wall": Mats.get_mat("castle_brick_07", 2.4, Color("#C2B4AC")), "floor": Mats.get_mat("hangar_concrete_floor", 3.0, Color("#C9C2BC"), 0.8),
		"ceiling": Kit.paint(Color("#6B737C"), 0.5, 0.1, 0.7), "trim": Kit.paint(Color("#565F69"), 0.55, 0.2, 0.55),
		"ceiling_kind": "flat", "height": 5.5, "windows": 2, "sill": 2.3, "window_tint": Color("#7FB0FF"), "sign": "none", "layout": "nave", "rule": "No pours on Friday."}

func mood() -> Dictionary:
	return {"ambient": Color("#56647A"), "ambient_energy": 0.95, "fog": Color("#A8917C"), "fog_density": 0.024, "fog_emission": Color("#0C0705"), "exposure": 1.2}

func idle_spots() -> Array:
	return [
		{"transform": Transform3D(Basis(Vector3.UP, 0.5), Vector3(1.9, 0, _z_bed + 0.4)), "anim": "look"},
		{"transform": Transform3D(Basis(Vector3.UP, -0.5), Vector3(-1.9, 0, _z_bed + 0.4)), "anim": "stand"},
	]

func set_activity(level: float) -> void:
	_pulse.aim(level)


func dress(focal: AABB, strips: Array[AABB]) -> void:
	_rng.seed = 7
	_pulse.jump(0.3)
	_half = focal.size.x * 0.5
	_rail = focal.size.y - 1.15
	_dials = Kit.Cards.new(_pulse.shader(Kit.DIAL))
	_lamps = Kit.Cards.new(_pulse.shader(Kit.LAMP))
	_melt = _pulse.shader(MOLTEN, {"heat": 0.95, "flow": 0.8})
	var furnace := Vector3(0, 0, focal.position.z + 1.62)
	_z_tap = furnace.z + 1.78 * BIG
	_z_bed = _z_tap + 1.06
	_z_front = strips[0].end.z - 1.6
	_last_z = _z_tap
	var b := Kit.Build.new()
	_furnace(furnace, focal)
	await Breath.take()
	_casting_bed(b, Vector3(0, 0, _z_bed))
	await Breath.take()
	_hammer(b, Vector3(-_half + 1.6, 0, focal.position.z + 1.9))
	await Breath.take()
	_smithy(b, Vector3(_half - 1.65, 0, focal.position.z + 1.9))
	await Breath.take()
	_rails(b, focal, strips)
	await Breath.take()
	_crane()
	await Breath.take()
	_floor_marks(b, strips)
	await Breath.take()
	_left(b, Kit.Strip.new(strips[0]))
	await Breath.take()
	_right(b, Kit.Strip.new(strips[1]))
	await Breath.take()
	_lights(b, furnace, strips)
	await Breath.take()
	b.commit(self, "Works")
	await Breath.take()
	_dials.commit(self, "Dials")
	_lamps.commit(self, "Lamps")

func set_name_sign(words: String, small: String) -> void:
	for n in _names:
		Kit.write_name(n[0], n[1], n[2], _name_wide, 0.56, words.to_upper(), small)


#region the furnace

## A cupola with a mouth, teeth and two gauges for eyes. Nobody planned it, and everybody sees it.
func _furnace(at_: Vector3, focal: AABB) -> void:
	var holder := Node3D.new()
	holder.name = "Furnace"
	holder.transform = Transform3D(Basis.from_scale(Vector3.ONE * BIG), at_)
	add_child(holder)
	var b := Kit.Build.new()
	var brick := Mats.get_mat("red_brick", 1.3, Color("#8A6A5C"))
	var skin := Kit.paint(Color("#5A5350"), 0.7, 0.25, 0.6)
	var iron := Kit.iron()
	var t := Transform3D.IDENTITY
	var r := 1.18
	b.lathe(brick, t, PackedVector2Array([Vector2(1.52, 0), Vector2(1.52, 0.42), Vector2(1.44, 0.5), Vector2(1.1, 0.5)]), 8, PI / 8)
	b.lathe(skin, t, PackedVector2Array([Vector2(r + 0.04, 0.48), Vector2(r + 0.04, 0.6), Vector2(r, 0.64), Vector2(r, 0.98)]), 40)
	# The belt with the mouth in it: a gap to the front (+Z is 90 degrees).
	var gap := deg_to_rad(39.0)
	b.lathe(skin, t, PackedVector2Array([Vector2(r, 0.98), Vector2(r, 2.12)]), 34, PI / 2 + gap, TAU - gap * 2.0)
	b.lathe(skin, t, PackedVector2Array([Vector2(r, 2.12), Vector2(r, 2.98), Vector2(r + 0.05, 3.02), Vector2(r + 0.05, 3.12), Vector2(0.62, 3.56), Vector2(0.52, 3.60), Vector2(0.52, focal.size.y / BIG)]), 40)
	for y: float in [0.80, 2.17, 2.94]:
		b.lathe(iron, t.translated_local(Vector3(0, y, 0)), PackedVector2Array([Vector2(r, 0), Vector2(r + 0.045, 0.01), Vector2(r + 0.045, 0.13), Vector2(r, 0.14)]), 40)
		for k in 28:
			var a := TAU * (k + 0.5) / 28.0
			var out := Vector3(cos(a), 0, sin(a))
			b.lathe(iron, Kit.along(out * (r + 0.04) + Vector3(0, y + 0.07, 0), out), PackedVector2Array([Vector2(0.022, 0), Vector2(0.016, 0.012), Vector2(0, 0.018)]), 6)
	b.lathe(iron, Kit.at(0, 3.74, 0), PackedVector2Array([Vector2(0.52, 0), Vector2(0.57, 0.01), Vector2(0.57, 0.09), Vector2(0.52, 0.1)]), 28)
	_mouth(holder, b, r)
	_eyes(holder, b, r)
	# Blast pipes on both cheeks, fed from the back wall. The furnace itself stands against that wall.
	var blue := Kit.paint(Color("#4C6E84"), 0.5, 0.2)
	var reach := r + 0.3
	for s: float in [-1.0, 1.0]:
		var main := PackedVector3Array()
		for k in 9:
			var a := lerpf(-0.32, 0.62, k / 8.0)
			main.append(Vector3(s * cos(a) * reach, 2.5, -sin(a) * reach))
		b.tube(blue, main, 0.12, 12)
		for k: int in [0, 8]:
			b.ball(blue, main[k], 0.125, 14)
		for a: float in [-0.22, 0.40]:
			var out := Vector3(s * cos(a), 0, -sin(a))
			b.tube(blue, Kit.fillet(PackedVector3Array([out * reach + Vector3(0, 2.5, 0), out * reach + Vector3(0, 1.2, 0), out * (r - 0.05) + Vector3(0, 1.0, 0)]), 0.15), 0.06, 10)
		var end := (Vector3(s * (_half - 0.9), 2.5 * BIG, focal.position.z - 0.1) - at_) / BIG
		Kit.pipe(b, blue, iron, PackedVector3Array([Vector3(s * reach, 2.5, -0.2), Vector3(end.x, 2.5, -0.2), end]), 0.12, 1.4)
	Kit.solid_round(self, at_, 1.5 * BIG, 3.0)
	# Tap hole and spout
	var spout := PackedVector2Array([Vector2(-0.2, -0.06), Vector2(0.2, -0.06), Vector2(0.2, 0.09), Vector2(0.12, 0.09), Vector2(0.08, 0.0), Vector2(-0.08, 0.0), Vector2(-0.12, 0.09), Vector2(-0.2, 0.09)])
	var slope := Transform3D(Basis(Vector3.RIGHT, 0.24), Vector3(0, 0.80, 1.40))
	b.extrude(iron, slope, spout, 0.62)
	b.box(_melt, slope.translated_local(Vector3(0, 0.012, 0.0)), Vector3(0.18, 0.02, 0.63))
	for s: float in [-1.0, 1.0]:
		b.rod(iron, Vector3(s * 0.16, 0.45, 1.36), Vector3(s * 0.16, 0.74, 1.5), 0.025, 6)
	Kit.sign_plate(b, holder, Transform3D(Basis(Vector3.UP, -PI / 4), Vector3(-0.995, 0.25, 0.995)), 0.84, 0.24, "caution", "", "SUGGESTION BOX")
	b.commit(holder, "Body")

func _mouth(holder: Node3D, b: Kit.Build, r: float) -> void:
	var iron := Kit.iron()
	var mask := Kit.paint(Color("#5A5350"), 0.7, 0.25, 0.6)
	var hw := 0.74
	var frame := PackedVector3Array([Vector3(-hw, 0.96, r - 0.06)])
	for k in 13:
		var a := PI - PI * k / 12.0
		frame.append(Vector3(cos(a) * hw, 1.56 + sin(a) * 0.52, r - 0.06))
	frame.append(Vector3(hw, 0.96, r - 0.06))
	b.sweep(iron, frame, PackedVector2Array([Vector2(-0.28, -0.03), Vector2(0.10, -0.03), Vector2(0.13, 0.02), Vector2(0.13, 0.10), Vector2(0.08, 0.14), Vector2(-0.28, 0.14)]), Vector3.BACK)
	b.box(iron, Kit.at(0, 0.95, r - 0.05), Vector3(1.8, 0.14, 0.44), 0.03)
	for s: float in [-1.0, 1.0]:
		# Corner plates between the round frame and the square gap
		var corner := PackedVector2Array([Vector2(s * 0.92, 1.0), Vector2(s * 0.92, 2.2), Vector2(0, 2.2), Vector2(0, 2.06), Vector2(s * 0.42, 1.98), Vector2(s * 0.72, 1.74), Vector2(s * 0.76, 1.5), Vector2(s * 0.76, 1.0)])
		b.extrude(mask, Kit.at(0, 0, r - 0.10), corner, 0.06)
		b.box(mask, Transform3D(Basis(Vector3.UP, s * 1.1), Vector3(s * 0.90, 1.6, r - 0.24)), Vector3(0.36, 1.2, 0.04))
	# The fire is a picture on a curved back wall, deep enough to look round the teeth.
	var fire := Kit.Build.new()
	var burn := _pulse.shader(FIRE)
	for k in 10:
		var u := Vector2(k / 10.0, (k + 1) / 10.0)
		var x := Vector2(lerpf(-0.95, 0.95, u.x), lerpf(-0.95, 0.95, u.y))
		var z := Vector2(0.2 + 0.36 * pow(x.x / 0.95, 2.0), 0.2 + 0.36 * pow(x.y / 0.95, 2.0))
		fire.face(burn, PackedVector3Array([Vector3(x.x, 0.9, z.x), Vector3(x.y, 0.9, z.y), Vector3(x.y, 2.2, z.y), Vector3(x.x, 2.2, z.x)]), Vector3.BACK, PackedVector2Array([Vector2(u.x, 0), Vector2(u.y, 0), Vector2(u.y, 1), Vector2(u.x, 1)]))
	fire.commit(holder, "Fire", false)
	b.box(_pulse.shader(MOLTEN, {"heat": 0.72, "flow": 0.05, "scale": 5.0}), Kit.at(0, 0.98, 0.72), Vector3(1.5, 0.1, 0.7), 0.04)
	for k in 10:
		b.ball(_coals(), Vector3(_rng.randf_range(-0.6, 0.6), 1.04, _rng.randf_range(0.62, 0.98)), _rng.randf_range(0.06, 0.11), 7, 0.75)
	# Teeth
	for k in 6:
		_tooth(b, Vector3((k - 2.5) * 0.225, 1.0, r), 0.0, 0.32)
	for k in 5:
		var x := (k - 2) * 0.23
		_tooth(b, Vector3(x, 1.58 + 0.52 * sqrt(1.0 - pow(x / hw, 2.0)), r), PI, 0.36)
	if Moods.plain():
		return   # hot air bends a copy of the whole picture, which is dear in a browser
	var haze := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.4, 2.4)
	haze.name = "Haze"
	haze.mesh = q
	haze.material_override = _pulse.shader(HAZE)
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	haze.position = Vector3(0, 2.0, r + 0.35)
	holder.add_child(haze)

func _tooth(b: Kit.Build, root: Vector3, turn: float, long: float) -> void:
	b.lathe(Kit.iron(), Transform3D(Basis(Vector3.RIGHT, turn), root), PackedVector2Array([Vector2(0.062, 0), Vector2(0.056, long * 0.25), Vector2(0.036, long * 0.65), Vector2(0, long)]), 6)

func _coals() -> ShaderMaterial:
	if _coal == null:
		_coal = _pulse.shader(MOLTEN, {"heat": 0.6, "flow": 0.0, "scale": 9.0})
	return _coal

func _eyes(holder: Node3D, b: Kit.Build, r: float) -> void:
	var dials := Kit.Cards.new(_pulse.shader(Kit.DIAL))
	for s: float in [-1.0, 1.0]:
		var turn := s * 0.40
		var eye := Transform3D(Basis(Vector3.UP, turn), Vector3(sin(turn) * (r + 0.02), 2.58, cos(turn) * (r + 0.02)))
		b.cylinder(Kit.iron(), Kit.along(eye.origin - eye.basis.z * 0.06, eye.basis.z), 0.29, 0.1, 28, 0.02)
		b.ring(Mats.glow(Color("#FFB04A"), 2.6), Transform3D(eye.basis * Basis(Vector3.RIGHT, PI / 2), eye.origin + eye.basis.z * 0.05), 0.262, 0.012, 32, 6)
		Kit.gauge(b, dials, eye.translated_local(Vector3(0, 0, 0.04)), 0.215, Kit.dial_data(0.18, 0.62, 0.10, 0.3 + s * 0.2), Color("#FFE0AE") * 1.6)
		# Brows: rain hoods, both bent the same way by the same forklift.
		var hood := eye * Transform3D(Basis(Vector3.BACK, -s * 0.36), Vector3(0, 0.25, 0.13))
		b.box(Kit.iron(), hood * Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3.ZERO), Vector3(0.66, 0.05, 0.34), 0.012)
	dials.commit(holder, "Eyes")

#endregion


#region the floor of the hall

func _casting_bed(b: Kit.Build, c: Vector3) -> void:
	var brick := Mats.get_mat("red_brick", 1.1, Color("#8A6A5C"))
	var sand := Mats.get_mat("medieval_wall_02", 1.8, Color("#6B5B48"))
	for s: float in [-1.0, 1.0]:
		b.box(brick, Kit.at(c.x + s * 0.92, 0.14, c.z), Vector3(0.14, 0.28, 1.36), 0.012)
		b.box(brick, Kit.at(c.x, 0.14, c.z + s * 0.65), Vector3(1.98, 0.28, 0.14), 0.012)
	b.box(sand, Kit.at(c.x, 0.11, c.z), Vector3(1.8, 0.22, 1.28))
	# The quarter in its ring, still liquid.
	_emblem = _pulse.shader(MOLTEN, {"heat": 0.8, "flow": 0.15, "scale": 7.0})
	b.lathe(_emblem, Kit.at(c.x, 0.215, c.z), PackedVector2Array([Vector2(0.50, 0.0), Vector2(0.50, 0.012), Vector2(0.42, 0.012), Vector2(0.42, 0.0)]), 48)
	b.lathe(sand, Kit.at(c.x, 0.205, c.z), PackedVector2Array([Vector2(0.60, 0.0), Vector2(0.55, 0.045), Vector2(0.505, 0.015)]), 48)
	_quarter(Kit.at(c.x, 0.222, c.z) * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO), 0.60, _emblem)
	Kit.solid(self, Kit.at(c.x, 0.14, c.z), Vector3(2.0, 0.3, 1.45))
	Kit.sign_plate(b, self, Transform3D(Basis(Vector3.RIGHT, -0.5), c + Vector3(0.0, 0.18, 0.75)), 0.9, 0.17, "caution", "", "MOLTEN. STILL MOLTEN.")
	_splash = Kit.sparks(self, Vector3(c.x, 0.32, c.z), Vector3.UP, 70, 2.8, 0.8)
	_splash.emitting = false

## The mark of the house: a quarter. t looks at the reader along +Z.
func _quarter(t: Transform3D, size: float, mat: Material) -> void:
	var m := TextMesh.new()
	m.text = "¼"
	m.font = load(Kit.FONTS["sign"])
	m.font_size = 64
	m.pixel_size = size / 64.0
	m.depth = 0.012
	m.curve_step = 2.0
	m.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Quarter"
	mi.mesh = m
	mi.transform = t
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## A steam hammer as tall as the ceiling allows. The ram falls twice in a bar.
func _hammer(b: Kit.Build, c: Vector3) -> void:
	var green := Kit.paint(Color("#3E5C4C"), 0.6, 0.2)
	var iron := Kit.iron()
	var t := Transform3D(Basis(Vector3.UP, 0.42), c)
	b.box(iron, t.translated_local(Vector3(0, 0.14, 0)), Vector3(1.35, 0.28, 1.25), 0.03)
	for s: float in [-1.0, 1.0]:
		# Two legs that lean together, as on a letter A.
		var leg := PackedVector2Array([Vector2(s * 0.62, 0.28), Vector2(s * 0.36, 0.28), Vector2(s * 0.24, 1.2), Vector2(s * 0.22, 2.1), Vector2(s * 0.46, 2.1), Vector2(s * 0.44, 1.2)])
		b.extrude(green, t.translated_local(Vector3(0, 0, -0.1)), leg, 0.42)
		b.extrude(iron, t.translated_local(Vector3(0, 0, 0.115)), PackedVector2Array([Vector2(s * 0.55, 0.36), Vector2(s * 0.41, 0.36), Vector2(s * 0.30, 1.2), Vector2(s * 0.28, 2.0), Vector2(s * 0.40, 2.0), Vector2(s * 0.38, 1.2)]), 0.02)
		b.box(Kit.steel(), t.translated_local(Vector3(s * 0.195, 1.35, -0.1)), Vector3(0.05, 1.3, 0.2), 0.006)
	b.box(green, t.translated_local(Vector3(0, 2.2, -0.1)), Vector3(1.06, 0.26, 0.56), 0.03)
	b.lathe(green, t.translated_local(Vector3(0, 2.33, -0.1)), PackedVector2Array([Vector2(0.3, 0), Vector2(0.3, 0.06), Vector2(0.24, 0.08), Vector2(0.24, 0.78), Vector2(0.3, 0.8), Vector2(0.3, 0.88), Vector2(0.12, 0.96), Vector2(0, 0.97)]), 24)
	for k in 8:
		var a := TAU * k / 8.0
		b.cylinder(Kit.steel(), t.translated_local(Vector3(cos(a) * 0.27, 3.2, -0.1 + sin(a) * 0.27)), 0.018, 0.04, 6)
	Kit.pipe(b, Kit.copper(), iron, PackedVector3Array([t * Vector3(0.22, 2.9, -0.1), t * Vector3(0.62, 2.9, -0.1), t * Vector3(0.62, 5.6, -0.1)]), 0.055, 1.6, 12)
	Kit.valve(b, Kit.paint(Color("#B3231A"), 0.4), iron, t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.62, 2.55, -0.04)), 0.13)
	Kit.gauge(b, _dials, t.translated_local(Vector3(-0.32, 2.2, 0.19)), 0.09, Kit.dial_data(0.2, 0.6, 0.25, 0.71))
	# Anvil block and what lies on it
	b.box(iron, t.translated_local(Vector3(0, 0.46, -0.1)), Vector3(0.44, 0.36, 0.46), 0.03)
	b.box(Kit.steel(), t.translated_local(Vector3(0, 0.67, -0.1)), Vector3(0.36, 0.08, 0.4), 0.02)
	var bar := _pulse.shader(MOLTEN, {"heat": 0.62, "flow": 0.02, "scale": 6.0})
	b.box(bar, t.translated_local(Vector3(0.12, 0.745, -0.1)), Vector3(0.66, 0.075, 0.11), 0.018)
	b.rod(iron, t * Vector3(0.44, 0.75, -0.08), t * Vector3(1.1, 0.95, 0.25), 0.012, 6)
	b.rod(iron, t * Vector3(0.44, 0.75, -0.12), t * Vector3(1.12, 0.93, 0.19), 0.012, 6)
	var g := Kit.Build.new()
	g.box(Kit.steel(true), Kit.at(0, 0.09, 0), Vector3(0.3, 0.18, 0.34), 0.03)
	g.box(Kit.paint(Color("#3E5C4C"), 0.5, 0.2, 0.5, true), Kit.at(0, 0.36, 0), Vector3(0.34, 0.38, 0.38), 0.03)
	g.cylinder(Kit.steel(true), Kit.at(0, 0.5, 0), 0.055, 1.3, 14)
	_ram = g.commit(self, "Ram")
	_ram.transform = t.translated_local(Vector3(0, 0.79, -0.1))
	_ram.set_meta("low", 0.785)
	_hit = Kit.sparks(self, t * Vector3(0, 0.80, -0.1), Vector3.UP, 48, 4.2, 0.6)
	(_hit.process_material as ParticleProcessMaterial).spread = 85.0
	_hit.one_shot = true
	_hit.explosiveness = 0.95
	_hit.emitting = false
	_hit_light = Kit.omni(self, t * Vector3(0.1, 1.0, 0.25), EMBER, 0.0, 4.0)
	Kit.solid(self, t.translated_local(Vector3(0, 1.0, -0.05)), Vector3(1.4, 2.0, 1.3))
	Kit.sign_plate(b, self, t.translated_local(Vector3(0, 0.14, 0.625)), 0.86, 0.19, "slate", "", "PRODUCTION IMPACT")

## Anvil, trough and a rack of ingots that cool from left to right.
func _smithy(b: Kit.Build, c: Vector3) -> void:
	var iron := Kit.iron()
	var t := Transform3D(Basis(Vector3.UP, -0.45), c + Vector3(0.15, 0, 0.15))
	# Ingots
	var rack := t.translated_local(Vector3(0.1, 0, -0.75))
	for s: float in [-1.0, 1.0]:
		for d: float in [-0.22, 0.22]:
			b.box(iron, rack.translated_local(Vector3(s * 0.86, 0.68, d)), Vector3(0.06, 1.36, 0.06), 0.006)
		b.box(iron, rack.translated_local(Vector3(s * 0.86, 0.45, 0)), Vector3(0.05, 0.05, 0.5))
	for y: float in [0.42, 0.86, 1.30]:
		b.box(iron, rack.translated_local(Vector3(0, y, 0)), Vector3(1.78, 0.05, 0.52), 0.006)
	var heats: Array[ShaderMaterial] = []
	for h: float in [0.74, 0.52, 0.36, 0.2, 0.0]:
		heats.append(_pulse.shader(MOLTEN, {"heat": h, "flow": 0.0, "scale": 5.0}))
	for row in 3:
		for k in 5:
			var n := 1 + (k * 7 + row * 3) % 3
			for j in n:
				var y: float = [0.42, 0.86, 1.30][row] + 0.025 + 0.05 + j * 0.1
				if row == 2 and j > 1:
					continue
				var ingot := PackedVector2Array([Vector2(-0.075, -0.05), Vector2(0.075, -0.05), Vector2(0.055, 0.05), Vector2(-0.055, 0.05)])
				var at_ := rack.translated_local(Vector3(-0.68 + k * 0.33 + (0.02 if j % 2 else 0.0), y, 0))
				var cold: Material = heats[mini(4, k + (2 - row))]
				b.extrude(cold, at_, ingot, 0.4)
	Kit.solid(self, rack.translated_local(Vector3(0, 0.7, 0)), Vector3(1.8, 1.4, 0.55))
	# Anvil on its stump
	var a := t.translated_local(Vector3(-0.75, 0, 0.55))
	Kit.prop(self, "wine_barrel_01", a * Transform3D(Basis.from_scale(Vector3(0.8, 0.62, 0.8)), Vector3.ZERO))
	var side := PackedVector2Array([Vector2(-0.16, 0), Vector2(0.16, 0), Vector2(0.14, 0.05), Vector2(0.07, 0.09), Vector2(0.06, 0.17), Vector2(0.2, 0.2), Vector2(0.24, 0.30), Vector2(-0.24, 0.30), Vector2(-0.22, 0.2), Vector2(-0.07, 0.17), Vector2(-0.07, 0.09), Vector2(-0.14, 0.05)])
	b.extrude(Kit.steel(), a.translated_local(Vector3(0, 0.54, 0)), side, 0.17)
	b.lathe(Kit.steel(), Kit.along(a * Vector3(0.22, 0.785, 0), a.basis.x), PackedVector2Array([Vector2(0.075, 0), Vector2(0.06, 0.1), Vector2(0.03, 0.22), Vector2(0, 0.27)]), 14)
	Kit.prop(self, "ornate_war_hammer", a * Transform3D(Basis(Vector3.UP, 0.7) * Basis(Vector3.RIGHT, PI / 2), Vector3(-0.1, 0.875, 0.1)), 0.8)
	Kit.solid_round(self, a.origin, 0.34, 0.9)
	# Quench trough
	var q := t.translated_local(Vector3(0.62, 0, 0.62))
	for s: float in [-1.0, 1.0]:
		b.box(Kit.paint(Color("#4B4038"), 0.8, 0.2), q.translated_local(Vector3(s * 0.44, 0.27, 0)), Vector3(0.04, 0.54, 0.56), 0.006)
		b.box(Kit.paint(Color("#4B4038"), 0.8, 0.2), q.translated_local(Vector3(0, 0.27, s * 0.27)), Vector3(0.9, 0.54, 0.04), 0.006)
	b.box(Mats.plain(Color("#0A1014"), 0.04), q.translated_local(Vector3(0, 0.44, 0)), Vector3(0.85, 0.01, 0.5))
	b.rod(_pulse.shader(MOLTEN, {"heat": 0.45, "flow": 0.0, "scale": 6.0}), q * Vector3(0.1, 0.42, 0), q * Vector3(0.26, 0.66, 0.05), 0.028, 8)
	b.rod(iron, q * Vector3(0.26, 0.66, 0.05), q * Vector3(0.52, 1.05, 0.12), 0.013, 6)
	_steam = Kit.steam(self, q * Vector3(0.05, 0.46, 0), Vector3.UP, 14, 0.8, 0.8, 2.8, Color(0.75, 0.72, 0.7, 0.12))
	Kit.solid(self, q.translated_local(Vector3(0, 0.3, 0)), Vector3(0.95, 0.6, 0.62))
	# The last good casting hangs on the wall behind.
	var plate := Transform3D(Basis.IDENTITY, Vector3(_half - 1.55, 3.45, c.z - 1.5 + 0.12))
	var old := Kit.paint(Color("#6B5A45"), 0.6, 0.4)
	b.lathe(old, plate * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), PackedVector2Array([Vector2(0.60, -0.1), Vector2(0.60, 0.06), Vector2(0.56, 0.08), Vector2(0.50, 0.08), Vector2(0.48, 0.04), Vector2(0.48, -0.1)]), 40)
	_quarter(plate.translated_local(Vector3(0, 0, 0.05)) * Transform3D(Basis.from_scale(Vector3(1, 1, 5)), Vector3.ZERO), 0.78, old)

func _floor_marks(b: Kit.Build, strips: Array[AABB]) -> void:
	var z0 := strips[0].end.z - 0.2
	var z1 := _z_bed + 1.15
	for s: float in [-1.0, 1.0]:
		b.box(Kit.hazard(Color("#D8A11E"), Color("#171512"), 0.16), Kit.at(s * 1.02, 0.002, (z0 + z1) * 0.5), Vector3(0.10, 0.006, z0 - z1))
	b.box(Kit.hazard(Color("#D8A11E"), Color("#171512"), 0.16), Kit.at(0, 0.002, z1), Vector3(2.14, 0.006, 0.1))
	Kit.text(self, Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0.008, z0 - 1.0)), "KEEP CLEAR\nOF THE LOAD", "sign", 1.5, 0.62, Color("#C99A2A") * 0.75)

#endregion


#region the crane

func _rails(b: Kit.Build, focal: AABB, strips: Array[AABB]) -> void:
	var steel := Kit.paint(Color("#4A5058"), 0.6, 0.3)
	var z0 := strips[0].end.z + 0.9
	var z1 := focal.position.z + 0.6
	for s: float in [-1.0, 1.0]:
		var x := s * (_half - 0.46)
		var mid := (z0 + z1) * 0.5
		var long := z0 - z1
		b.box(steel, Kit.at(x, _rail - 0.03, mid), Vector3(0.2, 0.03, long))
		b.box(steel, Kit.at(x, _rail - 0.16, mid), Vector3(0.025, 0.24, long))
		b.box(steel, Kit.at(x, _rail - 0.29, mid), Vector3(0.2, 0.03, long))
		b.box(Kit.steel(), Kit.at(x, _rail, mid), Vector3(0.05, 0.035, long), 0.006)
		var n := int(long / 2.1) + 1
		for k in n:
			var z := lerpf(z0 - 0.25, z1 + 0.25, float(k) / (n - 1))
			b.box(steel, Kit.at(s * (_half - 0.23), _rail - 0.36, z), Vector3(0.52, 0.08, 0.14), 0.008)
			b.box(steel, Transform3D(Basis(Vector3.BACK, s * 0.75), Vector3(s * (_half - 0.22), _rail - 0.60, z)), Vector3(0.60, 0.06, 0.1), 0.008)
			b.box(steel, Kit.at(s * (_half - 0.05), _rail - 0.62, z), Vector3(0.12, 0.74, 0.2), 0.008)

func _crane() -> void:
	var span := _half * 2.0 - 0.92
	var yellow := Kit.paint(Color("#D79A1C"), 0.45, 0.1, 0.45, true)
	var iron := Kit.iron(true)
	_bridge = Node3D.new()
	_bridge.name = "Bridge"
	add_child(_bridge)
	_bridge.position = Vector3(0, _rail, _z_tap)
	var b := Kit.Build.new()
	for z: float in [-0.42, 0.42]:
		b.box(yellow, Kit.at(0, 0.22, z), Vector3(span, 0.34, 0.025))
		b.box(yellow, Kit.at(0, 0.395, z), Vector3(span, 0.03, 0.17), 0.005)
		b.box(yellow, Kit.at(0, 0.045, z), Vector3(span, 0.03, 0.17), 0.005)
		b.box(iron, Kit.at(0, 0.425, z), Vector3(span - 0.5, 0.03, 0.04))
		for k in int(span / 0.8):
			b.box(yellow, Kit.at((k + 0.5) * 0.8 - span * 0.5, 0.22, z), Vector3(0.02, 0.32, 0.15))
		for s: float in [-1.0, 1.0]:
			b.box(Kit.hazard(Palette.ORANGE, Color("#15130F"), 0.13), Kit.at(s * (span * 0.5 - 0.62), 0.22, z + signf(z) * 0.016), Vector3(0.7, 0.3, 0.006))
	for s: float in [-1.0, 1.0]:
		b.box(yellow, Kit.at(s * (span * 0.5), 0.2, 0), Vector3(0.24, 0.24, 1.5), 0.02)
		for z: float in [-0.6, 0.6]:
			b.cylinder(iron, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(s * span * 0.5 + 0.07, 0.11, z)), 0.11, 0.14, 18, 0.015)
		b.box(iron, Kit.at(s * (span * 0.5 - 0.05), 0.42, 0.55), Vector3(0.24, 0.2, 0.34), 0.02)
	b.commit(_bridge, "Girders")
	var n := Kit.Build.new()
	for s: float in [-1.0, 1.0]:
		var turn := Basis.IDENTITY if s > 0.0 else Basis(Vector3.UP, PI)
		# The name of the session on a lit board, so that it can be read from the door.
		var wide := minf(4.4, span * 0.5)
		var board := Transform3D(turn, Vector3(0, 0.22, s * 0.5))
		n.box(iron, board, Vector3(wide, 0.56, 0.10), 0.015)
		n.box(Mats.plain(Color("#120D08"), 0.3), board.translated_local(Vector3(0, 0, 0.05)), Vector3(wide - 0.07, 0.49, 0.006))
		_name_wide = wide
		var words := board.translated_local(Vector3(0, 0, 0.057))
		var title := Kit.text(_bridge, words, " ", "sign", wide, 0.5, Color.WHITE, false)
		_names.append([title, Kit.text(_bridge, words, " ", "sign", wide, 0.2, Color("#E8D9B8"), false), words.origin])
		dye(func(c: Color) -> void:
			title.modulate = c * 2.4
			title.outline_modulate = title.modulate)
		Kit.text(_bridge, Transform3D(turn, Vector3(span * 0.36, 0.22, s * 0.438)), "5 t  OR ONE MONOREPO", "note", 1.6, 0.17, Color("#1A150C"))
	n.commit(_bridge, "Boards")
	var work := Kit.omni(_bridge, Vector3(0, -0.35, 1.5), Color("#FFD2A0"), 2.2, 5.5)
	work.light_specular = 0.2
	_trolley = Node3D.new()
	_trolley.name = "Trolley"
	_bridge.add_child(_trolley)
	var c := Kit.Build.new()
	var grey := Kit.paint(Color("#59616A"), 0.5, 0.2, 0.5, true)
	c.box(grey, Kit.at(0, 0.5, 0), Vector3(0.86, 0.06, 1.0), 0.01)
	c.cylinder(iron, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0.24, 0.66, 0)), 0.13, 0.48, 20, 0.01)
	for k in 9:
		c.ring(Kit.steel(true), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-0.2 + k * 0.05, 0.66, 0)), 0.135, 0.012, 20, 5)
	c.box(yellow, Kit.at(0.0, 0.64, -0.32), Vector3(0.5, 0.24, 0.26), 0.03)
	c.box(grey, Kit.at(-0.33, 0.62, 0.1), Vector3(0.14, 0.24, 0.4), 0.02)
	c.commit(_trolley, "Winch")
	# Four falls of rope, a metre long, stretched to the length that is needed.
	var r := Kit.Build.new()
	for x: float in [-0.07, 0.07]:
		for z: float in [-0.05, 0.05]:
			r.rod(Kit.steel(true), Vector3(x, 0, z), Vector3(x * 0.8, -1, z * 0.8), 0.008, 5)
	_ropes = r.commit(_trolley, "Ropes")
	_ropes.position.y = 0.62
	_hook = Node3D.new()
	_hook.name = "Hook"
	_trolley.add_child(_hook)
	var h := Kit.Build.new()
	h.box(yellow, Kit.at(0, 0.08, 0), Vector3(0.2, 0.22, 0.1), 0.03)
	h.box(Kit.hazard(Palette.ORANGE, Color("#15130F"), 0.07), Kit.at(0, 0.08, 0.052), Vector3(0.15, 0.17, 0.004))
	h.cylinder(iron, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.1, -0.07)), 0.085, 0.14, 16, 0.01)
	h.tube(Kit.steel(true), PackedVector3Array([Vector3(0, -0.02, 0), Vector3(0, -0.1, 0), Vector3(0.055, -0.15, 0), Vector3(0.05, -0.21, 0), Vector3(-0.01, -0.235, 0), Vector3(-0.06, -0.2, 0), Vector3(-0.065, -0.16, 0)]), 0.021, 8, false, 0.012)
	# Bail
	h.tube(iron, Kit.fillet(PackedVector3Array([Vector3(-0.41, -0.8, 0), Vector3(-0.41, -0.42, 0), Vector3(-0.2, -0.2, 0), Vector3(0.2, -0.2, 0), Vector3(0.41, -0.42, 0), Vector3(0.41, -0.8, 0)]), 0.12), 0.026, 8)
	h.commit(_hook, "Block")
	_bucket = Node3D.new()
	_bucket.name = "Ladle"
	_hook.add_child(_bucket)
	_bucket.position.y = -0.8
	var l := Kit.Build.new()
	var shell_ := Kit.paint(Color("#4A413C"), 0.85, 0.3, 0.6, true)
	l.lathe(shell_, Transform3D.IDENTITY, PackedVector2Array([Vector2(0, -0.36), Vector2(0.22, -0.36), Vector2(0.27, -0.31), Vector2(0.35, 0.24), Vector2(0.37, 0.25), Vector2(0.37, 0.29), Vector2(0.32, 0.29), Vector2(0.27, -0.1), Vector2(0.2, -0.28)]), 28)
	for y: float in [-0.12, 0.08]:
		l.lathe(iron, Kit.at(0, y, 0), PackedVector2Array([Vector2(0.30, 0), Vector2(0.355, 0), Vector2(0.36, 0.045), Vector2(0.32, 0.045)]), 28)
	l.cylinder(iron, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0.45, 0, 0)), 0.035, 0.9, 12)
	l.box(iron, Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0, 0.27, 0.38)), Vector3(0.16, 0.025, 0.14), 0.006)
	_ladle_melt = _pulse.shader(MOLTEN, {"heat": 0.9, "flow": 0.2, "scale": 6.0})
	l.lathe(_ladle_melt, Transform3D.IDENTITY, PackedVector2Array([Vector2(0.318, 0.2), Vector2(0, 0.2)]), 28)
	l.commit(_bucket, "Bucket")
	_ladle_light = Kit.omni(_hook, Vector3(0, -0.35, 0), EMBER, 3.0, 6.5)
	_ladle_light.light_volumetric_fog_energy = 1.8
	var stream := Kit.Build.new()
	stream.tube(_melt, PackedVector3Array([Vector3.ZERO, Vector3(0, -1, 0)]), 0.032, 10, false, 0.022)
	_pour = stream.commit(self, "Pour", false)
	stream.tube(_melt, PackedVector3Array([Vector3.ZERO, Vector3(0, -1, 0)]), 0.045, 10, false, 0.03)
	_pour.position = Vector3(0, 1.3, _z_bed)
	_tap = stream.commit(self, "Tap", false)
	_tap.position = Vector3(0, 0.735 * BIG, _z_tap - 0.06)

## Where the ladle is and what it does, one instance for the whole life of the room.
class Load:
	var z := 0.0
	var x := 0.0
	var y := 0.0       # of the hook
	var tilt := 0.0
	var heat := 0.25
	var pour := 0.0
	var tap := 0.0

## Moves the load to second u of the loop.
func _set_load(u: float) -> void:
	var high := CLEAR + 1.16
	var low := 1.38
	var over_bed := _z_bed - 0.42
	_load.z = _z_tap
	_load.x = 0.0
	_load.y = high
	_load.tilt = 0.0
	_load.pour = 0.0
	_load.tap = 0.0
	if u < 5.0:
		_load.y = low
		_load.tap = smoothstep(0.2, 0.6, u) * smoothstep(5.0, 4.4, u)
		_load.heat = lerpf(0.4, 1.0, smoothstep(0.0, 3.0, u))
	elif u < 8.0:
		_load.y = lerpf(low, 2.05, smoothstep(5.0, 7.0, u))
		_load.z = lerpf(_z_tap, over_bed, smoothstep(5.5, 8.0, u))
		_load.heat = 1.0
	elif u < 15.0:
		_load.y = 2.05
		_load.z = over_bed
		_load.tilt = smoothstep(8.0, 9.6, u) * smoothstep(15.0, 13.4, u) * 0.95
		_load.pour = smoothstep(9.2, 9.6, u) * smoothstep(13.8, 13.2, u)
		_load.heat = lerpf(1.0, 0.72, smoothstep(9.0, 15.0, u))
	elif u < 48.0:
		# The tour: out along the right side, back along the left.
		var home := over_bed if u < 35.0 else _z_tap
		_load.y = lerpf(2.05, high, smoothstep(15.0, 18.0, u))
		_load.z = lerpf(home, _z_front, smoothstep(18.0, 30.0, u) - smoothstep(35.0, 47.0, u))
		_load.x = (_half - 2.7) * (smoothstep(19.0, 26.0, u) - 2.0 * smoothstep(29.0, 36.0, u) + smoothstep(40.0, 47.0, u))
		_load.heat = lerpf(0.72, 0.34, smoothstep(15.0, 48.0, u))
	else:
		_load.y = lerpf(high, low, smoothstep(50.0, 56.0, u))
		_load.heat = lerpf(0.34, 0.3, smoothstep(48.0, 60.0, u))

func _run_crane(delta: float) -> void:
	_set_load(fposmod(_pulse.phase, LOOP))
	_bridge.position.z = _load.z
	_trolley.position.x = _load.x
	# The load lags behind the crane and swings after it.
	var pull := (_load.z - _last_z) / maxf(delta, 0.001)
	_last_z = _load.z
	_swing = lerpf(_swing, clampf(pull * 0.10, -0.16, 0.16), 1.0 - exp(-delta * 1.2))
	var sway := _swing + sin(_time * 1.9) * 0.012
	var rope := _rail + 0.62 - _load.y - 0.17
	_ropes.scale = Vector3(1, rope, 1)
	_ropes.rotation.x = sway
	_hook.position = Vector3(0, 0.62, 0) + Basis(Vector3.RIGHT, sway) * Vector3(0, -rope - 0.17, 0)
	_hook.rotation.x = sway * 1.3
	_bucket.rotation.x = _load.tilt
	_ladle_melt.set_shader_parameter(&"heat", _load.heat)
	_ladle_light.light_energy = lerpf(0.4, 4.6, _load.heat) * lerpf(0.7, 1.0, _pulse.act)
	_pour.visible = _load.pour > 0.02
	if _pour.visible:
		var lip := to_local(_bucket.to_global(Vector3(0, 0.29, 0.43)))
		_pour.position = lip
		_pour.scale = Vector3(_load.pour, maxf(0.05, lip.y - 0.22), _load.pour)
	_splash.emitting = _load.pour > 0.5
	_splash.position.z = _pour.position.z
	_tap.visible = _load.tap > 0.02
	_tap.scale = Vector3(_load.tap, 0.32, _load.tap)
	_heat_bed = move_toward(_heat_bed, 1.0, delta * 1.2) if _splash.emitting else maxf(0.40, _heat_bed - delta * 0.02 * lerpf(0.5, 2.0, _pulse.act))
	_emblem.set_shader_parameter(&"heat", _heat_bed)

#endregion


#region the walls

func _left(b: Kit.Build, strip: Kit.Strip) -> void:
	strip.fill([
		[2.6, func(t: Transform3D) -> void: _bench(b, t)],
		[1.5, func(t: Transform3D) -> void: _grinder(b, t)],
		[1.9, func(t: Transform3D) -> void:
			Kit.prop(self, "old_military_compressor", t * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(-0.1, 0, 4.23)), 1.0)
			Kit.solid(self, t.translated_local(Vector3(0, 0.5, 0.42)), Vector3(1.7, 1.0, 0.66))
			Kit.sign_plate(b, self, t.translated_local(Vector3(0, 1.75, 0)), 1.0, 0.6, "danger", "DANGER", "Hard hats for\nhard problems.")],
		[1.4, func(t: Transform3D) -> void:
			Kit.prop(self, "tool_cart", t.translated_local(Vector3(0, 0, 0.45)), 0.95, "box")
			Kit.prop(self, "metal_toolbox", t * Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.25, 0.91, 0.42)))
			Kit.prop(self, "bench_vice_01", t * Transform3D(Basis(Vector3.UP, 0.4), Vector3(-0.3, 1.0, 0.45)))],
		[1.4, func(t: Transform3D) -> void:
			for k in 2:
				Kit.prop(self, "barrel_03" if k else "barrel_stove", t * Transform3D(Basis(Vector3.UP, k * 1.3), Vector3((k - 0.5) * 0.66, 0, 0.42)), 1.0, "box")],
	])

func _right(b: Kit.Build, strip: Kit.Strip) -> void:
	strip.fill([
		[2.9, func(t: Transform3D) -> void: _lathe_machine(b, t)],
		[1.3, func(t: Transform3D) -> void: _tea_corner(b, t)],
		[2.0, func(t: Transform3D) -> void: _pattern_shelf(b, t)],
		[1.5, func(t: Transform3D) -> void:
			for k in 2:
				Kit.prop(self, "propane_tank", t.translated_local(Vector3(k * 0.42 - 0.4, 0, 0.35 + k * 0.05)), 1.25, "box")
			Kit.prop(self, "korean_fire_extinguisher_01", t.translated_local(Vector3(0.45, 0, 0.35)), 1.0, "box")
			Kit.sign_plate(b, self, t.translated_local(Vector3(0, 1.7, 0)), 0.9, 0.55, "notice", "NOTICE", "Sparks are not\na notification.")],
	])

func _bench(b: Kit.Build, t: Transform3D) -> void:
	var wood := Mats.get_mat("dark_wooden_planks", 1.2, Color("#B09478"))
	b.box(wood, t.translated_local(Vector3(0, 0.88, 0.42)), Vector3(2.4, 0.08, 0.72), 0.012)
	for s: float in [-1.0, 1.0]:
		for d: float in [0.14, 0.7]:
			b.box(Kit.iron(), t.translated_local(Vector3(s * 1.08, 0.42, d)), Vector3(0.08, 0.84, 0.08), 0.006)
	b.box(wood, t.translated_local(Vector3(0, 0.24, 0.42)), Vector3(2.2, 0.04, 0.6), 0.006)
	Kit.prop(self, "drill_press_01", t.translated_local(Vector3(-0.78, 0.92, 0.46)), 1.0)
	Kit.prop(self, "bench_vice_01", t.translated_local(Vector3(0.86, 0.92, 0.62)))
	Kit.prop(self, "metal_tool_chest", t.translated_local(Vector3(0.12, 0.92, 0.3)), 0.95)
	Kit.prop(self, "wooden_crate_01", t * Transform3D(Basis(Vector3.UP, 0.1), Vector3(-0.5, 0.26, 0.42)), 1.0)
	Kit.prop(self, "metal_toolbox", t.translated_local(Vector3(0.6, 0.26, 0.42)), 1.1)
	# A board with an outline for every tool, and one outline too many.
	var board := t.translated_local(Vector3(0, 1.62, -0.03))
	b.box(Kit.paint(Color("#3D5A52"), 0.4, 0.0, 0.6), board, Vector3(2.3, 0.84, 0.05), 0.008)
	b.box(Kit.iron(), board.translated_local(Vector3(0, 0.0, -0.05)), Vector3(1.8, 0.5, 0.08))
	var pale := Mats.plain(Color("#C9C2AE"), 0.8)
	for k in 5:
		var p := board.translated_local(Vector3(-0.92 + k * 0.24, 0.05, 0.03))
		b.rod(Mats.get_mat("medieval_wood", 0.6, Color("#C9A072")), p * Vector3(0, -0.3, 0.0), p * Vector3(0, 0.12, 0), 0.014, 7)
		b.box(Kit.iron(), p.translated_local(Vector3(0, 0.16, 0)), Vector3(0.10 + 0.02 * (k % 3), 0.055 + 0.01 * k, 0.05), 0.012)
	for k in 6:
		var p := board.translated_local(Vector3(0.34 + k * 0.10, 0.12, 0.03))
		var size := 0.16 + 0.035 * k
		b.box(Kit.steel(), p, Vector3(0.022, size, 0.01), 0.004)
		b.ring(Kit.steel(), p * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, size * 0.55, 0)), 0.022, 0.008, 12, 5)
	var ghost := board.translated_local(Vector3(1.02, 0.02, 0.0265))
	b.box(pale, ghost.translated_local(Vector3(0, -0.06, 0)), Vector3(0.03, 0.4, 0.002))
	b.box(pale, ghost.translated_local(Vector3(0, 0.17, 0)), Vector3(0.13, 0.1, 0.002))
	Kit.text(self, ghost.translated_local(Vector3(0, -0.33, 0.003)), "WHO?", "terminal", 0.2, 0.09, Color("#C9C2AE"))
	Kit.solid(self, t.translated_local(Vector3(0, 0.6, 0.42)), Vector3(2.4, 1.2, 0.74))

## Pedestal grinder that throws a fan of sparks into the walkway.
func _grinder(b: Kit.Build, t: Transform3D) -> void:
	var body := Kit.paint(Color("#6B4A2C"), 0.6, 0.2)
	b.lathe(body, t.translated_local(Vector3(0, 0, 0.45)), PackedVector2Array([Vector2(0, 0), Vector2(0.27, 0), Vector2(0.27, 0.05), Vector2(0.13, 0.12), Vector2(0.11, 0.8), Vector2(0.17, 0.88), Vector2(0, 0.9)]), 20)
	b.cylinder(body, t * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0.2, 1.0, 0.45)), 0.14, 0.4, 24, 0.03)
	for s: float in [-1.0, 1.0]:
		var hood := t * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(s * 0.31 + 0.05, 1.0, 0.45))
		b.lathe(body, hood, PackedVector2Array([Vector2(0.175, 0), Vector2(0.195, 0), Vector2(0.195, 0.1), Vector2(0.175, 0.1)]), 20, PI * 0.55, PI * 1.25)
		b.box(Kit.steel(), t.translated_local(Vector3(s * 0.31, 0.93, 0.64)), Vector3(0.11, 0.02, 0.08), 0.004)
	var g := Kit.Build.new()
	for s: float in [-1.0, 1.0]:
		g.cylinder(Kit.paint(Color("#8A8378"), 0.3, 0.0, 0.9, true), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(s * 0.31 + 0.04, 0, 0)), 0.165, 0.08, 28, 0.006)
		g.cylinder(Kit.steel(true), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(s * 0.31 + 0.06, 0, 0)), 0.04, 0.12, 8)
	_wheel = g.commit(self, "Wheels")
	_wheel.transform = t.translated_local(Vector3(0, 1.0, 0.45))
	_wheel.set_meta("home", _wheel.basis)
	_grind = Kit.sparks(self, t * Vector3(0.31, 0.92, 0.62), (t.basis * Vector3(0.15, -0.55, 1.0)).normalized(), 90, 4.5, 0.55)
	var fan := _grind.process_material as ParticleProcessMaterial
	fan.spread = 20.0
	# Thin ones: seen from the door, thick sparks close to the wheel run into one white blot.
	fan.scale_min = 0.25
	fan.scale_max = 0.6
	_grind.explosiveness = 0.0
	Kit.solid(self, t.translated_local(Vector3(0, 0.6, 0.45)), Vector3(0.9, 1.2, 0.5))
	Kit.sign_plate(b, self, t.translated_local(Vector3(0, 1.8, 0)), 0.9, 0.5, "caution", "GRINDING", "Daily, by request.")

## A big engine lathe. The chuck turns and curls of hot swarf fall in the tray.
func _lathe_machine(b: Kit.Build, t: Transform3D) -> void:
	var blue := Kit.paint(Color("#4F6E7C"), 0.45, 0.2)
	var iron := Kit.iron()
	var steel := Kit.steel()
	for x: float in [-0.95, 0.95]:
		b.box(blue, t.translated_local(Vector3(x, 0.34, 0.46)), Vector3(0.62, 0.68, 0.52), 0.03)
	b.box(iron, t.translated_local(Vector3(0, 0.44, 0.48)), Vector3(1.5, 0.05, 0.62), 0.01)
	b.box(blue, t.translated_local(Vector3(0, 0.75, 0.44)), Vector3(2.6, 0.16, 0.36), 0.02)
	for z: float in [0.33, 0.55]:
		b.box(steel, t.translated_local(Vector3(0.2, 0.845, z)), Vector3(2.1, 0.035, 0.06), 0.012)
	b.box(blue, t.translated_local(Vector3(-0.98, 1.12, 0.42)), Vector3(0.62, 0.62, 0.52), 0.05)
	for k in 3:
		b.cylinder(steel, t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-1.13 + k * 0.16, 1.26, 0.68)), 0.03, 0.03, 12, 0.005)
		b.rod(iron, t * Vector3(-1.13 + k * 0.16, 1.26, 0.72), t * Vector3(-1.13 + k * 0.16 + 0.03 * (k - 1), 1.34, 0.76), 0.009, 6)
	b.box(blue, t.translated_local(Vector3(1.0, 1.0, 0.42)), Vector3(0.4, 0.3, 0.3), 0.04)
	b.cylinder(steel, t * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0.82, 1.14, 0.42)), 0.035, 0.28, 12)
	Kit.valve(b, steel, iron, t * Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(1.18, 1.14, 0.42)), 0.1)
	var post := t.translated_local(Vector3(-0.05, 0.92, 0.48))
	b.box(iron, post, Vector3(0.34, 0.1, 0.46), 0.015)
	b.box(steel, post.translated_local(Vector3(0, 0.11, -0.02)), Vector3(0.14, 0.12, 0.14), 0.01)
	Kit.valve(b, steel, iron, post * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.0, -0.02, 0.22)), 0.085)
	var g := Kit.Build.new()
	var spin := Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3.ZERO)
	g.cylinder(Kit.steel(true), spin, 0.17, 0.13, 28, 0.015)
	for k in 3:
		var a := TAU * k / 3.0
		g.box(Kit.iron(true), Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO) * Kit.at(0.15, 0.09, 0), Vector3(0.09, 0.09, 0.05), 0.008)
	g.lathe(Kit.copper(true), spin.translated_local(Vector3(0, 0.13, 0)), PackedVector2Array([Vector2(0, 0), Vector2(0.06, 0), Vector2(0.06, 0.3), Vector2(0.085, 0.32), Vector2(0.085, 0.42), Vector2(0.045, 0.44), Vector2(0.045, 0.95), Vector2(0, 1.0)]), 20)
	_chuck = g.commit(self, "Chuck")
	_chuck.transform = t.translated_local(Vector3(-0.66, 1.14, 0.42))
	_chuck.set_meta("home", _chuck.basis)
	_turnings = Kit.sparks(self, t * Vector3(-0.06, 1.12, 0.46), (t.basis * Vector3(0.1, 0.4, 1.0)).normalized(), 30, 1.8, 0.6)
	Kit.gauge(b, _dials, t.translated_local(Vector3(-0.78, 1.32, 0.676)), 0.07, Kit.dial_data(0.2, 0.6, 0.2, 0.55))
	Kit.lamp(b, _lamps, t.translated_local(Vector3(-1.2, 1.0, 0.682)), 0.02, Color("#3BE07A"), Kit.lamp_data(Kit.Lamp.STEADY, 0.1))
	Kit.lamp(b, _lamps, t.translated_local(Vector3(-1.1, 1.0, 0.682)), 0.02, Color("#FF3B24"), Kit.lamp_data(Kit.Lamp.BLINK, 0.4, 0.5))
	Kit.solid(self, t.translated_local(Vector3(0, 0.7, 0.45)), Vector3(2.7, 1.4, 0.66))
	Kit.sign_plate(b, self, t.translated_local(Vector3(0.2, 1.95, 0)), 1.5, 0.52, "slate", "TOLERANCE", "± 0.01 mm. OF PEOPLE, LESS.")

func _tea_corner(b: Kit.Build, t: Transform3D) -> void:
	Kit.prop(self, "barrel_stove", t.translated_local(Vector3(-0.15, 0, 0.45)), 0.95, "box")
	Kit.prop(self, "vintage_electric_kettle", t * Transform3D(Basis(Vector3.UP, 0.7), Vector3(-0.15, 0.81, 0.45)), 0.9)
	Kit.prop(self, "metal_stool_01", t.translated_local(Vector3(0.48, 0, 0.5)), 0.62)
	Kit.prop(self, "modified_thermos", t.translated_local(Vector3(0.46, 0.55, 0.5)), 0.8)
	b.box(_coals(), t.translated_local(Vector3(-0.15, 0.16, 0.725)), Vector3(0.2, 0.09, 0.02), 0.01)
	b.tube(Kit.iron(), Kit.fillet(PackedVector3Array([t * Vector3(-0.35, 0.75, 0.35), t * Vector3(-0.35, 1.5, 0.3), t * Vector3(-0.35, 1.7, -0.2)]), 0.12), 0.06, 12)
	Kit.sign_plate(b, self, t.translated_local(Vector3(0.12, 1.62, 0)), 0.62, 0.5, "paper", "", "TEA BREAK\n3.6 SECONDS\n(token bucket\nrefills)")

## Shelf with wooden patterns and castings: gears, rings, and quarters in three sizes.
func _pattern_shelf(b: Kit.Build, t: Transform3D) -> void:
	var wood := Mats.get_mat("dark_wooden_planks", 1.2, Color("#B09478"))
	for s: float in [-1.0, 1.0]:
		b.box(Kit.iron(), t.translated_local(Vector3(s * 0.9, 0.95, 0.3)), Vector3(0.05, 1.9, 0.5), 0.006)
	for y: float in [0.2, 0.78, 1.34, 1.88]:
		b.box(wood, t.translated_local(Vector3(0, y, 0.3)), Vector3(1.78, 0.05, 0.54), 0.008)
	var tones: Array[Material] = [Kit.iron(), Kit.brass(), Kit.copper(), Kit.steel(), Mats.get_mat("medieval_wood", 0.7, Color("#D0A878"))]
	for row in 3:
		var y: float = [0.225, 0.805, 1.365][row]
		var x := -0.72
		while x < 0.72:
			var r := _rng.randf_range(0.12, 0.21)
			_gear(b, t * Transform3D(Basis(Vector3.RIGHT, PI / 2 - 0.22), Vector3(x + r, y + r + 0.02, 0.22 + _rng.randf() * 0.1)), r, 9 + _rng.randi() % 8, tones[_rng.randi() % 5])
			x += r * 2.0 + 0.05
	_quarter(t.translated_local(Vector3(-0.3, 2.13, 0.3)), 0.42, Kit.brass())
	_quarter(t.translated_local(Vector3(0.28, 2.05, 0.3)), 0.28, Kit.copper())
	Kit.solid(self, t.translated_local(Vector3(0, 0.95, 0.3)), Vector3(1.85, 1.9, 0.55))

func _gear(b: Kit.Build, t: Transform3D, r: float, teeth: int, mat: Material) -> void:
	b.lathe(mat, t, PackedVector2Array([Vector2(r * 0.18, -0.03), Vector2(r * 0.3, -0.03), Vector2(r * 0.3, -0.015), Vector2(r * 0.7, -0.015), Vector2(r * 0.72, -0.025), Vector2(r * 0.86, -0.025), Vector2(r * 0.86, 0.025), Vector2(r * 0.72, 0.025), Vector2(r * 0.7, 0.015), Vector2(r * 0.3, 0.015), Vector2(r * 0.3, 0.03), Vector2(r * 0.18, 0.03)]), 24)
	for k in teeth:
		var a := TAU * k / teeth
		b.box(mat, t * Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * r * 0.92, 0, sin(a) * r * 0.92)), Vector3(r * 0.2, 0.05, r * 0.24), 0.004)

#endregion


func _lights(b: Kit.Build, furnace: Vector3, strips: Array[AABB]) -> void:
	_fire_light = Kit.omni(self, furnace + Vector3(0, 2.2, 2.35), EMBER, 9.0, 16.0, true)
	_fire_light.light_volumetric_fog_energy = 1.6
	_fire_light.light_size = 0.15
	# Cold tubes over the benches, and moonlight across the hall.
	for s: float in [-1.0, 1.0]:
		var strip := strips[0]
		var z := strip.end.z - strip.size.z * 0.30
		var p := Vector3(s * (_half - 1.05), 3.05, z)
		_tube_lamp(b, p, _rail)
		var l := Kit.spot(self, p, Vector3(s * (_half - 0.75), 0, z), STEEL, 6.0, 74.0)
		l.spot_range = 6.0
		l.light_volumetric_fog_energy = 1.4
	var moon := Kit.spot(self, Vector3(-_half + 0.2, 4.7, strips[0].end.z - strips[0].size.z * 0.65), Vector3(1.6, 0, strips[0].end.z - strips[0].size.z * 0.55), Palette.MOON, 7.0, 32.0, true)
	moon.light_volumetric_fog_energy = 2.2
	_embers = Kit.motes(self, AABB(furnace + Vector3(-1.8, 1.2, 1.2), Vector3(3.6, 2.9, 2.8)), 110, Color(1.0, 0.42, 0.10, 0.9), 0.02, 0.9, 4.5)
	Kit.motes(self, AABB(Vector3(-_half + 1, 0.5, furnace.z + 2), Vector3(_half * 2 - 2, 3.6, -furnace.z - 4)), 90, Color(0.75, 0.80, 0.9, 0.22), 0.012, 0.05)
	for k in 5:
		var x: float = [-0.62, -0.5, 0.55, 0.68, -0.78][k] * _half
		var z := lerpf(furnace.z + 1.2, furnace.z + 2.9, fposmod(k * 0.41, 1.0))
		var c := Kit.chain(self, Kit.iron(true), Vector3(x, 5.2, z), 1.5 + 0.35 * (k % 3), 0.085)
		_chains.append(c)

	# Over the door, for everybody who thinks of leaving.
	var over := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3.6, strips[0].end.z + 1.18))
	Kit.light_box(b, self, over, 2.9, 0.62, "¼ DAY SINCE THE\nLAST GREEN BUILD", Color("#FFA53A"))
	for s: float in [-1.0, 1.0]:
		b.lathe(Kit.iron(), over.translated_local(Vector3(s * 1.66, 0.0, 0.1)) * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), PackedVector2Array([Vector2(0.14, -0.1), Vector2(0.14, 0.04), Vector2(0.10, 0.06), Vector2(0, 0.06)]), 20)
		_lamps.add(over.translated_local(Vector3(s * 1.66, 0.0, 0.165)), Vector2.ONE * 0.2, Color("#FF7A20"), Kit.lamp_data(Kit.Lamp.BLINK, 0.25 + s * 0.25, 0.8))

func _tube_lamp(b: Kit.Build, p: Vector3, hook: float) -> void:
	Kit.prop(self, "caged_hanging_light", Transform3D(Basis(Vector3.UP, PI / 2), p + Vector3(0, 0.75, 0)))
	b.box(Mats.glow(Color("#CFE2FF"), 4.0), Kit.at(p.x, p.y + 0.035, p.z), Vector3(0.07, 0.02, 0.95))
	for s: float in [-1.0, 1.0]:
		b.rod(Kit.rubber(), p + Vector3(0, 0.72, s * 0.36), Vector3(p.x, hook + 1.1, p.z + s * 0.36), 0.008, 5)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_pulse.step(delta)
	var act := _pulse.act
	var p := _pulse.phase
	_run_crane(delta)
	if _wheel:
		_wheel.basis = (_wheel.get_meta("home") as Basis) * Basis(Vector3.RIGHT, p * 26.0)
		_grind.amount_ratio = clampf(act * 1.2 - 0.05, 0.0, 1.0)
		# Nobody grinds all day: press, look at it, press again.
		_grind.emitting = act > 0.12 and fposmod(p * 0.22, 1.0) < lerpf(0.35, 0.8, act)
	if _chuck:
		_chuck.basis = (_chuck.get_meta("home") as Basis) * Basis(Vector3.RIGHT, p * 9.0)
		_turnings.emitting = act > 0.2
		_turnings.amount_ratio = act
	_run_hammer(delta, act, p)
	var flicker := 0.86 + 0.10 * sin(_time * 8.7) * sin(_time * 5.1) + 0.07 * sin(_time * 17.3 + 1.0)
	_fire_light.light_energy = lerpf(4.0, 13.0, act) * flicker
	_embers.amount_ratio = lerpf(0.15, 1.0, act)
	_embers.speed_scale = lerpf(0.6, 1.5, act)
	_steam.amount_ratio = lerpf(0.35, 1.0, act)
	for i in _chains.size():
		_chains[i].rotation = Vector3(sin(_time * 1.1 + i * 1.7) * 0.022, 0, cos(_time * 0.9 + i * 2.3) * 0.018)

func _run_hammer(delta: float, act: float, p: float) -> void:
	# Up slowly, then steam and weight together.
	var beat := fposmod(p * 0.42, 1.0)
	var lift := smoothstep(0.0, 0.7, beat) if beat < 0.86 else 1.0 - pow((beat - 0.86) / 0.14, 2.0)
	_ram.position.y = float(_ram.get_meta("low")) + lift * 0.52
	var down := beat < 0.2
	if down and not _was_down and act > 0.15:
		_hit.restart()
		_hit_light.light_energy = 9.0
	_was_down = down
	_hit_light.light_energy = maxf(1.0 + act, _hit_light.light_energy - delta * 26.0)


const MOLTEN := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float heat = 0.8;
uniform float flow = 0.2;
uniform float scale = 4.0;
uniform float act = 0.5;
uniform float phase = 0.0;
varying vec3 lp;
""" + KitTech.NOISE + """
vec3 glow_of(float t) {
	vec3 c = mix(vec3(0.0), vec3(0.55, 0.02, 0.0), smoothstep(0.08, 0.34, t));
	c = mix(c, vec3(1.0, 0.20, 0.015), smoothstep(0.30, 0.55, t));
	c = mix(c, vec3(1.0, 0.52, 0.08), smoothstep(0.52, 0.75, t));
	return mix(c, vec3(1.0, 0.83, 0.42), smoothstep(0.74, 1.0, t));
}
void vertex() { lp = VERTEX; }
void fragment() {
	vec3 q = lp * scale + vec3(0.0, phase * flow, -phase * flow);
	float warp = fbm3(q * 0.8 + 3.0);
	float n = fbm3(q + warp * 2.2);
	float crack = pow(1.0 - abs(fbm3(q * 1.5 + warp * 1.4 + 7.0) * 2.0 - 1.0), 5.0);
	float crust = smoothstep(0.34, 0.62, n + (0.62 - heat) * 0.75) * (1.0 - crack * 0.85);
	float t = heat * (1.0 - crust * mix(0.55, 0.30, heat)) + crack * 0.10 * heat;
	vec3 skin = mix(vec3(0.045, 0.040, 0.038), vec3(0.085, 0.055, 0.040), n);
	ALBEDO = to_screen(skin);
	METALLIC = 0.2;
	ROUGHNESS = mix(0.85, 0.35, heat * (1.0 - crust));
	EMISSION = to_screen(glow_of(t) * (0.6 + 5.2 * t * t));
}
"""

const FIRE := """
shader_type spatial;
render_mode unshaded;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
""" + KitTech.NOISE + """
void fragment() {
	vec2 q = vec2((UV.x - 0.5) * 1.7, UV.y);
	float t = phase * 1.5 + TIME * 0.5;
	vec2 w = vec2(fbm2(vec2(q.x * 3.0, q.y * 2.2 - t * 1.6)), fbm2(vec2(q.x * 3.0 + 7.0, q.y * 2.0 - t * 1.3))) - 0.5;
	float n = fbm2(vec2(q.x * 4.6 + w.x * 2.0, q.y * 2.4 - t * 2.3 + w.y * 1.6));
	float reach = mix(0.55, 1.15, act);
	float body = n * 1.75 - q.y / reach - abs(q.x) * 0.35 + 0.18;
	float tongue = smoothstep(0.0, 0.75, body);
	// White coals at the foot
	float lump = fbm2(q * vec2(9.0, 11.0) + 3.0);
	float bed = smoothstep(0.34, 0.08, q.y + lump * 0.16);
	vec3 deep = vec3(0.16, 0.018, 0.004) * (0.7 + 0.6 * n);
	vec3 c = mix(deep, vec3(1.0, 0.16, 0.01), smoothstep(0.05, 0.4, tongue));
	c = mix(c, vec3(1.0, 0.50, 0.07), smoothstep(0.35, 0.75, tongue));
	c = mix(c, vec3(1.0, 0.86, 0.45), smoothstep(0.72, 1.0, tongue));
	c = mix(c, mix(vec3(1.0, 0.22, 0.02), vec3(1.0, 0.80, 0.38), smoothstep(0.35, 0.65, lump)), bed * 0.9);
	ALBEDO = to_screen(c * mix(1.2, 3.2, act) * (0.8 + 0.6 * tongue));
}
"""

const HAZE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float act = 0.5;
uniform float phase = 0.0;
""" + KitTech.NOISE + """
void fragment() {
	float n = noise2(vec2(UV.x * 7.0, UV.y * 9.0 + TIME * 2.2)) - 0.5;
	float m = noise2(vec2(UV.x * 13.0 + 5.0, UV.y * 15.0 + TIME * 3.1)) - 0.5;
	vec2 b = min(UV, 1.0 - UV);
	float inside = smoothstep(0.0, 0.25, min(b.x, b.y));
	ALBEDO = to_screen(texture(screen, SCREEN_UV + vec2(n, m) * 0.010 * inside * mix(0.5, 1.4, act)).rgb);
	ALPHA = inside;
}
"""
