class_name KitTech
extends RefCounted
## Parts that the four technical rooms share (reactor_crypt, signals_room, foundry, glasshouse).
##
##   Build   collects geometry by material and commits it as one mesh, so that a wall of pipes is a few draw calls
##   Cards   collects quads for one shader (lamps, dials, screens, paper, leaves) and commits them as one MultiMesh
##   Pulse   the activity of the room: smooths it, keeps a phase that never jumps, feeds both to the shaders
##   Strip   walks along a side wall and gives out places
##
## The rest are small builders that write into a Build or Cards: pipes, cables, valves, racks, signs, chains.

const FONTS := {
	"sign": "res://assets/fonts/Rajdhani-Bold.ttf", "note": "res://assets/fonts/Rajdhani-Medium.ttf",
	"engraved": "res://assets/fonts/Cinzel.ttf", "terminal": "res://assets/fonts/VT323.ttf",
}

## Screen kinds for `screen_data`.
enum Tube { SCOPE, RADAR, SPECTRUM, TEXT, SNOW, WATERFALL, LEVEL }
## Lamp kinds for `lamp_data`.
enum Lamp { STEADY, BLINK, CHATTER }

static var _mats := {}
static var _shaders := {}


#region geometry

## Geometry by material. Points and normals are in the space of `frame`, which is then in the space of the parent.
class Build:
	class Surf:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var u := PackedVector2Array()
		var i := PackedInt32Array()
		var c := PackedColorArray()      ## only of paint that was mixed

	## Everything that is added goes through this first. Set it to place a group.
	var frame := Transform3D.IDENTITY
	var _surfs := {}

	func _of(mat: Material) -> Surf:
		if not _surfs.has(mat):
			_surfs[mat] = Surf.new()
		return _surfs[mat]

	## One flat face. The points may run either way around; n says which side is out.
	func face(mat: Material, pts: PackedVector3Array, normal: Vector3, uvs := PackedVector2Array()) -> void:
		_face(_of(mat), frame, pts, normal, uvs)

	func _face(s: Surf, t: Transform3D, pts: PackedVector3Array, normal: Vector3, uvs: PackedVector2Array) -> void:
		var base := s.v.size()
		var n := (t.basis * normal).normalized()
		for k in pts.size():
			s.v.append(t * pts[k])
			s.n.append(n)
			s.u.append(uvs[k] if uvs.size() > k else Vector2.ZERO)
		# Godot draws triangles that run clockwise when seen from the front.
		var turn := (s.v[base + 1] - s.v[base]).cross(s.v[base + 2] - s.v[base])
		var flip := turn.dot(n) > 0.0
		for k in range(1, pts.size() - 1):
			s.i.append(base)
			s.i.append(base + (k + 1 if flip else k))
			s.i.append(base + (k if flip else k + 1))

	## A box around the origin of t. The bevel catches the light on the edges; without it things look like cardboard.
	func box(mat: Material, t: Transform3D, size: Vector3, bevel := 0.0) -> void:
		var s := _of(mat)
		var x := frame * t
		var h := size * 0.5
		var c := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.8)
		var q := h - Vector3(c, c, c)
		for a in 3:
			var b := (a + 1) % 3
			var d := (a + 2) % 3
			for sg: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[a] = sg
				var pts := PackedVector3Array()
				var uvs := PackedVector2Array()
				for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					var p := Vector3.ZERO
					p[a] = sg * h[a]
					p[b] = k.x * q[b]
					p[d] = k.y * q[d]
					pts.append(p)
					uvs.append(Vector2(p.x if a != 0 else p.z, -p.y if a != 1 else p.z))
				_face(s, x, pts, n, uvs)
			if c <= 0.0:
				continue
			for sa: float in [-1.0, 1.0]:
				for sb: float in [-1.0, 1.0]:
					var n := Vector3.ZERO
					n[a] = sa
					n[b] = sb
					var p0 := Vector3.ZERO
					p0[a] = sa * h[a]
					p0[b] = sb * q[b]
					p0[d] = -q[d]
					var p1 := p0
					p1[a] = sa * q[a]
					p1[b] = sb * h[b]
					var p2 := p1
					p2[d] = q[d]
					var p3 := p0
					p3[d] = q[d]
					_face(s, x, PackedVector3Array([p0, p1, p2, p3]), n.normalized(), PackedVector2Array())
		if c > 0.0:
			for k in 8:
				var g := Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)
				_face(s, x, PackedVector3Array([g * Vector3(h.x, q.y, q.z), g * Vector3(q.x, h.y, q.z), g * Vector3(q.x, q.y, h.z)]), g.normalized(), PackedVector2Array())

	## Turns a profile of (radius, y) around the y axis of t. Run the profile from the bottom centre outwards and up.
	## Corners flatter than about 40 degrees are smoothed.
	func lathe(mat: Material, t: Transform3D, profile: PackedVector2Array, sides := 20, from := 0.0, sweep := TAU) -> void:
		var s := _of(mat)
		var x := frame * t
		var segs := profile.size() - 1
		var flat: Array[Vector2] = []
		for j in segs:
			var e := profile[j + 1] - profile[j]
			flat.append(Vector2(e.y, -e.x).normalized())
		var along := 0.0
		for j in segs:
			var n0 := flat[j]
			var n1 := flat[j]
			if j > 0 and flat[j - 1].dot(flat[j]) > 0.75:
				n0 = (flat[j - 1] + flat[j]).normalized()
			if j < segs - 1 and flat[j + 1].dot(flat[j]) > 0.75:
				n1 = (flat[j + 1] + flat[j]).normalized()
			var base := s.v.size()
			var next := along + profile[j].distance_to(profile[j + 1])
			for k in sides + 1:
				var a := from + sweep * k / sides
				var ca := cos(a)
				var sa := sin(a)
				var p0 := profile[j]
				var p1 := profile[j + 1]
				s.v.append(x * Vector3(ca * p0.x, p0.y, sa * p0.x))
				s.v.append(x * Vector3(ca * p1.x, p1.y, sa * p1.x))
				s.n.append((x.basis * Vector3(ca * n0.x, n0.y, sa * n0.x)).normalized())
				s.n.append((x.basis * Vector3(ca * n1.x, n1.y, sa * n1.x)).normalized())
				var r := maxf(p0.x, p1.x)
				s.u.append(Vector2(a * r, along))
				s.u.append(Vector2(a * r, next))
			for k in sides:
				var i := base + k * 2
				for w: int in [i, i + 3, i + 1, i, i + 2, i + 3]:
					s.i.append(w)
			along = next

	func cylinder(mat: Material, t: Transform3D, radius: float, height: float, sides := 16, bevel := 0.0) -> void:
		var c := minf(bevel, minf(radius, height * 0.5) * 0.8)
		var p := PackedVector2Array([Vector2(0, 0), Vector2(radius - c, 0)])
		if c > 0.0:
			p.append_array([Vector2(radius, c), Vector2(radius, height - c)])
		else:
			p.append(Vector2(radius, height))
		if c > 0.0:
			p.append(Vector2(radius - c, height))
		p.append(Vector2(0, height))
		lathe(mat, t, p, sides)

	func ball(mat: Material, centre: Vector3, radius: float, sides := 16, squash := 1.0) -> void:
		var p := PackedVector2Array()
		var rings := maxi(4, sides / 2)
		for k in rings + 1:
			var a := -PI / 2 + PI * k / rings
			p.append(Vector2(maxf(cos(a), 0.0) * radius, sin(a) * radius * squash))
		lathe(mat, Transform3D(Basis.IDENTITY, centre), p, sides)

	## A round tube along points. r1 is the radius at the far end; -1 keeps it even.
	func tube(mat: Material, pts: PackedVector3Array, r0: float, sides := 8, closed := false, r1 := -1.0) -> void:
		var count := pts.size()
		if count < 2:
			return
		var s := _of(mat)
		if r1 < 0.0:
			r1 = r0
		var base := s.v.size()
		var along := 0.0
		var up := Vector3.ZERO
		var rows := count + 1 if closed else count
		for k in rows:
			var i := k % count
			var before := pts[(i - 1 + count) % count] if closed or i > 0 else pts[i]
			var after := pts[(i + 1) % count] if closed or i < count - 1 else pts[i]
			var dir := (after - before).normalized()
			if up == Vector3.ZERO:
				up = dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.UP).normalized()
			# Carry the frame along the curve so that the tube does not twist.
			up = (up - dir * up.dot(dir)).normalized()
			var side := dir.cross(up)
			if k > 0:
				along += pts[i].distance_to(pts[(k - 1) % count])
			var r := lerpf(r0, r1, float(k) / (rows - 1))
			for j in sides + 1:
				var a := TAU * j / sides
				var n := up * cos(a) + side * sin(a)
				s.v.append(frame * (pts[i] + n * r))
				s.n.append((frame.basis * n).normalized())
				s.u.append(Vector2(a * r0, along))
		for k in rows - 1:
			for j in sides:
				var i := base + k * (sides + 1) + j
				var o := i + sides + 1
				for w: int in [i, o, o + 1, i, o + 1, i + 1]:
					s.i.append(w)
		if not closed:
			_disc(s, pts[0], (pts[0] - pts[1]).normalized(), r0, sides)
			_disc(s, pts[count - 1], (pts[count - 1] - pts[count - 2]).normalized(), r1, sides)

	func _disc(s: Surf, centre: Vector3, dir: Vector3, r: float, sides: int) -> void:
		if r < 0.004:
			return
		var up := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.UP).normalized()
		var side := dir.cross(up)
		var pts := PackedVector3Array()
		for j in sides:
			var a := TAU * j / sides
			pts.append(centre + (up * cos(a) + side * sin(a)) * r)
		_face(s, frame, pts, dir, PackedVector2Array())

	func rod(mat: Material, a: Vector3, b: Vector3, r: float, sides := 8) -> void:
		tube(mat, PackedVector3Array([a, b]), r, sides)

	func ring(mat: Material, t: Transform3D, radius: float, thick: float, segs := 32, sides := 8) -> void:
		var pts := PackedVector3Array()
		for k in segs:
			var a := TAU * k / segs
			pts.append(t * Vector3(cos(a) * radius, 0, sin(a) * radius))
		tube(mat, pts, thick, sides, true)

	## Carries a flat profile along a path that lies in one plane, with mitred corners. In the profile x runs along the
	## plane's normal and y points to the left of the path.
	func sweep(mat: Material, pts: PackedVector3Array, profile: PackedVector2Array, plane: Vector3, closed := false) -> void:
		var s := _of(mat)
		var count := pts.size()
		var rings: Array[PackedVector3Array] = []
		for i in count:
			var d0 := (pts[i] - pts[i - 1]).normalized() if i > 0 else ((pts[0] - pts[count - 1]).normalized() if closed else (pts[1] - pts[0]).normalized())
			var d1 := (pts[i + 1] - pts[i]).normalized() if i < count - 1 else ((pts[0] - pts[i]).normalized() if closed else d0)
			var dir := (d0 + d1).normalized()
			var left := plane.cross(dir).normalized()
			var stretch := 1.0 / maxf(0.3, left.dot(plane.cross(d0).normalized()))
			var ring := PackedVector3Array()
			for p in profile:
				ring.append(pts[i] + plane * p.x + left * p.y * stretch)
			rings.append(ring)
		var m := profile.size()
		var middle := Vector2.ZERO
		for p in profile:
			middle += p / m
		var along := 0.0
		for i in (count if closed else count - 1):
			var r0 := rings[i]
			var r1 := rings[(i + 1) % count]
			var len := pts[i].distance_to(pts[(i + 1) % count])
			var dir := (pts[(i + 1) % count] - pts[i]).normalized()
			var left := plane.cross(dir).normalized()
			for j in m:
				var k := (j + 1) % m
				var e := profile[k] - profile[j]
				var o := Vector2(e.y, -e.x).normalized()
				if o.dot((profile[j] + profile[k]) * 0.5 - middle) < 0.0:
					o = -o
				_face(s, frame, PackedVector3Array([r0[j], r1[j], r1[k], r0[k]]), plane * o.x + left * o.y,
					PackedVector2Array([Vector2(along, 0), Vector2(along + len, 0), Vector2(along + len, e.length()), Vector2(along, e.length())]))
			along += len
		if not closed:
			for side: int in [0, count - 1]:
				var out := (pts[0] - pts[1]) if side == 0 else (pts[count - 1] - pts[count - 2])
				_plate(s, frame, rings[side], profile, out.normalized())

	## A flat shape in the xy plane of t, given some depth along z.
	func extrude(mat: Material, t: Transform3D, poly: PackedVector2Array, depth: float) -> void:
		var s := _of(mat)
		var x := frame * t
		var h := depth * 0.5
		for sg: float in [-1.0, 1.0]:
			var pts := PackedVector3Array()
			for p in poly:
				pts.append(Vector3(p.x, p.y, sg * h))
			_plate(s, x, pts, poly, Vector3(0, 0, sg))
		var turn := 1.0 if Geometry2D.is_polygon_clockwise(poly) else -1.0
		var along := 0.0
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var e := b - a
			_face(s, x, PackedVector3Array([Vector3(a.x, a.y, -h), Vector3(b.x, b.y, -h), Vector3(b.x, b.y, h), Vector3(a.x, a.y, h)]), Vector3(-e.y, e.x, 0).normalized() * turn,
				PackedVector2Array([Vector2(along, 0), Vector2(along + e.length(), 0), Vector2(along + e.length(), depth), Vector2(along, depth)]))
			along += e.length()

	func _plate(s: Surf, t: Transform3D, pts: PackedVector3Array, poly: PackedVector2Array, n: Vector3) -> void:
		var idx := Geometry2D.triangulate_polygon(poly)
		for k in range(0, idx.size(), 3):
			_face(s, t, PackedVector3Array([pts[idx[k]], pts[idx[k + 1]], pts[idx[k + 2]]]), n, PackedVector2Array([poly[idx[k]], poly[idx[k + 1]], poly[idx[k + 2]]]))

	func is_empty() -> bool:
		return _surfs.is_empty()

	## Makes the mesh. The Build is empty after this.
	## All the painted metal of one mesh as one surface: what makes one paint differ from another goes to the points.
	func _mix_paints() -> void:
		for moving: bool in [false, true]:
			var paints: Array[ShaderMaterial] = []
			for mat: Material in _surfs:
				var m := mat as ShaderMaterial
				if m and m.shader == KitTech.shader(KitTech.PAINT) and bool(m.get_shader_parameter("in_world")) != moving:
					paints.append(m)
			if paints.size() < 2:
				continue
			var all := Surf.new()
			for m in paints:
				var s: Surf = _surfs[m]
				var from := all.v.size()
				all.v.append_array(s.v)
				all.n.append_array(s.n)
				for k in s.i:
					all.i.append(from + k)
				var look: Color = m.get_shader_parameter("paint")
				look.a = m.get_shader_parameter("gloss")
				var colours := PackedColorArray()
				colours.resize(s.v.size())
				colours.fill(look)
				all.c.append_array(colours)
				var rest := PackedVector2Array()
				rest.resize(s.v.size())
				rest.fill(Vector2(m.get_shader_parameter("wear"), m.get_shader_parameter("metal")))
				all.u.append_array(rest)
				_surfs.erase(m)
			_surfs[KitTech.mixed_paint(moving)] = all

	func commit(parent: Node, name: String, shadows := true) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		if Moods.plain():
			_mix_paints()
		for mat: Material in _surfs:
			var s: Surf = _surfs[mat]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = s.v
			arrays[Mesh.ARRAY_NORMAL] = s.n
			arrays[Mesh.ARRAY_TEX_UV] = s.u
			arrays[Mesh.ARRAY_INDEX] = s.i
			if not s.c.is_empty():
				arrays[Mesh.ARRAY_COLOR] = s.c
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		_surfs = {}
		var mi := MeshInstance3D.new()
		mi.name = name
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		return mi


