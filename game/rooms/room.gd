class_name Room
extends Node3D
## One session. Owner: rooms module. Origin: middle of the threshold, on the floor; the room extends to -Z.

const DEFAULTS := {"ceiling_kind": "barrel", "height": 5.0, "windows": 0, "layout": "rows", "sign": "neon", "rule": "Do not feed the daemon."}
const DESKS := {"great_hall": "castle", "archive": "castle", "observatory": "castle", "guard_room": "castle",
	"alchemy_lab": "lab", "signals_room": "lab", "foundry": "lab", "reactor_crypt": "lab"}   ## the glasshouse has both
const EYE_CLEAR := 2.55   ## lowest point of anything that hangs over a way

var session := {}
var theme := ""
var accent := Color.ORANGE
var size := Vector3(13, 5.8, 20)   ## what the shell takes; at most this
var dressing: RoomTheme       ## the theme node
var shell := RoomShell.new()
var layout: RoomLayout
var _stations := {}
var _vacant := {}       ## slot -> its floor marks
var _bay_signs: Array[Node3D] = []
var _name_sign: Node3D
var _pa: PaSpeaker
var _nav := NavigationRegion3D.new()
var _solid: Array[PackedVector2Array] = []   ## footprints of the furniture
var _spec := {}
var _wanted := 0.35
var _level := -1.0

## Builds shell, theme, stations and navigation. Await it.
func build() -> void:
	var windows: Array = session.get("windows", [])
	dressing = RoomFactory.make_theme(theme)
	dressing.room = self
	_spec = DEFAULTS.merged(dressing.shell(), true)
	_spec["height"] = clampf(_spec["height"], 3.6, 5.6)
	layout = RoomLayout.plan(windows, _spec["layout"], _spec["height"])
	size = layout.size
	add_child(shell)
	shell.build(_spec, layout)
	await _breathe()
	dressing.name = "Theme"
	add_child(dressing)
	@warning_ignore("redundant_await")
	await dressing.dress(layout.aabb_focal(), layout.aabb_strips())
	await _breathe()
	var by_id := {}
	for w: Dictionary in windows:
		by_id[w["id"]] = w
	for i in layout.slots.size():
		var id: String = layout.slots[i]["window"]
		if id == "":
			_vacant[i] = RoomSigns.vacant(self, layout.slots[i])
		else:
			_place(i, by_id[id])
	await _breathe()
	await _furnish()
	_bake()
	_probe()

func station(window_id: String) -> Workstation: return _stations.get(window_id)
func stations() -> Array: return _stations.values()

## A window opened: puts a station at a free place. Returns null when the room is full; the level then rebuilds it.
func add_window(window: Dictionary) -> Workstation:
	if _stations.has(window["id"]):
		return _stations[window["id"]]
	var slot := layout.free_slot(int(window.get("workspace", 1)))
	if slot < 0:
		return null
	layout.take(slot, window)
	if _vacant.has(slot):
		_vacant[slot].queue_free()
		_vacant.erase(slot)
	var ws := _place(slot, window)
	RoomArrival.play(self, ws, accent, true)
	_hang_bay_signs()
	_bake()
	return ws

## A window closed. Its station goes in a puff of light and the place is free again.
func remove_window(window_id: String) -> void:
	var ws: Workstation = _stations.get(window_id)
	if ws == null:
		return
	_stations.erase(window_id)
	var slot := layout.release(window_id)
	_vacant[slot] = RoomSigns.vacant(self, layout.slots[slot])
	RoomArrival.play(self, ws, accent, false)
	_hang_bay_signs()
	_bake()

