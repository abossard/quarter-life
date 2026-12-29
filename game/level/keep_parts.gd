class_name KeepParts
extends RefCounted
## The stones a storey is made of. Built once and shared by every storey and side; all sizes in metres.
##
## Drawn for the north side: the well is towards +Z, the rooms towards -Z. Turn it for the other sides.
##   z = -8.0 edge of the well, -8.5 line of the piers, -13.4 face of the wall, -14.0 thresholds of the rooms.

const STOREY := 7.0
const WELL := 8.0
const PIER := 8.5
const WALL := 13.4
const OUTER := 14.0
const PIER_X := 2.8        ## piers beside the axis; the others stand in the corners
const RESPOND_X := 4.7     ## wall shafts between the axis bay and a portal bay
const CORNER_X := 9.3      ## wall shafts between a portal bay and the corner
const SLOT_X := 7.0
const SPRING := 3.3
const RISE := 2.7
const TURRET := 11.45      ## centre of a stair turret, in x and z
const TURRET_R := 1.95     ## its apothem outside
const DOOR_HALF := 1.6     ## opening in the wall for a portal, filled by RoomPortal
const DOOR_SPRING := 3.0
const DOOR_RISE := 1.9

static var _cache := {}

static func shared(key: String, make: Callable) -> ArrayMesh:
	if not _cache.has(key):
		var kit := MeshKit.new()
		make.call(kit)
		_cache[key] = kit.bake()
	return _cache[key]

static func clear() -> void:
	_cache.clear()

## Turn of a side: N, E, S, W go clockwise as seen from above.
static func side_basis(side: int) -> Basis:
	return Basis(Vector3.UP, -PI * 0.5 * side)

## Arcade towards the well: piers, arches, frieze. rail: "full", "lift" (a gap on the axis) or "none".
static func arcade(rail: String) -> ArrayMesh:
	return shared("arcade_" + rail, func(k: MeshKit) -> void: _arcade(k, rail))

## The outer wall with two portal openings. centre: "window", "niche", "plain" or "gate".
static func wall(centre: String) -> ArrayMesh:
	return shared("wall_" + centre, func(k: MeshKit) -> void: _wall(k, centre))

## Vaults over the three bays of a side.
static func vaults() -> ArrayMesh:
	return shared("vaults", _vaults)

## Corner behind the north-east pier. kind: "vault" or "stair" (a flat ceiling with a hole for the turret).
static func corner(kind: String) -> ArrayMesh:
	return shared("corner_" + kind, func(k: MeshKit) -> void: _corner(k, kind))

## Paving of the gallery. holes: leaves the stairwells of the north-east and south-west turrets open.
static func paving(holes: bool) -> ArrayMesh:
	return shared("paving_%s" % holes, func(k: MeshKit) -> void: _paving(k, holes))

## What the research programme bolted on along a side: a cable tray with tubes under it, conduit and boxes on the piers.
static func tech() -> ArrayMesh:
	return shared("tech", _tech)

