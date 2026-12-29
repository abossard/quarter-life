class_name MeshBatch
extends RefCounted
## Collects boxes, turned parts, pipes and cut-outs by material and commits them as one mesh, so that a room full of
## woodwork is a handful of draw calls. UVs are in metres with u along the grain; winding and tangents are handled here.

class Surface:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var i := PackedInt32Array()

## Applied to everything that is added next.
var xf := Transform3D.IDENTITY
var _surfaces := {}

func at(pos: Vector3, yaw := 0.0) -> MeshBatch:
	xf = Transform3D(Basis(Vector3.UP, yaw), pos)
	return self

func home() -> MeshBatch:
	xf = Transform3D.IDENTITY
	return self

## Four corners, counter-clockewise as seen from the front. u runs from a to b, in metres.
func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv0 := Vector2.ZERO, normals: Array = []) -> void:
	var s := _on(mat)
	var base := s.v.size()
	var u := b - a
	var up := d - a
	var normal := u.cross(up).normalized()
	if normal == Vector3.ZERO:
		normal = (c - a).cross(d - a).normalized()
	var len_u := u.length()
	var len_v := up.length()
	var tangent := (xf.basis * u).normalized()
	var i := 0
	for p: Vector3 in [a, b, c, d]:
		s.v.append(xf * p)
		s.n.append((xf.basis * (normals[i] if normals.size() == 4 else normal)).normalized())
		s.t.append_array([tangent.x, tangent.y, tangent.z, 1.0])
		s.uv.append(uv0 + Vector2(len_u if i == 1 or i == 2 else 0.0, 0.0 if i > 1 else len_v))
		i += 1
	s.i.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

## The same, but turns the corners round when they would face away from `out`.
func quad_out(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, uv0 := Vector2.ZERO) -> void:
	if (b - a).cross(d - a).dot(out) < 0.0:
		quad(mat, b, a, d, c, uv0)
	else:
		quad(mat, a, b, c, d, uv0)

func tri(mat: Material, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	var s := _on(mat)
	var base := s.v.size()
	var flip := (b - a).cross(c - a).dot(out) < 0.0
	var normal := (xf.basis * out).normalized()
	var tangent := (xf.basis * (b - a)).normalized()
	for p: Vector3 in [a, b, c]:
		s.v.append(xf * p)
		s.n.append(normal)
		s.t.append_array([tangent.x, tangent.y, tangent.z, 1.0])
		s.uv.append(Vector2((p - a).dot((b - a).normalized()), (p - a).length()))
	s.i.append_array([base, base + 1, base + 2] if flip else [base, base + 2, base + 1])

## A box with chamfered edges (bevel in metres; 0 for sharp ones). The chamfers are what catches the light.
func box(mat: Material, center: Vector3, size: Vector3, bevel := 0.0, turn := Basis.IDENTITY) -> void:
	var keep := xf
	xf = xf * Transform3D(turn, center)
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.9)
	# Every box starts elsewhere in the texture, or a row of beams would be a row of twins.
	var uv0 := Vector2(fposmod(center.x * 1.7 + center.z * 2.3, 5.0), fposmod(center.y * 3.1 + center.x * 0.9, 5.0))
	for f: Array in [[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP], [Vector3.BACK, Vector3.RIGHT, Vector3.UP],
			[Vector3.FORWARD, Vector3.LEFT, Vector3.UP], [Vector3.UP, Vector3.RIGHT, Vector3.FORWARD], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK]]:
		var n: Vector3 = f[0]
		var p: Vector3 = f[1] * (absf((f[1] as Vector3).dot(h)) - b)
		var q: Vector3 = f[2] * (absf((f[2] as Vector3).dot(h)) - b)
		var o := n * absf(n.dot(h))
		if p.length_squared() >= q.length_squared():
			quad(mat, o - p - q, o + p - q, o + p + q, o - p + q, uv0)
		else:
			quad(mat, o - q + p, o + q + p, o + q - p, o - q - p, uv0)
	if b > 0.0:
		for a in 3:
			var e1 := Vector3.ZERO
			var e2 := Vector3.ZERO
			var e3 := Vector3.ZERO
			e1[a] = 1.0
			e2[(a + 1) % 3] = 1.0
			e3[(a + 2) % 3] = 1.0
			for s1: float in [-1.0, 1.0]:
				for s2: float in [-1.0, 1.0]:
					var on1 := e1 * s1 * h[a] + e2 * s2 * (h[(a + 1) % 3] - b)
					var on2 := e1 * s1 * (h[a] - b) + e2 * s2 * h[(a + 1) % 3]
					var along := e3 * (h[(a + 2) % 3] - b)
					quad_out(mat, on1 - along, on1 + along, on2 + along, on2 - along, e1 * s1 + e2 * s2, uv0)
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var o := Vector3(sx, sy, sz)
					tri(mat, Vector3(h.x, h.y - b, h.z - b) * o, Vector3(h.x - b, h.y, h.z - b) * o, Vector3(h.x - b, h.y - b, h.z) * o, o)
	xf = keep