## Quads that share a shader. They face +Z of the transform. `tint` and `data` reach the shader as COLOR (linear) and INSTANCE_CUSTOM.
class Cards:
	var mat: Material
	var mesh: Mesh
	var _at: Array[Transform3D] = []
	var _tint: Array[Color] = []
	var _data: Array[Color] = []

	func _init(material: Material, shape: Mesh = null) -> void:
		mat = material
		mesh = shape
		if mesh == null:
			var q := QuadMesh.new()
			q.size = Vector2.ONE
			mesh = q

	func add(t: Transform3D, size: Vector2, tint := Color.WHITE, data := Color(0, 0, 0, 0)) -> void:
		_at.append(Transform3D(t.basis * Basis.from_scale(Vector3(size.x, size.y, minf(size.x, size.y))), t.origin))
		_tint.append(tint.srgb_to_linear())
		_data.append(data)

	func count() -> int:
		return _at.size()

	func commit(parent: Node, name: String, shadows := false) -> MultiMeshInstance3D:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh
		mm.instance_count = _at.size()
		for i in _at.size():
			mm.set_instance_transform(i, _at[i])
			mm.set_instance_color(i, _tint[i])
			mm.set_instance_custom_data(i, _data[i])
		var mi := MultiMeshInstance3D.new()
		mi.name = name
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		return mi

#endregion


#region life

## The activity of one room. Shaders read `act` (0 to 1) and `phase` (seconds that run faster when the room is busy).
class Pulse:
	var act := 0.0
	var phase := 0.0
	var slow := 0.25
	var fast := 2.4
	var _goal := 0.0
	var _mats: Array[ShaderMaterial] = []

	## A material of its own for this room, so that two rooms with the same theme keep their own rhythm.
	func shader(code: String, params := {}) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = KitTech.shader(code)
		for k: String in params:
			m.set_shader_parameter(k, params[k])
		_mats.append(m)
		return m

	func aim(level: float) -> void:
		_goal = clampf(level, 0.0, 1.0)

	## Goes straight to a level, for the first frame.
	func jump(level: float) -> void:
		aim(level)
		act = _goal

	func step(delta: float) -> void:
		act = lerpf(act, _goal, 1.0 - exp(-delta * 1.6))
		phase += delta * lerpf(slow, fast, act)
		for m in _mats:
			m.set_shader_parameter("act", act)
			m.set_shader_parameter("phase", phase)


