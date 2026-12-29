class_name Gatehouse
extends Node3D
## The way in: portcullis, castle door, and a vaulted hall that ends at the gallery of the ground floor, with the Core in its arch.
## World space: the hall runs from z = 34.4 (outside) to z = 14.

const HALF := 4.5
const INNER := 14.0
const DOOR_Z := 31.0
const FACE_Z := 34.4
const GRILLE_Z := 33.7
const GATE_HALF := 2.2
const GATE_SPRING := 2.6
const GATE_RISE := 2.1

## 0 shut … 1 open.
var door_amount := 0.0
var grille_amount := 0.0
var directory: DirectoryBoard

var _leaves: Array[Node3D] = []
var _door_shapes: Array[CollisionShape3D] = []
var _grille := Node3D.new()
var _grille_shape: CollisionShape3D
var _near_door := 0
var _near_grille := 0
var _linger := 0.0
var _solids: Array = []

func build() -> void:
	name = "Gatehouse"
	_hall()
	_gate()
	_lodge()
	_furnish()
	_collide()

func _hall() -> void:
	var k := MeshKit.new()
	var wall := LevelMats.wall()
	var trim := LevelMats.trim()
	var ashlar := LevelMats.ashlar()
	# Paving: chequers, a worn red runner, the mark.
	KeepParts.floor_rect(k, LevelMats.stone("checkered_pavement_tiles", 3.2, Color(0.55, 0.52, 0.52), {"damp": 0.8}), Rect2(-HALF - 0.1, 13.9, HALF * 2.0 + 0.2, 16.9))
	KeepParts.floor_rect(k, LevelMats.stone("cobblestone_floor_08", 2.4, Color(0.42, 0.42, 0.45), {"damp": 1.0}), Rect2(-2.4, 30.8, 4.8, 3.8))
	k.block(LevelMats.stone("quatrefoil_jacquard_fabric", 0.8, Color(0.42, 0.10, 0.09), {"macro_amount": 0.6}), Vector3(-1.05, 0.0, 14.8), Vector3(1.05, 0.012, 30.0), 0.0)
	for s: float in [-1.0, 1.0]:
		k.block(LevelMats.brass(), Vector3(s * 1.05 - 0.02, 0.0, 14.8), Vector3(s * 1.05 + 0.02, 0.014, 30.0), 0.0)
	# Three bays: side walls with blind arches, shafts and vaults.
	var lines: Array[float] = [14.35, 19.8, 25.2, 30.65]
	for i in 3:
		var z0 := lines[i]
		var z1 := lines[i + 1]
		KeepParts.groin(k, [Vector2(-HALF, z0), Vector2(HALF, z0), Vector2(HALF, z1), Vector2(-HALF, z1)] as Array[Vector2], LevelMats.web(), [0] as Array[int])
		for s: float in [-1.0, 1.0]:
			# Local: x along the hall, +Z into it.
			k.push(Transform3D(Basis(Vector3.UP, -PI * 0.5 * s), Vector3(HALF * s, 0, (z0 + z1) * 0.5)))
			var h := (z1 - z0) * 0.5
			var line := PackedVector2Array([Vector2(-h, 0)])
			line.append_array(MeshKit.opening(1.9, 2.7, 2.1))
			line.append_array([Vector2(h, 0), Vector2(h, 6.6), Vector2(-h, 6.6)])
			k.prism(wall, line, -0.32, 0.0, 0.0, trim, false)
			# The lodge looks into the hall through the middle arch on the left.
			if not (s < 0.0 and i == 1):
				k.block(ashlar, Vector3(-2.0, 0, -0.5), Vector3(2.0, 5.0, -0.3), 0.0)
			k.moulding(trim, MeshKit.opening(1.9, 2.7, 2.1), PackedVector2Array([Vector2(0, 0), Vector2(0.07, 0), Vector2(0.07, 0.08), Vector2(0.03, 0.12), Vector2(0.03, 0.2), Vector2(0, 0.26)]), 0.0)
			k.pop()
	for i in 4:
		for s: float in [-1.0, 1.0]:
			k.push(Transform3D(Basis(Vector3.UP, -PI * 0.5 * s), Vector3(HALF * s, 0, lines[i])))
			KeepParts.respond(k, Vector3(0, 0, 0.05))
			k.pop()
	# End walls, seen from the hall.
	var end := PackedVector2Array([Vector2(-HALF - 0.1, 0)])
	end.append_array(MeshKit.opening(2.6, 3.0, 2.6))
	end.append_array([Vector2(HALF + 0.1, 0), Vector2(HALF + 0.1, 6.6), Vector2(-HALF - 0.1, 6.6)])
	k.prism(wall, end, INNER, INNER + 0.3, 0.0, trim, false)
	k.push(Transform3D(Basis.IDENTITY, Vector3(0, 0, INNER + 0.3)))
	k.moulding(trim, MeshKit.opening(2.6, 3.0, 2.6), PackedVector2Array([Vector2(0, 0), Vector2(0.08, 0), Vector2(0.08, 0.1), Vector2(0.03, 0.16), Vector2(0.03, 0.28), Vector2(0, 0.34)]), 0.0)
	k.pop()
	k.push(Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 30.7)))
	var back := PackedVector2Array([Vector2(-HALF - 0.1, 0)])
	back.append_array(MeshKit.opening(GATE_HALF, GATE_SPRING, GATE_RISE))
	back.append_array([Vector2(HALF + 0.1, 0), Vector2(HALF + 0.1, 6.6), Vector2(-HALF - 0.1, 6.6)])
	k.prism(wall, back, -0.2, 0.0, 0.0, trim, false)
	k.moulding(trim, MeshKit.opening(GATE_HALF, GATE_SPRING, GATE_RISE), PackedVector2Array([Vector2(0, 0), Vector2(0.08, 0), Vector2(0.08, 0.1), Vector2(0.03, 0.16), Vector2(0.03, 0.28), Vector2(0, 0.34)]), 0.0)
	k.pop()
	# The passage between door and portcullis: jambs and barrel, from the back wall to the facade.
	var rows: Array[PackedVector3Array] = []
	for q in MeshKit.opening(GATE_HALF, GATE_SPRING, GATE_RISE):
		rows.append(PackedVector3Array([Vector3(q.x, q.y, 30.9), Vector3(q.x, q.y, FACE_Z - 0.5)]))
	k.grid(ashlar, rows, true)
	# Conduit and a cable tray along the hall, over the lodge side.
	var steel := LevelMats.steel()
	k.block(steel, Vector3(-4.32, 5.0, 14.4), Vector3(-4.02, 5.02, 30.6), 0.0)
	for s: float in [-4.32, -4.02]:
		k.block(steel, Vector3(s - 0.01, 5.0, 14.4), Vector3(s + 0.01, 5.1, 30.6), 0.0)
	for c in 3:
		var path := PackedVector3Array()
		for i in 30:
			path.append(Vector3(-4.25 + c * 0.08 + 0.02 * sin(i * 1.3 + c), 5.06, 14.4 + i * 16.2 / 29.0))
		k.tube([LevelMats.rubber(), LevelMats.painted(Color(0.75, 0.28, 0.05)), LevelMats.rubber()][c], path, 0.025, 6, 0.0, false)
	add_child(k.instance("Hall"))

