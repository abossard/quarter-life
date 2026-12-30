class_name RoomShell
extends Node3D
## Walls, floor, ceiling, windows, doorway and door of one room, after RoomTheme.shell(). Closed boxes all round, so no light leaks.

const DOOR := Vector2(2.4, 3.0)
const WINDOW_WIDTH := 1.15

var height := 5.0            ## highest point of the ceiling
var wall_height := 5.0       ## where the ceiling meets the side walls
var bay_edges: Array[float] = []   ## z of the pilasters, front to back
var bay_length := 3.0
var windows: Array[Dictionary] = []   ## {pos: middle of the pane, side: -1|1, size: Vector2, moon: bool}
var ceiling := Node3D.new()
var door: RoomDoor

var _spec := {}
var _x := 6.2       ## inner half width
var _back := -19.7  ## inner face of the back wall
var _wall: Material
var _trim: Material

func build(spec: Dictionary, layout: RoomLayout) -> void:
	name = "Shell"
	_spec = spec
	_x = layout.inner_x
	_back = RoomLayout.WALL - layout.size.z
	height = spec["height"]
	_wall = spec["wall"]
	_trim = spec["trim"]
	var kind: String = spec["ceiling_kind"]
	wall_height = {"barrel": height * 0.56, "rib": height * 0.52, "beams": height - 1.25, "glass": height - 1.35, "dome": minf(3.5, height * 0.62), "flat": height}.get(kind, height)
	var inside := -_back - RoomLayout.WALL
	var bays := maxi(3, roundi(inside / 3.1))
	bay_length = inside / bays
	for i in bays + 1:
		bay_edges.append(-RoomLayout.WALL - i * bay_length)
	_place_windows(int(spec.get("windows", 0)), kind)
	var b := MeshBatch.new()
	_floor(b, layout)
	await Breath.take()
	_side_wall(b, -1)
	_side_wall(b, 1)
	_end_walls(b, layout)
	await Breath.take()
	_mouldings(b)
	await Breath.take()
	b.commit(self, "Walls")
	await Breath.take()
	door = RoomDoor.new(spec.get("door", ""))
	add_child(door)
	await Breath.take()
	_window_glass()
	await Breath.take()
	add_child(ceiling)
	ceiling.name = "Ceiling"
	var c := MeshBatch.new()
	match kind:
		"barrel": _barrel(c)
		"rib": _rib(c)
		"beams": _beams(c)
		"glass": _glass_roof(c)
		"dome": _dome(c)
		_: _flat(c)
	c.commit(ceiling, "Vault")
	await Breath.take()
	var lid := MeshBatch.new()
	lid.box(_wall, Vector3(0, height + 0.12, _back * 0.5), Vector3(layout.size.x, 0.14, layout.size.z))
	lid.commit(ceiling, "Lid")
	_colliders(layout)

## Which wall the moon is on: only that side has shafts.
func moon_side() -> int:
	return -1

# --- walls -------------------------------------------------------------------

func _place_windows(per_side: int, kind: String) -> void:
	if per_side <= 0:
		return
	var top := wall_height - 0.3
	if kind == "rib":
		top = height - 0.55
	elif kind == "flat":
		top = height - 0.6
	var sill: float = _spec.get("sill", 1.75)
	var size := Vector2(WINDOW_WIDTH, clampf(top - sill, 1.1, 3.0))
	var bays := bay_edges.size() - 1
	for i in per_side:
		var bay := clampi(int((i + 0.5) * bays / per_side), 0, bays - 1)
		var z := (bay_edges[bay] + bay_edges[bay + 1]) * 0.5
		for side: int in [-1, 1]:
			windows.append({"pos": Vector3(side * (_x + 0.2), sill + size.y * 0.5, z), "side": side, "size": size, "moon": side == moon_side()})

func _floor(b: MeshBatch, layout: RoomLayout) -> void:
	b.box(_spec["floor"], Vector3(0, -0.1, -layout.size.z * 0.5), Vector3(layout.size.x, 0.2, layout.size.z))

