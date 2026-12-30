class_name RoomDoor
extends Node3D
## The door of a room as those inside see it: the back of what the gallery sees as a RoomPortal, dressed like the room.
## It belongs to the room and not to the portal, because nothing of the storey is drawn while the door is shut.
## Both sides move by place(), so they are one door. Origin and size are those of the doorway; what is built here
## faces +Z, and the whole node is turned towards the room.

const Kit := preload("res://rooms/kit_tech.gd")
const HALF := 1.22        ## a little wider than the doorway: nobody sees past the edge
const TALL := 3.02
const BACK := -0.07       ## here the leaf of the portal begins
const FACE := 0.05
const SLIDE := 1.17       ## metres that a leaf goes to its side
const LIFT := 2.92        ## and the one that goes up
const HALL := Color("#FFC98C")   ## what shines in under a shut door

static var _stained: StandardMaterial3D

var way := "lift"
var _leaves: Array[Node3D] = []
var _gleam := Node3D.new()

## How the door of a room with this theme moves: "wood" and "split" have two leaves that slide apart, "lift" has one that rises.
static func way_of(theme: String) -> String:
	return "wood" if theme in ["great_hall", "archive", "observatory"] else ("split" if theme in ["signals_room", "glasshouse", "alchemy_lab"] else "lift")

## Where leaves are when the door is open so far, 0 shut … 1 open. The first one is that at -X.
static func place(leaves: Array[Node3D], how: String, open: float) -> void:
	var e := open * open * (3.0 - 2.0 * open)
	for i in leaves.size():
		if how == "lift":
			leaves[i].position.y = e * LIFT
		else:
			leaves[i].position.x = e * SLIDE * (-1.0 if i == 0 else 1.0)
			leaves[i].visible = e < 0.995      # it is all in the wall

func _init(theme := "") -> void:
	name = "Door"
	rotation.y = PI
	way = way_of(theme)
	for i in (1 if way == "lift" else 2):
		var leaf := Node3D.new()
		leaf.name = "Leaf%d" % i
		add_child(leaf)
		_leaves.append(leaf)
		var b := MeshBatch.new()
		var s := -1.0 if i == 0 else 1.0
		match theme:
			"great_hall": _hall(b, leaf, s)
			"archive": _library(b, leaf, s)
			"observatory": _heavens(b, leaf, s)
			"alchemy_lab": _lab(b, leaf, s)
			"signals_room": _studio(b, leaf, s)
			"glasshouse": _garden(b, leaf, s)
			"reactor_crypt": _vault(b, leaf)
			"foundry": _shutter(b, leaf)
			_: _portcullis(b, leaf)
		b.commit(leaf, "Work")
		StationPack.weld(leaf).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # there is nothing behind it
	_gleam.name = "Gleam"
	add_child(_gleam)
	var gap := MeshBatch.new()
	gap.box(Mats.glow(HALL, 0.35), Vector3(0, 0.008, FACE + 0.012), Vector3(2.4, 0.016, 0.004))
	gap.commit(_gleam, "Gap", false)
	var pool := RoomKit.halo(_gleam, Vector3(0, 0.02, 0.3), Vector2(3.0, 0.8), Color(HALL, 0.7 if Moods.plain() else 0.26), false)
	pool.rotation.x = -PI * 0.5
	(pool.material_override as StandardMaterial3D).render_priority = -9     # names are drawn over it

func _ready() -> void:
	if _stained and _stained.emission_texture == null:
		var glass := await RoomSigns.paint(self, "stained glass", Vector2i(704, 768), _draw_tree)
		_stained.emission_texture = glass
		_stained.albedo_texture = glass

func move(open: float) -> void:
	place(_leaves, way, open)
	_gleam.visible = open <= 0.0

# --- pieces -----------------------------------------------------------------------------------------------------------

## Half of a round, on the side of this leaf. The other half is on the other one, and an open door takes them apart.
static func _half(at: Vector3, radius: float, s: float, steps := 18) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in steps + 1:
		var a := PI * (0.5 - float(i) / steps)
		out.append(at + Vector3(s * cos(a), sin(a), 0) * radius)
	return out

static func _flat(b: MeshBatch, mat: Material, outline: PackedVector3Array, z: float, thick: float) -> void:
	var flat := PackedVector2Array()
	for p in outline:
		flat.append(Vector2(p.x, p.y))
	b.xf = Transform3D(Basis.IDENTITY, Vector3(0, 0, z))
	b.extrude(mat, flat, thick)
	b.home()

## A wall anchor, a smith's flourish: a line that rolls itself up.
static func _scroll(b: MeshBatch, mat: Material, from: Vector3, s: float, up: float, size: float) -> void:
	var path := PackedVector3Array()
	for i in 19:
		var t := i / 18.0
		var a := PI * 0.5 - t * PI * 1.75
		var r := size * (1.0 - 0.72 * t)
		path.append(from + Vector3(-s * (cos(a) * r + size * 0.9 * t), up * (size - sin(a) * r), 0))
	b.tube(mat, path, size * 0.13, 6)