static func _tech(k: MeshKit) -> void:
	var steel := LevelMats.painted(Color(0.40, 0.42, 0.43))
	var iron := LevelMats.iron()
	var z := -9.38
	var y := 3.02
	var inner := PIER_X - 0.32     # the middle bay stays open: that is where one sees the Core
	for side: float in [-1.0, 1.0]:
		var a := minf(inner * side, 9.55 * side)
		var b := maxf(inner * side, 9.55 * side)
		for s: float in [-1.0, 1.0]:
			k.block(steel, Vector3(a, y, z + 0.17 * s - 0.008), Vector3(b, y + 0.09, z + 0.17 * s + 0.008), 0.0)
		for i in 19:
			k.box(steel, Vector3(side * (2.6 + i * 0.35), y + 0.012, z), Vector3(0.05, 0.024, 0.34), 0.0)
		# Hangers, up into the vault.
		for x: float in [3.7, 5.65, 7.6]:
			for s: float in [-1.0, 1.0]:
				k.cylinder(iron, Vector3(x * side, y, z + 0.19 * s), 0.008, 2.75, 5)
	# Cables that somebody laid in a hurry. Over the middle arch they are strapped to the stone.
	var colors: Array[Material] = [LevelMats.rubber(), LevelMats.rubber(), LevelMats.painted(Color(0.75, 0.28, 0.05)), LevelMats.painted(Color(0.10, 0.26, 0.45)), LevelMats.rubber()]
	for c in colors.size():
		var path := PackedVector3Array()
		for i in 15:
			path.append(Vector3(-9.5 + i * 0.49, y + 0.045 + 0.02 * (c % 3) + 0.01 * sin(i * 1.7 + c), z - 0.11 + c * 0.055 + 0.022 * sin(i * 0.9 + c * 2.1)))
		for q in MeshKit.arch(2.52, SPRING + 0.05, 2.5, 8):
			path.append(Vector3(q.x * (1.0 + 0.016 * c), q.y + 0.045 * c + 0.012 * sin(q.x * 4.0 + c), -8.93 - 0.02 * (c % 2)))
		for i in 15:
			path.append(Vector3(2.64 + i * 0.49, y + 0.045 + 0.02 * (c % 3) + 0.01 * sin(i * 1.3 + c), z - 0.11 + c * 0.055 + 0.022 * sin(i * 1.1 + c * 1.7)))
		k.tube(colors[c], path, 0.022 - 0.002 * c, 6, 0.0, false)
	for t: float in [0.18, 0.36, 0.64, 0.82]:
		var arch := MeshKit.arch(2.58, SPRING + 0.1, 2.52, 8)
		var q := arch[int(t * (arch.size() - 1))]
		k.box(iron, Vector3(q.x, q.y + 0.05, -8.95), Vector3(0.26, 0.26, 0.12), 0.02)
	# One hangs through.
	var loop := PackedVector3Array()
	for i in 13:
		var t := i / 12.0
		loop.append(Vector3(lerpf(3.6, 5.5, t), y + 0.06 - 0.42 * 4.0 * t * (1.0 - t), z + 0.15 + 0.05 * sin(t * PI)))
	k.tube(LevelMats.rubber(), loop, 0.018, 6)
	# Tubes under the tray. The lamps themselves are nodes of the storey.
	for x: float in [-5.65, 5.65]:
		k.box(LevelMats.painted(Color(0.62, 0.64, 0.6)), Vector3(x, y - 0.03, z), Vector3(1.35, 0.06, 0.2), 0.015)
		for e: float in [-1.0, 1.0]:
			k.box(iron, Vector3(x + e * 0.64, y - 0.095, z), Vector3(0.04, 0.07, 0.17), 0.008)
	# Down the back of the piers beside the axis.
	for s: float in [-1.0, 1.0]:
		var x := PIER_X * s
		k.tube(steel, PackedVector3Array([Vector3(x + 0.12, y, z), Vector3(x + 0.12, 2.7, z), Vector3(x + 0.12, 2.6, -9.1), Vector3(x + 0.12, 1.55, -9.1)]), 0.024, 6, 0.12)
		k.tube(LevelMats.painted(Color(0.75, 0.28, 0.05)), PackedVector3Array([Vector3(x - 0.08, y, z), Vector3(x - 0.08, 2.75, z), Vector3(x - 0.08, 2.62, -9.08), Vector3(x - 0.08, 1.55, -9.08)]), 0.017, 6, 0.12)
		k.box(LevelMats.painted(Color(0.28, 0.33, 0.33)), Vector3(x, 1.38, -9.06), Vector3(0.42, 0.52, 0.2), 0.02)
		k.box(LevelMats.hazard(0.05), Vector3(x, 1.18, -9.165), Vector3(0.36, 0.06, 0.012), 0.0)
		k.box(steel, Vector3(x + 0.17, 1.4, -9.17), Vector3(0.03, 0.12, 0.03), 0.008)
		# Clamps.
		for cy: float in [1.9, 2.4]:
			k.box(iron, Vector3(x, cy, -9.07), Vector3(0.36, 0.035, 0.07), 0.006)
	# Fire main along the wall, high over the portals, through the vaults.
	k.tube(LevelMats.painted(Color(0.50, 0.07, 0.05)), PackedVector3Array([Vector3(-9.6, 5.42, -13.1), Vector3(9.6, 5.42, -13.1)]), 0.055, 8)
	for x: float in [-7.9, -5.9, -1.6, 1.6, 5.9, 7.9]:
		k.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x + 0.05, 5.42, -13.1)))
		k.cylinder(iron, Vector3.ZERO, 0.085, 0.1, 10, 0.01)
		k.pop()
		k.box(iron, Vector3(x, 5.5, -13.25), Vector3(0.03, 0.05, 0.3), 0.0)