func _wall_top() -> float:
	return height + 0.06

## One long wall as an outline in (z, y), cut into pieces so that every piece is a simple polygon.
func _side_wall(b: MeshBatch, side: int) -> void:
	var top := _wall_top()
	var from := _back - RoomLayout.WALL
	var cuts: Array = windows.filter(func(w: Dictionary) -> bool: return w["side"] == side)
	cuts.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return a["pos"].z < c["pos"].z)
	# Extruding goes along local z, so turn it to the side.
	b.xf = Transform3D(Basis(Vector3.FORWARD * -1.0, Vector3.UP, Vector3.LEFT), Vector3(-_x if side < 0 else _x + RoomLayout.WALL, 0, 0))
	var z := from
	for w: Dictionary in cuts:
		var hw: float = w["size"].x * 0.5
		var c: float = w["pos"].z
		var y0: float = w["pos"].y - w["size"].y * 0.5
		var y1: float = w["pos"].y + w["size"].y * 0.5
		_slab(b, z, c - hw, 0, top)
		_slab(b, c - hw, c + hw, 0, y0)
		var outline := PackedVector2Array([Vector2(c - hw, top)])
		for p in _pointed_arch(hw, y1):
			outline.append(Vector2(c + p.x, p.y))
		outline.append(Vector2(c + hw, top))
		b.extrude(_wall, outline, RoomLayout.WALL)
		z = c + hw
	_slab(b, z, 0.0, 0, top)
	b.home()

func _slab(b: MeshBatch, u0: float, u1: float, y0: float, y1: float) -> void:
	b.extrude(_wall, PackedVector2Array([Vector2(u0, y0), Vector2(u1, y0), Vector2(u1, y1), Vector2(u0, y1)]), RoomLayout.WALL)

## Left springing to right springing over the point; `top` is the height of the point.
static func _pointed_arch(half: float, top: float, steps := 8) -> PackedVector2Array:
	var out := PackedVector2Array()
	# Two arcs with their centres on the far springing points: height = half * sqrt(3).
	var spring := top - half * 1.732
	for i in steps + 1:
		var a := PI - (PI / 3.0) * i / steps
		out.append(Vector2(half + cos(a) * half * 2.0, spring + sin(a) * half * 2.0))
	for i in range(1, steps + 1):
		var a := PI * 2.0 / 3.0 - (PI / 3.0) * i / steps - PI / 3.0
		out.append(Vector2(-half + cos(a) * half * 2.0, spring + sin(a) * half * 2.0))
	return out

func _end_walls(b: MeshBatch, layout: RoomLayout) -> void:
	var top := _wall_top()
	var w := layout.size.x
	b.box(_wall, Vector3(0, top * 0.5, _back - RoomLayout.WALL * 0.5), Vector3(w, top, RoomLayout.WALL))
	var side := (w - DOOR.x) * 0.5
	for s: float in [-1.0, 1.0]:
		b.box(_wall, Vector3(s * (DOOR.x + side) * 0.5, top * 0.5, -RoomLayout.WALL * 0.5), Vector3(side, top, RoomLayout.WALL))
	b.box(_wall, Vector3(0, (DOOR.y + top) * 0.5, -RoomLayout.WALL * 0.5), Vector3(DOOR.x, top - DOOR.y, RoomLayout.WALL))
	# Architrave.
	var z := -RoomLayout.WALL - 0.03
	for s: float in [-1.0, 1.0]:
		b.box(_trim, Vector3(s * (DOOR.x * 0.5 + 0.13), DOOR.y * 0.5, z), Vector3(0.26, DOOR.y, 0.14), 0.02)
		b.box(_trim, Vector3(s * (DOOR.x * 0.5 + 0.13), 0.18, z), Vector3(0.34, 0.36, 0.2), 0.02)
	b.box(_trim, Vector3(0, DOOR.y + 0.15, z), Vector3(DOOR.x + 0.7, 0.3, 0.18), 0.02)

