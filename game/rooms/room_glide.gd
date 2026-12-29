class_name RoomGlide
extends Node
## Takes the desks of a room to the places of another layout, with the people who sit at them.

signal done()

var is_done := false
var _room: Room
var _people: Array[Character] = []
var _from := {}              ## Workstation -> where it began

func _init(room: Room = null, people: Array[Character] = []) -> void:
	name = "Glide"
	_room = room
	_people = people

func start(seconds: float) -> void:
	for ws: Workstation in _room.stations():
		_from[ws] = ws.transform
	if _is_home():
		_finish()
		return
	if seconds > 0.0:
		# Somebody who is just sitting down does that first.
		var left := 2.6
		while left > 0.0 and _people.any(func(c: Character) -> bool: return is_instance_valid(c) and c.posture == Character.Posture.CHANGING):
			await get_tree().process_frame
			left -= get_process_delta_time()
		var t := create_tween()
		t.tween_method(_move, 0.0, 1.0, seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		await t.finished
	_move(1.0)
	_finish()

func _is_home() -> bool:
	for slot in _room.layout.slots:
		var ws := _room.station(slot["window"])
		if ws and not ws.transform.is_equal_approx(Transform3D(Basis(Vector3.UP, slot["yaw"]), slot["pos"])):
			return false
	return true

func _move(t: float) -> void:
	for slot in _room.layout.slots:
		var ws := _room.station(slot["window"])
		if ws == null:
			continue
		if t >= 1.0:
			_room.set_down(ws, slot)
		elif _from.has(ws):
			var from: Transform3D = _from[ws]
			var way := wrapf(float(slot["yaw"]) - from.basis.get_euler().y, -PI, PI)
			ws.transform = Transform3D(Basis(Vector3.UP, from.basis.get_euler().y + way * t), from.origin.lerp(slot["pos"], t))
	for c in _people:
		if is_instance_valid(c) and c.is_inside_tree() and is_instance_valid(c.station) and c.posture == Character.Posture.SEATED:
			c.global_transform = c.station.seat.global_transform.orthonormalized()

func _finish() -> void:
	is_done = true
	done.emit()