func _gate() -> void:
	# Two leaves of oak under one arch, hinged at the jambs, swinging inwards.
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var hinge := Node3D.new()
		hinge.position = Vector3(s * GATE_HALF, 0, DOOR_Z)
		add_child(hinge)
		var k := MeshKit.new()
		var arch := MeshKit.arch(GATE_HALF, GATE_SPRING, GATE_RISE)
		var shape := PackedVector2Array([Vector2(0, 0.02)])
		for q in arch:
			if q.x * s >= -0.001:
				shape.append(Vector2(q.x, q.y))
		shape.append(Vector2(s * GATE_HALF, 0.02))
		if s < 0.0:
			shape = PackedVector2Array([Vector2(0, 0.02), Vector2(-GATE_HALF, 0.02)])
			for q in arch:
				if q.x <= 0.001:
					shape.append(Vector2(q.x, q.y))
		var moved := PackedVector2Array()
		for q in shape:
			moved.append(Vector2(q.x - s * GATE_HALF, q.y))
		k.prism(LevelMats.wood(true), moved, -0.07, 0.07, 0.01)
		var iron := LevelMats.iron(true)
		for y: float in [0.5, 1.6, 2.7]:
			for f: float in [-1.0, 1.0]:
				k.box(iron, Vector3(-s * 1.02, y, 0.085 * f), Vector3(1.96, 0.15, 0.03), 0.012)
				for r in 8:
					k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5 * f), Vector3(-s * (0.18 + r * 0.245), y, 0.1 * f)))
					k.lathe(iron, PackedVector2Array([Vector2(0.04, 0), Vector2(0.03, 0.025), Vector2(0, 0.04)]), 8)
					k.pop()
		for f: float in [-1.0, 1.0]:
			k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-s * 1.9, 1.15, 0.13 * f)))
			k.torus(iron, 0.14, 0.02, 20, 6)
			k.pop()
			k.box(LevelMats.brass(true), Vector3(-s * 1.05, 2.15, 0.082 * f), Vector3(0.5, 0.62, 0.02), 0.01)
		k.box(LevelMats.hazard(0.12, true), Vector3(-s * 2.17, 1.4, 0.0), Vector3(0.05, 2.6, 0.17), 0.0)
		var leaf := k.instance("Leaf")
		hinge.add_child(leaf)
		for f: float in [-1.0, 1.0]:
			var m := KeepSigns.mark(0.2, LevelMats.iron(true), 0.02)
			m.position = Vector3(-s * 1.05, 2.15, 0.1 * f)
			m.rotation.y = 0.0 if f > 0.0 else PI
			hinge.add_child(m)
		_leaves.append(hinge)
	# Portcullis.
	_grille.position = Vector3(0, 0, GRILLE_Z)
	add_child(_grille)
	var g := MeshKit.new()
	var iron := LevelMats.iron(true)
	for i in 13:
		var x := -2.16 + i * 0.36
		g.box(iron, Vector3(x, 2.45, 0), Vector3(0.07, 4.7, 0.07), 0.012)
		g.push(Transform3D(Basis.IDENTITY, Vector3(x, 0.12, 0)))
		g.lathe(iron, PackedVector2Array([Vector2(0.0, -0.12), Vector2(0.05, 0.0)]), 4)
		g.pop()
	for i in 11:
		g.box(iron, Vector3(0, 0.35 + i * 0.42, 0.0), Vector3(4.4, 0.06, 0.05), 0.01)
	_grille.add_child(g.instance("Grille"))

