extends Node
## Shows the keep without a person: a camera on a dolly comes over the bridge, through the hall, into the rooms, and up
## the well from floor to floor. For videos, and to test everything at once. It also knows where to stand for pictures.
##
## The player's body rides along below the camera, so that doors open and rooms are lit as for a person.
## --from=people leaves out the way to the first room with somebody in it.

const EYE := 1.68
const WALK := 2.3
const GLIDE := 3.6
const ACCEL := 2.4
const TURN := 2.6            ## how fast the head follows the eyes
const ROOMS := 6
const WELL := 5.4            ## beside the core, inside the rail of the galleries
const OVER_RAIL := 2.05

var level: Level
var player: Player
var director: Director

var _cam := Camera3D.new()
var _speed := 0.0
var _look: Variant = null    ## Vector3, Node3D, or null: along the way
var _aim := Vector3.FORWARD
var _at := Vector3.ZERO      ## where the dolly is; the camera sways a little around it
var _clock := 0.0
var _answered := ""          ## window whose answer has come
var _has_talked := false

func _ready() -> void:
	_cam.fov = 74.0
	_cam.near = 0.05
	_cam.far = 260.0
	add_child(_cam)
	Bus.answer_ready.connect(func(window: String, _msg: Dictionary) -> void: _answered = window)

func _process(delta: float) -> void:
	_clock += delta

func play() -> void:
	player.frozen = true
	_cam.global_transform = level.spawn_transform()
	_at = _cam.global_position + Vector3(0, EYE, 0)
	_aim = -_cam.global_basis.z
	_cam.make_current()
	_has_talked = false
	var at := 0
	if Net.user_arg("from") == "people":
		at = await _begin_with_people()
	else:
		await _arrive()
	# Not before: people come in and sit down while the camera is on its way.
	for f: Dictionary in _route_plan():
		if f["floor"] != at:
			await _crane(at, f["floor"])
			at = f["floor"]
		for id: String in f["sessions"]:
			await _visit(id)
	await _farewell(at)
	player.frozen = false

# --- acts --------------------------------------------------------------------------------------------------------------------

func _arrive() -> void:
	var from := _at
	if from.z < 40.0:
		return          # a level without a forecourt
	await _go([from + Vector3(0, 0, -4), Vector3(-1.5, 2.3, 54), Vector3(-1.0, 1.9, 45), Vector3(0, EYE, 38)], GLIDE, Vector3(0, 9.5, 33), false)
	await _go([Vector3(0, EYE, 31), Vector3(0.7, EYE, 24), Vector3(0.9, EYE, 14.4)], GLIDE, Vector3(0, 3.2, 0), false)
	await _go([Vector3(2.4, 1.8, 10.6), Vector3(4.9, 1.9, 9.7)], WALK, Vector3(0, 8.5, 0))
	await _stay(2.5)

## Stands before the first room with somebody in it, and says on which floor that is.
func _begin_with_people() -> int:
	await _while(func() -> bool: return _route_plan().is_empty(), 60.0)
	var route := _route_plan()
	if route.is_empty():
		return 0
	_at = level.door_transform(route[0]["sessions"][0]).origin + Vector3(0, EYE, 0)
	_cam.global_position = _at
	return route[0]["floor"]

## Rooms with somebody in them, those with most going on first, floor by floor: [{floor, sessions}]
func _route_plan() -> Array[Dictionary]:
	var ids: Array = Store.sessions.keys().filter(func(id: String) -> bool: return level.room(id) != null and not director.people_in(id).is_empty())
	ids.sort_custom(func(a: String, b: String) -> bool: return _interest(a) > _interest(b))
	ids.resize(mini(ids.size(), ROOMS))
	var floors := {}
	for id: String in ids:
		floors.get_or_add(level.floor_index_at(level.room(id).global_position), []).append(id)
	var out: Array[Dictionary] = []
	var order := floors.keys()
	order.sort()
	for f: int in order:
		out.append({"floor": f, "sessions": floors[f]})
	return out

