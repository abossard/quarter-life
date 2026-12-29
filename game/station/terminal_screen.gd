class_name TerminalScreen
extends Node3D
## A CRT that shows a pane. Owner: station module.

var window_id := ""
func show_screen(_screen: Dictionary) -> void: pass
func set_power(_on: bool) -> void: pass