## The porter's lodge, behind glass on the left.
func _lodge() -> void:
	var k := MeshKit.new()
	var z := 22.5
	var paint := LevelMats.stone("painted_concrete", 2.2, Color(0.55, 0.62, 0.55), {})
	# A small room behind the arch.
	k.block(LevelMats.concrete(), Vector3(-8.2, -0.1, z - 2.3), Vector3(-4.8, 0.0, z + 2.3), 0.0)
	k.quad(paint, Vector3(-8.1, 0, z + 2.2), Vector3(-8.1, 0, z - 2.2), Vector3(-8.1, 3.4, z - 2.2), Vector3(-8.1, 3.4, z + 2.2))
	k.quad(paint, Vector3(-8.1, 0, z - 2.2), Vector3(-4.8, 0, z - 2.2), Vector3(-4.8, 3.4, z - 2.2), Vector3(-8.1, 3.4, z - 2.2))
	k.quad(paint, Vector3(-4.8, 0, z + 2.2), Vector3(-8.1, 0, z + 2.2), Vector3(-8.1, 3.4, z + 2.2), Vector3(-4.8, 3.4, z + 2.2))
	k.quad(LevelMats.concrete(), Vector3(-8.1, 3.4, z - 2.2), Vector3(-4.8, 3.4, z - 2.2), Vector3(-4.8, 3.4, z + 2.2), Vector3(-8.1, 3.4, z + 2.2))
	# Counter, frame, glass.
	k.block(LevelMats.painted(Color(0.24, 0.29, 0.29)), Vector3(-4.95, 0, z - 1.9), Vector3(-4.62, 1.02, z + 1.9), 0.01)
	k.block(LevelMats.wood(), Vector3(-5.2, 1.02, z - 1.9), Vector3(-4.35, 1.08, z + 1.9), 0.02)
	k.block(LevelMats.painted(Color(0.24, 0.29, 0.29)), Vector3(-4.9, 2.55, z - 1.9), Vector3(-4.66, 4.9, z + 1.9), 0.0)
	for i in 4:
		k.box(LevelMats.steel(), Vector3(-4.78, 1.82, z - 1.84 + i * 1.2266), Vector3(0.07, 1.5, 0.07), 0.01)
	k.box(LevelMats.hazard(0.12), Vector3(-4.64, 2.62, z), Vector3(0.03, 0.12, 3.76), 0.0)
	k.box(Mats.glow(Color("#CFE4FF"), 3.0), Vector3(-6.4, 3.33, z), Vector3(0.24, 0.05, 1.6), 0.0)
	add_child(k.instance("Lodge"))
	var glass := MeshInstance3D.new()
	var pane := QuadMesh.new()
	pane.size = Vector2(3.7, 1.5)
	glass.mesh = pane
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.5, 0.65, 0.7, 0.10)
	gm.roughness = 0.08
	gm.metallic = 0.3
	glass.material_override = gm
	glass.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-4.78, 1.82, z))
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)
	_light(Vector3(-6.4, 2.9, z), Color("#CFE4FF"), 2.4, 4.6)
	for d: Array in [["metal_office_desk", Vector3(-7.4, 0, z), PI * 0.5, 1.0], ["television_02", Vector3(-7.45, 0.79, z - 0.55), PI * 0.5, 1.0], ["television_01", Vector3(-7.5, 0.79, z + 0.15), PI * 0.5 - 0.2, 1.0], ["television_02", Vector3(-7.5, 1.2, z - 0.5), PI * 0.5 + 0.1, 1.0], ["modified_thermos", Vector3(-7.1, 0.79, z + 0.7), 0.0, 1.0],
			["modern_arm_chair_01", Vector3(-6.1, 0, z + 0.2), -PI * 0.5 + 0.3, 1.0], ["drawer_cabinet", Vector3(-7.2, 0, z + 1.9), PI, 1.0], ["vintage_telephone_wall_clock", Vector3(-8.07, 1.7, z + 0.9), PI * 0.5, 1.0], ["megaphone_01", Vector3(-4.95, 1.27, z - 1.2), -0.5, 1.0], ["clipboard", Vector3(-4.6, 1.09, z + 0.5), 1.2, 1.0]]:
		var p := Props.make(d[0])
		p.position = d[1]
		p.rotation.y = d[2]
		add_child(p)
	var s := KeepSigns.letters("PORTER", "sign", 0.36, LevelMats.neon(Palette.AMBER, 2.4), 0.02)
	s.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-4.64, 2.98, z))
	add_child(s)
	var l := KeepSigns.label("BACK IN 5 MINUTES\nSINCE 05:00", "crt", 0.17, Color("#2A2620"), true, 0.78)
	l.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-4.73, 1.95, z + 1.2))
	var card := MeshKit.new()
	card.box(Mats.plain(Color("#E6DDC4"), 0.9), Vector3.ZERO, Vector3(0.006, 0.4, 0.86), 0.0)
	var c := card.instance("Card")
	c.position = Vector3(-4.74, 1.95, z + 1.2)
	add_child(c)
	add_child(l)