## Places along a side wall. A place has its origin on the floor at the wall, +Z into the room and +X along the wall.
class Strip:
	var side := 1.0        ## -1 left wall, 1 right wall
	var length := 0.0
	var depth := 1.0
	var height := 5.0
	var _z0 := 0.0
	var _wall := 0.0
	var _used := 0.0

	## The strip starts in front of the pilasters, so the wall itself is up to 15 cm behind a place.
	func _init(box: AABB) -> void:
		side = -1.0 if box.get_center().x < 0.0 else 1.0
		length = box.size.z
		depth = box.size.x
		height = box.size.y
		_z0 = box.end.z
		_wall = box.position.x if side < 0.0 else box.end.x

	func left_over() -> float:
		return length - _used

	## The place that is `along` metres from the door end, without taking it.
	func at(along: float) -> Transform3D:
		return Transform3D(Basis(Vector3.UP, -side * PI / 2), Vector3(_wall, 0, _z0 - along))

	## The middle of the next `width` metres.
	func take(width: float) -> Transform3D:
		_used += width
		return at(_used - width * 0.5)

	## Goes through [width, Callable(place)] and builds what fits.
	func fill(items: Array) -> void:
		for it: Array in items:
			if float(it[0]) <= left_over() + 0.01:
				(it[1] as Callable).call(take(it[0]))

#endregion


#region materials

static func shader(code: String) -> Shader:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	return _shaders[code]

## Painted metal: chips down to rust, streaks and dirt from a photo of old concrete, so that no colour looks like plastic.
## Set moving for parts that turn or slide.
static func paint(color: Color, wear := 0.35, metal := 0.0, gloss := 0.5, moving := false) -> ShaderMaterial:
	var key := "paint|%s|%.2f|%.2f|%.2f|%s" % [color.to_html(), wear, metal, gloss, moving]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = shader(PAINT)
		m.set_shader_parameter("paint", color)
		m.set_shader_parameter("wear", wear)
		m.set_shader_parameter("metal", metal)
		m.set_shader_parameter("gloss", gloss)
		m.set_shader_parameter("in_world", not moving)
		m.set_shader_parameter("blotch", load("res://assets/materials/painted_concrete/diff.webp"))
		m.set_shader_parameter("streak", load("res://assets/materials/concrete_wall_006/diff.webp"))
		m.set_shader_parameter("bumps", load("res://assets/materials/concrete_wall_006/nor.webp"))
		_mats[key] = m
	return _mats[key]

## One material for paints of every kind: Build puts the colour and the gloss into COLOR, wear and metal into UV.
static func mixed_paint(moving: bool) -> ShaderMaterial:
	var key := "mixed|%s" % moving
	if not _mats.has(key):
		var m := paint(Color.WHITE, 0.0, 0.0, 0.5, moving).duplicate() as ShaderMaterial
		var code := PAINT.replace("uniform vec3 paint : source_color = vec3(0.3);", "varying flat vec3 paint;")
		for one: String in ["wear = 0.35", "metal = 0.0", "gloss = 0.5"]:
			code = code.replace("uniform float %s;" % one, "varying flat float %s;" % one.get_slice(" ", 0))
		m.shader = shader(code.replace("void vertex() {", "void vertex() {\n\tpaint = COLOR.rgb;\n\tgloss = COLOR.a;\n\twear = UV.x;\n\tmetal = UV.y;"))
		_mats[key] = m
	return _mats[key]

static func iron(moving := false) -> ShaderMaterial: return paint(Color("#34373B"), 0.30, 0.35, 0.5, moving)
static func steel(moving := false) -> ShaderMaterial: return paint(Color("#9BA1A6"), 0.22, 0.45, 0.36, moving)
static func brass(moving := false) -> ShaderMaterial: return paint(Color("#C8944A"), 0.12, 0.45, 0.34, moving)
static func copper(moving := false) -> ShaderMaterial: return paint(Color("#C2714A"), 0.16, 0.45, 0.36, moving)
static func rubber() -> StandardMaterial3D: return Mats.plain(Color("#0E0F11"), 0.75)

## Slanted warning stripes with worn edges. UV is in metres, as Build writes it.
static func hazard(a := Palette.ORANGE, b := Color("#15130F"), width := 0.12) -> ShaderMaterial:
	var key := "hazard|%s|%s|%.2f" % [a.to_html(), b.to_html(), width]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = shader(HAZARD)
		m.set_shader_parameter("a", a)
		m.set_shader_parameter("b", b)
		m.set_shader_parameter("width", width)
		m.set_shader_parameter("blotch", load("res://assets/materials/painted_concrete/diff.webp"))
		_mats[key] = m
	return _mats[key]

#endregion


#region small parts

static func at(x: float, y: float, z: float, yaw := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y, z))

## A frame whose +Y runs along dir, for lathe and cylinder.
static func along(origin: Vector3, dir: Vector3) -> Transform3D:
	var y := dir.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), origin)

## The points of a hanging line.
static func sag(a: Vector3, b: Vector3, drop: float, segs := 14) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for k in segs + 1:
		var t := float(k) / segs
		pts.append(a.lerp(b, t) + Vector3.DOWN * drop * 4.0 * t * (1.0 - t))
	return pts

static func cable(b: Build, mat: Material, from: Vector3, to: Vector3, drop: float, radius := 0.014, sides := 6) -> void:
	b.tube(mat, sag(from, to, drop), radius, sides)

## Rounds the corners of a path.
static func fillet(pts: PackedVector3Array, radius: float, segs := 5) -> PackedVector3Array:
	var out := PackedVector3Array([pts[0]])
	for i in range(1, pts.size() - 1):
		var r := minf(radius, minf(pts[i].distance_to(pts[i - 1]), pts[i].distance_to(pts[i + 1])) * 0.49)
		var a := pts[i] + (pts[i - 1] - pts[i]).normalized() * r
		var c := pts[i] + (pts[i + 1] - pts[i]).normalized() * r
		for k in segs + 1:
			var t := float(k) / segs
			out.append(a.lerp(pts[i], t).lerp(pts[i].lerp(c, t), t))
	out.append(pts[pts.size() - 1])
	return out

## A pipe with round corners, and a bolted flange at both ends, beside each corner and every `every` metres.
static func pipe(b: Build, mat: Material, flange: Material, pts: PackedVector3Array, radius: float, every := 2.0, sides := 14) -> void:
	b.tube(mat, fillet(pts, radius * 2.6), radius, sides)
	for i in pts.size() - 1:
		var dir := (pts[i + 1] - pts[i]).normalized()
		var from := radius * (3.0 if i > 0 else 0.35)
		var to := pts[i].distance_to(pts[i + 1]) - radius * (3.0 if i < pts.size() - 2 else 0.35)
		if to <= from:
			continue
		var n := maxi(1, roundi((to - from) / every))
		for k in n + 1:
			joint(b, flange, pts[i] + dir * lerpf(from, to, float(k) / n), dir, radius)

## Two plates and a ring of bolts.
static func joint(b: Build, mat: Material, centre: Vector3, dir: Vector3, radius: float) -> void:
	var w := radius * 0.16 + 0.008
	var r := radius * 1.42 + 0.01
	var t := along(centre, dir)
	for s: float in [-1.0, 1.0]:
		b.cylinder(mat, t.translated_local(Vector3(0, s * w * 0.56 - w * 0.5, 0)), r, w, 16, w * 0.2)
	if radius > 0.05:
		for k in 8:
			var a := TAU * k / 8.0
			b.cylinder(mat, t.translated_local(Vector3(cos(a) * radius * 1.24, -w * 1.5, sin(a) * radius * 1.24)), radius * 0.09 + 0.004, w * 3.0, 6)

## Wheel, spokes and stem. +Y of t points at the person who turns it.
static func valve(b: Build, wheel: Material, stem: Material, t: Transform3D, radius: float) -> void:
	b.cylinder(stem, t, radius * 0.13, radius * 0.95, 10)
	b.cylinder(stem, t.translated_local(Vector3(0, radius * 0.1, 0)), radius * 0.32, radius * 0.24, 6, 0.008)
	var top := t.translated_local(Vector3(0, radius * 0.8, 0))
	b.ring(wheel, top, radius, radius * 0.1, 28, 8)
	for k in 5:
		var a := TAU * k / 5.0
		b.rod(wheel, top.origin, top * Vector3(cos(a) * radius, 0, sin(a) * radius), radius * 0.07, 6)
	b.cylinder(wheel, top.translated_local(Vector3(0, -radius * 0.1, 0)), radius * 0.2, radius * 0.22, 12, 0.006)

## Bracket that holds a pipe to a wall. t: origin at the pipe, +Z away from the wall that is `gap` behind it.
static func clamp_to_wall(b: Build, mat: Material, t: Transform3D, radius: float, gap: float) -> void:
	b.ring(mat, t * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO), radius + 0.012, 0.014, 18, 5)
	b.box(mat, t.translated_local(Vector3(0, 0, -gap * 0.5 - radius * 0.5)), Vector3(0.05, 0.05, maxf(0.02, gap - radius)), 0.005)
	b.box(mat, t.translated_local(Vector3(0, 0, -gap + 0.01)), Vector3(0.09, radius * 2.0 + 0.16, 0.02), 0.004)

