class_name Player
extends CharacterBody3D
## First-person controller. Owner: player module.

var camera := Camera3D.new()
var frozen := false   ## no movement or look (menus, terminal, cutscene)

func _init() -> void:
	add_child(camera)
	camera.position.y = 1.65
func place(t: Transform3D) -> void: global_transform = t
