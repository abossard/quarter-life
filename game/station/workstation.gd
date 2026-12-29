class_name Workstation
extends Node3D
## One TUIOS window. Owner: station module. Origin: floor under the front edge of the desk; sitter at +Z facing -Z.

var window_id := ""
var accent := Color.ORANGE
## Markers, all direct children. A character's root goes on them as is.
var seat := Marker3D.new()      ## seated at the desk, faces -Z
var stand := Marker3D.new()     ## standing behind the chair, faces the room (+Z)
var visitor := Marker3D.new()   ## where someone stands to talk to the sitter
var screen: TerminalScreen
var phone: DeskPhone

func _init() -> void:
	add_child(seat); add_child(stand); add_child(visitor)
	seat.position = Vector3(0, 0, 0.55)
	stand.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0.75, 0, 1.0))
	visitor.transform = Transform3D(Basis(Vector3.UP, 0.4), Vector3(1.1, 0, 1.9))

func setup(window: Dictionary, room_accent: Color) -> void:
	window_id = window.get("id", "")
	accent = room_accent
	screen = TerminalScreen.new()
	phone = DeskPhone.new()
	add_child(screen); add_child(phone)
	screen.position = Vector3(0, 1.1, -0.5)
	phone.position = Vector3(0.7, 0.79, -0.3)

func apply(_window: Dictionary) -> void: pass
func set_state(_state: String) -> void: pass
func set_subagents(_list: Array) -> void: pass
## Where the camera goes for the full-screen terminal, and its fov.
func terminal_view() -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, 1.1, 0.2))