## A ladder of cable tray with a bundle in it. The path is flat; `up` is its open side.
static func tray(b: Build, metal: Material, cables: Array[Material], pts: PackedVector3Array, width: float, up := Vector3.UP) -> void:
	for s: float in [-1.0, 1.0]:
		var rail := PackedVector3Array()
		for i in pts.size():
			var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			rail.append(pts[i] + dir.cross(up).normalized() * width * 0.5 * s)
		for i in rail.size() - 1:
			var d := rail[i + 1] - rail[i]
			b.box(metal, Transform3D(Basis.looking_at(d, up), (rail[i] + rail[i + 1]) * 0.5), Vector3(0.015, 0.07, d.length()))
	for i in pts.size() - 1:
		var d := pts[i + 1] - pts[i]
		var n := maxi(1, int(d.length() / 0.3))
		for k in n:
			b.box(metal, Transform3D(Basis.looking_at(d, up), pts[i] + d * (k + 0.5) / n - up * 0.025), Vector3(width, 0.012, 0.03))
		for c in cables.size():
			var side := d.normalized().cross(up) * lerpf(-0.38, 0.38, (c + 0.5) / cables.size()) * width
			var line := PackedVector3Array()
			for k in n + 1:
				var wave := sin(k * 1.7 + c * 2.1) * 0.014
				line.append(pts[i] + d * k / n + side + d.normalized().cross(up) * wave + up * (0.004 + absf(wave) * 0.6))
			b.tube(cables[c], line, 0.015 + 0.006 * (c % 3), 6)

## A row of hex bolts from a to b, heads towards n.
static func bolts(b: Build, mat: Material, a: Vector3, z: Vector3, n: Vector3, count: int, r := 0.014) -> void:
	for k in count:
		b.cylinder(mat, along(a.lerp(z, float(k) / maxi(1, count - 1)), n), r, r * 0.9, 6)

## A chain that hangs from the origin of the node. It swings when `sway_chains` moves it.
static func chain(parent: Node, mat: Material, top: Vector3, length: float, link := 0.075) -> MeshInstance3D:
	var b := Build.new()
	chain_into(b, mat, Vector3.ZERO, length, link)
	var m := b.commit(parent, "Chain")
	m.position = top
	return m

static func chain_into(b: Build, mat: Material, top: Vector3, length: float, link := 0.075) -> void:
	var step := link * 0.72
	for k in int(length / step):
		var turn := Basis(Vector3.UP, PI / 2 * (k % 2))
		var pts := PackedVector3Array()
		for j in 10:
			var a := TAU * j / 10.0
			var y := sin(a) * link * 0.27 + (link * 0.23 if sin(a) > 0.01 else (-link * 0.23 if sin(a) < -0.01 else 0.0))
			pts.append(top + Vector3(0, -step * (k + 0.5), 0) + turn * Vector3(cos(a) * link * 0.3, y, 0))
		b.tube(mat, pts, link * 0.085, 5, true)