static func _arcade(k: MeshKit, rail: String) -> void:
	var trim := LevelMats.trim()
	var ashlar := LevelMats.ashlar()
	for x: float in [-PIER_X, PIER_X]:
		pier(k, Vector3(x, 0, -PIER))
	pier(k, Vector3(PIER, 0, -PIER))
	k.block(ashlar, Vector3(PIER - 0.42, SPRING, -PIER - 0.42), Vector3(PIER + 0.42, 6.5, -PIER + 0.42), 0.03)
	# The arcade wall: three pointed arches in one shape.
	var bays: Array[Vector2] = [Vector2(-PIER, -PIER_X), Vector2(-PIER_X, PIER_X), Vector2(PIER_X, PIER)]
	var line := PackedVector2Array([Vector2(-PIER, SPRING)])
	for b in bays:
		line.append_array(MeshKit.arch((b.y - b.x) * 0.5 - 0.42, SPRING, 2.45, 10, (b.x + b.y) * 0.5))
	line.append_array([Vector2(PIER, SPRING), Vector2(PIER, 6.5), Vector2(-PIER, 6.5)])
	k.prism(ashlar, line, -PIER - 0.33, -PIER + 0.33, 0.0, trim)
	var profile := PackedVector2Array([Vector2(0, 0), Vector2(0.1, 0), Vector2(0.1, 0.09), Vector2(0.045, 0.15), Vector2(0.045, 0.24), Vector2(0, 0.3)])
	for b in bays:
		var path := MeshKit.arch((b.y - b.x) * 0.5 - 0.42, SPRING, 2.45, 10, (b.x + b.y) * 0.5)
		k.moulding(trim, path, profile, -PIER + 0.33)
		k.push(Transform3D(Basis(Vector3.UP, PI), Vector3((b.x + b.y), 0, -PIER * 2.0)))
		k.moulding(trim, path, profile, -PIER + 0.33)
		k.pop()
	# Roundels in the spandrels, a brass eye in each.
	for x: float in [-PIER_X, PIER_X]:
		k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 5.35, -PIER + 0.34)))
		k.torus(trim, 0.42, 0.06, 24, 6)
		k.torus(LevelMats.brass(), 0.27, 0.035, 20, 6)
		k.sphere(LevelMats.brass(), Vector3.ZERO, 0.12, 10)
		k.pop()
	# Frieze and cornice, the edge of the next floor.
	k.block(ashlar, Vector3(-WELL - 0.85, 6.5, -WELL - 0.85), Vector3(WELL, 6.985, -WELL + 0.0), 0.0)
	var cornice := PackedVector2Array([Vector2(0, -0.12), Vector2(0.05, -0.12), Vector2(0.09, -0.05), Vector2(0.17, 0.0), Vector2(0.17, 0.09), Vector2(0.13, 0.13), Vector2(0, 0.13)])
	k.moulding(trim, PackedVector2Array([Vector2(-WELL, 6.86), Vector2(WELL, 6.86)]), cornice, -WELL)
	k.moulding(trim, PackedVector2Array([Vector2(-WELL, 6.5), Vector2(WELL, 6.5)]), PackedVector2Array([Vector2(0, -0.05), Vector2(0.06, -0.05), Vector2(0.08, 0.0), Vector2(0.03, 0.05), Vector2(0, 0.05)]), -WELL)
	for i in 31:
		k.box(trim, Vector3(-7.75 + i * 0.5167, 6.38, -WELL - 0.06), Vector3(0.17, 0.2, 0.22), 0.02)
	if rail != "none":
		for b in bays:
			var a := b.x + 0.4
			var e := b.y - 0.4
			if rail == "lift" and b.x < 0.0 and b.y > 0.0:
				_balustrade(k, a, -1.3)
				_balustrade(k, 1.3, e)
				for x: float in [-1.3, 1.3]:
					k.box(trim, Vector3(x, 0.62, -WELL - 0.22), Vector3(0.24, 1.24, 0.3), 0.03)
			else:
				_balustrade(k, a, e)