func _light(at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.2
	add_child(l)
	return l

func _place(id: String, at: Vector3, turn := 0.0, size := 1.0, solid := true) -> Node3D:
	var p := Props.make(id)
	p.position = at
	p.rotation.y = turn
	p.scale = Vector3.ONE * size
	add_child(p)
	if solid:
		var box := Props.bounds(id)
		_solids.append([p.transform * box.get_center(), box.size * size, Basis(Vector3.UP, turn)])
	return p

func _furnish() -> void:
	for z: float in [17.1, 27.9]:
		_place("chandelier_01", Vector3(0, 4.9, z), 0.0, 1.5, false)
		add_child(CoreShaft.chain(Vector3(0, 4.85, z), Vector3(0, 5.75, z), 0.0))
		_light(Vector3(0, 4.0, z), Color("#FFCF9E"), 7.0, 10.0)
	_light(Vector3(0, 4.2, 22.5), Color("#FFCF9E"), 4.5, 8.5)
	# The arch that checks everyone.
	var k := MeshKit.new()
	var steel := LevelMats.steel()
	for s: float in [-1.0, 1.0]:
		k.box(LevelMats.painted(Color(0.30, 0.34, 0.35)), Vector3(s * 1.25, 1.55, 24.4), Vector3(0.16, 3.1, 0.62), 0.03)
		k.box(Mats.glow(Color("#3BE07A"), 2.6), Vector3(s * 1.165, 1.6, 24.4), Vector3(0.012, 2.5, 0.04), 0.0)
		k.box(LevelMats.hazard(0.12), Vector3(s * 1.25, 0.14, 24.715), Vector3(0.15, 0.24, 0.012), 0.0)
		# Rails that lead people through it.
		for q in 3:
			k.cylinder(LevelMats.brass(), Vector3(s * (1.75 + q * 0.95), 0, 24.4), 0.03, 1.0, 10)
			k.cylinder(LevelMats.brass(), Vector3(s * (1.75 + q * 0.95), 0, 24.4), 0.15, 0.03, 16)
			k.sphere(LevelMats.brass(), Vector3(s * (1.75 + q * 0.95), 1.03, 24.4), 0.05, 10)
		for q in 2:
			var a := Vector3(s * (1.75 + q * 0.95), 0.94, 24.4)
			var b := a + Vector3(s * 0.95, 0, 0)
			var rope := PackedVector3Array()
			for t in 9:
				rope.append(a.lerp(b, t / 8.0) - Vector3(0, 0.2 * 4.0 * (t / 8.0) * (1.0 - t / 8.0), 0))
			k.tube(LevelMats.stone("quatrefoil_jacquard_fabric", 0.4, Color(0.4, 0.07, 0.07), {}), rope, 0.025, 8)
	k.box(LevelMats.painted(Color(0.30, 0.34, 0.35)), Vector3(0, 3.26, 24.4), Vector3(2.66, 0.42, 0.66), 0.03)
	k.box(LevelMats.rubber(), Vector3(0, 3.26, 24.735), Vector3(2.4, 0.32, 0.01), 0.0)
	k.box(LevelMats.rubber(), Vector3(0, 3.26, 24.065), Vector3(2.4, 0.32, 0.01), 0.0)
	# Rack for coats of mail.
	k.box(steel, Vector3(4.4, 1.9, 28.0), Vector3(0.05, 0.05, 3.0), 0.01)
	add_child(k.instance("Scanner"))
	for f: Array in [[24.745, 0.0, "DECLARE ALL FORKS"], [24.055, PI, "THANK YOU FOR FORKING"]]:
		var l := KeepSigns.label(f[2], "crt", 0.29, Color("#5BFF9E") * 1.5, false, 2.25)
		l.position = Vector3(0, 3.26, f[0])
		l.rotation.y = f[1]
		add_child(l)
	_light(Vector3(0, 1.6, 24.4), Color("#3BE07A"), 0.7, 2.6)
	_solids.append([Vector3(-3.0, 0.6, 24.4), Vector3(2.9, 1.2, 0.2), Basis.IDENTITY])
	_solids.append([Vector3(3.0, 0.6, 24.4), Vector3(2.9, 1.2, 0.2), Basis.IDENTITY])
	for s: float in [-1.0, 1.0]:
		_solids.append([Vector3(s * 1.27, 1.5, 24.4), Vector3(0.2, 3.0, 0.62), Basis.IDENTITY])
	# Right wall: directory, arms, a board. Left wall: arms and a bench.
	directory = DirectoryBoard.new(0)
	directory.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(4.78, 1.95, 22.5))
	add_child(directory)
	_light(Vector3(3.6, 3.3, 22.5), Color("#FFD9A0"), 1.4, 3.6)
	for w: Array in [[Vector3(4.75, 2.3, 17.1), -PI * 0.5], [Vector3(-4.75, 2.3, 17.1), PI * 0.5], [Vector3(-4.75, 2.3, 27.9), PI * 0.5]]:
		var b := Basis(Vector3.UP, w[1])
		var shield := Props.make("kite_shield")
		shield.transform = Transform3D(b.scaled(Vector3.ONE * 1.25), w[0])
		add_child(shield)
		for s: float in [-1.0, 1.0]:
			var sword := Props.make("antique_estoc")
			sword.transform = Transform3D((b * Basis(Vector3.BACK, s * 0.75)).scaled(Vector3.ONE * 1.3), (w[0] as Vector3) + b * Vector3(-s * 0.35, -0.75, 0.02 + 0.02 * s))
			add_child(sword)
	for b: Array in [[Vector3(4.35, 0, 17.1), PI * 0.5], [Vector3(-4.35, 0, 17.1), PI * 0.5], [Vector3(-4.35, 0, 27.9), PI * 0.5]]:
		_place("woodentable_01", b[0], b[1])
	_place("potted_plant_01", Vector3(4.1, 0, 19.0), 0.4, 1.2)
	_place("potted_plant_01", Vector3(-4.1, 0, 26.2), 2.0, 1.2)
	_place("wetfloorsign_01", Vector3(1.7, 0, 28.9), 0.5, 1.0, false)
	for i in 5:
		var mask := Props.make("old_gas_mask")
		mask.position = Vector3(4.3, 1.75, 26.8 + i * 0.6)
		mask.rotation.y = -PI * 0.5 + 0.1 * (i % 3 - 1)
		add_child(mask)
	var title := KeepSigns.letters("ALL SESSIONS MUST BE ATTACHED BEYOND THIS POINT", "sign", 0.2, LevelMats.paint(Palette.ORANGE, 0.42), 0.0)
	title.transform = Transform3D(Basis.IDENTITY, Vector3(0, 6.0, INNER + 0.31))
	add_child(title)
	_place("security_camera_01", Vector3(4.2, 4.1, 30.3), PI + 0.8, 1.2, false)
	# Out in the passage: a lamp on either jamb, a keypad.
	for s: float in [-1.0, 1.0]:
		var lamp := _place("industrial_wall_lamp", Vector3(s * 2.17, 2.3, 32.4), -s * PI * 0.5, 1.2, false)
		lamp.name = "PassageLamp"
	_light(Vector3(0, 3.2, 32.3), Color("#FFB066"), 2.2, 5.0)