## An invisible wall for the player and for navigation.
static func solid(parent: Node, t: Transform3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(parent, t, shape)

static func solid_round(parent: Node, centre: Vector3, radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_body(parent, Transform3D(Basis.IDENTITY, centre + Vector3(0, height * 0.5, 0)), shape)

static func _body(parent: Node, t: Transform3D, shape: Shape3D) -> void:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	c.shape = shape
	body.add_child(c)
	body.transform = t
	parent.add_child(body)

## A prop on a place. `keep` leaves only the parts whose name contains it, for sheets that hold several models.
static func prop(parent: Node, id: String, t: Transform3D, scale := 1.0, collide := "", keep := "") -> Node3D:
	var p := Props.make(id, collide, false, keep == "")
	if keep != "":
		var middle := Vector3.ZERO
		for c in p.get_children():
			if c is Node3D and not str(c.name).contains(keep):
				c.free()
		for c in p.find_children("*", "MeshInstance3D", true, false):
			var m := c as MeshInstance3D
			var box := m.transform * m.mesh.get_aabb()
			middle = Vector3(box.get_center().x, box.position.y, box.get_center().z)
			break
		for c in p.get_children():
			if c is Node3D:
				(c as Node3D).position -= middle
	p.transform = Transform3D(t.basis * Basis.from_scale(Vector3.ONE * scale), t.origin)
	parent.add_child(p)
	return p

## An enamel lamp on a cable, with a bulb that glows. `centre` is the bulb, `ceiling` the height of the hook.
static func hanging_lamp(b: Build, parent: Node, centre: Vector3, ceiling: float, color: Color, scale := 1.0) -> void:
	prop(parent, "hanging_industrial_lamp", Transform3D(Basis.IDENTITY, centre + Vector3(0, 1.24, 0) * scale), scale)
	b.lathe(Mats.glow(color, 5.0), at(centre.x, centre.y - 0.075 * scale, centre.z), PackedVector2Array([Vector2(0, 0), Vector2(0.17 * scale, 0.03 * scale), Vector2(0.2 * scale, 0.07 * scale)]), 20)
	if ceiling > centre.y + 1.2 * scale:
		b.rod(rubber(), centre + Vector3(0, 1.2 * scale, 0), Vector3(centre.x, ceiling, centre.z), 0.012, 6)

static func omni(parent: Node, at_: Vector3, color: Color, energy: float, reach: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at_
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.3
	if shadow:
		Shades.wish(l)
	l.shadow_blur = 1.5
	l.light_volumetric_fog_energy = 1.0
	_fade(l)
	parent.add_child(l)
	return l

static func spot(parent: Node, from: Vector3, to: Vector3, color: Color, energy: float, angle: float, shadow := false) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.spot_range = from.distance_to(to) * 1.6
	l.spot_angle = angle
	l.spot_attenuation = 0.9
	l.spot_angle_attenuation = 0.8
	if shadow:
		Shades.wish(l)
	l.shadow_blur = 1.4
	_fade(l)
	parent.add_child(l)
	l.look_at_from_position(from, to, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.FORWARD)
	return l

## Far rooms do not need their lights to be exact.
static func _fade(l: Light3D) -> void:
	l.distance_fade_enabled = true
	l.distance_fade_begin = 30.0
	l.distance_fade_shadow = 22.0
	l.distance_fade_length = 8.0

#endregion


#region text and signs

## Text that fills w x h metres: the largest size at which it fits. Faces +Z. shaded = false makes it glow.
static func text(parent: Node, t: Transform3D, words: String, font: String, w: float, h: float, color: Color, shaded := true, left := false) -> Label3D:
	var l := Label3D.new()
	l.font = load(FONTS[font])
	l.font_size = 64
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.line_spacing = -14.0 if font == "sign" or font == "note" else -4.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER
	write(l, words, w, h)
	l.modulate = color
	# Thin letters vanish in a small mipmap; a line of the same colour round them keeps them readable.
	l.outline_size = {"sign": 0, "terminal": 2}.get(font, 6)
	l.outline_modulate = color
	l.shaded = shaded
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.transform = t
	parent.add_child(l)
	return l

## Other words on a label that text() made, again as large as they fit.
static func write(l: Label3D, words: String, w: float, h: float) -> void:
	var f := l.font
	var px := h / 60.0
	for i in 60:
		var box := f.get_multiline_string_size(words, l.horizontal_alignment, w / px, 64, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
		var lines := maxf(1.0, box.y / f.get_height(64))
		if box.x <= w / px + 1.0 and box.y + l.line_spacing * (lines - 1.0) <= h / px and _longest(f, words) <= w / px:
			break
		px *= 0.94
	l.pixel_size = px
	l.text = words
	l.width = w / px

## A name in one or two lines, as large as the box of light_box or a board of that size allows.
static func write_name(title: Label3D, small: Label3D, middle: Vector3, w: float, h: float, words: String, line: String) -> void:
	write(title, words, w * 0.84, h * (1.05 if line == "" else 0.74))
	write(small, line, w * 0.84, h * 0.32)
	title.position = middle + title.basis.y * (0.0 if line == "" else h * 0.12)
	small.position = middle - title.basis.y * h * 0.32

static func _longest(f: Font, words: String) -> float:
	var w := 0.0
	for word in words.replace("\n", " ").split(" "):
		w = maxf(w, f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)
	return w

## A plate on a wall. t: origin at the middle of the plate's back, +Z out of the wall.
## style: "danger", "caution", "notice", "brass", "paper" or "slate". `head` is the big word on top; "" leaves it out.
static func sign_plate(b: Build, parent: Node, t: Transform3D, w: float, h: float, style: String, head: String, body: String) -> void:
	var thick := 0.018
	var front := thick + 0.003
	var face := Color("#E4DCC8")
	var bar := Color("#B3231A")
	var ink := Color("#17140F")
	var on_bar := Color("#F4ECDA")
	var fonts := ["sign", "note"]
	match style:
		"caution":
			face = Color("#E2A21A")
			bar = Color("#17140F")
			on_bar = Color("#E9AE2B")
		"notice":
			bar = Color("#1F4E86")
		"slate":
			face = Color("#23272B")
			bar = Color("#C96A14")
			ink = Color("#E4DCC8")
		"brass":
			# Not metallic: letters on a mirror are hard to read in a dark room.
			face = Color("#C49A52")
			fonts = ["engraved", "engraved"]
			ink = Color("#1C1206")
	if style != "paper" and w > 0.3:
		# Stand-offs: the wall may be a hand's breadth behind, between two pilasters.
		for x: float in [-1.0, 1.0]:
			b.box(iron(), t.translated_local(Vector3(x * w * 0.36, 0, -0.09)), Vector3(0.04, h * 0.7, 0.18))
	if style == "paper":
		b.box(Mats.plain(Color("#CFC5A8"), 0.95), t.translated_local(Vector3(0, 0, 0.004)), Vector3(w, h, 0.003))
		var tape := Mats.plain(Color("#8D8B72"), 0.5)
		for s: float in [-1.0, 1.0]:
			b.box(tape, t * Transform3D(Basis(Vector3.BACK, s * 0.7), Vector3(s * w * 0.46, h * 0.46, 0.007)), Vector3(0.07, 0.022, 0.001))
		text(parent, t.translated_local(Vector3(0, 0, 0.009)), body if head == "" else head + "\n" + body, "terminal", w * 0.88, h * 0.86, Color("#1D1B2B"))
		return
	b.box(paint(face, 0.3, 0.0, 0.45), t.translated_local(Vector3(0, 0, thick * 0.5)), Vector3(w, h, thick), 0.005)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			b.cylinder(iron(), along(t * Vector3(x * (w * 0.5 - 0.022), y * (h * 0.5 - 0.022), thick), t.basis.z), 0.008, 0.005, 8)
	var top := 0.0
	if head != "":
		top = h * (0.30 if body != "" else 0.86)
		if style != "brass" and body != "":
			b.box(paint(bar, 0.25, 0.0, 0.45), t.translated_local(Vector3(0, h * 0.5 - top * 0.5 - 0.03, thick)), Vector3(w - 0.07, top, 0.004))
			front += 0.003
		text(parent, t.translated_local(Vector3(0, h * 0.5 - top * 0.5 - (0.03 if body != "" else h * 0.07), front)), head, fonts[0], w * 0.84, top * 0.94, on_bar if style != "brass" and body != "" else ink)
		top += 0.03
	if body != "":
		var room_h := h - top - 0.05
		text(parent, t.translated_local(Vector3(0, -h * 0.5 + 0.025 + room_h * 0.5, front)), body, fonts[1 if head != "" else 0], w * 0.88, room_h * 0.94, ink)

## A glowing box with letters, as over a studio door.
static func light_box(b: Build, parent: Node, t: Transform3D, w: float, h: float, words: String, color: Color) -> Label3D:
	b.box(iron(), t.translated_local(Vector3(0, 0, 0.045)), Vector3(w, h, 0.09), 0.01)
	b.box(Mats.plain(color.darkened(0.88), 0.25), t.translated_local(Vector3(0, 0, 0.09)), Vector3(w - 0.05, h - 0.05, 0.006))
	var l := text(parent, t.translated_local(Vector3(0, 0, 0.096)), words, "sign", w * 0.84, h * 1.05, color * 2.2, false)
	return l

#endregion


#region instruments

## data for a screen card: what it shows, a seed from 0 to 1, and width / height.
static func screen_data(kind: Tube, seed_: float, aspect := 1.0) -> Color:
	return Color(float(kind), seed_, aspect, 0.0)

## data for a lamp card. speed goes from 0 to 1.
static func lamp_data(kind: Lamp, seed_: float, speed := 0.5) -> Color:
	return Color(float(kind), seed_, speed, 0.0)

## data for a dial: where the needle rests (0 to 1), how much activity adds, how much it trembles, seed.
static func dial_data(rest: float, gain: float, tremble: float, seed_: float) -> Color:
	return Color(rest, gain, tremble, seed_)

## A round gauge: bezel into b, face into dials. +Z of t looks at the reader.
static func gauge(b: Build, dials: Cards, t: Transform3D, r: float, data: Color, tint := Color("#EDE3C8")) -> void:
	var out := Transform3D(t.basis * Basis(Vector3.RIGHT, PI / 2), t.origin)
	b.lathe(iron(), out, PackedVector2Array([Vector2(0, 0), Vector2(r * 1.12, 0), Vector2(r * 1.16, r * 0.1), Vector2(r * 1.16, r * 0.42), Vector2(r * 1.06, r * 0.5), Vector2(r * 0.98, r * 0.46), Vector2(r * 0.96, r * 0.3)]), 24)
	dials.add(t.translated_local(Vector3(0, 0, r * 0.31)), Vector2.ONE * r * 1.94, tint, data)

## A lamp with a bezel.
static func lamp(b: Build, lamps: Cards, t: Transform3D, r: float, color: Color, data: Color) -> void:
	b.cylinder(iron(), along(t.origin, t.basis.z), r * 1.35, r * 0.7, 10, r * 0.2)
	lamps.add(t.translated_local(Vector3(0, 0, r * 0.75)), Vector2.ONE * r * 2.0, color, data)

## A 19-inch rack full of equipment. t: origin on the floor at the middle of the back, +Z to the reader.
static func rack(b: Build, faces: Cards, lamps: Cards, t: Transform3D, w: float, h: float, d: float, color: Color, rng: RandomNumberGenerator) -> void:
	var shell := paint(color, 0.35)
	var frame := paint(color.darkened(0.45), 0.3)
	b.box(shell, t.translated_local(Vector3(0, h * 0.5 + 0.04, d * 0.46)), Vector3(w, h - 0.08, d * 0.9), 0.015)
	b.box(frame, t.translated_local(Vector3(0, 0.05, d * 0.46)), Vector3(w - 0.05, 0.1, d * 0.84))
	for s: float in [-1.0, 1.0]:
		b.box(frame, t.translated_local(Vector3(s * (w * 0.5 - 0.025), h * 0.5 + 0.04, d * 0.92)), Vector3(0.05, h - 0.12, 0.05), 0.006)
	b.box(frame, t.translated_local(Vector3(0, h - 0.03, d * 0.92)), Vector3(w, 0.06, 0.05), 0.008)
	var y := 0.14
	var inner := w - 0.11
	while y < h - 0.16:
		var u: float = [0.09, 0.09, 0.135, 0.18, 0.27][rng.randi() % 5]
		u = minf(u, h - 0.09 - y)
		var row := t.translated_local(Vector3(0, y + u * 0.5, d * 0.925))
		var tone := [Color("#25292D"), Color("#3B4147"), Color("#5A5F58"), Color("#1A1C20"), color.lightened(0.05)][rng.randi() % 5] as Color
		b.box(paint(tone, 0.22, 0.2, 0.5), row, Vector3(inner, u - 0.008, 0.03), 0.004)
		faces.add(row.translated_local(Vector3(0, 0, 0.0165)), Vector2(inner * 0.93, u * 0.86), Color("#FFB34A") if rng.randf() < 0.5 else Color("#59E08B"), Color(rng.randi() % 4, rng.randf(), inner / u, 0))
		for s: float in [-1.0, 1.0]:
			if u > 0.1:
				b.tube(steel(), PackedVector3Array([row * Vector3(s * inner * 0.475, -u * 0.3, 0.012), row * Vector3(s * inner * 0.475, -u * 0.3, 0.045), row * Vector3(s * inner * 0.475, u * 0.3, 0.045), row * Vector3(s * inner * 0.475, u * 0.3, 0.012)]), 0.006, 5)
		y += u
	for s in 3:
		lamp(b, lamps, t.translated_local(Vector3((s - 1) * 0.07, h - 0.03, d * 0.92 + 0.026)), 0.012, [Color("#FF3B24"), Color("#FFB01E"), Color("#3BE07A")][s], lamp_data(Lamp.CHATTER, rng.randf(), rng.randf()))

## A teleprinter on a stand. Returns the node; the paper and the head move by themselves. +Z to the reader.
static func teleprinter(parent: Node, pulse: Pulse, t: Transform3D, color: Color, seed_: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Teleprinter"
	root.transform = t
	parent.add_child(root)
	var b := Build.new()
	var body := paint(color, 0.4)
	var dark := paint(Color("#1D1F22"), 0.2, 0.1, 0.5)
	# Pedestal and body, cut as a side view and given width.
	b.box(body, at(0, 0.34, 0), Vector3(0.5, 0.68, 0.42), 0.03)
	b.box(dark, at(0, 0.04, 0), Vector3(0.56, 0.08, 0.5), 0.01)
	var side := PackedVector2Array([Vector2(-0.30, 0.68), Vector2(0.36, 0.68), Vector2(0.36, 0.75), Vector2(0.12, 0.84), Vector2(0.06, 1.0), Vector2(-0.10, 1.06), Vector2(-0.30, 1.02)])
	b.extrude(body, Transform3D(Basis(Vector3.UP, -PI / 2), Vector3.ZERO), side, 0.6)
	b.box(dark, Transform3D(Basis(Vector3.RIGHT, 0.36), Vector3(0, 0.802, 0.235)), Vector3(0.46, 0.012, 0.2), 0.004)
	var keys := Mats.plain(Color("#D8D0B8"), 0.5)
	for r in 4:
		for k in 11:
			var q := Transform3D(Basis(Vector3.RIGHT, 0.36), Vector3(0, 0.81, 0.235)) * Vector3((k - 5) * 0.038 + r * 0.008, 0.006, (r - 1.5) * 0.043)
			b.cylinder(keys if (k + r) % 7 else Mats.plain(Color("#A33A22"), 0.5), Transform3D(Basis(Vector3.RIGHT, 0.36), q), 0.0135, 0.014, 8, 0.004)
	b.box(dark, at(0, 0.975, 0.075), Vector3(0.5, 0.05, 0.02))
	b.rod(Mats.plain(Color("#CFC5A8"), 0.9), Vector3(-0.22, 1.12, -0.16), Vector3(0.22, 1.12, -0.16), 0.07, 16)
	b.rod(steel(), Vector3(-0.3, 1.12, -0.16), Vector3(0.3, 1.12, -0.16), 0.014, 8)
	for s: float in [-1.0, 1.0]:
		b.box(dark, at(s * 0.275, 1.07, -0.16), Vector3(0.02, 0.18, 0.06), 0.004)
	b.cylinder(steel(), Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3(0.3, 1.02, 0.02)), 0.03, 0.04, 14, 0.006)
	b.commit(root, "Body")
	# The sheet comes up behind the head, bends back and falls to the floor in folds.
	var paper := Build.new()
	var mat := pulse.shader(PAPER, {"seed": seed_})
	var line := PackedVector3Array([Vector3(0, 0.98, 0.06), Vector3(0, 1.12, 0.04), Vector3(0, 1.24, -0.02), Vector3(0, 1.28, -0.12), Vector3(0, 1.22, -0.24), Vector3(0, 1.0, -0.31), Vector3(0, 0.5, -0.33), Vector3(0, 0.03, -0.35), Vector3(0, 0.02, -0.5), Vector3(0, 0.04, -0.34), Vector3(0, 0.05, -0.52)])
	var curve := fillet(line, 0.08, 4)
	var run := 0.0
	for i in curve.size() - 1:
		var d := curve[i + 1] - curve[i]
		var n := d.cross(Vector3.RIGHT).normalized()
		var next := run + d.length()
		for s: float in [1.0, -1.0]:
			paper.face(mat, PackedVector3Array([curve[i] + Vector3(-0.2, 0, 0) + n * 0.001 * s, curve[i] + Vector3(0.2, 0, 0) + n * 0.001 * s, curve[i + 1] + Vector3(0.2, 0, 0) + n * 0.001 * s, curve[i + 1] + Vector3(-0.2, 0, 0) + n * 0.001 * s]), n * s,
				PackedVector2Array([Vector2(0, run), Vector2(1, run), Vector2(1, next), Vector2(0, next)]))
		run = next
	paper.commit(root, "Paper")
	var head := Build.new()
	head.box(iron(true), Transform3D.IDENTITY, Vector3(0.05, 0.05, 0.05), 0.008)
	head.box(Mats.glow(Color("#FFB347"), 1.5), at(0, 0.0, 0.026), Vector3(0.012, 0.012, 0.003))
	var hm := head.commit(root, "Head", false)
	hm.position = Vector3(0, 1.02, 0.085)
	hm.set_meta("seed", seed_)
	return root

## Moves the print head of a teleprinter. Call it each frame.
static func print_step(printer: Node3D, pulse: Pulse) -> void:
	var head := printer.get_node("Head") as Node3D
	var seed_: float = head.get_meta("seed")
	# A line of characters, then the carriage flies back; it rests when the room is quiet.
	var t := fposmod(pulse.phase * 0.9 + seed_ * 9.0, 1.0)
	var x := t / 0.86 if t < 0.86 else 1.0 - (t - 0.86) / 0.14
	head.position.x = lerpf(-0.18, 0.18, floorf(x * 26.0) / 26.0)

## Spark shower. dir is where they fly; amount is for full activity (set amount_ratio later).
static func sparks(parent: Node, origin: Vector3, dir: Vector3, amount: int, speed: float, life := 0.7, color := Color("#FFB04A")) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.25
	p.randomness = 0.6
	p.position = origin
	p.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var m := ParticleProcessMaterial.new()
	m.direction = dir
	m.spread = 24.0
	m.initial_velocity_min = speed * 0.35
	m.initial_velocity_max = speed
	m.gravity = Vector3(0, -7.5, 0)
	m.scale_min = 0.5
	m.scale_max = 1.3
	m.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	m.collision_bounce = 0.4
	m.collision_friction = 0.2
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 0.95, 0.75), color, Color(0.9, 0.22, 0.04), Color(0.2, 0.02, 0, 0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	m.color_ramp = tex
	p.process_material = m
	var q := BoxMesh.new()
	q.size = Vector3(0.006, 0.075, 0.006)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.vertex_color_use_as_albedo = true
	look.albedo_color = Color(5, 5, 5)
	q.material = look
	p.draw_pass_1 = q
	parent.add_child(p)
	return p

## Slow specks in the air (dust, embers, spores).
static func motes(parent: Node, box: AABB, amount: int, color: Color, size := 0.012, rise := 0.08, life := 9.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.randomness = 1.0
	p.position = box.get_center()
	p.visibility_aabb = AABB(-box.size * 0.5, box.size).grow(0.6)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = box.size * 0.5
	m.direction = Vector3.UP
	m.spread = 60.0
	m.initial_velocity_min = rise * 0.3
	m.initial_velocity_max = rise
	m.gravity = Vector3.ZERO
	m.scale_min = 0.4
	m.scale_max = 1.4
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.35
	m.turbulence_noise_scale = 3.0
	m.turbulence_influence_min = 0.02
	m.turbulence_influence_max = 0.08
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(color, 0), color, color, Color(color, 0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	m.color_ramp = tex
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var look := ShaderMaterial.new()
	look.shader = shader(MOTE)
	q.material = look
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p

## Soft puffs: steam, smoke, mist. color.a is how thick they are.
static func steam(parent: Node, origin: Vector3, dir: Vector3, amount: int, speed: float, size: float, life: float, color := Color(0.8, 0.85, 0.9, 0.12)) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.randomness = 0.5
	p.position = origin
	p.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 6, 4))
	var m := ParticleProcessMaterial.new()
	m.direction = dir
	m.spread = 9.0
	m.initial_velocity_min = speed * 0.6
	m.initial_velocity_max = speed
	m.damping_min = speed * 0.2
	m.damping_max = speed * 0.4
	m.gravity = Vector3(0, 0.12, 0)
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.angular_velocity_min = -12.0
	m.angular_velocity_max = 12.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 1.0))
	var gt := CurveTexture.new()
	gt.curve = grow
	m.scale_curve = gt
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(color, 0), color, Color(color, 0)])
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	m.color_ramp = tex
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var look := ShaderMaterial.new()
	look.shader = shader(PUFF)
	q.material = look
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p