static func _balustrade(k: MeshKit, a: float, b: float) -> void:
	var trim := LevelMats.trim()
	var z := -WELL - 0.22
	k.block(trim, Vector3(a, 0.0, z - 0.14), Vector3(b, 0.14, z + 0.14), 0.02)
	k.block(trim, Vector3(a, 0.98, z - 0.16), Vector3(b, 1.1, z + 0.16), 0.03)
	var n := int((b - a) / 0.36)
	var step := (b - a) / n
	var line := PackedVector2Array([Vector2(a, 0.98), Vector2(a, 0.14)])
	for i in n:
		line.append_array(MeshKit.opening(step * 0.5 - 0.045, 0.62, 0.24, 0.14, a + (i + 0.5) * step, 3))
	line.append_array([Vector2(b, 0.14), Vector2(b, 0.98)])
	k.prism(trim, line, z - 0.055, z + 0.055)

## A clustered pier: plinth, core with eight shafts, moulded capital.
static func pier(k: MeshKit, at: Vector3, height := SPRING) -> void:
	var trim := LevelMats.trim()
	k.push(Transform3D(Basis.IDENTITY, at))
	k.box(trim, Vector3(0, 0.16, 0), Vector3(1.12, 0.32, 1.12), 0.05)
	k.lathe(trim, PackedVector2Array([Vector2(0.56, 0.32), Vector2(0.56, 0.4), Vector2(0.5, 0.47), Vector2(0.5, 0.52), Vector2(0.45, 0.6), Vector2(0.3, 0.62)]), 16)
	k.lathe(trim, PackedVector2Array([Vector2(0.31, 0.6), Vector2(0.31, height - 0.4)]), 12)
	for i in 8:
		var a := TAU * i / 8.0
		k.push(Transform3D(Basis.IDENTITY, Vector3(cos(a), 0, sin(a)) * 0.34))
		var r := 0.1 if i % 2 == 0 else 0.07
		k.lathe(trim, PackedVector2Array([Vector2(r, 0.55), Vector2(r, height - 0.38)]), 8)
		k.pop()
	k.lathe(trim, PackedVector2Array([Vector2(0.45, height - 0.46), Vector2(0.48, height - 0.43), Vector2(0.45, height - 0.4), Vector2(0.44, height - 0.36), Vector2(0.5, height - 0.24), Vector2(0.6, height - 0.13), Vector2(0.6, height - 0.1)]), 16)
	k.box(trim, Vector3(0, height - 0.05, 0), Vector3(1.0, 0.14, 1.0), 0.04)
	k.pop()

## A shaft against the wall that carries a rib.
static func respond(k: MeshKit, at: Vector3, height := SPRING) -> void:
	var trim := LevelMats.trim()
	k.push(Transform3D(Basis.IDENTITY, at))
	k.box(trim, Vector3(0, 0.18, 0.02), Vector3(0.78, 0.36, 0.5), 0.04)
	k.box(trim, Vector3(0, height * 0.5, -0.02), Vector3(0.62, height - 0.3, 0.16), 0.03)
	for x: float in [-0.17, 0.0, 0.17]:
		k.push(Transform3D(Basis.IDENTITY, Vector3(x, 0, 0.1 if x == 0.0 else 0.05)))
		var r := 0.12 if x == 0.0 else 0.075
		k.lathe(trim, PackedVector2Array([Vector2(r * 1.5, 0.34), Vector2(r * 1.5, 0.42), Vector2(r, 0.5), Vector2(r, height - 0.42), Vector2(r * 1.25, height - 0.38), Vector2(r, height - 0.34), Vector2(r * 1.9, height - 0.12)]), 10)
		k.pop()
	k.box(trim, Vector3(0, height - 0.06, 0.06), Vector3(0.76, 0.14, 0.44), 0.03)
	k.pop()

