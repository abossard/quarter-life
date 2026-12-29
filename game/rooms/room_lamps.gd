class_name RoomLamps
extends Node
## The little lamps on the desks of one room. A full room has a hundred, and each one costs time on every pixel that it
## reaches, so only the desks near the eye have theirs on. From far away a desk is the glow of its screen, which needs none.
##
## How near is near follows from the distance to the so-manyth desk. That changes smoothly as the person walks, and no lamp
## is ever seen to go on or off.

const DESKS := [6, 9, 14]        ## with their brightest lamp, by Settings.quality
const FULL := [3, 5, 8]          ## with all of them
const REACH := [6.0, 8.0, 11.0]  ## metres, at most
const FADE := 2.0

var _lamps := {}                 ## Workstation -> its lights, the one that reaches farthest first
var _ticks := 0

func _init() -> void:
	name = "Lamps"

func adopt(ws: Workstation) -> void:
	var list := ws.find_children("*", "Light3D", true, false)
	list.sort_custom(func(a: Light3D, b: Light3D) -> bool: return _reach_of(a) > _reach_of(b))
	_lamps[ws] = list
	for l: Light3D in list:
		l.distance_fade_enabled = true
		l.distance_fade_length = FADE
		l.distance_fade_begin = REACH[_quality()] - FADE

func _process(_delta: float) -> void:
	_ticks += 1
	if _ticks % 3 != 0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var far := PackedFloat32Array()
	for ws: Variant in _lamps.keys():
		if is_instance_valid(ws):
			far.append((ws as Node3D).global_position.distance_to(cam.global_position))
		else:
			_lamps.erase(ws)
	far.sort()
	var some := _until(far, DESKS[_quality()])
	var all := _until(far, FULL[_quality()])
	for ws: Workstation in _lamps:
		var first := true
		for l: Variant in _lamps[ws]:
			if is_instance_valid(l):
				(l as Light3D).distance_fade_begin = maxf((some if first else all) - FADE, 0.01)
				first = false

## Where the last of so many desks is dark. A lamp stands up to a metre from its desk's place.
static func _until(sorted: PackedFloat32Array, count: int) -> float:
	var most: float = REACH[_quality()]
	return minf(most, sorted[count] - 0.6) if count < sorted.size() else most

static func _quality() -> int:
	return clampi(Settings.quality, 0, 2)

static func _reach_of(l: Light3D) -> float:
	return (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