#endregion


#region shaders

const NOISE := """
float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float hash3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise1(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash1(i), hash1(i + 1.0), f); }
float noise2(vec2 x) {
	vec2 i = floor(x); vec2 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}
float noise3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1,0,0)), f.x), mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x), mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm2(vec2 p) { float s = 0.0; float a = 0.5; for (int k = 0; k < 4; k++) { s += a * noise2(p); p = p * 2.03 + 11.7; a *= 0.5; } return s; }
float fbm3(vec3 p) { float s = 0.0; float a = 0.5; for (int k = 0; k < 4; k++) { s += a * noise3(p); p = p * 2.03 + 11.7; a *= 0.5; } return s; }
"""

const PAINT := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform vec3 paint : source_color = vec3(0.3);
uniform float wear = 0.35;
uniform float metal = 0.0;
uniform float gloss = 0.5;
uniform bool in_world = true;
uniform sampler2D blotch : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D streak : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_roughness_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 p;
varying vec3 w;
void vertex() {
	p = in_world ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz : VERTEX;
	w = in_world ? normalize(MODEL_NORMAL_MATRIX * NORMAL) : NORMAL;
}
void fragment() {
	vec3 k = pow(abs(normalize(w)), vec3(6.0));
	k /= k.x + k.y + k.z;
	vec3 q = p * 0.62;
	vec3 r = p * 1.9 + 0.37;
	float big = to_light(texture(blotch, q.zy)).r * k.x + to_light(texture(blotch, q.xz)).r * k.y + to_light(texture(blotch, q.xy)).r * k.z;
	float fine = to_light(texture(blotch, r.zy)).r * k.x + to_light(texture(blotch, r.xz)).r * k.y + to_light(texture(blotch, r.xy)).r * k.z;
	float run = to_light(texture(streak, q.zy * 1.3)).g * k.x + to_light(texture(streak, q.xz * 1.3)).g * k.y + to_light(texture(streak, q.xy * 1.3)).g * k.z;
	float chip = smoothstep(0.30 - wear * 0.22, 0.42 - wear * 0.22, big * 0.6 + fine * 0.55);
	float grime = clamp(run * 11.0, 0.45, 1.25);
	vec3 rust = mix(vec3(0.055, 0.028, 0.016), vec3(0.17, 0.065, 0.025), fine * 3.0);
	ALBEDO = to_screen(mix(to_light(paint) * grime * (0.86 + fine * 1.4), rust, chip * min(1.0, wear * 2.2)));
	METALLIC = metal * (1.0 - chip * 0.8);
	ROUGHNESS = clamp(mix(gloss + (1.0 - grime) * 0.25 + (0.12 - fine) * 0.5, 0.9, chip), 0.12, 1.0);
	SPECULAR = 0.45;
}
"""

const HAZARD := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform vec3 a : source_color;
uniform vec3 b : source_color;
uniform float width = 0.12;
uniform sampler2D blotch : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 p;
void vertex() { p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float s = (UV.x + UV.y) / width;
	float e = fwidth(s);
	float f = abs(fract(s * 0.5) - 0.5) * 2.0;
	float m = smoothstep(0.5 - e, 0.5 + e, f);
	float g = to_light(texture(blotch, (p.xz + p.yy) * 0.9)).r;
	float chip = smoothstep(0.16, 0.30, g);
	vec3 c = mix(to_light(a), to_light(b), m) * (0.72 + g * 1.4);
	ALBEDO = to_screen(mix(c, vec3(0.05, 0.04, 0.035), chip * 0.75));
	ROUGHNESS = mix(0.55, 0.9, chip);
}
"""