static func _wall(k: MeshKit, centre: String) -> void:
	var stone := LevelMats.wall()
	var trim := LevelMats.trim()
	var ashlar := LevelMats.ashlar()
	for s: float in [-1.0, 1.0]:
		# "gate" is the ground floor's south side: the rooms' openings are walled up there.
		var a := RESPOND_X * s
		var b := WALL * s
		var line := PackedVector2Array([Vector2(minf(a, b), 0)])
		if centre != "gate":
			line.append_array(MeshKit.opening(DOOR_HALF, DOOR_SPRING, DOOR_RISE, 0.0, SLOT_X * s))
		line.append_array([Vector2(maxf(a, b), 0), Vector2(maxf(a, b), 6.9), Vector2(minf(a, b), 6.9)])
		k.prism(stone, line, -OUTER, -WALL, 0.0, trim, false)
		# Plinth, broken by the portal.
		for r: Vector2 in ([Vector2(4.95, 12.9)] if centre == "gate" else [Vector2(9.0, 12.9)]):
			k.block(ashlar, Vector3(minf(r.x * s, r.y * s), 0, -WALL - 0.05), Vector3(maxf(r.x * s, r.y * s), 0.55, -WALL + 0.09), 0.04)
		respond(k, Vector3(RESPOND_X * s, 0, -WALL + 0.05))
		respond(k, Vector3(CORNER_X * s, 0, -WALL + 0.05))
	var w := RESPOND_X
	match centre:
		"window":
			# Low wall with a seat, then three lancets under one arch, deep in the masonry.
			k.block(ashlar, Vector3(-w, 0, -WALL - 0.3), Vector3(w, 0.95, -WALL), 0.03)
			k.block(trim, Vector3(-2.35, 0.95, -OUTER), Vector3(2.35, 1.06, -WALL + 0.12), 0.03)
			var line := PackedVector2Array([Vector2(-w, 0.95)])
			line.append_array(MeshKit.opening(2.05, 3.1, 2.5, 0.95, 0.0, 12))
			line.append_array([Vector2(w, 0.95), Vector2(w, 6.9), Vector2(-w, 6.9)])
			k.prism(stone, line, -OUTER, -WALL, 0.0, trim, false)
			_tracery(k, 2.05, 1.06, 3.1, 2.5, -OUTER + 0.22)
			_portal_moulding(k, 2.05, 3.1, 2.5, 0.95)
		"niche":
			k.block(ashlar, Vector3(-w, 0, -WALL - 0.3), Vector3(w, 0.7, -WALL), 0.03)
			var line := PackedVector2Array([Vector2(-w, 0.7)])
			line.append_array(MeshKit.opening(1.05, 3.0, 1.5, 0.7))
			line.append_array([Vector2(w, 0.7), Vector2(w, 6.9), Vector2(-w, 6.9)])
			k.prism(stone, line, -OUTER, -WALL, 0.0, trim, false)
			k.block(trim, Vector3(-1.2, 0.7, -OUTER), Vector3(1.2, 0.8, -WALL + 0.12), 0.03)
			var back: Array[PackedVector3Array] = []
			for i in 9:
				var t := PI * i / 8.0
				back.append(PackedVector3Array([Vector3(-cos(t) * 1.05, 0.8, -WALL - 0.1 - sin(t) * 0.48), Vector3(-cos(t) * 1.05, 4.6, -WALL - 0.1 - sin(t) * 0.48)]))
			k.grid(LevelMats.web(), back, true)
			_portal_moulding(k, 1.05, 3.0, 1.5, 0.7)
		"gate":
			var line := PackedVector2Array([Vector2(-w, 0)])
			line.append_array(MeshKit.opening(2.6, 3.0, 2.6))
			line.append_array([Vector2(w, 0), Vector2(w, 6.9), Vector2(-w, 6.9)])
			k.prism(stone, line, -OUTER, -WALL, 0.0, trim, false)
			_portal_moulding(k, 2.6, 3.0, 2.6, 0.0)
		_:
			k.prism(stone, PackedVector2Array([Vector2(-w, 0), Vector2(w, 0), Vector2(w, 6.9), Vector2(-w, 6.9)]), -OUTER, -WALL, 0.0, null, false)
			k.block(ashlar, Vector3(-w + 0.3, 0, -WALL - 0.05), Vector3(w - 0.3, 0.55, -WALL + 0.09), 0.04)

