extends Node3D
## The thing in the person's hand while it looks for a place: aims, slides along walls, turns, grows, and says whether it fits.

const Kinds := preload("res://studio/kinds.gd")
const FITS := Color("#59F2B8")
const WRONG := Color("#FF5A3C")
const FAR := 9.0             ## metres that one can reach
const DEEP := 1.0            ## what stands at a wall is no deeper than this
const TURN := 15.0
const GROW := 1.1

var room: Room
var id := ""
var key := ""                ## of the prop that is being moved, "" for a new one
var at := Vector3.ZERO       ## in room space, as in a look
var yaw := 0.0
var scale_by := 1.0
var mount := Kinds.Mount.FLOOR
var fault := ""              ## why it cannot be here, in words

var _body: Node3D
var _skins: Array[ShaderMaterial] = []
var _mark := MeshInstance3D.new()
var _mark_skin := ShaderMaterial.new()

func _init() -> void:
	name = "Ghost"
	_mark_skin.shader = preload("res://studio/mark.gdshader")
	_mark.mesh = PlaneMesh.new()
	_mark.material_override = _mark_skin
	add_child(_mark)
	visible = false

## prop: {id} for a new thing, or one of the look's props, which it takes the place of.
func begin(in_room: Room, prop: Dictionary) -> void:
	room = in_room
	id = prop["id"]
	key = prop.get("key", "")
	scale_by = prop.get("scale", 1.0)
	yaw = prop.get("yaw", 0.0)
	mount = Kinds.mount_of(id)
	if _body:
		_body.queue_free()
	_body = Props.make(id)
	_skins.clear()
	for mi: MeshInstance3D in _body.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var from := mi.get_active_material(i) as BaseMaterial3D
			var skin := ShaderMaterial.new()
			skin.shader = preload("res://studio/ghost.gdshader")
			if from:
				skin.set_shader_parameter("picture", from.albedo_texture)
			mi.set_surface_override_material(i, skin)
			_skins.append(skin)
	add_child(_body)
	if key != "":
		at = Vector3(prop["pos"][0], prop["pos"][1], prop["pos"][2])
	if room.is_inside_tree():
		global_transform = room.global_transform
	visible = true
	_show()

func end() -> void:
	visible = false
	if _body:
		_body.queue_free()
		_body = null
	_skins.clear()

func is_active() -> bool:
	return _body != null

## Where the eye looks, in the world.
func aim(from: Vector3, way: Vector3) -> void:
	var inverse := room.global_transform.affine_inverse()
	var a := inverse * from
	var d := (inverse.basis * way).normalized()
	var hit := _ray(a, a + d * FAR)
	match mount:
		Kinds.Mount.WALL:
			_aim_at_wall(a, d, hit)
		Kinds.Mount.CEILING:
			var up := (room.shell.height - a.y) / d.y if d.y > 0.05 else INF
			var there: Vector3 = a + d * up if up < FAR else (hit["at"] if not hit.is_empty() else a + d * minf(FAR, 4.0))
			at = Vector3(there.x, _ceiling_over(there), there.z)
		_:
			var there: Vector3 = hit["at"] if not hit.is_empty() else a + d * FAR
			if not hit.is_empty() and (hit["normal"] as Vector3).y < 0.7:
				# A wall or the side of something: in front of it, on whatever is below.
				there += (hit["normal"] as Vector3) * Vector3(1, 0, 1) * _half() * 1.02
			at = Vector3(there.x, _top_at(there), there.z)
	_show()

## By hand: a step in room space. up moves what hangs on a wall.
func step(way: Vector3) -> void:
	match mount:
		Kinds.Mount.WALL:
			_slide_on_wall(way)
		Kinds.Mount.CEILING:
			at += way * Vector3(1, 0, 1)
			at.y = _ceiling_over(at)
		_:
			at += way * Vector3(1, 0, 1)
			at.y = _top_at(at)
	_show()

## With the keyboard alone, a thing starts in front of the person.
func start_near(from: Vector3, way: Vector3) -> void:
	aim(from, (way * Vector3(1, 0, 1)).normalized() * (0.92 if mount != Kinds.Mount.WALL else 1.0) + Vector3(0, -0.4 if mount in [Kinds.Mount.FLOOR, Kinds.Mount.TOP] else 0.0, 0))

