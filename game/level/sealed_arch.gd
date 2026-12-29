class_name SealedArch
extends RefCounted
## What stands in an arch that no session uses. Each kind has its own look; the sign is dry.

const TOP := 3.0

## Local space of RoomPortal: fills x ±1.2 up to y 3, its front between z 0.3 and 0.6.
static func make(kind: String, h: int) -> Node3D:
	var n := Node3D.new()
	n.name = "Seal_" + kind
	var k := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = h
	var at := Vector3(0, 1.75, 0.5)
	match kind:
		"brick":
			_brick(k, rng)
			at = Vector3(0.1, 1.7, 0.52)
		"shutter":
			_shutter(k)
			at = Vector3(0, 1.75, 0.36)
		"boards":
			_boards(k, rng)
			at = Vector3(-0.1, 1.5, 0.47)
		"plate":
			_plate(k)
			at = Vector3(0, 1.62, 0.4)
		"gate":
			_gate(k, n)
			at = Vector3(0, 1.9, 0.46)
		_:
			_crates(k, n, rng)
			at = Vector3(0, 2.35, 0.36)
	n.add_child(k.instance("Fill"))
	_sign(n, at, rng, KeepSigns.FREE[h % KeepSigns.FREE.size()])
	return n

static func _sign(n: Node3D, at: Vector3, rng: RandomNumberGenerator, text: String) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.z = rng.randf_range(-0.05, 0.05)
	var k := MeshKit.new()
	k.box(LevelMats.painted(Color(0.70, 0.66, 0.52)), Vector3(0, 0, 0.0), Vector3(1.18, 0.5, 0.03), 0.01)
	k.box(LevelMats.hazard(0.05), Vector3(0, 0.215, 0.016), Vector3(1.12, 0.05, 0.006), 0.0)
	k.box(LevelMats.hazard(0.05), Vector3(0, -0.215, 0.016), Vector3(1.12, 0.05, 0.006), 0.0)
	for x: float in [-0.54, 0.54]:
		k.tube(LevelMats.iron(), PackedVector3Array([Vector3(x, 0.24, 0), Vector3(x * 0.6, 0.62, -0.03)]), 0.007, 5)
	holder.add_child(k.instance("Plate"))
	var l := KeepSigns.label(text, "sign", 0.15, Color("#1B1712"), true, 1.08)
	l.position.z = 0.022
	holder.add_child(l)
	n.add_child(holder)

static func _brick(k: MeshKit, rng: RandomNumberGenerator) -> void:
	var brick := LevelMats.stone("castle_brick_07", 1.7, Color(0.62, 0.55, 0.52), {"grime": 1.0, "bump": 1.4})
	k.block(brick, Vector3(-1.34, 0, 0.1), Vector3(1.34, TOP + 0.1, 0.4), 0.0)
	# Some stand out, some were never put in.
	for i in 26:
		var y := 0.1 + int(rng.randf() * 28.0) * 0.105
		var x := rng.randf_range(-1.1, 1.1)
		k.box(brick, Vector3(x, y, 0.4), Vector3(0.21, 0.075, rng.randf_range(0.03, 0.1)), 0.012)
	for i in 5:
		k.box(LevelMats.rubber(), Vector3(rng.randf_range(-1.0, 1.0), 2.93 - 0.105 * (i % 2), 0.36), Vector3(0.22, 0.08, 0.09), 0.0)
	# Leftovers.
	for i in 9:
		k.push(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf_range(-1.0, 0.2), 0.04 + 0.075 * int(i / 6.0), 0.72 + rng.randf() * 0.25)))
		k.box(brick, Vector3.ZERO, Vector3(0.21, 0.075, 0.1), 0.01)
		k.pop()

static func _shutter(k: MeshKit) -> void:
	var sheet := LevelMats.stone("blue_metal_plate", 1.6, Color(0.44, 0.45, 0.44), {"recolor": 0.85, "metallic_add": 0.6})
	var rows: Array[PackedVector3Array] = []
	for i in 121:
		var y := i / 120.0 * TOP
		var z := 0.2 + 0.022 * sin(y * TAU / 0.1)
		rows.append(PackedVector3Array([Vector3(-1.22, y, z), Vector3(1.22, y, z)]))
	k.grid(sheet, rows)
	k.box(LevelMats.steel(), Vector3(0, 0.05, 0.24), Vector3(2.4, 0.1, 0.1), 0.02)
	k.box(LevelMats.steel(), Vector3(0, 2.84, 0.33), Vector3(2.44, 0.34, 0.3), 0.04)
	k.box(LevelMats.brass(), Vector3(0.0, 0.16, 0.31), Vector3(0.12, 0.1, 0.05), 0.015)
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.22, 0.31)))
	k.torus(LevelMats.steel(), 0.04, 0.01, 14, 6)
	k.pop()