static func _portal_moulding(k: MeshKit, half: float, spring: float, rise: float, base: float) -> void:
	var trim := LevelMats.trim()
	var path := MeshKit.opening(half, spring, rise, base)
	k.moulding(trim, path, PackedVector2Array([Vector2(0, 0), Vector2(0.07, 0), Vector2(0.07, 0.08), Vector2(0.03, 0.12), Vector2(0.03, 0.2), Vector2(0.09, 0.24), Vector2(0.09, 0.32), Vector2(0, 0.38)]), -WALL)

## Three lancets and a round light under one arch; glass behind.
static func _tracery(k: MeshKit, half: float, base: float, spring: float, rise: float, z: float) -> void:
	var trim := LevelMats.trim()
	var glass := LevelMats.window(Palette.ORANGE)
	var line := MeshKit.opening(half, spring, rise, base, 0.0, 12)
	k.push(Transform3D(Basis.IDENTITY, Vector3(0, 0, z - 0.12)))
	k.prism(glass, line, -0.01, 0.0, 0.0, null, false)
	k.pop()
	var w := half * 2.0 / 3.0
	for i in 3:
		var cx := -half + (i + 0.5) * w
		var top := spring + (0.55 if i == 1 else -0.15)
		var path := MeshKit.opening(w * 0.5 - 0.03, top, w * 0.62, base, cx, 6)
		var p3 := PackedVector3Array()
		for q in path:
			p3.append(Vector3(q.x, q.y, z))
		k.tube(trim, p3, 0.055, 6)
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, spring + 1.66, z)))
	k.torus(trim, 0.36, 0.055, 20, 6)
	for i in 4:
		k.push(Transform3D(Basis.IDENTITY, Vector3(cos(i * PI * 0.5), 0, sin(i * PI * 0.5)) * 0.17))
		k.torus(trim, 0.15, 0.025, 12, 5)
		k.pop()
	k.pop()
	for s: float in [-1.0, 1.0]:
		k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(1.08 * s, spring + 0.92, z)))
		k.torus(trim, 0.24, 0.045, 16, 6)
		k.pop()
	# Iron saddle bars.
	for y: float in [1.7, 2.35, 3.0]:
		k.box(LevelMats.iron(), Vector3(0, y, z - 0.05), Vector3(half * 2.0, 0.03, 0.03), 0.0)

static func bay_point(q: Array[Vector2], u: float, v: float, lift := 0.0) -> Vector3:
	var a := q[0].lerp(q[1], (u + 1.0) * 0.5)
	var b := q[3].lerp(q[2], (u + 1.0) * 0.5)
	var p := a.lerp(b, (v + 1.0) * 0.5)
	return Vector3(p.x, SPRING + MeshKit.arch_height(minf(absf(u), absf(v)) * 2.5, 2.5, RISE) + lift, p.y)