static func _interest(id: String) -> float:
	var sum := 0.0
	for w: Dictionary in Store.session(id).get("windows", []):
		if w.get("agent") is Dictionary:
			sum += {"needs_input": 3.0, "errored": 2.6, "working": 2.0, "done": 1.6}.get(w["agent"].get("state", ""), 1.0)
	return sum

func _visit(id: String) -> void:
	var room := level.room(id)
	if room == null:
		return
	var door := level.door_transform(id)
	await _go(_way(_at, door.origin), WALK * 1.25, null)
	_look = room.global_transform * Vector3(0, 1.9, -8)
	await _stay(1.3)          # the door takes a moment
	var inside := room.global_transform * Vector3(0, 0, -2.2)
	await _go([_eye(inside)], WALK, _look)
	await _stay(1.2)
	for c in _people_worth_seeing(id):
		if not is_instance_valid(c):
			continue
		var ws := director.station(c.window_id)
		var to: Vector3 = ws.visitor.global_position if ws else c.global_position + c.global_basis.x * 1.6
		await _go(_way(_at, to), WALK, c)
		await _stay(3.0)
		if _may_talk() and not _has_talked and is_instance_valid(c) and not director.is_taken(c.window_id) and c.state in ["idle", "done", "working"]:
			_has_talked = true
			await _chat(c)
	_look = room.global_transform * Vector3(0, 2.6, -18)
	await _stay(2.6)
	await _go(_way(_at, door.origin), WALK * 1.2, null)

func _people_worth_seeing(id: String) -> Array[Character]:
	var people := director.people_in(id)
	var score := func(c: Character) -> float: return (2.0 if director.calls.is_on_line(c.window_id) else 0.0) + float({"needs_input": 3.0, "errored": 2.0, "working": 1.5}.get(c.state, 1.0))
	people.sort_custom(func(a: Character, b: Character) -> bool: return score.call(a) > score.call(b))
	return people.slice(0, 2)

## Only where nobody real is asked: a prompt costs somebody's tokens.
func _may_talk() -> bool:
	return Net.mode == "fixture"

func _chat(c: Character) -> void:
	var window := c.window_id
	Bus.talk_started.emit(window)
	Bus.subtitle.emit("YOU", "How is it going?", 1.6, Palette.HUD)
	await _stay(1.8)
	_answered = ""
	Net.say(window, "How is it going?")
	Bus.talk_ended.emit(window)
	await _while(func() -> bool: return director.talk.has(window), 12.0)
	var ws := director.station(window)
	if ws:
		_look = ws.global_transform * Vector3(0, 1.15, -0.4)
	await _while(func() -> bool: return _answered != window, 18.0)
	if is_instance_valid(c):
		_look = c
		await _stay(0.5)
		await _while(func() -> bool: return director.talk.has(window), 18.0)
	await _stay(1.0)

func _while(check: Callable, limit: float) -> void:
	var until := _clock + limit
	while _clock < until and check.call():
		await _stay(0.1)

## Over the rail into the well, up or down beside the core, and over the rail again.
func _crane(from: int, to: int) -> void:
	var low := from * Level.FLOOR_HEIGHT
	var high := to * Level.FLOOR_HEIGHT
	var lane := _nearest_lane(_at)
	await _go(_way(_at, Vector3(lane.x, low, lane.z) + _outward(lane) * 5.0), WALK * 1.25, null, false)
	_look = Vector3(0, high + 2.5, 0)
	await _go([lane + Vector3(0, low + OVER_RAIL, 0), Vector3(lane.x, low + 3.2, lane.z) - _outward(lane) * 2.0,
		Vector3(lane.x, high + 2.9, lane.z) - _outward(lane) * 2.0, lane + Vector3(0, high + OVER_RAIL, 0), _eye(Vector3(lane.x, high, lane.z) + _outward(lane) * 2.6)], GLIDE * 0.7, _look)