static func _boards(k: MeshKit, rng: RandomNumberGenerator) -> void:
	k.block(LevelMats.rubber(), Vector3(-1.2, 0, 0.02), Vector3(1.2, TOP, 0.06), 0.0)
	var wood := LevelMats.stone("dark_wooden_planks", 1.1, Color(0.72, 0.60, 0.48), {"grime": 0.8})
	for i in 11:
		var y := 0.15 + i * 0.275
		k.push(Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.09, 0.09)), Vector3(rng.randf_range(-0.05, 0.05), y, 0.32 + 0.03 * (i % 3))))
		k.box(wood, Vector3.ZERO, Vector3(2.5, rng.randf_range(0.17, 0.25), 0.035), 0.008)
		for x: float in [-1.08, 1.08]:
			k.box(LevelMats.iron(), Vector3(x, 0, 0.02), Vector3(0.025, 0.025, 0.02), 0.006)
		k.pop()
	for s: float in [-1.0, 1.0]:
		k.push(Transform3D(Basis(Vector3.BACK, s * 0.86), Vector3(0, 1.5, 0.42 + 0.02 * s)))
		k.box(LevelMats.hazard(0.12), Vector3.ZERO, Vector3(3.5, 0.1, 0.006), 0.0)
		k.pop()

static func _plate(k: MeshKit) -> void:
	var paint := LevelMats.painted(Color(0.40, 0.47, 0.45))
	k.block(paint, Vector3(-1.3, 0, 0.12), Vector3(1.3, TOP + 0.06, 0.3), 0.02)
	k.box(LevelMats.hazard(0.2), Vector3(0, 0.35, 0.31), Vector3(2.4, 0.5, 0.02), 0.0)
	k.box(LevelMats.hazard(0.2), Vector3(0, 2.7, 0.31), Vector3(2.4, 0.4, 0.02), 0.0)
	for s: float in [-1.0, 1.0]:
		k.push(Transform3D(Basis(Vector3.BACK, s * 0.62), Vector3(0, 1.55, 0.33)))
		k.box(LevelMats.steel(), Vector3.ZERO, Vector3(2.7, 0.18, 0.06), 0.02)
		k.pop()
	for x: float in [-1.12, 1.12]:
		for i in 9:
			k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 0.2 + i * 0.33, 0.3)))
			k.lathe(LevelMats.steel(), PackedVector2Array([Vector2(0.04, 0), Vector2(0.03, 0.022), Vector2(0, 0.032)]), 8)
			k.pop()

static func _gate(k: MeshKit, n: Node3D) -> void:
	k.block(LevelMats.stone("castle_brick_07", 1.7, Color(0.25, 0.22, 0.22), {"bump": 1.4}), Vector3(-1.3, 0, 0.0), Vector3(1.3, TOP + 0.1, 0.05), 0.0)
	var iron := LevelMats.iron()
	for i in 13:
		k.cylinder(iron, Vector3(-1.14 + i * 0.19, 0.0, 0.4), 0.016, 2.9, 6)
	for y: float in [0.2, 1.1, 2.0, 2.9]:
		k.box(iron, Vector3(0, y, 0.4), Vector3(2.4, 0.055, 0.05), 0.01)
	k.box(LevelMats.brass(), Vector3(0, 1.1, 0.46), Vector3(0.16, 0.2, 0.06), 0.02)
	var gnome := Props.make("garden_gnome")
	gnome.position = Vector3(0.55, 0, 0.2)
	gnome.rotation.y = -0.3
	n.add_child(gnome)

static func _crates(k: MeshKit, n: Node3D, rng: RandomNumberGenerator) -> void:
	k.block(LevelMats.planks(), Vector3(-1.25, 0, 0.0), Vector3(1.25, TOP + 0.05, 0.1), 0.0)
	k.box(LevelMats.hazard(0.2), Vector3(0, 0.25, 0.11), Vector3(2.4, 0.5, 0.02), 0.0)
	var y := 0.0
	for row: Array in [["wooden_military_crate", -0.55], ["wooden_military_crate", 0.62], ["wooden_crate_01", -0.65], ["cardboard_box_01", 0.1], ["cardboard_box_01", 0.65], ["wooden_crate_01", 0.35]]:
		var p := Props.make(row[0])
		y = [0.0, 0.0, 0.465, 0.465, 0.465, 0.8][n.get_child_count()]
		p.position = Vector3(row[1], y, 0.36)
		p.rotation.y = rng.randf_range(-0.07, 0.07)
		n.add_child(p)
