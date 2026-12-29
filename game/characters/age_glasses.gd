class_name AgeGlasses
extends RefCounted
## Reading glasses, five models, built once and shared. The origin is the middle of the bridge between the eyes, +Y up,
## and the wearer faces +Z, as with the headphones of HandProps.

const KINDS: Array[String] = ["round", "library", "browline", "cat_eye", "half_moon"]
const LENS := 0.0330             ## from the bridge to the middle of a lens
const EAR := Vector3(0.0815, -0.004, -0.114)
const COLORS := {
	"round": [Color("#C9A45C")],
	"library": [Color("#2A1A10"), Color("#191A1E"), Color("#5B2A16")],
	"browline": [Color("#1D1A19"), Color("#3E2415")],
	"cat_eye": [Color("#5E1F2C"), Color("#1F3B4A"), Color("#201C1E")],
	"half_moon": [Color("#8F9499"), Color("#B08D4C")],
}

static var _made := {}
static var _glass: StandardMaterial3D

static func make(kind: String, color := 0) -> Node3D:
	var key := "%s/%d" % [kind, color % (COLORS[kind] as Array).size()]
	if not _made.has(key):
		var root := Node3D.new()
		root.name = "Glasses"
		_build(root, kind, COLORS[kind][color % (COLORS[kind] as Array).size()])
		for c in root.get_children():
			c.owner = root
		var packed := PackedScene.new()
		packed.pack(root)
		root.free()
		_made[key] = packed
	return (_made[key] as PackedScene).instantiate()

