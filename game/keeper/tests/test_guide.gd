extends Node
## "Take me there", in a real keep: over the floor, up the stairs, with the lift, and what happens when nobody follows.

class FakeEars extends "res://director/ears.gd":
	var body := Node3D.new()
	func node() -> Node3D: return body

class FakeDirector extends Director:
	func _init() -> void:
		ears = FakeEars.new()

var _level: Level
var _director: FakeDirector
var _guide: Guide
var _ended: Array[bool] = []

func _open(count: int) -> void:
	_ended.clear()
	Store.manager = {"mode": "off"}
	var sessions := []
	for i in count:
		sessions.append({"id": "g%d" % i, "name": "room %d" % i, "label": "Room %d" % i, "space": "", "windows": []})
	Store.apply_world({"rev": 1, "sessions": sessions})
	_level = Level.new()
	add_child(_level)
	await _level.build()
	_director = FakeDirector.new()
	_director.ears.level = _level
	add_child(_director.ears.body)
	_guide = Guide.new()
	_guide.level = _level
	_guide.director = _director
	add_child(_guide)
	_guide.ended.connect(func(a: bool) -> void: _ended.append(a))
	for i in 12:
		await get_tree().physics_frame

func _close() -> void:
	_guide.free()
	_director.ears.body.free()
	_director.free()
	_level.queue_free()
	Store.apply_world({"rev": 0, "sessions": []})
	await get_tree().process_frame
	await get_tree().process_frame

func _stand(at: Vector3) -> void:
	_director.ears.body.global_position = at + Vector3(0, 1.65, 0)

## Follows the drone's path like a person who does as told. Returns false when it takes too long.
func _follow(steps: int) -> bool:
	for i in steps:
		if _guide.phase == "":
			return true
		if _guide.phase == "ride" or _guide.phase == "wait":
			var cab := _level.lift.platform().global_position
			if _guide.phase == "ride" or absf(cab.y - (_director.ears.body.global_position.y - 1.65)) < 0.2:
				_stand(cab)
		else:
			_stand(Guide.point_at(_guide.path, _guide._at + 0.6))
		await get_tree().physics_frame
	return _guide.phase == ""

func test_the_way_leads_to_every_door() -> String:
	await _open(12)
	var out := ""
	for id: String in ["g0", "g5", "g11"]:
		_stand(Vector3(0, 0, 14))
		Bus.guide_requested.emit(id, "")
		var drone := _guide.drone
		if drone == null:
			out = "nobody comes to show the way to %s" % id
			break
		var up := _level.floor_index_at(_guide.goal_of(id, ""))
		if (up >= Guide.LIFT_FROM) != (not _guide._leg.is_empty()): out = "%s on floor %d: by lift %s" % [id, up, _guide._leg]
		if not await _follow(6000): out = "the way to %s does not end; %s, %d of %d m" % [id, _guide.phase, _guide._at, _guide._length]
		var short: float = (_director.ears.body.global_position - Vector3(0, 1.65, 0)).distance_to(_guide.goal_of(id, ""))
		if out == "" and short > 5.0: out = "it ends %.1f m from %s" % [short, id]
		if out != "":
			break
	if out == "" and _ended != [true, true, true]: out = "arrived: %s" % [_ended]
	await _close()
	return out

func test_it_waits_and_finds_you_again() -> String:
	await _open(5)
	_stand(Vector3(0, 0, 14))
	Bus.guide_requested.emit("g1", "")
	for i in 260:
		await get_tree().physics_frame
	var out := ""
	var there := _guide.drone.global_position.distance_to(_director.ears.body.global_position)
	if there > 6.5: out = "it flies away: %.1f m" % there
	if not _guide.drone.waits: out = "it does not wait for who stands still"
	var arrow := _guide.trail._places[ceili((_guide._at + GuideTrail.FROM) / GuideTrail.STEP) % GuideTrail.COUNT].origin
	if arrow.distance_to(_director.ears.body.global_position) > 3.2: out = "the arrows begin at %s" % arrow
	if absf(arrow.y - GuideTrail.LIFT) > 0.02: out = "the arrows lie %.2f m above the floor" % arrow.y
	_stand(Vector3(0, 7, 8.0))
	for i in 130:
		await get_tree().physics_frame
	if _guide.path[0].distance_to(Vector3(0, 7, 8.0)) > 2.5: out = "it does not find who went another way: %s" % _guide.path[0]
	Bus.session_removed.emit("g1")
	if _guide.phase != "" or _ended != [false]: out = "it leads to a room that is gone"
	await _close()
	return out