## A beam from one point to another. width is across, height is up and down.
func beam(mat: Material, from: Vector3, to: Vector3, width: float, height: float, bevel := 0.0) -> void:
	var d := to - from
	var up := Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.BACK
	box(mat, (from + to) * 0.5, Vector3(width, height, d.length()), bevel, Basis.looking_at(d, up))

## A flat outline in the xy plane, given thickness from z = 0 to z = depth.
func extrude(mat: Material, outline: PackedVector2Array, depth: float, caps := true) -> void:
	var poly := outline
	var area := 0.0
	for i in poly.size():
		area += poly[i].cross(poly[(i + 1) % poly.size()])
	if area < 0.0:
		poly = outline.duplicate()
		poly.reverse()
	var run := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		quad(mat, Vector3(a.x, a.y, depth), Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(b.x, b.y, depth), Vector2(0, run))
		run += a.distance_to(b)
	if not caps:
		return
	var index := Geometry2D.triangulate_polygon(poly)
	var s := _on(mat)
	for face: int in [0, 1]:
		var base := s.v.size()
		var side := 1.0 if face == 1 else -1.0
		var normal := (xf.basis * Vector3(0, 0, side)).normalized()
		var tangent := (xf.basis * Vector3(side, 0, 0)).normalized()
		for p in poly:
			s.v.append(xf * Vector3(p.x, p.y, depth * face))
			s.n.append(normal)
			s.t.append_array([tangent.x, tangent.y, tangent.z, 1.0])
			s.uv.append(Vector2(p.x * side, -p.y))
		for k in range(0, index.size(), 3):
			var p0 := poly[index[k]]
			var ccw := (poly[index[k + 1]] - p0).cross(poly[index[k + 2]] - p0) > 0.0
			# Godot's front faces are clockwise.
			if ccw == (face == 1):
				s.i.append_array([base + index[k], base + index[k + 2], base + index[k + 1]])
			else:
				s.i.append_array([base + index[k], base + index[k + 1], base + index[k + 2]])

## Moves a flat section (x along `side`, y at right angles to it and the path) along a path in one plane.
func sweep(mat: Material, path: PackedVector3Array, section: PackedVector2Array, side: Vector3, closed := false) -> void:
	var rings: Array[PackedVector3Array] = []
	var count := path.size()
	for i in count:
		var before := path[posmod(i - 1, count)] if closed or i > 0 else path[i]
		var after := path[(i + 1) % count] if closed or i < count - 1 else path[i]
		var dir := (after - before).normalized()
		var up := side.cross(dir).normalized()
		var stretch := 1.0
		if before != path[i] and after != path[i]:
			stretch = 1.0 / maxf(0.35, sqrt((1.0 + (path[i] - before).normalized().dot((after - path[i]).normalized())) * 0.5))
		var ring := PackedVector3Array()
		for p in section:
			ring.append(path[i] + side * p.x + up * p.y * stretch)
		rings.append(ring)
	var u := 0.0
	for i in (count if closed else count - 1):
		var r0 := rings[i]
		var r1 := rings[(i + 1) % count]
		var mid := (path[i] + path[(i + 1) % count]) * 0.5
		var v := 0.0
		for k in section.size():
			var m := (k + 1) % section.size()
			var centre := (r0[k] + r0[m] + r1[k] + r1[m]) * 0.25
			quad_out(mat, r0[k], r1[k], r1[m], r0[m], centre - mid, Vector2(u, v))
			v += section[k].distance_to(section[m])
		u += path[i].distance_to(path[(i + 1) % count])

## A round pipe or cable along any path.
func tube(mat: Material, path: PackedVector3Array, radius: float, sides := 8, closed := false) -> void:
	var s := _on(mat)
	var count := path.size()
	var rows := count + 1 if closed else count
	var base := s.v.size()
	var normal := Vector3.ZERO
	var u := 0.0
	for r in rows:
		var i := r % count
		var before := path[posmod(i - 1, count)] if closed or i > 0 else path[i]
		var after := path[(i + 1) % count] if closed or i < count - 1 else path[i]
		var dir := (after - before).normalized()
		if r == 0:
			normal = dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		else:
			normal = (normal - dir * normal.dot(dir)).normalized()
			u += path[posmod(i - 1, count)].distance_to(path[i])
		var other := dir.cross(normal)
		var tangent := (xf.basis * dir).normalized()
		for k in sides + 1:
			var a := TAU * k / sides
			var n := normal * cos(a) + other * sin(a)
			s.v.append(xf * (path[i] + n * radius))
			s.n.append((xf.basis * n).normalized())
			s.t.append_array([tangent.x, tangent.y, tangent.z, 1.0])
			s.uv.append(Vector2(u, a * radius))
	for r in rows - 1:
		for k in sides:
			var a := base + r * (sides + 1) + k
			var b := a + sides + 1
			s.i.append_array([a, b, a + 1, a + 1, b, b + 1])