## The rim of the right-hand lens as the wearer sees it, about its middle. x out to the ear, y up.
static func _rim(kind: String, steps := 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps:
		var a := TAU * i / steps
		var c := cos(a)
		var s := sin(a)
		var p := Vector2.ZERO
		match kind:
			"round": p = Vector2(c * 0.0228, s * 0.0215)
			"half_moon": p = Vector2(c * 0.0225, maxf(s, 0.18) * 0.0045 if s > 0.0 else s * 0.0165)
			_:
				# A rounded box, a little narrower at the cheek.
				var n := 3.2 if kind == "library" else 2.7
				var r := pow(pow(absf(c), n) + pow(absf(s), n), -1.0 / n)
				p = Vector2(c * r * 0.0255, s * r * 0.0190)
				p.x *= 1.0 + p.y * 3.5
				if kind == "cat_eye":
					p.y += 0.0085 * pow(clampf((p.x + 0.004) / 0.028, 0.0, 1.0), 2.0) * clampf(0.5 + p.y / 0.018, 0.0, 1.0)
					p.x += 0.0030 * clampf(p.y / 0.018, 0.0, 1.0) * clampf(p.x / 0.02, 0.0, 1.0)
		out.append(p)
	return out

## From the plane of a lens to the face: the frame follows the brow a little, and tips forward at the top.
static func _place(p: Vector2, side: float) -> Vector3:
	var x := LENS + p.x
	return Vector3(side * x, p.y - 0.003, -p.y * -0.10 - 1.7 * x * x)

static func _build(root: Node3D, kind: String, color: Color) -> void:
	var wire := kind in ["round", "half_moon"]
	var frame := Mats.plain(color, 0.28 if wire else 0.22, 0.9 if wire else 0.0)
	var metal := Mats.plain(Color("#B9A070"), 0.3, 0.9)
	var thick := Vector2(0.0009, 0.0009) if wire else Vector2(0.0019, 0.0016)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bright := SurfaceTool.new()
	bright.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := _rim(kind)
	for side: float in [-1.0, 1.0]:
		var ring := PackedVector3Array()
		var sizes := PackedFloat32Array()
		for p in rim:
			ring.append(_place(p, side))
			# The upper half of heavy frames is heavier.
			sizes.append(1.0 if wire else lerpf(0.75, 1.55 if kind == "cat_eye" else 1.35, clampf(0.5 + p.y / 0.02, 0.0, 1.0)))
		if kind == "browline":
			_tube(bright, ring, Vector2(0.0008, 0.0008), true)
			var brow := PackedVector3Array()
			for i in 17:
				var p := rim[(1 + i) % rim.size()] if i < 19 else Vector2.ZERO
				brow.append(_place(p + Vector2(0, 0.0008), side))
			_tube(st, brow, Vector2(0.0030, 0.0019), false)
		else:
			_tube(st, ring, thick, true, sizes)
		_pane(glass, ring)
		# The arm runs back from the outer upper corner and bends down behind the ear.
		var corner := _place(Vector2(0.0225, 0.006 if kind != "half_moon" else 0.002), side)
		if kind == "cat_eye":
			corner = _place(Vector2(0.0255, 0.0125), side)
		var ear := EAR * Vector3(side, 1, 1)
		var hinge := corner + Vector3(side * 0.0105, 0.0, -0.006)
		var arm := PackedVector3Array([corner, corner + Vector3(side * 0.0070, 0, -0.0008), hinge, hinge.lerp(ear, 0.35) + Vector3(side * 0.0040, 0, 0), hinge.lerp(ear, 0.7) + Vector3(side * 0.0035, 0, 0), ear, ear + Vector3(-side * 0.002, -0.010, -0.012), ear + Vector3(-side * 0.005, -0.024, -0.018)])
		_tube(st, _round(arm), Vector2(0.0009, 0.0011) if wire else Vector2(0.0012, 0.0024), false)
	var y := {"round": 0.006, "half_moon": 0.002, "browline": 0.010}.get(kind, 0.008) as float
	var bridge := PackedVector3Array()
	for i in 9:
		var k := i / 8.0 * 2.0 - 1.0
		var inner := _place(Vector2(-0.0195, y), 1.0)
		bridge.append(Vector3(k * inner.x, inner.y + (1.0 - k * k) * 0.0042, inner.z + (1.0 - k * k) * 0.0030))
	_tube(bright if kind == "browline" else st, bridge, thick * (1.0 if wire else 0.95), false)
	for side: float in [-1.0, 1.0]:      # pads on the nose
		_tube(bright, PackedVector3Array([Vector3(side * 0.0092, y - 0.010, -0.0065), Vector3(side * 0.0106, y - 0.015, -0.0070), Vector3(side * 0.0122, y - 0.019, -0.0066)]), Vector2(0.0020, 0.0010), false)
	_add(root, st, frame, "Frame")
	_add(root, bright, metal, "Metal")
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.albedo_color = Color(0.75, 0.85, 0.88, 0.07)
		_glass.roughness = 0.03
		_glass.metallic_specular = 0.7
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(root, glass, _glass, "Glass").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _add(root: Node3D, st: SurfaceTool, material: Material, id: String) -> MeshInstance3D:
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = st.commit()
	mi.material_override = material
	mi.visibility_range_end = 9.0
	root.add_child(mi)
	return mi

static func _round(p: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in p.size() - 1:
		for k in 4:
			out.append(p[i].cubic_interpolate(p[i + 1], p[maxi(i - 1, 0)], p[mini(i + 2, p.size() - 1)], k / 4.0))
	out.append(p[p.size() - 1])
	return out

## A bar with an oval section along a line. size: half width to the side and half height across it.
static func _tube(st: SurfaceTool, line: PackedVector3Array, size: Vector2, closed: bool, scale := PackedFloat32Array()) -> void:
	const SIDES := 8
	var n := line.size()
	var base := st.get_meta("count", 0) as int
	for i in n:
		var before := line[(i - 1 + n) % n] if closed or i > 0 else line[0]
		var after := line[(i + 1) % n] if closed or i < n - 1 else line[n - 1]
		var ahead := (after - before).normalized()
		var side := ahead.cross(Vector3.BACK if absf(ahead.z) < 0.8 else Vector3.UP).normalized()
		var over := side.cross(ahead)
		var k := scale[i] if not scale.is_empty() else 1.0
		for j in SIDES:
			var a := TAU * j / SIDES
			st.set_smooth_group(1)
			st.add_vertex(line[i] + side * cos(a) * size.x * k + over * sin(a) * size.y * k)
	for i in (n if closed else n - 1):
		for j in SIDES:
			var q := base + i * SIDES + j
			var r := base + i * SIDES + (j + 1) % SIDES
			var s := base + ((i + 1) % n) * SIDES + j
			var t := base + ((i + 1) % n) * SIDES + (j + 1) % SIDES
			for v: int in [q, s, r, r, s, t]:
				st.add_index(v)
	if not closed:
		for end: int in [0, n - 1]:
			for j in range(1, SIDES - 1):
				for v: int in ([0, j, j + 1] if end == 0 else [0, j + 1, j]):
					st.add_index(base + end * SIDES + v)
	st.set_meta("count", base + n * SIDES)

static func _pane(st: SurfaceTool, ring: PackedVector3Array) -> void:
	var middle := Vector3.ZERO
	for p in ring:
		middle += p / ring.size()
	for i in ring.size():
		for p: Vector3 in [middle, ring[i], ring[(i + 1) % ring.size()]]:
			st.set_smooth_group(1)
			st.add_vertex(p)
