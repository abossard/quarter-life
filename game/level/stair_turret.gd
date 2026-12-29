class_name StairTurret
extends Node3D
## An eight-sided turret in a corner of the gallery with a spiral stair to the next storey: two turns, 35 steps.
## Origin: its axis, on the floor. The door looks along local +Z.

const R := KeepParts.TURRET_R       ## apothem of the outside
const WALL := 0.17
const NEWEL := 0.36
const STEPS := 35
const LANDING := PI / 3.0           ## the flat part, half of it on either side of the door
const SWEEP := TAU * 2.0 - LANDING
const S := KeepParts.STOREY

static func angle_of(step: float) -> float:
	return LANDING * 0.5 + SWEEP * step / STEPS

## has_flight: a stair goes on up from here. upper: a stair comes up from below, so the floor is open.
func build(has_flight: bool, upper: bool) -> void:
	var shell := MeshInstance3D.new()
	shell.mesh = KeepParts.shared("turret_shell", _shell)
	add_child(shell)
	if has_flight:
		var stair := MeshInstance3D.new()
		stair.mesh = KeepParts.shared("turret_stair", _stair.bind(STEPS))
		add_child(stair)
		# The storeys have navigation of their own: this joins the last steps to the landing above.
		var link := NavigationLink3D.new()
		link.start_position = _at(angle_of(STEPS - 1.5), 1.1, S - 0.2)
		link.end_position = _at(0.0, 1.15, S)
		add_child(link)
	else:
		var stub := MeshInstance3D.new()
		stub.mesh = KeepParts.shared("turret_stub", _stub)
		add_child(stub)
		var sign_text := KeepSigns.label("ROOF CLOSED.\nTHE PIGEONS HAVE\nA PERMIT.", "sign", 0.12, Color("#1B1712"))
		var a := angle_of(5.6)
		sign_text.basis = Basis(Vector3.UP, a - PI * 0.5)
		sign_text.position = Vector3(sin(a) * 1.08, 2.42, cos(a) * 1.08) + sign_text.basis * Vector3(0, 0, 0.12)
		add_child(sign_text)
	if upper:
		var landing := MeshInstance3D.new()
		landing.mesh = KeepParts.shared("turret_landing", _landing)
		add_child(landing)
	_collide(has_flight, upper)
	for i in 2:
		var lamp := OmniLight3D.new()
		lamp.light_color = Palette.TORCH.lerp(Color.WHITE, 0.25)
		lamp.light_energy = 1.3
		lamp.omni_range = 4.2
		lamp.position = Vector3(0, 2.0 + i * 3.4, 0) + Vector3(1, 0, 0).rotated(Vector3.UP, 1.0 + i * PI) * 1.25
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 16.0
		lamp.distance_fade_length = 5.0
		add_child(lamp)