func turn(steps: float) -> void:
	if mount != Kinds.Mount.WALL:
		yaw = fposmod(yaw + steps * TURN, 360.0)
		_show()

func grow(steps: float) -> void:
	scale_by = clampf(snappedf(scale_by * pow(GROW, steps), 0.01), Looks.SCALE.x, Looks.SCALE.y)
	_show()

## As it goes into a look.
func prop() -> Dictionary:
	return {"id": id, "pos": [snappedf(at.x, 0.001), snappedf(at.y, 0.001), snappedf(at.z, 0.001)], "yaw": snappedf(yaw, 0.1), "scale": scale_by}

# --- where it lands --------------------------------------------------------------------------------------------------

func _show() -> void:
	_clamp()
	_body.transform = RoomProps.place_of({"pos": at, "yaw": yaw, "scale": scale_by})
	var reach := RoomProps.reach({"id": id, "pos": at, "scale": scale_by})
	fault = room.ground.fault_of(RoomGround.outline(id, at, yaw, scale_by), reach.x, reach.y, key)
	if fault == "" and mount == Kinds.Mount.WALL:
		fault = _wall_fault(reach)
	var b := Props.bounds(id)
	var wrong := 0.0 if fault == "" else 1.0
	var tint := FITS if fault == "" else WRONG
	for skin in _skins:
		skin.set_shader_parameter("tint", tint)
		skin.set_shader_parameter("wrong", wrong)
		skin.set_shader_parameter("still", 1.0 if Settings.calm else 0.0)
	_mark_skin.set_shader_parameter("tint", tint)
	_mark_skin.set_shader_parameter("wrong", wrong)
	var plane := _mark.mesh as PlaneMesh
	var turned := Basis(Vector3.UP, deg_to_rad(yaw))
	if mount == Kinds.Mount.WALL:
		plane.size = Vector2(b.size.x, b.size.y) * scale_by + Vector2.ONE * 0.12
		var middle := at + turned * (Vector3(b.get_center().x, b.get_center().y, b.position.z) * scale_by)
		_mark.transform = Transform3D(turned * Basis(Vector3.RIGHT, PI / 2), middle + turned * Vector3(0, 0, 0.012))
	else:
		plane.size = Vector2(b.size.x, b.size.z) * scale_by + Vector2.ONE * 0.12
		var middle := at + turned * (Vector3(b.get_center().x, 0, b.get_center().z) * scale_by)
		_mark.transform = Transform3D(turned, Vector3(middle.x, (0.0 if mount == Kinds.Mount.CEILING else at.y) + 0.012, middle.z))
	_mark_skin.set_shader_parameter("size", plane.size)

## Along the walls and not into them.
func _clamp() -> void:
	var foot := RoomGround.outline(id, Vector3.ZERO, yaw, scale_by)
	var low := foot[0]
	var high := foot[0]
	for q in foot:
		low = low.min(q)
		high = high.max(q)
	var wide := room.layout.inner_x
	var back := RoomLayout.WALL - room.layout.size.z
	if high.x - low.x < wide * 2.0:
		at.x = clampf(at.x, -wide - low.x, wide - high.x)
	if high.y - low.y < -back - RoomLayout.WALL:
		at.z = clampf(at.z, back - low.y, -RoomLayout.WALL - high.y)
	if mount == Kinds.Mount.WALL:
		var b := Props.bounds(id)
		at.y = clampf(at.y, 0.1 - b.position.y * scale_by, maxf(0.1 - b.position.y * scale_by, room.shell.height - b.end.y * scale_by - 0.05))

## The doorway is no wall.
func _wall_fault(reach: Vector2) -> String:
	var facing_door := absf(wrapf(yaw - 180.0, -180.0, 180.0)) < 1.0
	if facing_door and reach.x < RoomShell.DOOR.y + 0.3:
		for p in RoomGround.outline(id, at, yaw, scale_by):
			if absf(p.x) < RoomShell.DOOR.x * 0.5 + 0.35:
				return "There is no wall, there is a door."
	return ""