## Turns a profile (radius, height), bottom to top, round the y axis. Corners sharper than about 35 degrees stay crisp.
func lathe(mat: Material, profile: PackedVector2Array, segments := 24, arc := TAU) -> void:
	var s := _on(mat)
	var rows: Array = []   # [point, normal2d]
	var normals := PackedVector2Array()
	for i in profile.size() - 1:
		var d := (profile[i + 1] - profile[i]).normalized()
		normals.append(Vector2(d.y, -d.x))
	for i in profile.size():
		var prev := normals[maxi(i - 1, 0)]
		var next := normals[mini(i, normals.size() - 1)]
		if prev.dot(next) > 0.82:
			rows.append([profile[i], (prev + next).normalized()])
		else:
			rows.append([profile[i], prev])
			rows.append([profile[i], next])
	var base := s.v.size()
	var v := 0.0
	for r in rows.size():
		var p: Vector2 = rows[r][0]
		var n: Vector2 = rows[r][1]
		if r > 0:
			v += p.distance_to(rows[r - 1][0])
		for k in segments + 1:
			var a := arc * k / segments
			var dir := Vector3(sin(a), 0, cos(a))
			var tangent := (xf.basis * Vector3(cos(a), 0, -sin(a))).normalized()
			s.v.append(xf * Vector3(dir.x * p.x, p.y, dir.z * p.x))
			s.n.append((xf.basis * Vector3(dir.x * n.x, n.y, dir.z * n.x)).normalized())
			s.t.append_array([tangent.x, tangent.y, tangent.z, 1.0])
			s.uv.append(Vector2(a * maxf(p.x, 0.05), -v))
	for r in rows.size() - 1:
		if (rows[r][0] as Vector2).is_equal_approx(rows[r + 1][0]):
			continue
		for k in segments:
			var a := base + r * (segments + 1) + k
			var b := a + segments + 1
			s.i.append_array([a, b, a + 1, a + 1, b, b + 1])

## The same at a place, relative to the current transform.
func lathe_at(mat: Material, pos: Vector3, profile: PackedVector2Array, segments := 24, turn := Basis.IDENTITY) -> void:
	var keep := xf
	xf = xf * Transform3D(turn, pos)
	lathe(mat, profile, segments)
	xf = keep

func sphere(mat: Material, center: Vector3, radius: float, segments := 20, squash := 1.0) -> void:
	var keep := xf
	xf = xf * Transform3D(Basis.IDENTITY, center)
	var profile := PackedVector2Array()
	var rows := maxi(6, segments >> 1)
	for i in rows + 1:
		var a := PI * i / rows - PI / 2
		profile.append(Vector2(maxf(0.0, cos(a) * radius), sin(a) * radius * squash))
	lathe(mat, profile, segments)
	xf = keep

func cylinder(mat: Material, center: Vector3, radius: float, height: float, segments := 16, bevel := 0.0, turn := Basis.IDENTITY) -> void:
	var keep := xf
	xf = xf * Transform3D(turn, center)
	var h := height * 0.5
	if bevel > 0.0:
		lathe(mat, PackedVector2Array([Vector2(0, -h), Vector2(radius - bevel, -h), Vector2(radius, -h + bevel), Vector2(radius, h - bevel), Vector2(radius - bevel, h), Vector2(0, h)]), segments)
	else:
		lathe(mat, PackedVector2Array([Vector2(0, -h), Vector2(radius, -h), Vector2(radius, h), Vector2(0, h)]), segments)
	xf = keep

## A hoop round `axis`.
func ring(mat: Material, center: Vector3, radius: float, thickness: float, axis := Vector3.UP, segments := 48, sides := 8) -> void:
	var a := axis.normalized()
	var p := a.cross(Vector3.RIGHT if absf(a.x) < 0.9 else Vector3.UP).normalized()
	var q := a.cross(p)
	var path := PackedVector3Array()
	for i in segments:
		var w := TAU * i / segments
		path.append(center + (p * cos(w) + q * sin(w)) * radius)
	tube(mat, path, thickness, sides, true)

func to_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for mat: Material in _surfaces:
		var s: Surface = _surfaces[mat]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s.v
		arrays[Mesh.ARRAY_NORMAL] = s.n
		arrays[Mesh.ARRAY_TANGENT] = s.t
		arrays[Mesh.ARRAY_TEX_UV] = s.uv
		arrays[Mesh.ARRAY_INDEX] = s.i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh

func commit(parent: Node, title: String, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = title
	mi.mesh = to_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _on(mat: Material) -> Surface:
	if not _surfaces.has(mat):
		_surfaces[mat] = Surface.new()
	return _surfaces[mat]