## Plinth, cornice and pilasters.
func _mouldings(b: MeshBatch) -> void:
	var depth := -_back - RoomLayout.WALL
	var mid := (-RoomLayout.WALL + _back) * 0.5
	var pil := RoomLayout.PILASTER
	for s: float in [-1.0, 1.0]:
		b.box(_trim, Vector3(s * (_x - 0.03), 0.16, mid), Vector3(0.1, 0.32, depth), 0.02)
		b.box(_trim, Vector3(s * (_x - 0.05), wall_height - 0.09, mid), Vector3(0.16, 0.18, depth), 0.02)
		b.box(_trim, Vector3(s * (_x - 0.02), wall_height - 0.24, mid), Vector3(0.08, 0.07, depth), 0.01)
		for i in bay_edges.size():
			var z := bay_edges[i]
			var edge := i == 0 or i == bay_edges.size() - 1
			var width := 0.3 if edge else 0.46
			z += (-0.15 if i == 0 else 0.15) if edge else 0.0
			var h := wall_height - 0.2
			b.box(_trim, Vector3(s * (_x - pil * 0.4), h * 0.5, z), Vector3(pil * 0.8, h, width), 0.015)
			b.box(_trim, Vector3(s * (_x - pil * 0.5), 0.24, z), Vector3(pil, 0.48, width + 0.1), 0.02)
			b.box(_trim, Vector3(s * (_x - pil * 0.55), wall_height - 0.13, z), Vector3(pil * 1.1, 0.26, width + 0.12), 0.03)
			b.box(_trim, Vector3(s * (_x - pil * 0.45), wall_height - 0.36, z), Vector3(pil * 0.9, 0.08, width + 0.06), 0.02)
	# The plinth stops at the door.
	b.box(_trim, Vector3(0, 0.16, _back + 0.03), Vector3(_x * 2.0, 0.32, 0.1), 0.02)
	for s: float in [-1.0, 1.0]:
		var from := DOOR.x * 0.5 + 0.26
		b.box(_trim, Vector3(s * (from + _x) * 0.5, 0.16, -RoomLayout.WALL - 0.03), Vector3(_x - from, 0.32, 0.1), 0.02)

func _window_glass() -> void:
	if windows.is_empty():
		return
	var glass_l := RoomKit.shader("night_glass", {"size": windows[0]["size"], "energy": _spec.get("window_energy", 1.0), "tint": _spec.get("window_tint", Color("#FF8A1E"))})
	var stone := MeshBatch.new()
	for w: Dictionary in windows:
		var size: Vector2 = w["size"]
		var pos: Vector3 = w["pos"]
		var side: int = w["side"]
		var pane := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = size
		pane.mesh = q
		pane.material_override = glass_l
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pane)
		pane.position = pos
		pane.rotation.y = -PI / 2 * side
		stone.box(_wall, pos + Vector3(0.07 * side, 0, 0), Vector3(0.06, size.y + 0.1, size.x + 0.1))
		# Mullion, transom, sill and a moulding round the opening.
		var face := _x * side
		stone.box(_trim, pos + Vector3(-0.05 * side, 0, 0), Vector3(0.09, size.y, 0.07), 0.02)
		stone.box(_trim, pos + Vector3(-0.05 * side, size.y * 0.02, 0), Vector3(0.08, 0.07, size.x), 0.02)
		stone.box(_trim, Vector3(face, pos.y - size.y * 0.5 - 0.03, pos.z), Vector3(0.36, 0.1, size.x + 0.24), 0.02)
		var arch := PackedVector3Array([Vector3(face, pos.y - size.y * 0.5, pos.z - size.x * 0.5 - 0.05)])
		for p in _pointed_arch(size.x * 0.5 + 0.05, pos.y + size.y * 0.5 + 0.06):
			arch.append(Vector3(face, p.y, pos.z + p.x))
		arch.append(Vector3(face, pos.y - size.y * 0.5, pos.z + size.x * 0.5 + 0.05))
		stone.sweep(_trim, arch, PackedVector2Array([Vector2(-0.05, -0.05), Vector2(0.05, -0.05), Vector2(0.07, 0.0), Vector2(0.05, 0.05), Vector2(-0.05, 0.05)]), Vector3(-side, 0, 0))
		if w["moon"]:
			_shaft(pos, size, side)
	stone.commit(self, "Tracery")

