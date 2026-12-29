class_name MeshKit
extends RefCounted
## Collects generated geometry, one surface for each material, and bakes it into one ArrayMesh.
## Faces are given counter-clockwise as seen from the front. Everything goes through `xf` first.

class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var i := PackedInt32Array()

var xf := Transform3D.IDENTITY
var _parts := {}   ## Material -> Part
var _stack: Array[Transform3D] = []

func push(t: Transform3D) -> void:
	_stack.append(xf)
	xf = xf * t

func pop() -> void:
	xf = _stack.pop_back()

func part(mat: Material) -> Part:
	if not _parts.has(mat):
		_parts[mat] = Part.new()
	return _parts[mat]

func bake() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for mat: Material in _parts:
		var p: Part = _parts[mat]
		if p.i.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p.v
		a[Mesh.ARRAY_NORMAL] = p.n
		a[Mesh.ARRAY_TEX_UV] = p.uv
		a[Mesh.ARRAY_INDEX] = p.i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh

func instance(node_name := "Mesh") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = bake()
	return mi

func _vert(p: Part, pos: Vector3, normal: Vector3, uv := Vector2.ZERO) -> int:
	p.v.append(xf * pos)
	p.n.append((xf.basis * normal).normalized())
	p.uv.append(uv)
	return p.v.size() - 1

func tri(mat: Material, a: Vector3, b: Vector3, c: Vector3) -> void:
	var p := part(mat)
	var n := (b - a).cross(c - a).normalized()
	var i := _vert(p, a, n)
	_vert(p, b, n)
	_vert(p, c, n)
	p.i.append_array([i, i + 2, i + 1])

func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var p := part(mat)
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		n = (c - a).cross(d - a)
	n = n.normalized()
	var i := _vert(p, a, n, Vector2(0, 1))
	_vert(p, b, n, Vector2(1, 1))
	_vert(p, c, n, Vector2(1, 0))
	_vert(p, d, n, Vector2(0, 0))
	p.i.append_array([i, i + 2, i + 1, i, i + 3, i + 2])

## A box with chamfered edges. bevel 0 gives a plain box.
func box(mat: Material, centre: Vector3, size: Vector3, bevel := 0.015) -> void:
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.9)
	push(Transform3D(Basis.IDENTITY, centre))
	for axis in 3:
		var u := Vector3.ZERO
		var v := Vector3.ZERO
		var w := Vector3.ZERO
		w[axis] = 1.0
		u[(axis + 1) % 3] = 1.0
		v[(axis + 2) % 3] = 1.0
		var hu: float = h[(axis + 1) % 3] - b
		var hv: float = h[(axis + 2) % 3] - b
		var hw: float = h[axis]
		for s: float in [1.0, -1.0]:
			var c := w * hw * s
			var uu := u * hu * s
			var vv := v * hv
			quad(mat, c - uu - vv, c + uu - vv, c + uu + vv, c - uu + vv)
		if b <= 0.0:
			continue
		# Chamfers along this axis: the four edges that run parallel to w.
		var l := w * (hw - b)
		for su: float in [1.0, -1.0]:
			for sv: float in [1.0, -1.0]:
				var e1: Vector3 = u * (hu + b) * su + v * hv * sv
				var e2: Vector3 = u * hu * su + v * (hv + b) * sv
				if su * sv > 0.0:
					quad(mat, e1 - l, e2 - l, e2 + l, e1 + l)
				else:
					quad(mat, e2 - l, e1 - l, e1 + l, e2 + l)
	if b > 0.0:
		for sx: float in [1.0, -1.0]:
			for sy: float in [1.0, -1.0]:
				for sz: float in [1.0, -1.0]:
					var a := Vector3(h.x * sx, (h.y - b) * sy, (h.z - b) * sz)
					var c := Vector3((h.x - b) * sx, h.y * sy, (h.z - b) * sz)
					var d := Vector3((h.x - b) * sx, (h.y - b) * sy, h.z * sz)
					if sx * sy * sz > 0.0:
						tri(mat, a, c, d)
					else:
						tri(mat, a, d, c)
	pop()

