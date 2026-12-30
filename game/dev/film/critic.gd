extends Node
## Looks over the shoulder of the camera when a scene runs with --critic, also without pictures: says twice a second whether the
## lens is inside of something, whom one sees, where in the picture their face is, how large, and what stands in the way.

const EVERY := 0.5
const NEAR := 0.3      ## metres: hair, glasses and what they wear are in the picture then

var film: Node
var _wait := 0.0
var _started := 0.0
var _was := Vector3.INF

func _process(delta: float) -> void:
	_wait -= delta
	var cam := get_viewport().get_camera_3d()
	if cam == null or film.main.level == null:
		return
	# In every picture, because one flies through a head in a few of them.
	for c: Character in film.main.director.characters.values():
		if is_instance_valid(c) and c.is_visible_in_tree() and cam.global_position.distance_to(c.head_position()) < NEAR:
			print("CRITIC %5.2f NEAR the head of %s: %.2f m" % [film.clock - _started, c.window_id, cam.global_position.distance_to(c.head_position())])
	if _wait > 0.0:
		return
	_wait = EVERY
	if _started == 0.0:
		_started = film.clock
	var space := cam.get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.12
	ball.shape = shape
	ball.transform = cam.global_transform
	ball.collision_mask = 1
	var parts := PackedStringArray()
	for hit: Dictionary in space.intersect_shape(ball, 3):
		parts.append("INSIDE " + str((hit["collider"] as Node).name))
	var size := get_viewport().get_visible_rect().size
	for c: Character in film.main.director.characters.values():
		if not is_instance_valid(c) or not c.is_visible_in_tree() or cam.is_position_behind(c.head_position()) or cam.global_position.distance_to(c.head_position()) > 9.0:
			continue
		var head := c.head_position()
		var at := cam.unproject_position(head) / size
		if at.x < 0.0 or at.x > 1.0 or at.y < 0.0 or at.y > 1.0:
			continue
		var tall := (cam.unproject_position(head + Vector3(0, 0.12, 0)) - cam.unproject_position(head - Vector3(0, 0.12, 0))).length() / size.y
		var ray := PhysicsRayQueryParameters3D.create(cam.global_position, head, 1)
		var block := space.intersect_ray(ray)
		var face := (-cam.global_basis.z).dot(-(c.global_basis * Vector3(0, 0, -1)))
		parts.append("%s x%.2f y%.2f size %.2f front %.1f%s%s" % [c.window_id, at.x, at.y, tall, face, " talks" if c.face.talking() else "", " BEHIND " + str((block["collider"] as Node).name) if block else ""])
	var jump := " CUT" if _was != Vector3.INF and _was.distance_to(cam.global_position) > 3.0 else ""
	_was = cam.global_position
	var h: Hud = film.main.hud
	if h.visible:
		parts.append("hud %s radio %s talk %s target %s room %s" % [h.mode, h.radio.state, h.talk.state, h.target.get("window", ""), Net._room])
	print("CRITIC %5.1f %s fov %.0f%s | %s" % [film.clock - _started, cam.global_position.snapped(Vector3.ONE * 0.1), cam.fov, jump, " | ".join(parts)])