static func _shell(k: MeshKit) -> void:
	var ashlar := LevelMats.ashlar()
	var trim := LevelMats.trim()
	var w := R * tan(PI / 8.0) * 2.0
	var h := w * 0.5
	for i in 8:
		k.push(Transform3D(Basis(Vector3.UP, TAU * i / 8.0), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, 0, R)))
		if i == 0:
			var line := PackedVector2Array([Vector2(-h, 0)])
			line.append_array(MeshKit.opening(0.62, 2.0, 0.75))
			line.append_array([Vector2(h, 0), Vector2(h, 6.9), Vector2(-h, 6.9)])
			k.prism(ashlar, line, -WALL, 0.0, 0.0, trim)
			k.moulding(trim, MeshKit.opening(0.62, 2.0, 0.75), PackedVector2Array([Vector2(0, 0), Vector2(0.07, 0), Vector2(0.07, 0.07), Vector2(0.03, 0.1), Vector2(0, 0.16)]), 0.0)
			k.box(trim, Vector3(0, 0.012, -WALL * 0.5), Vector3(1.24, 0.024, WALL + 0.1), 0.006)
		elif i in [1, 7, 2, 6]:
			# Two tall slits, one over the other; the light of the stair shows through.
			for lift: float in [0.0, 3.35]:
				var sill := 1.0 if lift == 0.0 else 0.95
				k.block(ashlar, Vector3(-h, lift, -WALL), Vector3(h, lift + sill, 0), 0.0)
				var line := PackedVector2Array([Vector2(-h, lift + sill)])
				line.append_array(MeshKit.opening(0.24, lift + 2.2, 0.42, lift + sill, 0.0, 5))
				line.append_array([Vector2(h, lift + sill), Vector2(h, lift + 3.35), Vector2(-h, lift + 3.35)])
				k.prism(ashlar, line, -WALL, 0.0, 0.0, trim)
				k.moulding(trim, MeshKit.opening(0.24, lift + 2.2, 0.42, lift + sill, 0.0, 5), PackedVector2Array([Vector2(0, 0), Vector2(0.045, 0), Vector2(0.045, 0.05), Vector2(0, 0.1)]), 0.0)
				k.box(trim, Vector3(0, lift + sill, -0.04), Vector3(0.66, 0.08, WALL + 0.12), 0.015)
				k.cylinder(LevelMats.iron(), Vector3(0, lift + sill, -WALL * 0.5), 0.014, 1.6, 6)
			k.block(ashlar, Vector3(-h, 6.7, -WALL), Vector3(h, 6.9, 0), 0.0)
		else:
			k.block(ashlar, Vector3(-h, 0, -WALL), Vector3(h, 6.9, 0), 0.0)
		k.pop()
		# A roll moulding hides each corner; string courses tie them.
		k.push(Transform3D(Basis(Vector3.UP, TAU * (i + 0.5) / 8.0), Vector3.ZERO))
		k.push(Transform3D(Basis.IDENTITY, Vector3(0, 0, R / cos(PI / 8.0) - 0.05)))
		k.lathe(trim, PackedVector2Array([Vector2(0.13, 0), Vector2(0.13, 0.3), Vector2(0.09, 0.4), Vector2(0.09, 3.2), Vector2(0.14, 3.3), Vector2(0.14, 3.4), Vector2(0.09, 3.5), Vector2(0.09, 6.6)]), 8)
		k.pop()
		k.pop()
		k.push(Transform3D(Basis(Vector3.UP, TAU * i / 8.0), Vector3.ZERO))
		k.box(trim, Vector3(0, 3.35, R + 0.02), Vector3(w + 0.04, 0.13, 0.12), 0.03)
		if i != 0:
			k.box(trim, Vector3(0, 0.2, R + 0.02), Vector3(w + 0.04, 0.4, 0.1), 0.03)
		k.pop()
	k.cylinder(trim, Vector3.ZERO, NEWEL, S, 20)

## Outer end of a tread: far enough to die into the wall.
static func _rim(a: float) -> float:
	var f := fposmod(a + PI / 8.0, PI / 4.0) - PI / 8.0
	return (R - WALL * 0.6) / cos(f)

static func _at(a: float, r: float, y: float) -> Vector3:
	return Vector3(sin(a) * r, y, cos(a) * r)