## Where the rail can be crossed: the middle of a bay, not a pier. The lift has the side of -X.
static func _nearest_lane(at: Vector3) -> Vector3:
	var best := Vector3.ZERO
	for lane: Vector3 in [Vector3(5.6, 0, 8.0), Vector3(-5.6, 0, 8.0), Vector3(5.6, 0, -8.0), Vector3(-5.6, 0, -8.0), Vector3(8.0, 0, 5.6), Vector3(8.0, 0, -5.6)]:
		if best == Vector3.ZERO or Vector2(at.x - lane.x, at.z - lane.z).length() < Vector2(at.x - best.x, at.z - best.z).length():
			best = lane
	return best

static func _outward(lane: Vector3) -> Vector3:
	return Vector3(signf(lane.x), 0, 0) if absf(lane.x) > absf(lane.z) else Vector3(0, 0, signf(lane.z))

func _farewell(at: int) -> void:
	var y := at * Level.FLOOR_HEIGHT
	var lane := _nearest_lane(_at)
	await _go(_way(_at, Vector3(lane.x, y, lane.z) + _outward(lane) * 2.0), WALK * 1.25, null, false)
	await _go([lane + Vector3(0, y + 2.3, 0) - _outward(lane) * 0.4], WALK * 0.6, Vector3(0, y - 5.0, 0))
	await _stay(4.0)

# --- the dolly -------------------------------------------------------------------------------------------------------------------

static func _eye(at: Vector3) -> Vector3:
	return at + Vector3(0, EYE, 0)

## A way for feet, at the height of the eyes, by the navigation of level and rooms; a straight line where there is none.
func _way(from: Vector3, to: Vector3) -> Array:
	var map := level.get_world_3d().navigation_map
	var start := from - Vector3(0, EYE, 0)
	var path := PackedVector3Array()
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		path = NavigationServer3D.map_get_path(map, start, to, true)
	if path.size() < 2 or path[-1].distance_to(to) > 2.5 or path[0].distance_to(start) > 2.5:
		return [_eye(to)]
	return Array(path).slice(1).map(func(p: Vector3) -> Vector3: return _eye(Vector3(p.x, to.y, p.z)))

## Rounds the corners of a way.
static func _smooth(points: Array) -> Curve3D:
	var list := points.duplicate()
	for turn in 2:
		var next: Array = [list[0]]
		for i in list.size() - 1:
			var a: Vector3 = list[i]
			var b: Vector3 = list[i + 1]
			next.append(a.lerp(b, 0.25))
			next.append(a.lerp(b, 0.75))
		next.append(list[-1])
		list = next
	var curve := Curve3D.new()
	curve.bake_interval = 0.1
	for p: Vector3 in list:
		if curve.point_count == 0 or curve.get_point_position(curve.point_count - 1).distance_to(p) > 0.02:
			curve.add_point(p)
	return curve

## Moves along points. look: a place, a node or null for the way ahead. halt: slows down before the end.
func _go(points: Array, top: float, look: Variant, halt := true) -> void:
	_look = look
	var curve := _smooth([_at] + points)
	var total := curve.get_baked_length()
	var gone := 0.0
	while gone < total - 0.03:
		var delta := get_process_delta_time()
		var goal := minf(top, maxf(sqrt(2.0 * ACCEL * 0.6 * (total - gone)), 0.12)) if halt else top
		_speed = move_toward(_speed, goal, ACCEL * delta)
		gone = minf(gone + _speed * delta, total)
		_at = curve.sample_baked(gone)
		_sway()
		var ahead := curve.sample_baked(minf(gone + 2.6, total))
		_turn(ahead if ahead.distance_to(_at) > 0.8 else _at + _aim * 3.0, delta)
		_carry()
		await get_tree().process_frame
	if halt:
		_speed = 0.0

func _stay(seconds: float) -> void:
	var until := _clock + seconds
	while _clock < until:
		_sway()
		_turn(_at + _aim * 3.0, get_process_delta_time())
		await get_tree().process_frame

