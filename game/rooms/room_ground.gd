class_name RoomGround
extends NavigationRegion3D
## What stands on the floor of a room, seen from above: for the paths of its people, for places to stand, and for
## the question whether one more thing fits. All outlines are in room space, (x, z).

const BODY := 0.32
const WHEELCHAIR := 0.45     ## half of the width that every way keeps
const ENTRY := Rect2(-1.6, -3.0, 3.2, 3.0)
const ENTRY_HEIGHT := 2.4
const CELL := 0.2            ## of the map that says who can still be reached
const HEAD := 1.9            ## what hangs higher is in nobody's way
## What a desk needs its top for: x from, x to, z from, z to, as seen from the chair.
const IN_USE := [[-0.30, 0.30, -0.64, -0.24, "The screen stands there."], [-0.27, 0.27, -0.23, 0.02, "The keyboard stays free."], [0.54, 0.80, -0.40, -0.14, "The telephone stands there."]]

var furniture: Array[PackedVector2Array] = []
var desks: Array[PackedVector2Array] = []
## The place of a chair and of whoever pushes it back.
var seats: Array[PackedVector2Array] = []
var in_use: Array = []       ## [outline, words] on the desks
var things := {}             ## key of a placed prop -> its outline, for those that one can run into

var _room: Room
var _wide := 6.2
var _back := -19.7
var _columns := 0
var _rows := 0
var _known := {}             ## key that was left out -> [blocked cells, cells that can be reached]

func _init() -> void:
	name = "Navigation"

## Reads the room again and bakes its paths. Call it when something solid has moved.
func measure(room: Room) -> void:
	_room = room
	_wide = room.layout.inner_x
	_back = RoomLayout.WALL - room.layout.size.z
	_known.clear()
	furniture.clear()
	desks.clear()
	seats.clear()
	in_use.clear()
	things.clear()
	for shape: CollisionShape3D in room.dressing.find_children("*", "CollisionShape3D", true, false):
		var foot := _foot(shape)
		if not foot.is_empty():
			furniture.append(foot)
	for ws: Workstation in room.stations():
		desks.append(_square(room.rest_of(ws), -1.0, 1.0, -RoomLayout.DESK, 0.0))
		seats.append(_square(room.rest_of(ws), -0.45, 0.45, 0.0, 0.95))
		for u: Array in IN_USE:
			in_use.append([_square(room.rest_of(ws), u[0], u[1], u[2], u[3]), u[4]])
	things = room.props.outlines()
	_bake()

# --- places to stand -------------------------------------------------------------------------------------------------

func is_free(at: Vector3, radius := BODY) -> bool:
	if absf(at.x) > _wide - radius or at.z > -RoomLayout.WALL - radius + 0.02 or at.z < _back + radius:
		return false
	var body := _round(Vector2(at.x, at.z), radius)
	for list: Array in [furniture, desks, things.values()]:
		for foot: PackedVector2Array in list:
			if not Geometry2D.intersect_polygons(foot, body).is_empty():
				return false
	return true

## The nearest place where a person can stand. `at` itself when there is none within four metres.
func nearest_free(at: Vector3, radius := BODY) -> Vector3:
	if is_free(at, radius):
		return at
	for ring in range(1, 21):
		for i in 16:
			var there := at + Vector3(cos(TAU * i / 16.0), 0, sin(TAU * i / 16.0)) * ring * 0.2
			if is_free(there, radius):
				return there
	return at

# --- will it fit? ----------------------------------------------------------------------------------------------------

## What a prop covers on the floor.
static func outline(id: String, at: Vector3, yaw_deg: float, scale: float) -> PackedVector2Array:
	var b := Props.bounds(id)
	var turn := Basis(Vector3.UP, deg_to_rad(yaw_deg)).scaled(Vector3.ONE * scale)
	var out := PackedVector2Array()
	for c: Vector3 in [Vector3(b.position.x, 0, b.position.z), Vector3(b.end.x, 0, b.position.z), Vector3(b.end.x, 0, b.end.z), Vector3(b.position.x, 0, b.end.z)]:
		var p := at + turn * c
		out.append(Vector2(p.x, p.z))
	return out