static func _stair(k: MeshKit, count: int) -> void:
	var tread := LevelMats.stone("medieval_blocks_05", 2.2, Color(0.50, 0.48, 0.47), {"bump": 0.8})
	var trim := LevelMats.trim()
	var rise := S / STEPS
	for i in count:
		var a0 := angle_of(i)
		var a1 := angle_of(i + 1)
		var y := (i + 1) * rise
		var am := (a0 + a1) * 0.5
		k.quad(tread, _at(a0 - 0.035, NEWEL - 0.02, y), _at(a0 - 0.02, _rim(a0), y), _at(am, _rim(am), y), _at(am, NEWEL - 0.02, y))
		k.quad(tread, _at(am, NEWEL - 0.02, y), _at(am, _rim(am), y), _at(a1, _rim(a1), y), _at(a1, NEWEL - 0.02, y))
		# Nosing and riser.
		k.quad(trim, _at(a0 - 0.035, NEWEL, y - 0.045), _at(a0 - 0.02, _rim(a0), y - 0.045), _at(a0 - 0.02, _rim(a0), y), _at(a0 - 0.035, NEWEL, y))
		k.quad(tread, _at(a0, NEWEL, y - rise), _at(a0, _rim(a0), y - rise), _at(a0, _rim(a0), y - 0.045), _at(a0, NEWEL, y - 0.045))
	# Smooth underside, thin enough to leave headroom.
	var rows: Array[PackedVector3Array] = []
	for i in count * 2 + 1:
		var a := angle_of(i * 0.5)
		var y := maxf(i * 0.5 * rise - 0.12, 0.0)
		rows.append(PackedVector3Array([_at(a, NEWEL - 0.02, y), _at(a, _rim(a), y)]))
	k.grid(LevelMats.web(), rows, true)
	# A rope of cables and a light strip wind round the newel.
	for c in 3:
		var path := PackedVector3Array()
		for i in count * 2 + 1:
			var a := angle_of(i * 0.5) + c * 0.05
			path.append(_at(a, NEWEL + 0.02 + 0.015 * (c % 2), i * 0.5 * rise + 1.35 + c * 0.05))
		k.tube([LevelMats.rubber(), LevelMats.painted(Color(0.8, 0.32, 0.06)), Mats.glow(Palette.AMBER, 1.6)][c], path, 0.018 if c < 2 else 0.009, 6)
	# Handrail on the wall side.
	var rail := PackedVector3Array()
	for i in count * 2 + 1:
		var a := angle_of(i * 0.5)
		rail.append(_at(a, R - WALL - 0.09, i * 0.5 * rise + 1.0))
	k.tube(LevelMats.brass(), rail, 0.022, 6)

## The top storey: a few steps that lead to planks.
static func _stub(k: MeshKit) -> void:
	_stair(k, 7)
	var a := angle_of(5.6)
	k.push(Transform3D(Basis(Vector3.UP, a - PI * 0.5), Vector3.ZERO))
	for i in 7:
		k.box(LevelMats.wood(), Vector3(1.05, 1.0 + i * 0.36, 0.02 * (i % 2)), Vector3(1.7, 0.3, 0.05), 0.012)
	k.push(Transform3D(Basis(Vector3.BACK, 0.7), Vector3(1.05, 2.1, 0.06)))
	k.box(LevelMats.hazard(0.1), Vector3.ZERO, Vector3(2.0, 0.09, 0.01), 0.0)
	k.pop()
	k.box(LevelMats.painted(Color(0.70, 0.66, 0.52)), Vector3(1.08, 2.42, 0.09), Vector3(0.86, 0.46, 0.03), 0.01)
	k.pop()
	# Ceiling of the turret.
	k.push(Transform3D(Basis.IDENTITY, Vector3(0, 6.6, 0)))
	k.lathe(LevelMats.web(), PackedVector2Array([Vector2(0.0, 0.0), Vector2(R + 0.1, -0.25)]), 24)
	k.pop()

## The floor in front of the door, where the stair from below arrives.
static func _landing(k: MeshKit) -> void:
	var tread := LevelMats.stone("medieval_blocks_05", 2.2, Color(0.50, 0.48, 0.47), {"bump": 0.8})
	var n := 6
	for i in n:
		var a0 := lerpf(-LANDING * 0.5, LANDING * 0.5, float(i) / n)
		var a1 := lerpf(-LANDING * 0.5, LANDING * 0.5, float(i + 1) / n)
		k.quad(tread, _at(a0, NEWEL - 0.02, 0), _at(a0, _rim(a0) + 0.1, 0), _at(a1, _rim(a1) + 0.1, 0), _at(a1, NEWEL - 0.02, 0))
		k.quad(LevelMats.web(), _at(a1, NEWEL - 0.02, -0.2), _at(a1, _rim(a1), -0.2), _at(a0, _rim(a0), -0.2), _at(a0, NEWEL - 0.02, -0.2))
	var e := LANDING * 0.5
	k.quad(LevelMats.trim(), _at(e, _rim(e), -0.2), _at(e, NEWEL, -0.2), _at(e, NEWEL, 0), _at(e, _rim(e), 0))