## A box given by two corners.
func block(mat: Material, a: Vector3, b: Vector3, bevel := 0.015) -> void:
	box(mat, (a + b) * 0.5, (b - a).abs(), bevel)

## A smooth patch over rows of points; each row has the same count. Front is where rows x columns points to.
func grid(mat: Material, rows: Array[PackedVector3Array], flip := false, uv_scale := Vector2.ONE) -> void:
	var p := part(mat)
	var nr := rows.size()
	var nc := rows[0].size()
	var base := p.v.size()
	var s := -1.0 if flip else 1.0
	for r in nr:
		for c in nc:
			var dc := rows[r][mini(c + 1, nc - 1)] - rows[r][maxi(c - 1, 0)]
			var dr := rows[mini(r + 1, nr - 1)][c] - rows[maxi(r - 1, 0)][c]
			if dc.length_squared() < 1e-10:
				var r2 := r + 1 if r + 1 < nr else r - 1
				dc = rows[r2][mini(c + 1, nc - 1)] - rows[r2][maxi(c - 1, 0)]
			if dr.length_squared() < 1e-10:
				dr = Vector3.UP
			_vert(p, rows[r][c], dc.cross(dr) * s, Vector2(float(c) / maxi(nc - 1, 1), float(r) / maxi(nr - 1, 1)) * uv_scale)
	for r in nr - 1:
		for c in nc - 1:
			var a := base + r * nc + c
			var b := a + 1
			var d := a + nc
			var e := d + 1
			if flip:
				p.i.append_array([a, b, e, a, e, d])
			else:
				p.i.append_array([a, e, b, a, d, e])

## Turns a profile (x = radius, y = height, from the bottom up) around Y. Sharp corners where the profile bends hard.
func lathe(mat: Material, profile: PackedVector2Array, segments := 12, from := 0.0, to := TAU) -> void:
	var p := part(mat)
	for k in profile.size() - 1:
		var a := profile[k]
		var b := profile[k + 1]
		var d := b - a
		if d.length_squared() < 1e-10:
			continue
		var n2 := Vector2(d.y, -d.x).normalized()
		var na := n2
		var nb := n2
		if k > 0:
			var q := (a - profile[k - 1]).normalized()
			if q.dot(d.normalized()) > 0.75:
				na = (Vector2(q.y, -q.x) + n2).normalized()
		if k + 2 < profile.size():
			var q := (profile[k + 2] - b).normalized()
			if q.dot(d.normalized()) > 0.75:
				nb = (Vector2(q.y, -q.x) + n2).normalized()
		var base := p.v.size()
		for s in segments + 1:
			var t := lerpf(from, to, float(s) / segments)
			var dir := Vector3(sin(t), 0, cos(t))
			var u := float(s) / segments
			_vert(p, dir * a.x + Vector3(0, a.y, 0), dir * na.x + Vector3(0, na.y, 0), Vector2(u, 1.0 - float(k) / (profile.size() - 1)))
			_vert(p, dir * b.x + Vector3(0, b.y, 0), dir * nb.x + Vector3(0, nb.y, 0), Vector2(u, 1.0 - float(k + 1) / (profile.size() - 1)))
		for s in segments:
			var i := base + s * 2
			p.i.append_array([i, i + 3, i + 2, i, i + 1, i + 3])

func lathe_at(mat: Material, at: Vector3, profile: PackedVector2Array, segments := 12) -> void:
	push(Transform3D(Basis.IDENTITY, at))
	lathe(mat, profile, segments)
	pop()

func cylinder(mat: Material, base: Vector3, radius: float, height: float, segments := 12, bevel := 0.0) -> void:
	push(Transform3D(Basis.IDENTITY, base))
	var b := minf(bevel, minf(radius, height) * 0.45)
	lathe(mat, PackedVector2Array([Vector2(0, 0), Vector2(radius - b, 0), Vector2(radius, b), Vector2(radius, height - b), Vector2(radius - b, height), Vector2(0, height)]), segments)
	pop()

