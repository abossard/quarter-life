extends AudioStreamPlayer3D
## A sound that stays with a node: it follows the node, fades when the node is gone, is dull behind a wall, and (when it
## is a loop) rests while nobody is near enough to hear it.

const CLEAR_HZ := 5000.0
const DULL_HZ := 650.0
const WALL_DB := -11.0
const REST := 1.15            ## a loop rests beyond this many times its reach
const PATIENCE := 4.0         ## seconds that a sound waits for its node to enter the tree

var target: Node3D
var offset := Vector3.ZERO    ## in the space of the target
var level_db := 0.0
var lasting := false          ## a loop or speech: its caller keeps it, so it is freed and never used again
var rests := false            ## a loop: it pauses out of reach. Speech goes on, or its end would never come
var busy := false             ## between begin() and the end
var ghost := false            ## has no node and knows no walls: it stays where it was put
var behind_wall := false      ## set by the ears in sfx.gd
var started := 0              ## when, in ms; the pool takes the oldest first

var _dull := 0.0
var _fade := 1.0
var _goal := 1.0
var _pace := 0.0
var _waiting := false
var _from := 0.0
var _waited := 0.0

func _init() -> void:
	# No Area3D of the keep has a say in the sound; without a mask nobody has to look for one.
	area_mask = 0
	attenuation_filter_cutoff_hz = CLEAR_HZ

## Starts when the node is in the tree. Without a node it stays at `offset` in the world. rise: seconds of fade-in.
func begin(node: Node3D, sound: AudioStream, db: float, rise := 0.0, from := 0.0) -> void:
	target = node
	ghost = node == null
	busy = true
	stream = sound
	level_db = db
	started = int(Store.played * 1000.0)
	stream_paused = false
	behind_wall = false
	_dull = 0.0
	_goal = 1.0
	_fade = 0.0 if rise > 0.0 else 1.0
	_pace = 1.0 / maxf(rise, 0.001)
	_from = from
	_waited = 0.0
	_waiting = true
	_try_to_start()

func _try_to_start() -> void:
	if not ghost and not target.is_inside_tree():
		return
	_waiting = false
	global_position = offset if ghost else target.global_transform * offset
	_set_volume()
	play(_from)

## Fades out, then stops.
func let_go(seconds: float) -> void:
	_goal = 0.0
	_pace = 1.0 / maxf(seconds, 0.01)

func leaving() -> bool:
	return _goal == 0.0

## Called on every frame. False when the sound is over.
func follow(delta: float, ear: Vector3) -> bool:
	var alive := ghost or (is_instance_valid(target) and not target.is_queued_for_deletion())
	if _waiting:
		_waited += delta
		if not alive or _goal == 0.0 or (_waited > PATIENCE and not lasting):
			return false
		_try_to_start()
		return true
	if not playing and not stream_paused:
		return false
	if ghost:
		pass
	elif alive and target.is_inside_tree():
		global_transform = target.global_transform.orthonormalized()
		global_position = target.global_transform * offset
	elif _goal > 0.0:
		let_go(0.12)
	_fade = move_toward(_fade, _goal, delta * _pace)
	if _goal == 0.0 and _fade <= 0.0:
		stop()
		return false
	_dull = move_toward(_dull, 1.0 if behind_wall else 0.0, delta * 3.0)
	_set_volume()
	if rests and max_distance > 0.0:
		var out := ear.distance_to(global_position) > max_distance * REST
		if out != stream_paused:
			stream_paused = out
	return true

func _set_volume() -> void:
	volume_db = level_db + WALL_DB * _dull + linear_to_db(maxf(_fade * _fade, 0.00001))
	attenuation_filter_cutoff_hz = lerpf(CLEAR_HZ, DULL_HZ, sqrt(_dull))
