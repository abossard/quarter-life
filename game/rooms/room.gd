class_name Room
extends Node3D
## One session. Owner: rooms module. Origin: middle of the threshold, on the floor; the room extends to -Z.

var session := {}
var theme := ""
var accent := Color.ORANGE
var size := Vector3(13, 5.8, 20)   ## what the shell takes; at most this
var dressing: RoomTheme       ## the theme node
var _stations := {}

## Builds shell, theme, stations and navigation. Await it.
func build() -> void:
	var windows: Array = session.get("windows", [])
	for i in windows.size():
		var ws := Workstation.new()
		add_child(ws)
		ws.position = Vector3(-4.0 + (i % 3) * 4.0, 0, -4.0 - int(i / 3.0) * 4.0)
		ws.setup(windows[i], accent)
		_stations[windows[i]["id"]] = ws

func station(window_id: String) -> Workstation: return _stations.get(window_id)
func stations() -> Array: return _stations.values()
## A window opened: puts a station at a free place. Returns null when the room is full; the level then rebuilds it.
func add_window(_window: Dictionary) -> Workstation: return null
func remove_window(_window_id: String) -> void: pass
## Places in room space where an idle person can stand: [{transform: Transform3D, anim: "lean"|"stand"|"sit"|"look"}]
func idle_spots() -> Array: return []
func pa_speaker() -> Node3D: return self
## 0 asleep … 1 frantic. Drives the focal piece and lights.
func set_activity(_level: float) -> void: pass
## A partial look, see docs/MANAGER.md. Colour, light, name and props change at once. A new theme is built behind a short light-out;
## stations, and the people at them, stay. Await it.
func restyle(_look: Dictionary) -> void: pass
func set_visible_for_player(on: bool) -> void: visible = on
## What Moods.set_mood takes when the person is in here.
func mood() -> Dictionary: return dressing.mood() if dressing else {}