## A slanted prism of light from the pane to the floor.
func _shaft(pos: Vector3, size: Vector2, side: int) -> void:
	var mat := RoomKit.shader("shaft", {"color": Palette.MOON, "strength": _spec.get("shaft", 0.16)})
	mat.render_priority = -9     # light in the air has no place in the order from far to near: signs and lamps in it stay crisp (see Haze)
	var drop := pos.y + size.y * 0.5
	var reach := Vector3(-side * minf(drop * 1.15, _x * 1.7), -drop, -0.7)
	var b := SurfaceTool.new()
	b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := size.x * 0.46
	var origin := Vector3(pos.x - side * 0.02, 0, pos.z)
	# Slices one behind the other look like a volume from every angle a person can stand at.
	for k in 5:
		var y := pos.y + size.y * (0.36 - 0.18 * k)
		var end := y / drop
		_shaft_sheet(b, origin + Vector3(0, y, -hw), origin + Vector3(0, y, hw), reach * end)
	for k in 4:
		var z := lerpf(-hw, hw, (k + 0.5) / 4.0)
		var top := pos.y + size.y * 0.42
		var low := pos.y - size.y * 0.5
		_shaft_sheet(b, origin + Vector3(0, low, z), origin + Vector3(0, top, z), reach * (low / drop), reach * (top / drop))
	var mi := MeshInstance3D.new()
	mi.name = "Shaft"
	mi.mesh = b.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)

func _shaft_sheet(st: SurfaceTool, a: Vector3, b: Vector3, reach_a: Vector3, reach_b := Vector3.INF) -> void:
	var rb := reach_a if reach_b == Vector3.INF else reach_b
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var p := [a, b, b + rb, a + reach_a]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[i])
		st.set_normal(Vector3.UP)
		st.add_vertex(p[i])

## Ribs of the vault may differ from the other trim: the optional key "rib".
func _rib_mat() -> Material:
	return _spec.get("rib", _trim)

# --- ceilings ----------------------------------------------------------------

## A smooth surface over the plan: height(x, z), seen from below.
## crowd: closer steps at both ends of z too.
func _surface(b: MeshBatch, mat: Material, x_steps: int, z_from: float, z_to: float, z_steps: int, shape: Callable, crowd := false) -> void:
	var rows: Array[PackedVector3Array] = []
	for j in z_steps + 1:
		var row := PackedVector3Array()
		var t := float(j) / z_steps
		var z := lerpf(z_from, z_to, 0.5 - 0.5 * cos(PI * t) if crowd else t)
		for i in x_steps + 1:
			# Closer steps near the walls, where the curve is steep.
			var x := -cos(PI * i / x_steps) * _x
			row.append(Vector3(x, shape.call(x, z), z))
		rows.append(row)
	var normal := func(i: int, j: int) -> Vector3:
		var dx := rows[j][mini(i + 1, x_steps)] - rows[j][maxi(i - 1, 0)]
		var dz := rows[mini(j + 1, z_steps)][i] - rows[maxi(j - 1, 0)][i]
		var n := dx.cross(dz).normalized()
		return n if n.y < 0.0 else -n
	for j in z_steps:
		for i in x_steps:
			b.quad(mat, rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i], Vector2(rows[j][i].x, rows[j][i].z),
				[normal.call(i, j), normal.call(i + 1, j), normal.call(i + 1, j + 1), normal.call(i, j + 1)])

func _rect(w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-w * 0.5, -h * 0.5), Vector2(w * 0.5, -h * 0.5), Vector2(w * 0.5, h * 0.5), Vector2(-w * 0.5, h * 0.5)])

