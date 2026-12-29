class_name Guide
extends Node
## "Take me there": a brass drone with a lamp flies ahead of the person, along the way that one really walks, over the
## stairs or with the lift. It stays a few steps in front, waits where you wait, and is gone when you have arrived.

signal started(session: String, window: String)
signal ended(arrived: bool)

const AHEAD := 4.6              ## metres of the path between you and the drone
const FAR_BEHIND := 9.0         ## further than this and it waits and calls
const OFF_PATH := 4.5
const ARRIVED := 3.0
const PATIENCE := 150.0         ## seconds without a step forward
const LIFT_FROM := 2            ## storeys from which on it takes the lift
const LIFT_STOP := Vector3(-9.4, 0, 0)

var level: Level
var director: Director
var drone: GuideDrone
var trail: GuideTrail
var path := PackedVector3Array()   ## what is left of the way, on the floor
var window := ""
var session := ""
var phase := ""                 ## "" | "walk" | "wait" (for the lift) | "ride" | "there"

var _at := 0.0                  ## how far along the path the person is
var _length := 0.0
var _goal := Vector3.ZERO
var _leg := []                  ## the storey that the lift is to go to, or empty
var _idle := 0.0
var _again := 0.0
var _call := 0.0

func _ready() -> void:
	Bus.guide_requested.connect(lead)
	Bus.session_removed.connect(func(id: String) -> void:
		if id == session and phase != "":
			stop(false))

func _me() -> Vector3:
	return director.ears.position() if director else Vector3.INF

## Where the person should end up: before the desk, or at the door of the room.
func goal_of(to_session: String, to_window: String) -> Vector3:
	var ws := level.station(to_window) if to_window != "" else null
	if ws:
		return ws.visitor.global_position
	var room := level.room(to_session if to_session != "" else str(Store.window(to_window).get("session", "")))
	if room:
		return room.global_transform * Vector3(0, 0, -2.0)
	return Vector3.INF

func lead(to_session: String, to_window: String) -> void:
	if level == null or director == null:
		return
	if to_session == "":
		to_session = str(Store.window(to_window).get("session", ""))
	var goal := goal_of(to_session, to_window)
	if goal == Vector3.INF:
		Bus.toast.emit("There is no way to that room yet.", "warn")
		return
	if phase != "":
		_dismiss()
	session = to_session
	window = to_window
	_goal = goal
	_idle = 0.0
	drone = GuideDrone.new()
	level.add_child(drone)
	drone.build(_name())
	var eye := director.ears.node()
	drone.global_position = _me() + (-eye.global_basis.z * 1.6 + Vector3(0.5, 0.35, 0) if eye else Vector3.UP)
	drone.appear()
	trail = GuideTrail.new()
	level.add_child(trail)
	_plan()
	started.emit(session, window)
	Bus.toast.emit("Follow the lamp. It flies to %s." % _name(), "info")

func _name() -> String:
	return Store.name_of(window) if window != "" else KeepRoll.label_of(Store.session(session))

func _storey(at: Vector3) -> int:
	return level.floor_index_at(at)

## The way from where the person stands: to the goal, or first to the lift.
func _plan() -> void:
	var from := _me() - Vector3(0, 1.65, 0)
	var here := _storey(from)
	var there := _storey(_goal)
	var to := _goal
	_leg = []
	if absi(there - here) >= LIFT_FROM:
		_leg = [there]
		to = LIFT_STOP + Vector3(0, here * Level.FLOOR_HEIGHT, 0)
	path = way(level.get_world_3d(), from, to)
	_at = 0.0
	_length = length_of(path)
	phase = "walk"
	trail.visible = true