## A groin vault over a quadrangle of points (x, z), with ribs and a boss.
static func groin(k: MeshKit, q: Array[Vector2], mat: Material, wall_ribs: Array[int] = []) -> void:
	const NA := 5
	const NS := 5
	for web in 4:
		for hand: float in [-1.0, 1.0]:
			var rows: Array[PackedVector3Array] = []
			for i in NA + 1:
				# Denser towards the springing, where the curve is steep.
				var a := sqrt(float(i) / NA)
				var row := PackedVector3Array()
				for j in NS + 1:
					var s := hand * a * (1.0 - pow(1.0 - float(j) / NS, 1.5))
					match web:
						0: row.append(bay_point(q, s, a))
						1: row.append(bay_point(q, s, -a))
						2: row.append(bay_point(q, a, s))
						_: row.append(bay_point(q, -a, s))
				rows.append(row)
			var n := (rows[NA][1] - rows[NA][0]).cross(rows[NA][0] - rows[NA - 1][0])
			k.grid(mat, rows, n.y > 0.0)
	var trim := LevelMats.trim()
	for d: float in [1.0, -1.0]:
		var path := PackedVector3Array()
		for i in 25:
			var t := -cos(PI * i / 24.0)
			path.append(bay_point(q, t, t * d, 0.01))
		k.rib(trim, path, 0.17, 0.17)
	for e in wall_ribs:
		var path := PackedVector3Array()
		for i in 19:
			var t := -cos(PI * i / 20.0)
			match e:
				0: path.append(bay_point(q, t, -1.0))
				1: path.append(bay_point(q, 1.0, t))
				2: path.append(bay_point(q, t, 1.0))
				_: path.append(bay_point(q, -1.0, t))
		k.rib(trim, path, 0.3, 0.24)
	var c := bay_point(q, 0, 0)
	k.push(Transform3D(Basis.IDENTITY, c))
	k.lathe(trim, PackedVector2Array([Vector2(0.0, -0.32), Vector2(0.1, -0.31), Vector2(0.14, -0.26), Vector2(0.24, -0.22), Vector2(0.27, -0.14), Vector2(0.2, 0.05)]), 12)
	k.pop()

static func bays() -> Array:
	var out := []
	out.append([Vector2(-PIER, -PIER), Vector2(-PIER_X, -PIER), Vector2(-RESPOND_X, -WALL), Vector2(-CORNER_X, -WALL)] as Array[Vector2])
	out.append([Vector2(-PIER_X, -PIER), Vector2(PIER_X, -PIER), Vector2(RESPOND_X, -WALL), Vector2(-RESPOND_X, -WALL)] as Array[Vector2])
	out.append([Vector2(PIER_X, -PIER), Vector2(PIER, -PIER), Vector2(CORNER_X, -WALL), Vector2(RESPOND_X, -WALL)] as Array[Vector2])
	return out

static func _vaults(k: MeshKit) -> void:
	var all := bays()
	var web := LevelMats.web()
	groin(k, all[0], web, [2] as Array[int])
	groin(k, all[1], web, [1, 2, 3] as Array[int])
	groin(k, all[2], web, [2] as Array[int])

static func corner_bay() -> Array[Vector2]:
	return [Vector2(PIER, -PIER), Vector2(CORNER_X, -WALL), Vector2(WALL, -WALL), Vector2(WALL, -CORNER_X)]

static func _corner(k: MeshKit, kind: String) -> void:
	var ashlar := LevelMats.ashlar()
	var trim := LevelMats.trim()
	# A wall on an arch closes the bay on either side.
	var a := Vector3(PIER, 0, -PIER)
	for i in 2:
		var b := Vector3(CORNER_X, 0, -WALL) if i == 0 else Vector3(WALL, 0, -CORNER_X)
		var d := (b - a).normalized()
		var length := a.distance_to(b)
		k.push(Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), a))
		var half := (length - 0.42 - 0.18) * 0.5
		var mid := 0.42 + half
		var line := PackedVector2Array([Vector2(0, SPRING)])
		line.append_array(MeshKit.arch(half, SPRING, 2.25, 10, mid))
		line.append_array([Vector2(length + 0.1, SPRING), Vector2(length + 0.1, 6.9), Vector2(0, 6.9)])
		k.prism(ashlar, line, -0.22, 0.22, 0.0, trim)
		var profile := PackedVector2Array([Vector2(0, 0), Vector2(0.06, 0), Vector2(0.06, 0.1), Vector2(0, 0.18)])
		k.moulding(trim, MeshKit.arch(half, SPRING, 2.25, 10, mid), profile, 0.22)
		k.push(Transform3D(Basis(Vector3.UP, PI), Vector3(mid * 2.0, 0, 0)))
		k.moulding(trim, MeshKit.arch(half, SPRING, 2.25, 10, mid), profile, 0.22)
		k.pop()
		k.pop()
	if kind == "vault":
		groin(k, corner_bay(), LevelMats.web())
		return
	# Timber ceiling round the turret.
	var c := Vector2(TURRET, -TURRET)
	ring_plate(k, LevelMats.planks(), PackedVector2Array(corner_bay()), c, TURRET_R - 0.06, 5.9, true)
	for i in 3:
		var dir := Vector3(-1, 0, 1).normalized().rotated(Vector3.UP, (i - 1) * 0.42)
		var from := Vector3(c.x, 5.78, c.y) + dir * 1.9
		var to := from + dir * (1.85 if i == 1 else 1.05)
		k.push(Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), (from + to) * 0.5))
		k.box(LevelMats.wood(), Vector3.ZERO, Vector3(from.distance_to(to), 0.24, 0.2), 0.02)
		k.pop()