static func _rivet(b: MeshBatch, mat: Material, at: Vector3, radius := 0.02) -> void:
	b.lathe_at(mat, at, PackedVector2Array([Vector2(radius, 0), Vector2(radius * 0.75, radius * 0.55), Vector2(0, radius * 0.85)]), 8, Basis(Vector3.RIGHT, PI * 0.5))

## Places from 0 to 1 that lie evenly and in no order, without a dice.
static func _strewn(i: int) -> Vector2:
	return Vector2(fposmod(0.5 + i * 0.7549, 1.0), fposmod(0.5 + i * 0.5698, 1.0))

## The planks or the plate that everything else is fixed to.
static func _board(b: MeshBatch, mat: Material, x0: float, x1: float, front := FACE) -> void:
	b.box(mat, Vector3((x0 + x1) * 0.5, TALL * 0.5, (BACK + front) * 0.5), Vector3(absf(x1 - x0), TALL, front - BACK), 0.006)

static func _plate(b: MeshBatch, leaf: Node3D, at: Vector3, size: Vector2, plate: Material, words: Array, ink: Material, font := RoomKit.RAJDHANI) -> void:
	b.box(plate, at, Vector3(size.x, size.y, 0.014), 0.004)
	var y := at.y + (words.size() - 1) * 0.5 * size.y / words.size()
	for line: String in words:
		RoomKit.letters(leaf, line, Vector3(at.x, y, at.z + 0.007), size.y / words.size() * 0.72, ink, font, size.x - 0.05, 0.004)
		y -= size.y / words.size()

# --- two leaves of wood -------------------------------------------------------------------------------------------------

## Oak and wrought iron. The mark of the castle sits across both leaves: the 1 goes with one, the 4 with the other.
static func _hall(b: MeshBatch, leaf: Node3D, s: float) -> void:
	var oak := RoomKit.oak(Color("#C79A6E"))
	var iron := RoomKit.metal(Color("#54585E"), 0.5, 0.4)
	var brass := RoomKit.metal(Color("#D2A050"), 0.34, 0.55)
	for i in 5:
		var x := 0.122 + i * 0.244
		b.box(oak, Vector3(s * x, TALL * 0.5, -0.01 - 0.007 * (i % 2)), Vector3(0.24, TALL, 0.12), 0.012)
	b.box(iron, Vector3(s * 0.02, TALL * 0.5, FACE + 0.008), Vector3(0.04, TALL, 0.02), 0.004)
	for y: float in [0.46, 2.56]:
		# A strap as long as the leaf, that ends in a spearhead.
		_flat(b, iron, PackedVector3Array([Vector3(s * 1.22, y - 0.06, 0), Vector3(s * 0.42, y - 0.036, 0), Vector3(s * 0.33, y - 0.09, 0), Vector3(s * 0.12, y, 0), Vector3(s * 0.33, y + 0.09, 0), Vector3(s * 0.42, y + 0.036, 0), Vector3(s * 1.22, y + 0.06, 0)]), FACE - 0.004, 0.02)
		for up: float in [-1.0, 1.0]:
			_scroll(b, iron, Vector3(s * 0.86, y + up * 0.03, FACE + 0.008), s, up, 0.15)
		for x: float in [0.32, 0.6, 1.1]:
			_rivet(b, iron, Vector3(s * x, y, FACE + 0.014), 0.026)
	var at := Vector3(0, 1.62, 0)
	var disc := _half(at, 0.5, s)
	_flat(b, iron, disc, FACE - 0.004, 0.018)
	for r: Vector2 in [Vector2(0.475, 0.026), Vector2(0.395, 0.009)]:
		b.tube(brass, _half(at + Vector3(0, 0, FACE + 0.018), r.x, s, 26), r.y, 8)
	RoomKit.letters(leaf, "1" if s < 0.0 else "4", Vector3(s * 0.175, 1.62 - s * 0.12, FACE + 0.02), 0.32, brass, RoomKit.CINZEL, 0.0, 0.03)
	# Half of the fraction bar, cut where the leaves meet.
	_flat(b, brass, PackedVector3Array([at, at + Vector3(0, s * 0.028, 0), at + Vector3(s * 0.2, s * 0.345, 0), at + Vector3(s * 0.225, s * 0.325, 0), at + Vector3(s * 0.017, 0, 0)]), FACE + 0.01, 0.024)
	b.ring(iron, Vector3(s * 0.2, 0.93, FACE + 0.03), 0.085, 0.014, Vector3(0, 0.25, 1), 20, 6)
	_rivet(b, iron, Vector3(s * 0.2, 1.02, FACE), 0.045)