## The path over the floors, or a straight line where the map does not reach.
static func way(world: World3D, from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := NavigationServer3D.map_get_path(world.navigation_map, from, to, true)
	if out.size() < 2 or out[-1].distance_to(to) > 2.5:
		return PackedVector3Array([from, to])
	return out

static func length_of(line: PackedVector3Array) -> float:
	var sum := 0.0
	for i in range(1, line.size()):
		sum += line[i - 1].distance_to(line[i])
	return sum

static func point_at(line: PackedVector3Array, along: float) -> Vector3:
	for i in range(1, line.size()):
		var step := line[i - 1].distance_to(line[i])
		if along <= step and step > 0.0:
			return line[i - 1].lerp(line[i], maxf(along, 0.0) / step)
		along -= step
	return line[-1]

## [how far along the line its nearest point lies, how far away that point is]
static func nearest(line: PackedVector3Array, at: Vector3) -> Array:
	var best := [0.0, INF]
	var sum := 0.0
	for i in range(1, line.size()):
		var p := Geometry3D.get_closest_point_to_segment(at, line[i - 1], line[i])
		var far := p.distance_to(at)
		if far < best[1]:
			best = [sum + line[i - 1].distance_to(p), far]
		sum += line[i - 1].distance_to(line[i])
	return best

func _physics_process(delta: float) -> void:
	if phase == "" or drone == null:
		return
	var me := _me()
	if me == Vector3.INF:
		return
	var feet := me - Vector3(0, 1.65, 0)
	match phase:
		"walk": _walk(feet, delta)
		"wait": _wait_for_lift(feet)
		"ride": _ride(feet)

func _walk(feet: Vector3, delta: float) -> void:
	var near := nearest(path, feet)
	_again -= delta
	if near[1] > OFF_PATH and _again <= 0.0:
		_again = 1.5
		_plan()
		near = nearest(path, feet)
	if near[0] > _at + 0.05:
		_idle = 0.0
	_at = maxf(_at, near[0])
	_idle += delta
	if _idle > PATIENCE:
		stop(false)
		return
	var ahead := minf(_at + AHEAD, _length)
	trail.lay(path, _at, _length)
	var goal := point_at(path, ahead) + Vector3(0, 2.0 if ahead < _length else 1.75, 0)
	drone.fly_to(goal, point_at(path, minf(ahead + 1.5, _length)) + Vector3(0, 1.7, 0))
	var behind := feet.distance_to(point_at(path, ahead))
	drone.waits = behind > FAR_BEHIND or _idle > 3.0
	if drone.waits:
		drone.look_back(feet + Vector3(0, 1.6, 0))
		_call -= delta
		if _call <= 0.0:
			_call = 7.0
			Sfx.play_at("ui_move", drone, 2.0)
	if _length - _at < ARRIVED and feet.distance_to(path[-1]) < ARRIVED + 0.6:
		if _leg.is_empty():
			stop(true)
		else:
			level.lift.call_to(_storey(feet))
			phase = "wait"
			trail.visible = false

func _wait_for_lift(feet: Vector3) -> void:
	var cab := level.lift.platform().global_position
	drone.fly_to(cab + Vector3(0, 2.1, 0) if absf(cab.y - feet.y) < 1.0 else path[-1] + Vector3(0, 2.0, 0), feet + Vector3(0, 1.6, 0))
	drone.waits = true
	drone.look_back(feet + Vector3(0, 1.6, 0))
	if on_platform(cab, feet):
		level.lift.go_to(_leg[0])
		phase = "ride"
	elif feet.distance_to(path[-1]) > 9.0:
		_plan()

static func on_platform(cab: Vector3, feet: Vector3) -> bool:
	return absf(feet.x - cab.x) < 1.2 and absf(feet.z - cab.z) < 1.2 and absf(feet.y - cab.y) < 1.2

func _ride(feet: Vector3) -> void:
	var cab := level.lift.platform().global_position
	drone.fly_to(cab + Vector3(-0.7, 2.1, 0), cab + Vector3(-3, 1.8, 0))
	if not level.lift.moving and absf(cab.y - _leg[0] * Level.FLOOR_HEIGHT) < 0.1:
		_plan()
	elif not on_platform(cab, feet):
		_plan()

func stop(arrived: bool) -> void:
	if phase == "":
		return
	phase = "there" if arrived else ""
	ended.emit(arrived)
	_dismiss()
	phase = ""

func _dismiss() -> void:
	if drone:
		drone.leave(phase == "there")
		trail.queue_free()
	drone = null
	trail = null
