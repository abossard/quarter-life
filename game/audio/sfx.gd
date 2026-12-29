extends Node
## Sound. Owner: audio module. Stub: silent.
## ids: see docs/DESIGN.md. play_at returns the player so that a loop can be stopped.

func play(_id: String, _volume_db := 0.0) -> void: pass
func play_at(_id: String, _node: Node3D, _volume_db := 0.0, _loop := false) -> AudioStreamPlayer3D: return null
func stop(_player: AudioStreamPlayer3D, _fade := 0.2) -> void: pass
## style: "face" (in the room), "phone_far" (thin, from a handset), "pa" (speaker horn), "announcer" (keep-wide)
func speak_at(_stream: AudioStream, _node: Node3D, _style := "face") -> AudioStreamPlayer3D: return null
func announce(_stream: AudioStream) -> void: pass
func set_room(_theme: String, _size: float) -> void: pass
func set_mood(_tension: float) -> void: pass