func _collide() -> void:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.set_meta("surface", "tile")
	add_child(body)
	KeepParts.collide_box(body, Vector3(0, -0.25, 24.2), Vector3(9.6, 0.5, 20.8))
	for s: float in [-1.0, 1.0]:
		KeepParts.collide_box(body, Vector3(s * (HALF + 0.55), 3.3, 22.4), Vector3(1.0, 6.6, 17.0))
		KeepParts.collide_box(body, Vector3(s * 3.6, 3.0, 14.15), Vector3(1.96, 6.0, 0.3))
		KeepParts.collide_box(body, Vector3(s * 3.4, 3.0, 32.6), Vector3(2.4, 6.0, 3.8))
		for z: float in [14.35, 19.8, 25.2, 30.65]:
			KeepParts.collide_box(body, Vector3(s * (HALF - 0.1), 1.7, z), Vector3(0.5, 3.4, 0.76))
	for f: Array in _solids:
		KeepParts.collide_box(body, f[0], f[1], f[2])
	for i in 2:
		var leaf := StaticBody3D.new()
		leaf.collision_mask = 0
		_leaves[i].add_child(leaf)
		_door_shapes.append(KeepParts.collide_box(leaf, Vector3(1.1 if i == 0 else -1.1, 1.5, 0), Vector3(2.2, 3.0, 0.16)))
	_grille_shape = KeepParts.collide_box(body, Vector3(0, 1.6, GRILLE_Z), Vector3(4.4, 3.2, 0.14))
	_zone(Vector3(0, 1.5, 33.0), Vector3(5.6, 3.0, 13.0), func(d: int) -> void: _near_door += d)
	_zone(Vector3(0, 1.5, 38.0), Vector3(8.0, 3.0, 24.0), func(d: int) -> void: _near_grille += d)