## A moulded rib that follows shape(x) at one z.
func _cross_rib(b: MeshBatch, mat: Material, z: float, shape: Callable, width: float, drop: float) -> void:
	var path := PackedVector3Array()
	for i in 25:
		var x := -cos(PI * i / 24.0) * _x
		path.append(Vector3(x, shape.call(x, z) - drop * 0.3, z))
	b.sweep(mat, path, _rect(width, drop), Vector3.BACK)
	b.sweep(mat, path, _rect(width * 0.45, drop * 1.7), Vector3.BACK)

func _barrel(b: MeshBatch) -> void:
	var rise := height - wall_height
	var shape := func(x: float, _z: float) -> float: return wall_height + rise * sqrt(maxf(0.0, 1.0 - pow(absf(x) / _x, 2.0)))
	_surface(b, _spec["ceiling"], 24, _back, -RoomLayout.WALL, maxi(4, bay_edges.size()), shape)
	for i in bay_edges.size():
		_cross_rib(b, _rib_mat(), bay_edges[i], shape, 0.4, 0.2)

func _rib(b: MeshBatch) -> void:
	var rise := height - wall_height
	# A slightly pointed arch, the same one in both directions, so that the groins run straight in plan.
	var arch := func(t: float) -> float: return wall_height + rise * pow(maxf(0.0, 1.0 - pow(absf(t), 2.2)), 0.62)
	for i in bay_edges.size() - 1:
		var zc := (bay_edges[i] + bay_edges[i + 1]) * 0.5
		var hz := bay_length * 0.5
		var shape := func(x: float, z: float) -> float: return maxf(arch.call(x / _x), arch.call((z - zc) / hz))
		_surface(b, _spec["ceiling"], 26, zc - hz, zc + hz, 14, shape)
		for s: float in [-1.0, 1.0]:
			var path := PackedVector3Array()
			for k in 25:
				var t := -cos(PI * k / 24.0)
				path.append(Vector3(t * _x, arch.call(t) - 0.02, zc + t * hz * s))
			var side := Vector3(_x, 0, hz * s).normalized().cross(Vector3.UP)
			b.sweep(_rib_mat(), path, _rect(0.15, 0.13), side)
		# Boss where the ribs meet.
		b.cylinder(_trim, Vector3(0, height - 0.07, zc), 0.2, 0.16, 12, 0.04)
	for i in bay_edges.size():
		_cross_rib(b, _rib_mat(), bay_edges[i], func(x: float, _z: float) -> float: return arch.call(x / _x), 0.34, 0.16)

func _beams(b: MeshBatch) -> void:
	var rise := height - wall_height
	for s: float in [-1.0, 1.0]:
		var low := Vector3(s * _x, wall_height, 0)
		var a := low + Vector3(0, 0, -RoomLayout.WALL)
		var c := low + Vector3(0, 0, _back)
		b.quad_out(_spec["ceiling"], a, c, Vector3(0, height, _back), Vector3(0, height, -RoomLayout.WALL), Vector3(-s, -2, 0))
		for k in [0.34, 0.68]:
			b.beam(_trim, Vector3(s * _x * (1.0 - k), wall_height + rise * k - 0.09, -RoomLayout.WALL), Vector3(s * _x * (1.0 - k), wall_height + rise * k - 0.09, _back), 0.14, 0.18, 0.015)
	b.beam(_trim, Vector3(0, height - 0.1, -RoomLayout.WALL), Vector3(0, height - 0.1, _back), 0.18, 0.24, 0.02)
	for i in bay_edges.size():
		var z := clampf(bay_edges[i], _back + 0.12, -RoomLayout.WALL - 0.12)
		_truss(b, z, rise)