## A level plate with a round hole, as spokes from the hole to the rim. Every corner of the rim gets a spoke of its own.
static func ring_plate(k: MeshKit, mat: Material, rim: PackedVector2Array, c: Vector2, hole: float, y: float, down: bool) -> void:
	const N := 32
	var angles: Array[float] = []
	for i in N:
		angles.append(TAU * i / N)
	for q in rim:
		var a := fposmod((q - c).angle(), TAU)
		if not angles.any(func(o: float) -> bool: return absf(o - a) < 1e-3):
			angles.append(a)
	angles.sort()
	for i in angles.size():
		var d0 := Vector2.from_angle(angles[i])
		var d1 := Vector2.from_angle(angles[(i + 1) % angles.size()])
		var i0 := c + d0 * hole
		var i1 := c + d1 * hole
		var o0 := _to_rim(rim, c, d0)
		var o1 := _to_rim(rim, c, d1)
		var p := [Vector3(i0.x, y, i0.y), Vector3(o0.x, y, o0.y), Vector3(o1.x, y, o1.y), Vector3(i1.x, y, i1.y)]
		if down:
			k.quad(mat, p[0], p[1], p[2], p[3])
		else:
			k.quad(mat, p[3], p[2], p[1], p[0])

static func _to_rim(rim: PackedVector2Array, c: Vector2, d: Vector2) -> Vector2:
	for i in rim.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(c, c + d * 100.0, rim[i], rim[(i + 1) % rim.size()])
		if hit != null:
			return hit
	return c

static func rect_rim(r: Rect2) -> PackedVector2Array:
	return [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]

static func _paving(k: MeshKit, holes: bool) -> void:
	var tile := LevelMats.paving()
	var dark := LevelMats.paving_dark()
	for side in 4:
		k.push(Transform3D(side_basis(side), Vector3.ZERO))
		floor_rect(k, dark, Rect2(-8.7, -8.9, 17.4, 0.95))
		floor_rect(k, tile, Rect2(-8.7, -12.7, 17.4, 3.8))
		floor_rect(k, dark, Rect2(-8.7, -OUTER, 17.4, 1.3))
		var r := Rect2(8.7, -OUTER, OUTER - 8.7, OUTER - 8.7)
		if holes and side % 2 == 0:
			ring_plate(k, tile, rect_rim(r), Vector2(TURRET, -TURRET), TURRET_R - 0.1, 0.0, false)
		else:
			floor_rect(k, tile, r)
		k.pop()

static func floor_rect(k: MeshKit, mat: Material, r: Rect2) -> void:
	k.quad(mat, Vector3(r.position.x, 0, r.end.y), Vector3(r.end.x, 0, r.end.y), Vector3(r.end.x, 0, r.position.y), Vector3(r.position.x, 0, r.position.y))

static func collide_box(body: CollisionObject3D, centre: Vector3, size: Vector3, basis := Basis.IDENTITY) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.transform = Transform3D(basis, centre)
	body.add_child(c)
	return c
