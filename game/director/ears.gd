extends RefCounted
## Where the person stands, and what reaches their ears and eyes from there.

const IN_ROOM := 20.0       ## metres that a voice carries within one room
const THROUGH_DOOR := 13.0  ## from a room with its door open to the gallery, and along the gallery
const NEAR := 8.0           ## close enough to be spoken to

var level: Level
var player: Player

## The camera that shows the game; a tour or a cutscene may have its own.
func node() -> Node3D:
	if is_instance_valid(player) and player.is_inside_tree():
		var cam := player.get_viewport().get_camera_3d()
		return cam if cam else player.camera
	return null

func position() -> Vector3:
	var n := node()
	return n.global_position if n else Vector3.INF

func distance(at: Vector3) -> float:
	var me := position()
	return me.distance_to(at) if me != Vector3.INF else INF

func room() -> Room:
	return level.room_at(position()) if level and node() else null

## True when a voice at this place can be heard. Rooms with their door shut keep everything to themselves.
func hears(at: Vector3) -> bool:
	var me := position()
	var far := distance(at)
	if far > IN_ROOM or absf(me.y - at.y) > 4.5:
		return false
	var here := level.room_at(me)
	var there := level.room_at(at)
	if here != null and here == there:
		return true
	if there and not there.is_visible_in_tree():
		return false
	return far < THROUGH_DOOR

func is_near(at: Vector3) -> bool:
	return distance(at) < NEAR and hears(at)

## How much a place matters to the person now; less is more. For the order of calls and screens.
func rank(at: Vector3) -> float:
	var n := node()
	if n == null:
		return 1000.0
	var to := at - n.global_position
	var ahead := to.normalized().dot(-n.global_basis.z)
	return to.length() * (1.0 if ahead > 0.45 else 2.0) + absf(to.y) * 4.0