const LAMP := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying flat vec4 d;
varying flat vec3 ink;
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { d = INSTANCE_CUSTOM; ink = COLOR.rgb; }
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	if (r > 1.0) { discard; }
	float t = phase * mix(0.4, 1.8, d.z) + d.y * 41.0;
	float on = 1.0;
	if (d.x > 1.5) { on = step(1.0 - mix(0.12, 0.8, act), hash2(vec2(floor(t * 6.0), d.y * 91.0))); }
	else if (d.x > 0.5) { on = step(0.5, fract(t)); }
	ALBEDO = to_screen(ink * 0.12);
	EMISSION = to_screen(ink * mix(0.06, 5.0, on) * (1.0 - r * r * 0.6) + vec3(1.0) * on * 0.8 * smoothstep(0.5, 0.0, r));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(q.x, -q.y, 0.0, 0.0)).xyz * 0.4);
	ROUGHNESS = 0.15;
}
"""

const DIAL := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying flat vec4 d;
varying flat vec3 ink;
float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float noise1(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash1(i), hash1(i + 1.0), f); }
void vertex() { d = INSTANCE_CUSTOM; ink = COLOR.rgb; }
void fragment() {
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float r = length(q);
	if (r > 1.0) { discard; }
	// 0 is at the lower left, 1 at the lower right, 270 degrees apart.
	float a = atan(q.x, q.y) / 4.712389 + 0.5;
	float value = clamp(d.x + act * d.y + (noise1(phase * 5.0 + d.w * 50.0) - 0.5) * d.z * (0.4 + act), 0.02, 0.98);
	vec3 c = ink * (0.9 - 0.25 * r);
	float e = fwidth(r) * 1.2;
	if (a > 0.0 && a < 1.0) {
		float red = step(0.78, a) * smoothstep(0.80 - e, 0.80, r) * smoothstep(0.92, 0.92 - e, r);
		c = mix(c, vec3(0.62, 0.05, 0.02), red);
		float big = abs(fract(a * 10.0 + 0.5) - 0.5) / 10.0;
		float small = abs(fract(a * 50.0 + 0.5) - 0.5) / 50.0;
		float ea = fwidth(a) * 0.7;
		float tick = smoothstep(0.004 + ea, 0.004, big) * step(0.66, r) + smoothstep(0.0015 + ea, 0.0015, small) * step(0.80, r);
		c = mix(c, vec3(0.02), clamp(tick, 0.0, 1.0) * step(r, 0.92));
	}
	float na = (value - 0.5) * 4.712389;
	vec2 dir = vec2(sin(na), cos(na));
	float along = dot(q, dir);
	float off = abs(dot(q, vec2(dir.y, -dir.x)));
	float needle = smoothstep(0.045 + e, 0.045, off + max(along, 0.0) * 0.035) * step(-0.22, along) * step(along, 0.80);
	float shade = smoothstep(0.10, 0.0, abs(dot(q + vec2(-0.03, 0.05), vec2(dir.y, -dir.x)))) * step(-0.2, along) * step(along, 0.8);
	c = mix(c, c * 0.55, shade * 0.6);
	c = mix(c, vec3(0.45, 0.03, 0.01), needle);
	c = mix(c, vec3(0.03), smoothstep(0.12 + e, 0.12, r));
	ALBEDO = to_screen(c);
	// A small bulb behind the glass, so that a dial can be read in the dark.
	EMISSION = to_screen(c * vec3(1.0, 0.72, 0.42) * 0.34);
	ROUGHNESS = 0.18;
}
"""