func _zone(at: Vector3, size: Vector3, change: Callable) -> void:
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = 2 | 4
	KeepParts.collide_box(a, at, size)
	a.body_entered.connect(func(_b: Node3D) -> void: change.call(1))
	a.body_exited.connect(func(_b: Node3D) -> void: change.call(-1))
	add_child(a)

## Holes for the navigation of the ground floor: [centre, size, basis].
func obstacles() -> Array:
	var out := []
	for f: Array in _solids:
		out.append([f[0], Vector2(f[1].x, f[1].z), f[2]])
	return out

## For a camera without a body, or a cutscene.
func set_open(amount: float) -> void:
	door_amount = amount
	grille_amount = amount
	_linger = 0.0 if amount == 0.0 else 1e9
	_move()

func _physics_process(delta: float) -> void:
	_linger = 1.6 if _near_door > 0 else _linger - delta
	var door := 1.0 if _linger > 0.0 else 0.0
	var grille := 1.0 if _near_grille > 0 or _near_door > 0 or _linger > 1e6 else 0.0
	if door == door_amount and grille == grille_amount:
		return
	if door_amount == 0.0 and door > 0.0:
		Sfx.play_at("gate_open", self)
	if grille_amount == 0.0 and grille > 0.0:
		Sfx.play_at("portcullis", _grille)
	door_amount = move_toward(door_amount, door, delta / 2.2)
	grille_amount = move_toward(grille_amount, grille, delta / 3.0)
	_move()

func _move() -> void:
	var e := smoothstep(0.0, 1.0, door_amount)
	_leaves[0].rotation.y = e * 1.62
	_leaves[1].rotation.y = -e * 1.62
	_grille.position.y = smoothstep(0.0, 1.0, grille_amount) * 3.75
	for c in _door_shapes:
		c.disabled = door_amount > 0.05 and door_amount < 0.95
	_grille_shape.disabled = grille_amount > 0.55
