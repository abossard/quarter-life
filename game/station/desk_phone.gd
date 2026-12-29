class_name DeskPhone
extends Node3D
## Owner: station module.

func ring(_on: bool) -> void: pass
## Takes the handset off its cradle; the caller parents the returned node to a hand. hang_up puts it back.
func lift() -> Node3D: return null
func hang_up() -> void: pass