## Points of the walking line, for collision and navigation. y follows the noses of the steps.
static func ramp_faces(count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var rise := S / STEPS
	var rows: Array = [[-0.95, 0.0], [0.0, rise * 0.75]]
	for i in range(1, count + 1):
		rows.append([float(i), minf(i * rise + rise * 0.75, count * rise)])
	# Narrow rings and half steps: a wide quad of a helix folds into one slope that is flat and one that nobody can climb.
	for i in rows.size() - 1:
		for half in 2:
			var a0 := angle_of(lerpf(rows[i][0], rows[i + 1][0], half * 0.5))
			var a1 := angle_of(lerpf(rows[i][0], rows[i + 1][0], half * 0.5 + 0.5))
			var y0 := lerpf(rows[i][1], rows[i + 1][1], half * 0.5)
			var y1 := lerpf(rows[i][1], rows[i + 1][1], half * 0.5 + 0.5)
			var radii: Array[float] = [NEWEL, 0.75, 1.1, 1.45, R]
			for r in radii.size() - 1:
				var p := [_at(a0, radii[r], y0), _at(a0, radii[r + 1], y0), _at(a1, radii[r + 1], y1), _at(a1, radii[r], y1)]
				out.append_array([p[0], p[2], p[1], p[0], p[3], p[2]])
	return out

static func landing_faces() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 6:
		var a0 := lerpf(-LANDING * 0.5, LANDING * 0.5, i / 6.0)
		var a1 := lerpf(-LANDING * 0.5, LANDING * 0.5, (i + 1) / 6.0)
		out.append_array([_at(a0, 0.1, 0), _at(a1, _rim(a1) + 0.25, 0), _at(a0, _rim(a0) + 0.25, 0), _at(a0, 0.1, 0), _at(a1, 0.1, 0), _at(a1, _rim(a1) + 0.25, 0)])
	return out

func _collide(has_flight: bool, upper: bool) -> void:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	add_child(body)
	var w := R * tan(PI / 8.0) * 2.0
	for i in 8:
		var b := Basis(Vector3.UP, TAU * i / 8.0)
		if i == 0:
			for s: float in [-1.0, 1.0]:
				KeepParts.collide_box(body, b * Vector3(s * (0.62 + w * 0.5) * 0.5, S * 0.5, R - 0.1), Vector3(w * 0.5 - 0.62 + 0.02, S, 0.2), b)
			KeepParts.collide_box(body, b * Vector3(0, 4.7, R - 0.1), Vector3(1.3, 4.0, 0.2), b)
		else:
			KeepParts.collide_box(body, b * Vector3(0, S * 0.5, R - 0.1), Vector3(w + 0.05, S, 0.2), b)
	var newel := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = NEWEL + 0.04
	c.height = S
	newel.shape = c
	newel.position.y = S * 0.5
	body.add_child(newel)
	var faces := ramp_faces(STEPS if has_flight else 7)
	if upper:
		faces.append_array(landing_faces())
	var mesh := ConcavePolygonShape3D.new()
	mesh.backface_collision = true
	mesh.set_faces(faces)
	var ramp := CollisionShape3D.new()
	ramp.shape = mesh
	body.add_child(ramp)
	if not has_flight:
		var a := angle_of(5.6)
		KeepParts.collide_box(body, Vector3(sin(a) * 1.05, 2.2, cos(a) * 1.05), Vector3(1.9, 3.0, 0.16), Basis(Vector3.UP, a - PI * 0.5))