## Why a thing cannot be here, in words for the person, or "". from and to are its lowest and highest point.
## ignore: the key of the prop that is being moved.
func fault_of(foot: PackedVector2Array, from: float, to: float, ignore := "") -> String:
	for p in foot:
		if absf(p.x) > _wide + 0.02 or p.y > -RoomLayout.WALL + 0.02 or p.y < _back - 0.02:
			return "That is inside the wall."
	if from < -0.06 or to > _room.shell.height + 0.02:
		return "It does not fit under the ceiling." if from >= -0.06 else "That is under the floor."
	if from < ENTRY_HEIGHT and _meets(foot, _corners(ENTRY)):
		return "The way in stays free."
	if from > HEAD:
		return ""
	for d in desks:
		# On a desk is fine, in one is not.
		if from < DeskSet.TOP - 0.02 and _meets(foot, d):
			return "A desk stands there."
	if from > DeskSet.TOP - 0.02 and from < DeskSet.TOP + 0.3:
		for u: Array in in_use:
			if _meets(foot, u[0]):
				return u[1]
	for s in seats:
		if _meets(foot, s):
			return "Somebody sits there."
	if from < 0.3:
		for f in furniture:
			if _meets(foot, f):
				return "Something else stands there."
		for key: String in things:
			if key != ignore and _meets(foot, things[key]):
				return "Something else stands there."
		if to > 0.12 and not _leaves_ways(foot, ignore):
			return "Nobody in a wheelchair would get past."
	return ""

static func _meets(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for part in Geometry2D.intersect_polygons(a, b):
		# Touching is no collision.
		if absf(_area(part)) > 0.004:
			return true
	return false

static func _area(p: PackedVector2Array) -> float:
	var sum := 0.0
	for i in p.size():
		sum += p[i].cross(p[(i + 1) % p.size()])
	return sum * 0.5

## True when every desk that a wheelchair reaches from the door today can still be reached with this on the floor.
func _leaves_ways(foot: PackedVector2Array, ignore: String) -> bool:
	if not _known.has(ignore):
		var full := PackedByteArray()
		_columns = ceili(_wide * 2.0 / CELL)
		_rows = ceili(-_back / CELL)
		full.resize(_columns * _rows)
		for list: Array in [furniture, desks]:
			for f: PackedVector2Array in list:
				_stamp(full, f)
		for key: String in things:
			if key != ignore:
				_stamp(full, things[key])
		_known[ignore] = [full, _flood(full)]
	var blocked: PackedByteArray = (_known[ignore][0] as PackedByteArray).duplicate()
	_stamp(blocked, foot)
	var reached := _flood(blocked)
	var before: PackedByteArray = _known[ignore][1]
	for ws: Workstation in _room.stations():
		var goal := _room.rest_of(ws) * Vector3(0, 0, 1.35)
		if _near(before, goal) and not _near(reached, goal):
			return false
	return true

## Marks the cells whose middle is too close to an outline for a wheelchair.
func _stamp(cells: PackedByteArray, foot: PackedVector2Array) -> void:
	for wide in Geometry2D.offset_polygon(foot if _area(foot) > 0.0 else _reversed(foot), WHEELCHAIR):
		var low := Vector2.INF
		var high := -Vector2.INF
		for p in wide:
			low = low.min(p)
			high = high.max(p)
		# Rows count away from the door, against the axis.
		var from := _cell(Vector2(low.x, high.y))
		var to := _cell(Vector2(high.x, low.y))
		for y in range(maxi(from.y, 0), mini(to.y + 1, _rows)):
			for x in range(maxi(from.x, 0), mini(to.x + 1, _columns)):
				if cells[y * _columns + x] == 0 and Geometry2D.is_point_in_polygon(_middle(x, y), wide):
					cells[y * _columns + x] = 1

func _flood(blocked: PackedByteArray) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(blocked.size())
	var edge := ceili((WHEELCHAIR - 0.1) / CELL)
	var start := _cell(Vector2(0, -1.0))
	var open := PackedInt32Array([start.y * _columns + start.x])
	seen[open[0]] = 1
	while not open.is_empty():
		var at := open[open.size() - 1]
		open.resize(open.size() - 1)
		var x := at % _columns
		var y := at / _columns
		for n: Vector2i in [Vector2i(x - 1, y), Vector2i(x + 1, y), Vector2i(x, y - 1), Vector2i(x, y + 1)]:
			if n.x < edge or n.x >= _columns - edge or n.y < edge or n.y >= _rows - edge:
				continue
			var i := n.y * _columns + n.x
			if seen[i] == 0 and blocked[i] == 0:
				seen[i] = 1
				open.append(i)
	return seen

func _near(cells: PackedByteArray, at: Vector3) -> bool:
	var c := _cell(Vector2(at.x, at.z))
	for y in range(maxi(c.y - 3, 0), mini(c.y + 4, _rows)):
		for x in range(maxi(c.x - 3, 0), mini(c.x + 4, _columns)):
			if cells[y * _columns + x] == 1:
				return true
	return false

## Rows go from the door to the back.
func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x + _wide) / CELL), floori(-p.y / CELL)) if p.y != INF else Vector2i.ZERO