const RACK := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying flat vec4 d;
varying flat vec3 ink;
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { d = INSTANCE_CUSTOM; ink = COLOR.rgb; }
void fragment() {
	// A front panel in units where the height is 1.
	vec2 q = vec2(UV.x * d.z, 1.0 - UV.y);
	vec3 c = vec3(0.0);
	vec3 glow = vec3(0.0);
	float cover = 0.0;
	if (d.x < 0.5) {
		// Slots and drives, each with one lamp.
		float w = d.z / floor(d.z * 1.6 + 1.0);
		vec2 cell = vec2(floor(q.x / w), 0.0);
		vec2 f = vec2(fract(q.x / w), q.y);
		float line = step(f.x, 0.05) + step(0.95, f.x) + step(f.y, 0.06) + step(0.94, f.y);
		c = mix(vec3(0.035, 0.037, 0.04), vec3(0.008), clamp(line, 0.0, 1.0));
		c = mix(c, vec3(0.006), step(0.25, f.x) * step(f.x, 0.9) * step(0.5, fract(f.y * 7.0)) * step(0.3, f.y) * step(f.y, 0.85));
		cover = 1.0;
		vec2 l = (f - vec2(0.15, 0.16)) * vec2(w, 1.0);
		float on = step(1.0 - mix(0.10, 0.85, act), hash2(cell + floor(phase * 7.0 + d.y * 90.0) + d.y * 13.0));
		glow = ink * smoothstep(0.07, 0.04, length(l)) * mix(0.08, 6.0, on);
	} else if (d.x < 1.5) {
		// Jacks in rows with a lamp over each.
		vec2 s = vec2(0.24, 0.42);
		vec2 cell = floor(q / s);
		vec2 f = (fract(q / s) - 0.5) * s;
		float r = length(f + vec2(0.0, 0.05));
		c = mix(vec3(0.0), vec3(0.30, 0.22, 0.10), smoothstep(0.075, 0.065, r)) * step(0.045, r);
		cover = smoothstep(0.08, 0.07, r);
		float on = step(1.0 - mix(0.06, 0.6, act), hash2(cell + floor(phase * 3.0 + hash2(cell) * 5.0) * 0.37 + d.y * 13.0));
		glow = ink * smoothstep(0.035, 0.02, length(f - vec2(0.0, 0.12))) * mix(0.05, 5.0, on);
	} else if (d.x < 2.5) {
		// Louvres.
		float s = fract(q.y * 6.0);
		c = vec3(0.004) + vec3(0.05) * smoothstep(0.6, 1.0, s);
		cover = step(0.12, q.y) * step(q.y, 0.88) * step(0.06 * d.z, q.x) * step(q.x, d.z * 0.94) * step(0.04, abs(fract(q.x / d.z * 3.0) - 0.5));
	} else {
		// A strip of digits or a bar of lamps.
		vec2 s = vec2(0.17, 1.0);
		vec2 cell = floor(q / s);
		float n = hash2(vec2(floor(phase * 2.5 + d.y * 7.0), d.y * 31.0));
		float on = step(cell.x * s.x / d.z, mix(0.08, 0.95, clamp(act * 0.8 + n * 0.3, 0.0, 1.0)));
		vec2 f = abs((fract(q / s) - 0.5));
		float m = step(f.x, 0.34) * step(f.y, 0.16);
		c = vec3(0.006);
		cover = step(abs(q.y - 0.5), 0.26);
		glow = mix(ink, vec3(1.0, 0.06, 0.02), step(0.78, cell.x * s.x / d.z)) * m * mix(0.05, 3.2, on);
	}
	if (cover < 0.5 && max(glow.r, glow.g) < 0.01) { discard; }
	ALBEDO = to_screen(c);
	EMISSION = to_screen(glow);
	ROUGHNESS = 0.45;
}
"""

const SCREEN := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
varying flat vec4 d;
varying flat vec3 ink;
""" + NOISE + """
float glyph(vec2 q, float id) {
	// 5 x 7 dots, more or less letters.
	vec2 g = floor(q * vec2(7.0, 10.0));
	if (g.x > 4.5 || g.y > 6.5) { return 0.0; }
	return step(0.46, hash2(g + id * 17.3));
}
void vertex() { d = INSTANCE_CUSTOM; ink = COLOR.rgb; }
void fragment() {
	vec2 q = vec2(UV.x, 1.0 - UV.y) * 2.0 - 1.0;
	q *= 1.0 + 0.045 * dot(q, q);
	float s = d.y;
	float v = 0.0;
	float mask = 1.0;
	vec3 tone = ink;
	if (d.x < 0.5) {
		vec2 g = abs(fract((q + 1.0) * vec2(5.0, 4.0)) - 0.5);
		v += 0.05 * (smoothstep(0.46, 0.5, g.x) + smoothstep(0.46, 0.5, g.y));
		for (int k = 0; k < 2; k++) {
			float o = float(k) * 0.7;
			float amp = mix(0.05, 0.62, act) * (1.0 - o * 0.5);
			float x = q.x * (5.0 + s * 9.0 + o * 5.0) + phase * (4.0 + s * 5.0);
			float y = sin(x) * sin(q.x * 2.3 + phase * 0.9 + s * 6.0 + o) * amp + (noise1(q.x * 34.0 + phase * 30.0) - 0.5) * amp * 0.35;
			y += step(0.6, s) * amp * 0.9 * exp(-abs(fract(q.x * 1.5 - phase * 0.7) - 0.5) * 22.0);
			float e = abs(q.y - y) / (1.0 + amp * 5.0);
			v += (smoothstep(0.020, 0.0, e) * 1.5 + exp(-e * 26.0) * 0.35) * (1.0 - o * 0.6);
		}
	} else if (d.x < 1.5) {
		vec2 p = q * vec2(max(d.z, 1.0), max(1.0 / d.z, 1.0));
		float r = length(p);
		mask = smoothstep(1.0, 0.985, r);
		float a = atan(p.y, p.x);
		float beam = fract((-a / 6.2831853) + 0.5 + 1.0 - fract(phase * 0.16));
		v += pow(1.0 - beam, 9.0) * 0.55;
		v += 0.16 * (smoothstep(0.014, 0.0, abs(fract(r * 4.0 + 0.5) - 0.5) / 4.0) + smoothstep(0.008, 0.0, min(abs(p.x), abs(p.y))));
		v += 0.35 * smoothstep(0.02, 0.0, abs(r - 0.965)) * step(0.5, fract(a * 11.459));
		for (int k = 0; k < 9; k++) {
			float f = float(k);
			float ba = hash1(f + s * 31.0) * 6.2831853 + phase * 0.012 * (hash1(f * 3.3) - 0.5);
			float br = 0.2 + 0.72 * hash1(f * 7.7 + s * 13.0);
			float seen = fract((-ba / 6.2831853) + 0.5 + 1.0 - fract(phase * 0.16));
			float live = step(f, 1.0 + act * 8.0);
			v += live * smoothstep(0.045, 0.012, length(p - vec2(cos(ba), sin(ba)) * br)) * pow(1.0 - seen, 1.6) * 2.4;
		}
	} else if (d.x < 2.5) {
		float n = floor(14.0 * d.z);
		float x = floor((q.x * 0.5 + 0.5) * n);
		float h = 0.08 + (0.12 + 0.75 * act) * noise1(x * 0.7 + s * 20.0 + phase * 4.0) * exp(-abs(x / n - 0.35 - s * 0.3) * 1.6);
		float y = floor((q.y * 0.5 + 0.5) * 16.0) / 16.0;
		v = step(y, h) * step(0.2, fract((q.x * 0.5 + 0.5) * n)) * step(0.25, fract((q.y * 0.5 + 0.5) * 16.0));
		tone = mix(ink, vec3(1.0, 0.12, 0.03), smoothstep(0.45, 0.75, y));
	} else if (d.x < 3.5) {
		float rows = 11.0;
		float cols = floor(rows * d.z * 1.5);
		float scroll = floor(phase * 2.2 + s * 40.0);
		vec2 p = (q * 0.5 + 0.5) * vec2(cols, rows);
		float line = floor(rows - p.y) + scroll;
		float len = cols * (0.25 + 0.7 * hash1(line + s * 7.0));
		float col = floor(p.x);
		vec2 f = vec2(fract(p.x), 1.0 - fract(p.y));
		float word = step(0.16, hash2(vec2(col, line)));
		v = step(col, len) * step(1.0, col) * word * glyph(f, hash2(vec2(col, line * 1.3))) * (0.55 + 0.6 * step(0.86, hash1(line * 2.1)));
		v += step(0.5, fract(phase * 1.5)) * step(abs(p.y - 0.5), 0.4) * step(abs(col - floor(len) - 1.0), 0.1);
	} else if (d.x < 4.5) {
		float t = floor(phase * 24.0);
		v = hash2(floor(q * vec2(90.0, 70.0)) + t) * 0.5;
		float bar = fract(q.y * 0.5 + phase * 0.35);
		v *= 0.55 + smoothstep(0.0, 0.2, bar) * smoothstep(0.4, 0.2, bar);
		v += smoothstep(0.03, 0.0, abs(q.y - sin(phase * 0.8) * 0.8)) * 0.25;
	} else if (d.x < 5.5) {
		float t = (q.y * 0.5 + 0.5) * 34.0 + phase * 3.0;
		float x = floor((q.x * 0.5 + 0.5) * 60.0);
		float w = noise2(vec2(x * 0.28 + s * 30.0, floor(t) * 0.21)) * noise1(x * 0.9 + s * 11.0);
		v = smoothstep(0.42 - act * 0.25, 0.9 - act * 0.25, w + hash2(vec2(x, floor(t))) * 0.22) * 1.3;
		tone = mix(ink * 0.5, mix(ink, vec3(1.0, 0.8, 0.4), 0.7), v);
	} else {
		float h = clamp(0.12 + act * 0.6 + (noise1(phase * 9.0 + s * 60.0) - 0.5) * (0.15 + act * 0.4), 0.0, 1.0);
		float n = max(6.0, floor(d.z * 6.0));
		float x = (q.x * 0.5 + 0.5) * n;
		v = step(floor(x) / n, h) * step(0.2, fract(x)) * step(abs(q.y), 0.6) + 0.04;
		tone = mix(ink, vec3(1.0, 0.1, 0.02), step(0.74, floor(x) / n));
	}
	vec2 b = abs(q);
	float edge = smoothstep(1.0, 0.93, max(b.x, b.y));
	float lines = 0.78 + 0.22 * sin(UV.y * 420.0);
	vec3 base = tone * 0.028;
	ALBEDO = to_screen(vec3(0.012));
	EMISSION = to_screen((base + tone * v * 1.9 * lines + vec3(1.0) * max(v - 0.9, 0.0) * 0.5) * edge * mask * (1.0 - 0.3 * dot(q, q) * 0.5));
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
"""

const PAPER := """
shader_type spatial;
#include "res://core/plain.gdshaderinc"
uniform float act = 0.5;
uniform float phase = 0.0;
uniform float seed = 0.0;
float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	// UV: x across the sheet, y in metres from the head. New lines push the old ones along.
	float rows = 46.0;
	float y = UV.y * rows - floor(phase * 0.9 + seed * 9.0);
	float line = floor(y);
	float x = (UV.x - 0.1) * 48.0;
	float col = floor(x);
	float len = 36.0 * hash2(vec2(line, seed)) + 2.0;
	vec2 g = floor(vec2(fract(x), fract(y)) * vec2(6.0, 8.0));
	float dot_ = step(0.42, hash2(g + vec2(col * 3.1, line * 1.7))) * step(g.x, 4.0) * step(1.0, g.y) * step(g.y, 6.0);
	float ink = dot_ * step(0.0, col) * step(col, len) * step(0.15, hash2(vec2(col, line)));
	float far = smoothstep(0.6, 0.25, fwidth(x) * 1.2);
	ink = mix(step(0.0, col) * step(col, len) * 0.4 * step(0.2, fract(y)) , ink, far);
	float holes = smoothstep(0.012, 0.008, length(vec2((min(UV.x, 1.0 - UV.x) - 0.035) * 0.4, (fract(UV.y * 40.0) - 0.5) / 40.0)) / 1.0);
	vec3 c = mix(vec3(0.62, 0.56, 0.42), vec3(0.50, 0.47, 0.36), step(0.5, fract(line * 0.25)));
	ALBEDO = to_screen(mix(mix(c, vec3(0.03, 0.03, 0.07), ink * 0.85), vec3(0.02), holes * 0.7));
	ROUGHNESS = 0.95;
	BACKLIGHT = vec3(0.12);
}
"""

const MOTE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"
void vertex() {
	mat4 v = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * v * mat4(vec4(s, 0, 0, 0), vec4(0, s, 0, 0), vec4(0, 0, s, 0), vec4(0, 0, 0, 1));
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = to_screen(COLOR.rgb);
	ALPHA = COLOR.a * smoothstep(1.0, 0.0, r);
}
"""

const PUFF := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
#include "res://core/plain.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
varying float seed;
""" + NOISE + """
void vertex() {
	mat4 v = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	float a = float(INSTANCE_ID) * 2.4;
	mat4 spin = mat4(vec4(cos(a) * s, sin(a) * s, 0, 0), vec4(-sin(a) * s, cos(a) * s, 0, 0), vec4(0, 0, s, 0), vec4(0, 0, 0, 1));
	MODELVIEW_MATRIX = VIEW_MATRIX * v * spin;
	seed = float(INSTANCE_ID);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float n = fbm2(q * 1.7 + seed * 3.7);
	// Soft where a puff meets a wall.
	float raw = texture(depth_tex, SCREEN_UV).r;
	float gap = clamp((VERTEX.z + metres_to(raw, SCREEN_UV, INV_PROJECTION_MATRIX)) * 3.0, 0.0, 1.0);
	NORMAL = normalize(vec3(q.x, -q.y, 1.0));
	ALBEDO = to_screen(COLOR.rgb);
	ROUGHNESS = 1.0;
	ALPHA = COLOR.a * smoothstep(1.0, 0.1, r) * smoothstep(0.15, 0.75, n + 0.12) * gap;
}
"""

#endregion