func sphere(mat: Material, centre: Vector3, radius: float, segments := 12) -> void:
	var prof := PackedVector2Array()
	var rings := maxi(int(segments / 2.0), 4)
	for i in rings + 1:
		var a := -PI * 0.5 + PI * i / rings
		prof.append(Vector2(cos(a) * radius, sin(a) * radius))
	push(Transform3D(Basis.IDENTITY, centre))
	lathe(mat, prof, segments)
	pop()

func torus(mat: Material, radius: float, thickness: float, segments := 32, sides := 8, from := 0.0, to := TAU) -> void:
	var rows: Array[PackedVector3Array] = []
	for r in segments + 1:
		var t := lerpf(from, to, float(r) / segments)
		var dir := Vector3(cos(t), 0, sin(t))
		var row := PackedVector3Array()
		for s in sides + 1:
			var a := TAU * s / sides
			row.append(dir * (radius + cos(a) * thickness) + Vector3(0, sin(a) * thickness, 0))
		rows.append(row)
	_closed_tube(mat, rows, sides)

func _closed_tube(mat: Material, rows: Array[PackedVector3Array], sides: int) -> void:
	# Normals from the ring centre: right for round sections, with no seam.
	var p := part(mat)
	var base := p.v.size()
	for r in rows.size():
		var c := Vector3.ZERO
		for s in sides:
			c += rows[r][s]
		c /= sides
		for s in sides + 1:
			_vert(p, rows[r][s], rows[r][s] - c, Vector2(float(s) / sides, r))
	for r in rows.size() - 1:
		for s in sides:
			var a := base + r * (sides + 1) + s
			var d := a + sides + 1
			var va := p.v[a]
			var n := (p.v[a + 1] - va).cross(p.v[d + 1] - va)
			if n.dot(p.n[a]) > 0.0:
				p.i.append_array([a, d + 1, a + 1, a, d, d + 1])
			else:
				p.i.append_array([a, a + 1, d + 1, a, d + 1, d])

## A round pipe along a path. Corners are rounded with `bend`.
func tube(mat: Material, path: PackedVector3Array, radius: float, sides := 8, bend := 0.0, caps := true) -> void:
	var pts := _rounded(path, bend) if bend > 0.0 else path
	var rows: Array[PackedVector3Array] = []
	var up := Vector3.UP
	for i in pts.size():
		var d := Vector3.ZERO
		if i > 0:
			d += (pts[i] - pts[i - 1]).normalized()
		if i + 1 < pts.size():
			d += (pts[i + 1] - pts[i]).normalized()
		d = d.normalized()
		if absf(up.dot(d)) > 0.95:
			up = Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.BACK
		var side := up.cross(d).normalized()
		up = d.cross(side).normalized()
		var row := PackedVector3Array()
		for s in sides + 1:
			var a := TAU * s / sides
			row.append(pts[i] + (side * cos(a) + up * sin(a)) * radius)
		rows.append(row)
	_closed_tube(mat, rows, sides)
	if caps:
		for e: int in [0, pts.size() - 1]:
			var out := (pts[0] - pts[1]) if e == 0 else (pts[e] - pts[e - 1])
			for s in sides:
				var a := rows[e][s]
				var b := rows[e][s + 1]
				if (b - a).cross(pts[e] - a).dot(out) > 0.0:
					tri(mat, a, b, pts[e])
				else:
					tri(mat, b, a, pts[e])

func _rounded(path: PackedVector3Array, bend: float) -> PackedVector3Array:
	var out := PackedVector3Array([path[0]])
	for i in range(1, path.size() - 1):
		var a := path[i] - path[i - 1]
		var b := path[i + 1] - path[i]
		var r := minf(bend, minf(a.length(), b.length()) * 0.48)
		var p0 := path[i] - a.normalized() * r
		var p1 := path[i] + b.normalized() * r
		for k in 5:
			var t := k / 4.0
			out.append(p0.lerp(path[i], t).lerp(path[i].lerp(p1, t), t))
	out.append(path[path.size() - 1])
	return out

