class_name Character
extends CharacterBody3D
## One agent. Owner: characters module. Origin between the feet, faces -Z.

signal arrived()
signal speech_finished()

var window_id := ""
var state := "idle"
var station: Workstation

func apply(agent: Dictionary) -> void: state = agent.get("state", "idle")
func assign(ws: Workstation) -> void:
	station = ws
	global_transform = ws.seat.global_transform
## Speaks with lip sync. visemes as in docs/PROTOCOL.md. style: "face" | "phone"
func speak(_stream: AudioStream, _visemes: Array, _style := "face") -> void: speech_finished.emit()
func stop_speaking() -> void: pass
## Await these two.
func pick_up_phone() -> void: pass
func hang_up_phone() -> void: pass
## mood: "neutral" | "accept" | "deny" | "excited"
func listen(_on: bool, _mood := "neutral") -> void: pass
func look_at_node(_node: Node3D) -> void: pass
func turn_to(_point: Vector3) -> void: pass
func walk_to(_target: Transform3D) -> void: arrived.emit()
func return_to_station() -> void: pass
func gesture(_id: String) -> void: pass
func head_position() -> Vector3: return global_position + Vector3(0, 1.62, 0)
