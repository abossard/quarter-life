extends "res://dev/film/film_scene.gd"
## Not for the public: says where the desks stand and how much room is around them, so that one can plan the camera.

func set_stage() -> void:
	for id: String in Store.sessions:
		var room := level.room(id)
		print("ROOM ", id, " ", room.theme, " floor ", level.floor_of(id), " at ", room.global_position.snapped(Vector3.ONE * 0.1), " turned ", snappedf(rad_to_deg(room.global_rotation.y), 1))
		for w: Dictionary in Store.session(id)["windows"]:
			var ws := desk(w["id"])
			var at := room.global_transform.affine_inverse() * ws.global_position
			var free := PackedStringArray()
			for k in 8:
				var way := (ws.global_basis * Vector3(0, 0, 1)).rotated(Vector3.UP, k * PI / 4)
				var from := ws.global_transform * Vector3(0, 1.75, 0.3)
				var hit := ws.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * 12.0, 1))
				free.append("%.1f" % (from.distance_to(hit["position"]) if hit else 12.0))
			print("  ", w["id"], " at ", at.snapped(Vector3.ONE * 0.1), " turned ", snappedf(rad_to_deg(ws.rotation.y + ws.get_parent().rotation.y), 1), " visitor ", ws.visitor.position.snapped(Vector3.ONE * 0.1), " free from behind, turning left: ", " ".join(free))
	if Net.user_arg("things") != "":
		await _things(Net.user_arg("things"))

## What stands on one desk, in its own space: --things=w-tests
func _things(window: String) -> void:
	use_camera()
	cut(by_desk(window, Vector3(0, 1.6, 1.0)), desk(window), 60.0)     # rooms where nobody is are dark and empty
	await wait(2.0)
	var ws := desk(window)
	var room := ws.get_parent()
	for n: Node in ws.find_children("*", "Node3D", true, false) + room.find_children("*", "TaskBoard", true, false):
		if n.get_script() == null or not (n as Node3D).is_visible_in_tree():
			continue
		var box := AABB()
		for g: VisualInstance3D in ([n] if n is VisualInstance3D else []) + n.find_children("*", "GeometryInstance3D", true, false):
			if g.is_visible_in_tree():
				var b := ws.global_transform.affine_inverse() * g.global_transform * g.get_aabb()
				box = b if box.size == Vector3.ZERO else box.merge(b)
		print("THING ", (n.get_script() as Script).resource_path.get_file(), " middle ", box.get_center().snapped(Vector3.ONE * 0.01), " size ", box.size.snapped(Vector3.ONE * 0.01))