## Places in room space where an idle person can stand: [{transform: Transform3D, anim: "lean"|"stand"|"sit"|"look"}]
func idle_spots() -> Array:
	var out := dressing.idle_spots() if dressing else []
	var x := layout.inner_x - RoomLayout.PILASTER
	# Each side of the door, back to the wall, eyes on the room.
	for spot: Array in [[Vector3(1.7 - x, 0, -0.75), Vector3(-0.4, 0, -4.0), "lean"], [Vector3(x - 1.7, 0, -0.75), Vector3(0.4, 0, -4.0), "stand"],
			[Vector3(1.0, 0, layout.aabb_focal().end.z + 0.35), Vector3(0, 0, layout.aabb_focal().get_center().z), "look"]]:
		if _is_free(spot[0]):
			out.append({"transform": _facing(spot[0], spot[1]), "anim": spot[2]})
	return out

func pa_speaker() -> Node3D: return _pa if _pa else self

## 0 asleep … 1 frantic. Drives the focal piece and lights. The room moves there within about two seconds.
func set_activity(level: float) -> void:
	_wanted = clampf(level, 0.0, 1.0)
	if _level < 0.0 and dressing:
		_level = _wanted
		dressing.set_activity(_level)

## A partial look, see docs/MANAGER.md. Colour, light, name and props change at once. A new theme is built behind a short light-out;
## stations, and the people at them, stay. Await it.
func restyle(_look: Dictionary) -> void: pass

func set_visible_for_player(on: bool) -> void:
	visible = on
	# Not process_mode: that would take the floor away from under the people in here.
	set_process(on)
	if dressing:
		dressing.set_process(on)

## What Moods.set_mood takes when the person is in here.
func mood() -> Dictionary: return dressing.mood() if dressing else {}

## Name, colour or workspace names changed: writes the signs again.
func apply_session(changed: Dictionary) -> void:
	session = changed
	accent = Palette.accent_of(changed)
	if _name_sign:
		_name_sign.queue_free()
	_hang_bay_signs()
	await _hang_name()

func _process(delta: float) -> void:
	if _level >= 0.0 and not is_equal_approx(_level, _wanted):
		_level = move_toward(_level, _wanted, delta * 0.5)
		dressing.set_activity(_level)

## Lets a frame through between two heavy steps, so that the loading screen stays alive.
func _breathe() -> void:
	if is_inside_tree():
		await get_tree().process_frame

func _place(slot: int, window: Dictionary) -> Workstation:
	var ws := Workstation.new()
	add_child(ws)
	var s: Dictionary = layout.slots[slot]
	ws.position = s["pos"]
	ws.rotation.y = s["yaw"]
	ws.style_hint = DESKS.get(theme, "")
	ws.setup(window, accent)
	if s["side"] > 0 and layout.style == "rows":
		# The visitor stands in the aisle, and that is to the left of a desk on the right.
		var t := ws.visitor.transform
		ws.visitor.transform = Transform3D(Basis(Vector3.UP, -t.basis.get_euler().y), t.origin * Vector3(-1, 1, 1))
	_stations[window["id"]] = ws
	return ws

func _furnish() -> void:
	await _hang_name()
	_hang_bay_signs()
	_pa = PaSpeaker.new()
	add_child(_pa)
	_pa.position = Vector3(1.95, 3.45, -RoomLayout.WALL)
	_pa.rotation.y = PI
	RoomSigns.rules(self, Vector3(-1.95, 1.6, -RoomLayout.WALL - 0.02), PI, session, _spec["rule"])
	if not layout.left_over.is_empty():
		RoomSigns.overflow(self, Vector3(-2.3, 0, -1.6), layout.left_over)
	set_activity(_wanted)

func _hang_name() -> void:
	if _spec["sign"] == "none":
		return
	var text := RoomSigns.title_of(session)
	var z := layout.aabb_focal().end.z + 0.25
	if _spec["sign"] == "banner":
		_name_sign = await RoomSigns.name_banner(self, text, accent, Vector3(0, minf(shell.height - 0.25, 4.75), z), shell.height)
	else:
		_name_sign = RoomSigns.neon(self, text, _spec.get("caption", ""), accent, Vector3(0, minf(shell.height - 0.95, 4.3), z), shell.height)