## Buttoned leather on a frame of dark wood, and two plates for people who know their stacks.
static func _library(b: MeshBatch, leaf: Node3D, s: float) -> void:
	var wood := RoomKit.oak(Color("#7A4E30"))
	var brass := RoomKit.metal(Color("#C99A4C"), 0.32, 0.6)
	var hide := Mats.plain(Color("#5E1F1A"), 0.42)
	_board(b, wood, s * 0.0, s * HALF, 0.02)
	for x: float in [0.06, 1.14]:
		b.box(wood, Vector3(s * x, TALL * 0.5, 0.045), Vector3(0.12 if x < 1.0 else 0.16, TALL, 0.07), 0.012)
	for y: Vector2 in [Vector2(0.26, 0.52), Vector2(2.92, 0.2)]:
		b.box(wood, Vector3(s * 0.59, y.x, 0.045), Vector3(0.94, y.y, 0.07), 0.012)
	b.box(brass, Vector3(s * 0.59, 0.27, 0.084), Vector3(0.86, 0.34, 0.008), 0.003)
	# Buttons sit where the diagonals meet; between them the leather swells.
	var low := Vector2(0.12, 0.52)
	var size := Vector2(0.94, 2.3)
	var cell := Vector2(size.x / 3.0, size.y / 5.0)
	var swell := func(p: Vector2) -> float:
		var q := Vector2(p.x / cell.x + p.y / cell.y, p.x / cell.x - p.y / cell.y)
		return 0.03 + 0.046 * pow(absf(sin(q.x * PI) * sin(q.y * PI)), 0.42)
	var cols := 30
	var rows := 50
	var at := func(i: int, j: int) -> Vector2: return Vector2(size.x * i / cols, size.y * j / rows)
	var point := func(i: int, j: int) -> Vector3:
		var p: Vector2 = at.call(i, j)
		return Vector3(s * (low.x + p.x), low.y + p.y, float(swell.call(p)))
	var normal := func(i: int, j: int) -> Vector3:
		var p: Vector2 = at.call(i, j)
		var e := 0.012
		var tilt := Vector2(float(swell.call(p + Vector2(e, 0))) - float(swell.call(p - Vector2(e, 0))), float(swell.call(p + Vector2(0, e))) - float(swell.call(p - Vector2(0, e)))) / (2.0 * e)
		return Vector3(-tilt.x * s, -tilt.y, 1).normalized()
	for j in rows:
		for i in cols:
			var k := [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			var mid: Vector2 = (at.call(i, j) + at.call(i + 1, j + 1)) * 0.5 / cell
			if absf(sin((mid.x + mid.y) * PI)) < absf(sin((mid.x - mid.y) * PI)):
				k = [k[1], k[2], k[3], k[0]]      # the edge inside the square runs along the seam that is nearer
			if s < 0.0:
				k = [k[0], k[3], k[2], k[1]]
			var c := k.map(func(g: Vector2i) -> Vector3: return point.call(g.x, g.y))
			b.quad(hide, c[0], c[1], c[2], c[3], Vector2.ZERO, k.map(func(g: Vector2i) -> Vector3: return normal.call(g.x, g.y)))
	for j in 11:
		for i in 7:
			if (i + j) % 2 == 0:
				_rivet(b, brass, Vector3(s * (low.x + i * cell.x * 0.5), low.y + j * cell.y * 0.5, 0.036), 0.019)
	_plate(b, leaf, Vector3(s * 0.25, 1.3, 0.108), Vector2(0.2, 0.5), brass, ["PUSH" if s < 0.0 else "POP"], Mats.plain(Color("#1C1206"), 0.8), RoomKit.CINZEL)

## Midnight lacquer with the sky let in in brass. The sun stands on the gap: it opens first.
static func _heavens(b: MeshBatch, leaf: Node3D, s: float) -> void:
	var blue := Mats.plain(Color("#1B2A66"), 0.36)
	var deep := Mats.plain(Color("#111A44"), 0.4)
	var brass := RoomKit.metal(Color("#D6A857"), 0.32, 0.55)
	var sun := Mats.glow(Color("#FFC25E"), 1.3)
	var star := Mats.glow(Color("#DCE6FF"), 1.5)
	_board(b, blue, 0.0, s * HALF, 0.03)
	for x: float in [0.03, 1.15]:
		b.box(deep, Vector3(s * x, TALL * 0.5, 0.04), Vector3(0.06 if x < 1.0 else 0.14, TALL, 0.04), 0.008)
	for y: Vector2 in [Vector2(0.16, 0.32), Vector2(2.94, 0.16)]:
		b.box(deep, Vector3(s * 0.57, y.x, 0.04), Vector3(1.02, y.y, 0.04), 0.008)
	var frame := PackedVector3Array([Vector3(s * 0.075, 0.345, 0.036), Vector3(s * 1.065, 0.345, 0.036), Vector3(s * 1.065, 2.845, 0.036), Vector3(s * 0.075, 2.845, 0.036)])
	b.tube(brass, frame, 0.008, 6, true)
	var at := Vector3(0, 1.62, 0.035)
	_flat(b, sun, _half(at, 0.17, s), 0.03, 0.05)
	b.tube(brass, _half(at + Vector3(0, 0, 0.03), 0.185, s, 20), 0.014, 6)
	for i in 8:
		# Straight rays and wavy ones would take turns; from three metres long and short ones do as well.
		var a := PI * (0.5 - (i + 0.5) / 8.0)
		var d := Vector3(s * cos(a), sin(a), 0)
		var w := Vector3(-d.y, d.x, 0) * 0.026
		_flat(b, brass, PackedVector3Array([at + d * 0.21 - w, at + d * (0.36 if i % 2 == 0 else 0.29), at + d * 0.21 + w]), 0.03, 0.014)
	var worlds := [Color("#E8C48A"), Color("#5FA8E8"), Color("#D0603C"), Color("#E0B06A")]
	for i in 4:
		var r := [0.46, 0.62, 0.8, 0.99][i] as float
		b.tube(brass, _half(at, r, s, 30), 0.006, 5)
		var a: float = [[0.9, -0.55, 0.42, -0.95], [-0.7, 0.62, -0.3, 0.98]][0 if s < 0.0 else 1][i]
		if (i % 2 == 0) == (s < 0.0) or i == 3:
			var p := at + Vector3(s * cos(a), sin(a), 0) * r
			b.sphere(Mats.glow(worlds[i], 0.55), p + Vector3(0, 0, 0.01), [0.035, 0.045, 0.04, 0.07][i], 12, 1.0)
			if i == 3 and s > 0.0:
				b.ring(brass, p + Vector3(0, 0, 0.02), 0.115, 0.007, Vector3(0.35, 0.8, 0.55), 24, 5)
	for i in 26:
		var p := Vector2(0.12, 0.4) + _strewn(i + (40 if s > 0.0 else 0)) * Vector2(0.9, 2.4)
		if p.distance_to(Vector2(0, 1.62)) < 0.42 or absf(p.distance_to(Vector2(0, 1.62)) - 0.99) < 0.12:
			continue
		var r := 0.008 + 0.012 * fposmod(i * 0.733, 1.0)
		var c := Vector3(s * p.x, p.y, 0)
		_flat(b, star, PackedVector3Array([c + Vector3(r * 2.0, 0, 0), c + Vector3(r * 0.4, r * 0.4, 0), c + Vector3(0, r * 2.0, 0), c + Vector3(-r * 0.4, r * 0.4, 0), c + Vector3(-r * 2.0, 0, 0), c + Vector3(-r * 0.4, -r * 0.4, 0), c + Vector3(0, -r * 2.0, 0), c + Vector3(r * 0.4, -r * 0.4, 0)]), 0.03, 0.004)
	_plate(b, leaf, Vector3(s * 0.57, 0.17, 0.066), Vector2(0.72, 0.16), brass, ["PER SUDO" if s < 0.0 else "AD ASTRA"], Mats.plain(Color("#1C1206"), 0.8), RoomKit.CINZEL)

# --- two leaves that slide ------------------------------------------------------------------------------------------------

## Enamelled iron with a porthole in each leaf. What swims behind the glass is not the corridor.
static func _lab(b: MeshBatch, leaf: Node3D, s: float) -> void:
	var enamel := RoomKit.uv_mat("green_metal_rust", 2.4, Color(1.45, 1.6, 1.4), 0.75)
	var steel := Kit.steel(true)
	var brass := RoomKit.metal(Color("#C08A46"), 0.34, 0.6)
	_board(b, enamel, 0.0, s * HALF, 0.03)
	b.box(steel, Vector3(s * 0.025, TALL * 0.5, 0.03), Vector3(0.05, TALL, 0.05), 0.008)
	for y: float in [0.86, 2.62]:
		b.box(enamel, Vector3(s * 0.63, y, 0.04), Vector3(1.14, 0.1, 0.04), 0.01)
		for i in 6:
			_rivet(b, steel, Vector3(s * (0.14 + i * 0.2), y, 0.06), 0.017)
	var at := Vector3(s * 0.63, 1.77, 0)
	var r := 0.36
	var hue := Color("#7CFF4E") if s < 0.0 else Color("#C65CFF")
	var full := PackedVector3Array()
	var liquid := PackedVector3Array()
	for i in 33:
		var a := TAU * i / 32.0
		full.append(at + Vector3(cos(a), sin(a), 0) * r)
	# The surface has not come to rest since somebody last slammed the door.
	for i in 13:
		var x := lerpf(0.94, -0.94, i / 12.0)
		liquid.append(at + Vector3(x * r, r * (0.34 + 0.05 * sin(x * 5.0 + s)), 0))
	for i in range(1, 16):
		var a := lerpf(PI - 0.345, TAU + 0.345, i / 16.0)
		liquid.append(at + Vector3(cos(a), sin(a), 0) * r)
	full.remove_at(32)
	_flat(b, Mats.glow(hue, 0.10), full, 0.03, 0.006)
	_flat(b, Mats.glow(hue, 0.62), liquid, 0.034, 0.006)
	for i in 9:
		var q := _strewn(i + (9 if s > 0.0 else 0))
		var p := at + Vector3((q.x - 0.5) * r * 1.3, r * (0.26 - 0.95 * q.y), 0.04)
		b.sphere(Mats.glow(hue.lerp(Color.WHITE, 0.45), 1.3), p, 0.009 + 0.016 * fposmod(i * 0.29, 1.0), 8, 1.0)
	b.ring(brass, at + Vector3(0, 0, 0.05), r + 0.035, 0.042, Vector3.BACK, 40, 8)
	for i in 10:
		var a := TAU * (i + 0.5) / 10.0
		_rivet(b, steel, at + Vector3(cos(a), sin(a), 0) * (r + 0.035) + Vector3(0, 0, 0.088), 0.019)
	# A bar to push with the elbow.
	b.tube(brass, PackedVector3Array([Vector3(s * 0.2, 1.08, 0.13), Vector3(s * 1.06, 1.08, 0.13)]), 0.024, 10)
	for x: float in [0.24, 1.02]:
		b.box(steel, Vector3(s * x, 1.08, 0.08), Vector3(0.06, 0.09, 0.12), 0.012)
	b.box(Kit.hazard(Color("#E8B21C")), Vector3(s * 0.64, 0.2, 0.036), Vector3(1.1, 0.26, 0.012))
	_plate(b, leaf, Vector3(s * 0.63, 0.58, 0.038), Vector2(0.86, 0.2), Mats.plain(Color("#E6DFC8"), 0.45), ["WASH YOUR HANDS" if s < 0.0 else "TWICE IF THEY GLOW"], RoomKit.sign_paint(Color("#3A1512")))

## A studio door: wedges of foam that swallow every word, and the two things that one says last on a line.
static func _studio(b: MeshBatch, leaf: Node3D, s: float) -> void:
	var frame := Kit.paint(Color("#4A3A3A"), 0.4, 0.2, 0.5, true)
	var steel := Kit.steel(true)
	var foam := Mats.plain(Color("#4C4648"), 0.92)
	_board(b, frame, 0.0, s * HALF, 0.02)
	for x: float in [0.05, 1.17]:
		b.box(frame, Vector3(s * x, TALL * 0.5, 0.045), Vector3(0.1, TALL, 0.07), 0.01)
	for y: Vector2 in [Vector2(0.17, 0.34), Vector2(2.66, 0.72)]:
		b.box(frame, Vector3(s * 0.61, y.x, 0.045), Vector3(1.02, y.y, 0.07), 0.01)
	var cell := 0.17
	for j in 11:
		for i in 6:
			var c := Vector3(s * (0.1 + (i + 0.5) * cell), 0.34 + (j + 0.5) * 0.178, 0.02)
			if i in [0, 1] and j in range(4, 10):
				continue      # here is the window
			var tip := c + Vector3(0, 0, 0.085)
			var h := Vector3(cell * 0.5, 0.089, 0)
			for k in 4:
				var p := c + [Vector3(-h.x, -h.y, 0), Vector3(h.x, -h.y, 0), h, Vector3(-h.x, h.y, 0)][k] as Vector3
				var q := c + [Vector3(h.x, -h.y, 0), h, Vector3(-h.x, h.y, 0), Vector3(-h.x, -h.y, 0)][k] as Vector3
				b.tri(foam, p, q, tip, (q - p).cross(tip - p).normalized())
	# Wired glass, with the light of the corridor in it.
	var at := Vector3(s * 0.27, 1.586, 0)
	b.box(Mats.glow(Color("#7FA6D8"), 0.34), at + Vector3(0, 0, 0.03), Vector3(0.24, 0.98, 0.01))
	for x: float in [-1.0, 1.0]:
		b.box(steel, at + Vector3(x * 0.135, 0, 0.06), Vector3(0.05, 1.06, 0.07), 0.012)
		b.box(steel, at + Vector3(0, x * 0.51, 0.06), Vector3(0.3, 0.05, 0.07), 0.012)
	for i in 7:
		b.box(steel, at + Vector3(0, -0.42 + i * 0.14, 0.037), Vector3(0.24, 0.007, 0.004))
	b.box(steel, at + Vector3(0, 0, 0.037), Vector3(0.007, 0.98, 0.004))
	b.tube(steel, PackedVector3Array([Vector3(s * 0.05, 0.66, 0.08), Vector3(s * 0.05, 0.7, 0.15), Vector3(s * 0.05, 1.5, 0.15), Vector3(s * 0.05, 1.54, 0.08)]), 0.017, 8)
	b.box(Mats.plain(Color("#120507"), 0.4), Vector3(s * 0.61, 2.66, 0.084), Vector3(0.86, 0.36, 0.016), 0.004)
	RoomKit.letters(leaf, "OVER" if s < 0.0 else "OUT", Vector3(s * 0.61, 2.66, 0.094), 0.27, Mats.glow(Color("#FF3B24"), 0.9), RoomKit.RAJDHANI, 0.74, 0.006)

## Iron and stained glass: a tree that grows on the gap. Whoever comes in walks through the middle of it.
static func _garden(b: MeshBatch, leaf: Node3D, s: float) -> void:
	var iron := Kit.paint(Color("#35584C"), 0.5, 0.15, 0.5, true)
	var brass := RoomKit.metal(Color("#C08A46"), 0.34, 0.6)
	if _stained == null:
		_stained = StandardMaterial3D.new()
		_stained.roughness = 0.35
		_stained.albedo_color = Color(0.35, 0.35, 0.35)      # most of its light comes from behind
		_stained.emission_enabled = true
		_stained.emission = Color.BLACK
		_stained.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		_stained.emission_energy_multiplier = Mats.energy(0.55)
	_board(b, iron, 0.0, s * HALF, 0.0)
	for x: float in [0.035, 1.17]:
		b.box(iron, Vector3(s * x, TALL * 0.5, 0.03), Vector3(0.07 if x < 1.0 else 0.1, TALL, 0.09), 0.012)
	for y: Vector2 in [Vector2(0.24, 0.48), Vector2(2.96, 0.12)]:
		b.box(iron, Vector3(s * 0.61, y.x, 0.03), Vector3(1.04, y.y, 0.07), 0.012)
	for x: float in [0.3, 0.9]:
		b.box(iron, Vector3(s * x, 0.24, 0.07), Vector3(0.42, 0.3, 0.02), 0.008)
	# The picture goes over both leaves. x and u run the same way on either.
	var x0 := 0.07 if s > 0.0 else -1.12
	var x1 := x0 + 1.05
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector3(x0, 2.9, 0.012), Vector3(x1, 2.9, 0.012), Vector3(x1, 0.48, 0.012), Vector3(x0, 0.48, 0.012)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = corners[i]
		st.set_uv(Vector2((p.x + 1.12) / 2.24, (2.9 - p.y) / 2.42))
		st.set_normal(Vector3.BACK)
		st.add_vertex(p)
	st.set_material(_stained)
	var pane := MeshInstance3D.new()
	pane.name = "Glass"
	pane.mesh = st.commit()
	leaf.add_child(pane)
	# Tendrils of iron where a hand would look for a handle.
	var grip := PackedVector3Array()
	for i in 15:
		var t := i / 14.0
		grip.append(Vector3(s * (0.035 + 0.055 * sin(t * PI) + 0.02 * sin(t * TAU * 1.5)), 0.94 + 0.44 * t, 0.075 + 0.075 * pow(sin(t * PI), 0.6)))
	b.tube(brass, grip, 0.016, 8)

# --- one leaf that rises --------------------------------------------------------------------------------------------------

## A vault door. Four bolts run from the wheel into the walls.
static func _vault(b: MeshBatch, leaf: Node3D) -> void:
	var plate := RoomKit.uv_mat("blue_metal_plate", 2.6, Color("#C6D2DC"), 0.7)
	var steel := Kit.steel(true)
	var iron := Kit.iron(true)
	var cyan := Mats.glow(Color("#3FD0FF"), 0.85)
	_board(b, plate, -HALF, HALF, 0.02)
	for s: float in [-1.0, 1.0]:
		b.box(iron, Vector3(s * 1.1, TALL * 0.5, 0.05), Vector3(0.24, TALL, 0.08), 0.02)
		for i in 9:
			_rivet(b, steel, Vector3(s * 1.1, 0.5 + i * 0.29, 0.09), 0.024)
	for y: float in [0.52, 2.8]:
		b.box(iron, Vector3(0, y, 0.05), Vector3(1.98, 0.2, 0.08), 0.02)
	b.box(Kit.hazard(), Vector3(0, 0.2, 0.05), Vector3(1.96, 0.36, 0.05))
	var at := Vector3(0, 1.64, 0)
	b.lathe_at(iron, at + Vector3(0, 0, 0.02), PackedVector2Array([Vector2(0.62, 0), Vector2(0.62, 0.05), Vector2(0.58, 0.08), Vector2(0.5, 0.08), Vector2(0.48, 0.05), Vector2(0.0, 0.05)]), 40, Basis(Vector3.RIGHT, PI * 0.5))
	b.ring(cyan, at + Vector3(0, 0, 0.072), 0.47, 0.009, Vector3.BACK, 48, 6)
	for i in 4:
		var turn := Basis(Vector3.BACK, PI * 0.5 * i + PI * 0.25)
		var d := turn * Vector3.RIGHT
		b.beam(steel, at + d * 0.6 + Vector3(0, 0, 0.07), at + d * (0.99 / absf(d.x)) + Vector3(0, 0, 0.07), 0.1, 0.07, 0.02)
		b.box(iron, at + d * 0.86 + Vector3(0, 0, 0.075), Vector3(0.13, 0.22, 0.11), 0.02, turn)
	b.ring(steel, at + Vector3(0, 0, 0.19), 0.33, 0.028, Vector3.BACK, 40, 8)
	b.cylinder(steel, at + Vector3(0, 0, 0.13), 0.09, 0.17, 20, 0.015, Basis(Vector3.RIGHT, PI * 0.5))
	for i in 5:
		var d := Basis(Vector3.BACK, TAU * i / 5.0 + PI * 0.5) * Vector3.RIGHT
		b.tube(steel, PackedVector3Array([at + d * 0.08 + Vector3(0, 0, 0.17), at + d * 0.33 + Vector3(0, 0, 0.19)]), 0.018, 8)
		b.sphere(iron, at + d * 0.33 + Vector3(0, 0, 0.19), 0.042, 12)
	_plate(b, leaf, Vector3(0, 2.8, 0.098), Vector2(1.5, 0.16), Mats.plain(Color("#E2A21A"), 0.45), ["A QUARTER OF A TONNE. MIND YOUR HEAD."], RoomKit.sign_paint(Color("#17140F")))

## A roller shutter that has seen some heat, with chains on both sides and a row of slits.
static func _shutter(b: MeshBatch, leaf: Node3D) -> void:
	var slat := Kit.paint(Color("#7C7A76"), 0.55, 0.35, 0.42, true)
	var iron := Kit.iron(true)
	var steel := Kit.steel(true)
	var ember := Mats.glow(Color("#FF8A3C"), 0.9)
	_board(b, iron, -HALF, HALF, 0.0)
	var pitch := 0.128
	var from := 0.46
	for j in 20:
		var y := from + j * pitch
		var rows: Array[Vector3] = []
		var normals: Array[Vector3] = []
		for k in 5:
			var a := PI * (k / 4.0 - 0.5) * 0.92
			rows.append(Vector3(0, y + pitch * (0.5 + 0.5 * sin(a)), 0.012 + 0.05 * cos(a)))
			normals.append(Vector3(0, sin(a), cos(a)))
		for k in 4:
			var x := Vector3(1.02, 0, 0)
			b.quad(slat, rows[k] - x, rows[k] + x, rows[k + 1] + x, rows[k + 1] - x, Vector2(j * 0.37, y), [normals[k], normals[k], normals[k + 1], normals[k + 1]])
		if j == 11:
			for i in 7:
				b.box(iron, Vector3(-0.72 + i * 0.24, y + pitch * 0.5, 0.062), Vector3(0.17, 0.066, 0.012), 0.004)
				b.box(ember, Vector3(-0.72 + i * 0.24, y + pitch * 0.5, 0.068), Vector3(0.14, 0.036, 0.006))
	for s: float in [-1.0, 1.0]:
		b.box(iron, Vector3(s * 1.12, TALL * 0.5, 0.04), Vector3(0.2, TALL, 0.1), 0.012)
		RoomKit.chain(b, steel, Vector3(s * 1.12, 0.5, 0.115), Vector3(s * 1.12, 3.0, 0.115), 0.1)
		b.tube(steel, PackedVector3Array([Vector3(s * 0.62 - 0.12, 0.26, 0.08), Vector3(s * 0.62 - 0.1, 0.26, 0.16), Vector3(s * 0.62 + 0.1, 0.26, 0.16), Vector3(s * 0.62 + 0.12, 0.26, 0.08)]), 0.016, 8)
	b.box(iron, Vector3(0, 0.23, 0.04), Vector3(2.4, 0.46, 0.1), 0.015)
	b.box(Kit.hazard(), Vector3(0, 0.1, 0.092), Vector3(2.3, 0.17, 0.012))
	_plate(b, leaf, Vector3(0, 1.36, 0.076), Vector2(1.0, 0.36), Mats.plain(Color("#E4DCC8"), 0.45), ["CTRL + C DOES NOT", "STOP THIS DOOR"], RoomKit.sign_paint(Color("#8E2B1A")))

## Bars before planks, with teeth at the foot.
static func _portcullis(b: MeshBatch, leaf: Node3D) -> void:
	var oak := RoomKit.oak(Color("#7E6248"))
	var iron := RoomKit.metal(Color("#44474C"), 0.48, 0.5)
	for i in 8:
		b.box(oak, Vector3(-1.0675 + i * 0.305, TALL * 0.5, -0.03 - 0.006 * (i % 2)), Vector3(0.3, TALL, 0.09), 0.012)
	for i in 9:
		var x := -1.12 + i * 0.28
		b.box(iron, Vector3(x, 1.62, 0.045), Vector3(0.062, 2.8, 0.05), 0.012)
		b.lathe_at(iron, Vector3(x, 0.0, 0.045), PackedVector2Array([Vector2(0.004, 0.0), Vector2(0.056, 0.17), Vector2(0.044, 0.24)]), 4)
	for j in 7:
		var y := 0.4 + j * 0.4
		b.box(iron, Vector3(0, y, 0.082), Vector3(2.44, 0.058, 0.03), 0.01)
		for i in 9:
			_rivet(b, iron, Vector3(-1.12 + i * 0.28, y, 0.096), 0.022)
	_plate(b, leaf, Vector3(0, 1.62, 0.112), Vector2(1.02, 0.42), Mats.plain(Color("#BFA878"), 0.85), ["HALT. WHO GOES THERE?", "whoami IS AN ANSWER"], RoomKit.sign_paint(Color("#3A1B10")))

# --- the window with the tree ------------------------------------------------------------------------------------------

## Leaded glass, drawn as one picture over both leaves: a moon, its light in rays, and a tree with lamps in it.
static func _draw_tree(c: Control, size: Vector2) -> void:
	var lead := Color("#0A1210")
	var moon := Vector2(size.x * 0.5, size.y * 0.25)
	c.draw_rect(Rect2(Vector2.ZERO, size), Color("#17465A"))
	var skies := [Color("#1C6CA6"), Color("#23968F"), Color("#33479E"), Color("#1D7FB4"), Color("#5B4DB0")]
	var rays := 18
	for ring in 4:
		var r0 := size.x * ([0.17, 0.34, 0.6, 0.92][ring] as float)
		var r1 := size.x * ([0.34, 0.6, 0.92, 1.4][ring] as float)
		for i in rays:
			var a0 := TAU * (i + 0.5 * (ring % 2)) / rays
			var a1 := a0 + TAU / rays
			var glass: Color = skies[(i * 3 + ring * 2) % 5]
			glass = glass.lerp(Color("#CDE8A8"), [0.5, 0.2, 0.05, 0.0][ring] as float).darkened(0.12 * fposmod(i * 0.618, 1.0) + 0.06 * ring)
			var q := PackedVector2Array([moon + Vector2.from_angle(a0) * r0, moon + Vector2.from_angle(a0) * r1, moon + Vector2.from_angle(a1) * r1, moon + Vector2.from_angle(a1) * r0])
			c.draw_colored_polygon(q, glass)
			q.append(q[0])
			c.draw_polyline(q, lead, 4.0, true)
	c.draw_circle(moon, size.x * 0.17, Color("#F7EFC0"), true, -1.0, true)
	c.draw_circle(moon + Vector2(size.x * 0.03, -size.x * 0.02), size.x * 0.035, Color("#E3DBAE"), true, -1.0, true)
	c.draw_circle(moon - Vector2(size.x * 0.05, -size.x * 0.05), size.x * 0.022, Color("#E3DBAE"), true, -1.0, true)
	c.draw_arc(moon, size.x * 0.17, 0, TAU, 64, lead, 7.0, true)
	# Hills in three greens below.
	for h in 3:
		var hill := PackedVector2Array()
		for i in 25:
			var x := size.x * i / 24.0
			hill.append(Vector2(x, size.y * (0.78 + 0.075 * h) + sin(x * 0.012 + h * 2.1) * size.y * 0.02))
		var edge := hill.duplicate()
		hill.append_array([Vector2(size.x, size.y), Vector2(0, size.y)])
		c.draw_colored_polygon(hill, [Color("#2E7A4E"), Color("#1F5E3C"), Color("#164A33")][h])
		c.draw_polyline(edge, lead, 5.0, true)
	var foot := Vector2(size.x * 0.5, size.y * 0.93)
	var bark := Color("#8A4E22")
	var tips: Array[Array] = []
	for s: float in [-1.0, 1.0]:
		for k in 5:
			# Boughs leave the trunk one above the other and roll up at their end. The iron of the door hides the very middle.
			var at := foot - Vector2(-s * size.x * 0.03, size.y * (0.2 + 0.075 * k))
			var dir := Vector2(s, -0.35 - 0.13 * k).normalized()
			var path := PackedVector2Array([at])
			var long := size.x * (0.46 - 0.028 * k)
			for i in 16:
				var t := (i + 1) / 16.0
				at += dir * long / 16.0
				dir = dir.rotated(-s * (0.1 - 0.42 * t * t * t))
				path.append(at)
				if i > 3 and i % 2 == k % 2:
					tips.append([at, dir.rotated(1.25 if i % 4 < 2 else -1.25), k * 16 + i])
			tips.append([at, dir, k])
			c.draw_polyline(path, lead, 23.0 - 2.4 * k, true)
			c.draw_polyline(path, bark.lightened(0.06 * k), 14.0 - 1.8 * k, true)
	var trunk := PackedVector2Array()
	var shape := [Vector2(0.23, -0.02), Vector2(0.12, 0.03), Vector2(0.088, 0.1), Vector2(0.074, 0.24), Vector2(0.07, 0.4), Vector2(0.082, 0.52), Vector2(0.04, 0.5), Vector2(0.0, 0.47)]
	for i in shape.size() * 2 - 1:
		var p: Vector2 = shape[mini(i, shape.size() * 2 - 2 - i)]
		trunk.append(foot + Vector2(p.x * (-1.0 if i < shape.size() else 1.0) * size.x, -p.y * size.y))
	c.draw_colored_polygon(trunk, bark)
	trunk.append(trunk[0])
	c.draw_polyline(trunk, lead, 6.0, true)
	for i in 4:
		var y := foot.y - size.y * (0.1 + 0.1 * i)
		c.draw_line(Vector2(foot.x - size.x * 0.076, y + 11), Vector2(foot.x + size.x * 0.076, y - 11), lead, 4.0, true)
	var greens := [Color("#7CC44A"), Color("#4FA648"), Color("#B6D65A"), Color("#2F8A56"), Color("#E0B03A")]
	for i in tips.size():
		var tip: Array = tips[i]
		var at: Vector2 = tip[0]
		var dir: Vector2 = tip[1]
		var long := size.x * (0.075 + 0.03 * fposmod(i * 0.618, 1.0))
		var wide := dir.orthogonal() * long * 0.3
		var leaf := PackedVector2Array([at, at + dir * long * 0.3 + wide * 0.85, at + dir * long * 0.6 + wide * 0.8, at + dir * long, at + dir * long * 0.6 - wide * 0.8, at + dir * long * 0.3 - wide * 0.85])
		c.draw_colored_polygon(leaf, greens[(int(tip[2]) + i) % 5])
		leaf.append(leaf[0])
		c.draw_polyline(leaf, lead, 4.0, true)
		c.draw_line(at, at + dir * long * 0.8, lead, 2.0, true)
		if i % 5 == 2:
			var lamp := at + Vector2(0, size.x * 0.045)
			c.draw_circle(lamp, size.x * 0.024, Color("#FF9AD6") if i % 2 == 0 else Color("#FFD98A"), true, -1.0, true)
			c.draw_arc(lamp, size.x * 0.024, 0, TAU, 24, lead, 4.0, true)
