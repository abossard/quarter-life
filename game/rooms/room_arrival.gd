class_name RoomArrival
extends RefCounted
## The small effect when a window opens or closes: a beam from above and a ring on the floor, while the
## station unfolds out of the floor or folds back into it.

static func play(room: Node3D, station: Workstation, accent: Color, arriving: bool) -> void:
	if not room.is_inside_tree():
		if not arriving:
			station.queue_free()
		return
	var fx := Node3D.new()
	fx.name = "Arrival"
	room.add_child(fx)
	fx.transform = station.transform
	# A lamp's cone, head down: brightest on the floor.
	var beam := RoomKit.light_cone(fx, Vector3(0, 3.7, 0.2), 1.35, 0.6, 3.7, accent.lerp(Color.WHITE, 0.25), 1.1)
	beam.rotation.x = PI
	var ring := RoomKit.halo(fx, Vector3(0, 0.02, 0.2), Vector2(4.6, 4.6), Color(accent, 1.0), false)
	ring.rotation.x = -PI / 2
	var light := RoomKit.omni(fx, Vector3(0, 1.4, 0.6), accent.lerp(Color.WHITE, 0.4), 5.0, 6.0)
	var bits := RoomKit.sparks(fx, Vector3(0, 0.1, 0.2), Vector3(0.9, 0.05, 1.0), 46, 1.8, accent)
	bits.one_shot = true
	bits.explosiveness = 0.85
	var ring_mat := ring.material_override as StandardMaterial3D
	var t := fx.create_tween().set_parallel()
	t.tween_property(beam.material_override, "shader_parameter/strength", 0.0, 0.9).set_ease(Tween.EASE_IN)
	t.tween_property(beam, "scale", Vector3(0.25, 1.0, 0.25), 0.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(ring, "scale", Vector3.ONE * 1.5, 1.1).set_ease(Tween.EASE_OUT)
	t.tween_property(ring_mat, "albedo_color", Color(accent, 0.0), 1.1)
	t.tween_property(light, "light_energy", 0.0, 1.1)
	if arriving:
		station.deploy()
	else:
		_leave(station)
	t.chain().tween_interval(1.8)
	t.chain().tween_callback(fx.queue_free)

static func _leave(station: Workstation) -> void:
	await station.fold()
	station.queue_free()