## Nobody stands like a tripod.
func _sway() -> void:
	_cam.global_position = _at + _cam.global_basis.x * sin(_clock * 0.8) * 0.035 + Vector3(0, sin(_clock * 1.3) * 0.014, 0)

func _turn(ahead: Vector3, delta: float) -> void:
	var at := ahead
	if is_instance_valid(_look) and _look is Character:
		at = (_look as Character).head_position() - Vector3(0, 0.18, 0)
	elif is_instance_valid(_look) and _look is Node3D:
		at = (_look as Node3D).global_position
	elif _look is Vector3:
		at = _look
	var goal := at - _at
	if goal.length() < 0.05:
		return
	_aim = _aim.normalized().slerp(goal.normalized(), 1.0 - exp(-TURN * delta)).normalized() if _aim.normalized().dot(goal.normalized()) > -0.99 else goal.normalized()
	var flat := Vector3(_aim.x, clampf(_aim.y, -0.95, 0.95), _aim.z)
	_cam.look_at(_cam.global_position + flat)

func _carry() -> void:
	player.place(Transform3D(Basis(Vector3.UP, _cam.global_rotation.y), _at - Vector3(0, EYE - 0.02, 0)))

# --- pictures ------------------------------------------------------------------------------------------------------------------------

## The best places to stand. which: "tour" (default) the whole keep, "rooms" every room twice, "desks" everybody.
static func stills(main: Node, which: String) -> Array[Dictionary]:
	var lvl: Level = main.level
	var dir: Director = main.director
	var out: Array[Dictionary] = []
	if which in ["", "1", "tour"]:
		var spawn := lvl.spawn_transform()
		if spawn.origin.z > 40.0:
			out.append(_still(main, "bridge", _eye(spawn.origin), Vector3(0, 7.0, 34)))
			out.append(_still(main, "facade", Vector3(-1.6, 1.8, 49), Vector3(0.8, 9.0, 34), 86.0))
			out.append(_still(main, "hall", Vector3(0.9, 1.7, 13.4), Vector3(-0.2, 5.0, 0), 86.0))
			out.append(_still(main, "well", Vector3(6.4, 8.9, 6.2), Vector3(-1.5, 3.0, -2.0), 88.0))
	for id: String in Store.sessions:
		var room := lvl.room(id)
		if room == null:
			continue
		var tag := str(Store.session(id).get("name", id)).validate_filename()
		var t := room.global_transform
		if which != "desks":
			out.append(_still(main, "room_" + tag, t * Vector3(0.5, 1.75, -1.4), t * Vector3(-0.3, 1.7, -12.0), 82.0))
		if which == "rooms":
			# Between the last desks and the furnace, tank or tree at the end, which stand elsewhere in every size of room.
			var end := room.layout.aabb_focal().end.z
			out.append(_still(main, "back_" + tag, t * Vector3(-0.9, 1.75, end + 0.3), t * Vector3(0.5, 1.6, 0.0), 82.0))
		var people := dir.people_in(id)
		for c in people if which == "desks" else people.slice(0, 1):
			var ws := dir.station(c.window_id)
			if ws:
				# From where a visitor stands, which shows the face and the screen together.
				var from := ws.global_transform * Vector3(1.6 * signf(ws.visitor.position.x), 1.5, 0.62)
				out.append(_still(main, "desk_" + c.window_id.validate_filename(), from, ws.global_transform * Vector3(0, 1.06, -0.08), 54.0))
	return out

static func _still(main: Node, title: String, from: Vector3, look: Vector3, fov := 74.0) -> Dictionary:
	var stand := func() -> void:
		# Doors and lights go by the body, and the eyes of the level by the camera, which comes a frame later.
		main.player.frozen = true
		main.player.place(Transform3D(Basis.IDENTITY, from - Vector3(0, EYE, 0)))
	return {"name": title, "from": from, "look": look, "fov": fov, "do": stand}