## Hammer-beam truss: brackets on the wall, curved braces, a collar and a post.
func _truss(b: MeshBatch, z: float, rise: float) -> void:
	var hammer := _x * 0.34
	var y := wall_height - 0.02
	var slope := rise / _x
	for s: float in [-1.0, 1.0]:
		var tip := Vector3(s * (_x - hammer), y, z)
		b.beam(_trim, Vector3(s * _x, y, z), tip - Vector3(s * 0.12, 0, 0), 0.2, 0.22, 0.025)
		b.box(_trim, tip + Vector3(0, -0.2, 0), Vector3(0.16, 0.2, 0.16), 0.03)
		b.beam(_trim, tip, tip + Vector3(0, hammer * slope - 0.05, 0), 0.15, 0.16, 0.02)
		b.beam(_trim, Vector3(s * _x, wall_height - 0.1, z), Vector3(0, height - 0.12, z), 0.18, 0.22, 0.02)
		b.sweep(_trim, _arc(Vector3(s * (_x - 0.1), y - 1.15, z), Vector3(s * (_x - 0.35), y - 0.35, z), tip + Vector3(s * 0.2, -0.1, 0)), _rect(0.13, 0.17), Vector3.BACK)
		b.sweep(_trim, _arc(tip + Vector3(0, 0.05, 0), tip + Vector3(-s * 0.35, hammer * slope + 0.22, 0), Vector3(s * 0.25, height - 0.5, z)), _rect(0.12, 0.16), Vector3.BACK)
	b.beam(_trim, Vector3(-_x * 0.42, height - rise * 0.42, z), Vector3(_x * 0.42, height - rise * 0.42, z), 0.15, 0.18, 0.02)
	b.beam(_trim, Vector3(0, height - rise * 0.42 - 0.18, z), Vector3(0, height - 0.1, z), 0.15, 0.15, 0.02)

func _arc(a: Vector3, control: Vector3, c: Vector3, steps := 10) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in steps + 1:
		var t := float(i) / steps
		out.append(a.lerp(control, t).lerp(control.lerp(c, t), t))
	return out

func _glass_roof(b: MeshBatch) -> void:
	var sky := MeshBatch.new()
	sky.quad_out(Mats.glow(Color("#1B2F55"), 0.5),
		Vector3(-_x, height + 0.04, 0), Vector3(_x, height + 0.04, 0), Vector3(_x, height + 0.04, _back), Vector3(-_x, height + 0.04, _back), Vector3.DOWN)
	sky.commit(ceiling, "Sky", false)
	var depth := -_back - RoomLayout.WALL
	for s: float in [-1.0, 1.0]:
		b.quad_out(_spec["ceiling"], Vector3(s * _x, wall_height, -RoomLayout.WALL), Vector3(s * _x, wall_height, _back), Vector3(0, height, _back), Vector3(0, height, -RoomLayout.WALL), Vector3(-s, -2, 0))
		var bars := int(depth / 0.8)
		for i in bars + 1:
			var z := -RoomLayout.WALL - depth * i / bars
			b.beam(_trim, Vector3(s * _x, wall_height - 0.02, z), Vector3(0, height - 0.04, z), 0.045, 0.08)
		for k in [0.33, 0.66]:
			var p := Vector3(s * _x * (1.0 - k), lerpf(wall_height, height, k) - 0.04, 0)
			b.beam(_trim, p + Vector3(0, 0, -RoomLayout.WALL), p + Vector3(0, 0, _back), 0.05, 0.07)
	b.beam(_trim, Vector3(0, height - 0.07, -RoomLayout.WALL), Vector3(0, height - 0.07, _back), 0.12, 0.16)
	for z in bay_edges:
		for s: float in [-1.0, 1.0]:
			b.sweep(_trim, _arc(Vector3(s * _x, wall_height - 0.7, z), Vector3(s * _x * 0.9, wall_height + 0.25, z), Vector3(s * _x * 0.4, lerpf(wall_height, height, 0.6) - 0.08, z)), _rect(0.06, 0.09), Vector3.BACK)
		b.beam(_trim, Vector3(-_x, wall_height + 0.02, z), Vector3(_x, wall_height + 0.02, z), 0.05, 0.07)