## Pushes a closed profile (x = out of the wall, y = across the path) along a flat path in the XY plane; +Z is out of the wall.
## For mouldings round arches, cornices and string courses. The path runs with its inner side on the right hand.
func moulding(mat: Material, path: PackedVector2Array, profile: PackedVector2Array, z := 0.0) -> void:
	var rows: Array[PackedVector3Array] = []
	for i in path.size():
		var d0 := (path[i] - path[maxi(i - 1, 0)]).normalized() if i > 0 else (path[1] - path[0]).normalized()
		var d1 := (path[mini(i + 1, path.size() - 1)] - path[i]).normalized() if i + 1 < path.size() else d0
		var m := d0 + d1
		if m.length() < 0.05:
			m = d1
		m = m.normalized()
		var n := Vector2(-m.y, m.x)
		var stretch := 1.0 / maxf(absf(m.dot(d1)), 0.35)
		var row := PackedVector3Array()
		for q in profile:
			var at := path[i] + n * q.y * stretch
			row.append(Vector3(at.x, at.y, z + q.x))
		rows.append(row)
	# Flat facets along the profile, smooth along the path.
	for k in profile.size():
		var k2 := (k + 1) % profile.size()
		var strip: Array[PackedVector3Array] = []
		for r in rows:
			strip.append(PackedVector3Array([r[k], r[k2]]))
		grid(mat, strip, true)
	for e: int in [0, rows.size() - 1]:
		var tris := Geometry2D.triangulate_polygon(profile)
		for t in range(0, tris.size(), 3):
			var a := rows[e][tris[t]]
			var b := rows[e][tris[t + 1]]
			var c := rows[e][tris[t + 2]]
			var out := path[1] - path[0] if e == 0 else path[e] - path[e - 1]
			var o3 := Vector3(out.x, out.y, 0) * (-1.0 if e == 0 else 1.0)
			if (b - a).cross(c - a).dot(o3) > 0.0:
				tri(mat, a, b, c)
			else:
				tri(mat, a, c, b)

## A flat stripe on the floor along a path, mitred at the corners.
func ribbon(mat: Material, path: PackedVector3Array, width: float) -> void:
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in path.size():
		var d0 := (path[i] - path[maxi(i - 1, 0)]).normalized() if i > 0 else (path[1] - path[0]).normalized()
		var d1 := (path[mini(i + 1, path.size() - 1)] - path[i]).normalized() if i + 1 < path.size() else d0
		var m := (d0 + d1).normalized() if (d0 + d1).length() > 0.05 else d1
		var side := m.cross(Vector3.UP).normalized() * width * 0.5 / maxf(m.dot(d1), 0.4)
		left.append(path[i] - side)
		right.append(path[i] + side)
	for i in path.size() - 1:
		quad(mat, right[i], right[i + 1], left[i + 1], left[i])

## A rib of a vault: a chamfered section below a path in space.
func rib(mat: Material, path: PackedVector3Array, width: float, depth: float) -> void:
	var section: Array[Vector2] = [Vector2(-0.5, 0.15), Vector2(-0.5, -0.45), Vector2(-0.22, -1.0), Vector2(0.22, -1.0), Vector2(0.5, -0.45), Vector2(0.5, 0.15)]
	var rows: Array[PackedVector3Array] = []
	for i in path.size():
		var d := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := d.cross(Vector3.UP).normalized()
		var up := side.cross(d).normalized()
		var row := PackedVector3Array()
		for q in section:
			row.append(path[i] + side * q.x * width + up * q.y * depth)
		rows.append(row)
	for k in section.size() - 1:
		var strip: Array[PackedVector3Array] = []
		for r in rows:
			strip.append(PackedVector3Array([r[k], r[k + 1]]))
		grid(mat, strip, true)