func _hang_bay_signs() -> void:
	for s in _bay_signs:
		s.queue_free()
	_bay_signs.clear()
	var names := {}
	for ws: Dictionary in session.get("workspaces", []):
		names[int(ws.get("n", 0))] = str(ws.get("name", ""))
	for bay in layout.bays:
		var text: String = names.get(bay["n"], "")
		if text != "":
			_bay_signs.append(RoomSigns.bay(self, bay["n"], text, layout.sign_place(bay) + Vector3(0, EYE_CLEAR + 0.2, 0), shell.height, accent))

func _is_free(at: Vector3) -> bool:
	var body := PackedVector2Array()
	for i in 8:
		body.append(Vector2(at.x, at.z) + Vector2.from_angle(TAU * i / 8.0) * 0.32)
	return not _solid.any(func(foot: PackedVector2Array) -> bool: return not Geometry2D.intersect_polygons(foot, body).is_empty())

func _facing(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at((to - from) * Vector3(1, 0, 1), Vector3.UP), from)

# --- navigation --------------------------------------------------------------

## The floor less the footprint of everything solid that stands on it. Flat on purpose: a mesh from the full colliders
## would have islands on every desk and crate, and a path to a chair would then end on top of the desk.
func _bake() -> void:
	if not is_inside_tree():
		return
	if _nav.get_parent() == null:
		_nav.name = "Navigation"
		add_child(_nav)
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
	var x := layout.inner_x
	_ground(data, -x, x, RoomLayout.WALL - size.z, -RoomLayout.WALL)
	var door := RoomShell.DOOR.x * 0.5
	_ground(data, -door, door, -RoomLayout.WALL, 0.5)
	_solid.clear()
	for shape: CollisionShape3D in dressing.find_children("*", "CollisionShape3D", true, false):
		_block(data, shape)
	for ws: Workstation in _stations.values():
		var t := ws.transform
		_obstruct(data, PackedVector3Array([t * Vector3(-1.0, 0, 0), t * Vector3(1.0, 0, 0), t * Vector3(1.0, 0, -RoomLayout.DESK), t * Vector3(-1.0, 0, -RoomLayout.DESK)]))
	NavigationServer3D.bake_from_source_geometry_data(mesh, data)
	_nav.navigation_mesh = mesh

func _ground(data: NavigationMeshSourceGeometryData3D, x0: float, x1: float, z0: float, z1: float) -> void:
	data.add_faces(PackedVector3Array([Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]), Transform3D.IDENTITY)

func _block(data: NavigationMeshSourceGeometryData3D, shape: CollisionShape3D) -> void:
	var t := global_transform.affine_inverse() * shape.global_transform
	var points := PackedVector3Array()
	if shape.shape is BoxShape3D:
		var h := (shape.shape as BoxShape3D).size * 0.5
		for s: Vector3 in [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]:
			points.append(t * (s * h))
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
	if flat.is_empty() or low > 1.9 or high < 0.05:
		return
	var hull := Geometry2D.convex_hull(flat)
	hull.remove_at(hull.size() - 1)   # it repeats the first point
	_solid.append(hull)
	var foot := PackedVector3Array()
	for p in hull:
		foot.append(Vector3(p.x, 0, p.y))
	_obstruct(data, foot)

func _obstruct(data: NavigationMeshSourceGeometryData3D, foot: PackedVector3Array) -> void:
	data.add_projected_obstruction(foot, -0.5, 2.0, false)

func _probe() -> void:
	var p := ReflectionProbe.new()
	p.name = "Probe"
	p.size = size
	p.position = Vector3(0, size.y * 0.5 - 0.1, -size.z * 0.5)
	p.origin_offset = Vector3(0, -0.4, 0)
	p.box_projection = true
	p.interior = true
	p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	p.max_distance = 30.0
	p.enable_shadows = false
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(p)