## Height of the dome over a point of the floor.
func vault_height(x: float, z: float) -> float:
	var zc := (_back - RoomLayout.WALL) * 0.5
	var hz := -(_back + RoomLayout.WALL) * 0.5
	var a := maxf(0.0, 1.0 - pow(absf(x) / _x, 2.4))
	var c := maxf(0.0, 1.0 - pow(absf(z - zc) / hz, 5.0))
	return wall_height + (height - wall_height) * pow(a * c, 0.5)

## A coved vault that closes on all four sides, with thin ribs like the meridians of a globe.
func _dome(b: MeshBatch) -> void:
	var zc := (_back - RoomLayout.WALL) * 0.5
	var hz := -(_back + RoomLayout.WALL) * 0.5
	var shape := vault_height
	_surface(b, _spec["ceiling"], 32, _back, -RoomLayout.WALL, 40, shape, true)
	for i in range(1, bay_edges.size() - 1):
		_cross_rib(b, _rib_mat(), bay_edges[i], shape, 0.1, 0.1)
	for x: float in [-0.5, 0.0, 0.5]:
		var path := PackedVector3Array()
		for k in 41:
			var z := zc - cos(PI * k / 40.0) * hz
			path.append(Vector3(x * _x, shape.call(x * _x, z) - 0.03, z))
		b.sweep(_rib_mat(), path, _rect(0.08, 0.1), Vector3.RIGHT)

func _flat(b: MeshBatch) -> void:
	b.quad_out(_spec["ceiling"], Vector3(-_x, height, -RoomLayout.WALL), Vector3(_x, height, -RoomLayout.WALL), Vector3(_x, height, _back), Vector3(-_x, height, _back), Vector3.DOWN)
	for z in bay_edges:
		b.beam(_trim, Vector3(-_x, height - 0.16, z), Vector3(_x, height - 0.16, z), 0.3, 0.32, 0.03)
	for x: float in [-0.66, -0.33, 0.0, 0.33, 0.66]:
		b.beam(_trim, Vector3(x * _x, height - 0.11, -RoomLayout.WALL), Vector3(x * _x, height - 0.11, _back), 0.2, 0.22, 0.02)
	for i in bay_edges.size() - 1:
		b.beam(_trim, Vector3(-_x, height - 0.08, (bay_edges[i] + bay_edges[i + 1]) * 0.5), Vector3(_x, height - 0.08, (bay_edges[i] + bay_edges[i + 1]) * 0.5), 0.16, 0.16, 0.02)

# --- physics and culling -----------------------------------------------------

func _colliders(layout: RoomLayout) -> void:
	var w := layout.size.x
	var d := layout.size.z
	var h := height + 0.2
	var t := RoomLayout.WALL
	RoomKit.collider(self, Vector3(0, -0.1, -d * 0.5), Vector3(w, 0.2, d)).name = "Floor"
	RoomKit.collider(self, Vector3(0, h - 0.05, -d * 0.5), Vector3(w, 0.1, d)).name = "Roof"
	var side := (w - DOOR.x) * 0.5
	var walls: Array = [
		[Vector3(-_x - t * 0.5, h * 0.5, -d * 0.5), Vector3(t, h, d)],
		[Vector3(_x + t * 0.5, h * 0.5, -d * 0.5), Vector3(t, h, d)],
		[Vector3(0, h * 0.5, -d + t * 0.5), Vector3(w, h, t)],
		[Vector3(-(DOOR.x + side) * 0.5, h * 0.5, -t * 0.5), Vector3(side, h, t)],
		[Vector3((DOOR.x + side) * 0.5, h * 0.5, -t * 0.5), Vector3(side, h, t)],
		[Vector3(0, (DOOR.y + h) * 0.5, -t * 0.5), Vector3(DOOR.x, h - DOOR.y, t)]]
	for part: Array in walls:
		RoomKit.collider(self, part[0], part[1]).name = "Wall"
		var occ := OccluderInstance3D.new()
		var box := BoxOccluder3D.new()
		# A little smaller than the wall, so that it never hides what hangs on it.
		box.size = (part[1] as Vector3) - Vector3.ONE * 0.1
		occ.occluder = box
		add_child(occ)
		occ.position = part[0]
