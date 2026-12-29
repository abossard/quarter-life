class_name Level
extends Node3D
## The keep. Owner: level module. Stub: a flat floor with rooms in a row.

const FLOOR_HEIGHT := 7.0
const SLOTS: Array[String] = ["N1", "N2", "E1", "E2", "S1", "S2", "W1", "W2"]
var _rooms := {}

## Builds everything for Store.world. Await it. Emits Bus.build_progress, then Bus.level_ready.
func build() -> void:
	var i := 0
	for s: Dictionary in Store.world["sessions"]:
		var r := RoomFactory.create(s, Palette.theme_for(s["name"]))
		add_child(r)
		r.position = Vector3(i * 15.0, 0, 0)
		await r.build()
		_rooms[s["id"]] = r
		i += 1
	Bus.level_ready.emit()

func room(session_id: String) -> Room: return _rooms.get(session_id)
func rooms() -> Array: return _rooms.values()
## The room that contains a world position, or null.
func room_at(_pos: Vector3) -> Room: return null
func station(window_id: String) -> Workstation:
	var r := room(Store.window(window_id).get("session", ""))
	return r.station(window_id) if r else null
func spawn_transform() -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 4))
func floor_index_at(pos: Vector3) -> int: return int(round(pos.y / FLOOR_HEIGHT))
## [{title, sessions:[id…]}] from the ground up, for the directory.
func directory() -> Array: return []
## Where to put someone who wants to go to a room: on the gallery in front of the door, facing it.
func door_transform(_session_id: String) -> Transform3D: return Transform3D.IDENTITY