func _middle(x: int, y: int) -> Vector2:
	return Vector2((x + 0.5) * CELL - _wide, -(y + 0.5) * CELL)

# --- navigation ------------------------------------------------------------------------------------------------------

## The floor less the footprint of everything solid that stands on it. Flat on purpose: a mesh from the full colliders
## would have islands on every desk and crate, and a path to a chair would then end on top of the desk.
func _bake() -> void:
	if not is_inside_tree():
		return
	var mesh := NavigationMesh.new()
	mesh.cell_size = 0.1
	mesh.cell_height = 0.1
	mesh.agent_radius = 0.3
	mesh.agent_height = 1.8
	mesh.agent_max_climb = 0.1
	var map := get_world_3d().navigation_map
	if not is_equal_approx(NavigationServer3D.map_get_cell_size(map), mesh.cell_size):
		NavigationServer3D.map_set_cell_size(map, mesh.cell_size)
		NavigationServer3D.map_set_cell_height(map, mesh.cell_height)
	var data := NavigationMeshSourceGeometryData3D.new()
	_floor(data, Rect2(-_wide, _back, _wide * 2.0, -_back - RoomLayout.WALL))
	_floor(data, Rect2(-RoomShell.DOOR.x * 0.5, -RoomLayout.WALL, RoomShell.DOOR.x, RoomLayout.WALL + 0.5))
	for list: Array in [furniture, desks, things.values()]:
		for foot: PackedVector2Array in list:
			var points := PackedVector3Array()
			for p in foot:
				points.append(Vector3(p.x, 0, p.y))
			data.add_projected_obstruction(points, -0.5, 2.0, false)
	NavigationServer3D.bake_from_source_geometry_data(mesh, data)
	navigation_mesh = mesh

func _floor(data: NavigationMeshSourceGeometryData3D, r: Rect2) -> void:
	var a := Vector3(r.position.x, 0, r.position.y)
	var b := Vector3(r.end.x, 0, r.position.y)
	var c := Vector3(r.end.x, 0, r.end.y)
	var d := Vector3(r.position.x, 0, r.end.y)
	data.add_faces(PackedVector3Array([a, b, c, a, c, d]), Transform3D.IDENTITY)

# --- outlines --------------------------------------------------------------------------------------------------------

## Outline of a collider on the floor, or nothing when one can walk over or under it.
func _foot(shape: CollisionShape3D) -> PackedVector2Array:
	var t := _room.global_transform.affine_inverse() * shape.global_transform
	var points := PackedVector3Array()
	if shape.shape is BoxShape3D:
		var h := (shape.shape as BoxShape3D).size * 0.5
		for i in 8:
			points.append(t * (h * Vector3(1.0 if i & 1 else -1.0, 1.0 if i & 2 else -1.0, 1.0 if i & 4 else -1.0)))
	elif shape.shape is ConvexPolygonShape3D:
		points = t * (shape.shape as ConvexPolygonShape3D).points
	elif shape.shape is CylinderShape3D:
		var c := shape.shape as CylinderShape3D
		for i in 12:
			for y: float in [-0.5, 0.5]:
				points.append(t * Vector3(cos(TAU * i / 12) * c.radius, y * c.height, sin(TAU * i / 12) * c.radius))
	var low := INF
	var high := -INF
	var flat := PackedVector2Array()
	for p in points:
		low = minf(low, p.y)
		high = maxf(high, p.y)
		flat.append(Vector2(p.x, p.z))
	if flat.is_empty() or low > HEAD or high < 0.05:
		return PackedVector2Array()
	var hull := Geometry2D.convex_hull(flat)
	hull.remove_at(hull.size() - 1)   # it repeats the first point
	return hull

static func _square(t: Transform3D, x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c: Vector3 in [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]:
		var p := t * c
		out.append(Vector2(p.x, p.z))
	return out

static func _round(at: Vector2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 8:
		out.append(at + Vector2.from_angle(TAU * i / 8.0) * radius)
	return out

static func _corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])

static func _reversed(p: PackedVector2Array) -> PackedVector2Array:
	var out := p.duplicate()
	out.reverse()
	return out