## A flat shape in XY, given a thickness: front at z1, back at z0. Its rim gets smooth normals where it curves.
func prism(mat: Material, outline: PackedVector2Array, z0: float, z1: float, bevel := 0.0, rim: Material = null, back := true) -> void:
	var poly := outline
	if Geometry2D.is_polygon_clockwise(poly):
		poly = poly.duplicate()
		poly.reverse()
	var face := poly
	if bevel > 0.0:
		var inner := Geometry2D.offset_polygon(poly, -bevel, Geometry2D.JOIN_MITER)
		if inner.size() == 1 and inner[0].size() == poly.size():
			face = _align(inner[0], poly)
		else:
			bevel = 0.0
	var tris := Geometry2D.triangulate_polygon(face)
	for t in range(0, tris.size(), 3):
		var a := face[tris[t]]
		var b := face[tris[t + 1]]
		var c := face[tris[t + 2]]
		if (b - a).cross(c - a) < 0.0:
			var s := b
			b = c
			c = s
		tri(mat, Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(c.x, c.y, z1))
		if back:
			tri(mat, Vector3(a.x, a.y, z0), Vector3(c.x, c.y, z0), Vector3(b.x, b.y, z0))
	var rim_mat := rim if rim else mat
	var p := part(rim_mat)
	var count := poly.size()
	for k in count:
		var a := poly[k]
		var b := poly[(k + 1) % count]
		var d := (b - a).normalized()
		var n := Vector2(d.y, -d.x)
		var pa := (a - poly[(k - 1 + count) % count]).normalized()
		var nb := (poly[(k + 2) % count] - b).normalized()
		var n0 := (n + Vector2(pa.y, -pa.x)).normalized() if pa.dot(d) > 0.8 else n
		var n1 := (n + Vector2(nb.y, -nb.x)).normalized() if nb.dot(d) > 0.8 else n
		var zb := z1 - bevel
		var i := _vert(p, Vector3(a.x, a.y, z0), Vector3(n0.x, n0.y, 0))
		_vert(p, Vector3(b.x, b.y, z0), Vector3(n1.x, n1.y, 0))
		_vert(p, Vector3(b.x, b.y, zb), Vector3(n1.x, n1.y, 0))
		_vert(p, Vector3(a.x, a.y, zb), Vector3(n0.x, n0.y, 0))
		p.i.append_array([i, i + 2, i + 1, i, i + 3, i + 2])
		if bevel > 0.0:
			var fa := face[k]
			var fb := face[(k + 1) % count]
			quad(rim_mat, Vector3(a.x, a.y, zb), Vector3(b.x, b.y, zb), Vector3(fb.x, fb.y, z1), Vector3(fa.x, fa.y, z1))

## offset_polygon may start at another vertex; rotate it back so that both rims pair up.
static func _align(inner: PackedVector2Array, outer: PackedVector2Array) -> PackedVector2Array:
	var best := 0
	var best_d := INF
	for s in inner.size():
		var d := 0.0
		for k in inner.size():
			d += inner[(k + s) % inner.size()].distance_squared_to(outer[k])
		if d < best_d:
			best_d = d
			best = s
	var out := PackedVector2Array()
	for k in inner.size():
		out.append(inner[(k + best) % inner.size()])
	return out

## Height of a two-centred pointed arch over its springing line at distance x from the middle.
static func arch_height(x: float, half: float, rise: float) -> float:
	var c := (rise * rise - half * half) / (2.0 * half)
	var r := half + c
	var q := absf(x) + c
	return sqrt(maxf(r * r - q * q, 0.0))

## Points of a pointed arch from the left springing to the right one.
static func arch(half: float, spring: float, rise: float, steps := 10, centre := 0.0) -> PackedVector2Array:
	var c := (rise * rise - half * half) / (2.0 * half)
	var r := half + c
	var top := atan2(rise, c)
	var out := PackedVector2Array()
	for i in steps + 1:
		var a := top * i / steps
		out.append(Vector2(centre - (cos(a) * r - c), spring + sin(a) * r))
	for i in range(steps - 1, -1, -1):
		var a := top * i / steps
		out.append(Vector2(centre + (cos(a) * r - c), spring + sin(a) * r))
	return out

## The outline of an opening: up one jamb, over the arch, down the other.
static func opening(half: float, spring: float, rise: float, base := 0.0, centre := 0.0, steps := 10) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(centre - half, base)])
	out.append_array(arch(half, spring, rise, steps, centre))
	out.append(Vector2(centre + half, base))
	return out