func _half() -> float:
	var s := Props.bounds(id).size * scale_by
	return maxf(s.x, s.z) * 0.5

func _aim_at_wall(a: Vector3, d: Vector3, hit: Dictionary) -> void:
	var wide := room.layout.inner_x
	var back := RoomLayout.WALL - room.layout.size.z
	var best := INF
	var out := Vector3.BACK
	for wall: Array in [[(wide - a.x) / d.x if d.x > 0.0001 else INF, Vector3.LEFT], [(-wide - a.x) / d.x if d.x < -0.0001 else INF, Vector3.RIGHT],
			[(back - a.z) / d.z if d.z < -0.0001 else INF, Vector3.BACK], [(-RoomLayout.WALL - a.z) / d.z if d.z > 0.0001 else INF, Vector3.FORWARD]]:
		if wall[0] > 0.0 and wall[0] < best:
			best = wall[0]
			out = wall[1]
	var there := a + d * best
	if not hit.is_empty() and (hit["normal"] as Vector3).dot(out) > 0.8 and absf(((hit["at"] as Vector3) - there).dot(out)) < DEEP:
		there = hit["at"]
	else:
		there = _front(there, out)
	_hang(there, out)

## Bookcases, panels and pilasters stand out from a wall. A thing hangs on them and not behind them.
func _front(there: Vector3, out: Vector3) -> Vector3:
	var hit := _ray(there + out * DEEP, there - out * 0.2)
	return hit["at"] if not hit.is_empty() and (hit["normal"] as Vector3).dot(out) > 0.8 else there

func _hang(there: Vector3, out: Vector3) -> void:
	yaw = fposmod(rad_to_deg(atan2(out.x, out.z)), 360.0)
	var b := Props.bounds(id)
	at = there - out * b.position.z * scale_by
	at.y = there.y - b.get_center().y * scale_by

## With the arrows a thing on a wall goes left and right as the person sees it, and round the corners.
func _slide_on_wall(way: Vector3) -> void:
	var out := Basis(Vector3.UP, deg_to_rad(yaw)).z
	var along := way * Vector3(1, 0, 1)
	along -= out * along.dot(out)
	var was := at
	at += along + Vector3(0, way.y, 0)
	_clamp()
	var b := Props.bounds(id)
	var middle := at + Vector3(0, b.get_center().y * scale_by, 0)
	var wall := Vector3(signf(-out.x) * room.layout.inner_x, 0, 0) if absf(out.x) > 0.5 else Vector3(0, 0, RoomLayout.WALL - room.layout.size.z if out.z > 0.0 else -RoomLayout.WALL)
	_hang(_front(middle - out * (middle - wall).dot(out), out), out)
	if along.length() > 0.01 and (at - was).slide(Vector3.UP).length() < along.length() * 0.3:
		# The corner: on along the next wall.
		_hang(_front(at + Vector3(0, b.get_center().y * scale_by, 0) - along.normalized() * 0.05, -along.normalized()), -along.normalized())

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var g := room.global_transform
	var q := PhysicsRayQueryParameters3D.create(g * a, g * b, 1)
	var own := room.props.node_of(key) if key != "" else null
	if own:
		var skip: Array[RID] = []
		for body: StaticBody3D in own.find_children("*", "StaticBody3D", true, false):
			skip.append(body.get_rid())
		q.exclude = skip
	var hit := room.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	return {"at": g.affine_inverse() * (hit["position"] as Vector3), "normal": (g.basis.inverse() * (hit["normal"] as Vector3)).normalized()}

## What is under a place: the floor, or a desk or shelf for things that are small enough.
func _top_at(there: Vector3) -> float:
	if mount != Kinds.Mount.TOP:
		return 0.0
	var hit := _ray(Vector3(there.x, 1.9, there.z), Vector3(there.x, -0.2, there.z))
	return (hit["at"] as Vector3).y if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.7 else 0.0

func _ceiling_over(there: Vector3) -> float:
	var hit := _ray(Vector3(there.x, 2.2, there.z), Vector3(there.x, room.shell.height + 1.5, there.z))
	return minf((hit["at"] as Vector3).y, room.shell.height) if not hit.is_empty() else room.shell.height
