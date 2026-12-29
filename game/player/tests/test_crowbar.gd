extends Node3D
## The crowbar moves loose things. People and the building stay as they are.

var p: Player
var struck: Array = []

func _body(body: PhysicsBody3D, at: Vector3) -> PhysicsBody3D:
	var s := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.6, 0.6, 0.6)
	s.shape = b
	body.add_child(s)
	body.position = at
	add_child(body)
	return body

func _swing() -> void:
	p.crowbar.swing()
	for i in 200:
		if not p.crowbar.is_swinging(): break
		await get_tree().process_frame
	for i in 6: await get_tree().physics_frame

func test_moves_props_but_nobody() -> String:
	position = Vector3(-400, 0, 400)
	p = Player.new()
	p.crowbar_struck.connect(func(what: String, _at: Vector3) -> void: struck.append(what))
	add_child(p)
	p.place(global_transform)
	p.set_physics_process(false)   # no floor here
	var out := ""
	var crate := _body(RigidBody3D.new(), Vector3(0, 1.65, -1.2)) as RigidBody3D
	crate.gravity_scale = 0.0
	crate.set_meta("surface", "wood")
	await get_tree().physics_frame
	await _swing()
	if not struck.is_empty(): out = "it strikes while it is put away"
	p.crowbar.toggle()
	await get_tree().create_timer(0.4).timeout
	await _swing()
	if struck != ["wood"]: out = "a crate: %s" % [struck]
	if crate.linear_velocity.z > -0.5: out = "the crate does not move: %s" % crate.linear_velocity
	crate.free()
	struck.clear()
	var c := Character.new()
	c.collision_layer = 4
	_body(c, Vector3(0, 1.65, -1.2))
	var place := c.global_transform
	var state := c.state
	await get_tree().physics_frame
	await _swing()
	if struck != ["person"]: out = "a person: %s" % [struck]
	if c.global_transform != place or c.velocity != Vector3.ZERO or c.state != state: out = "a person was moved"
	p.hold(&"talk", true)
	await get_tree().create_timer(0.5).timeout
	if p.crowbar._hand.visible: out = "it stays up while the person talks"
	c.free()
	p.free()
	return out

func test_the_wrist_bends_like_a_wrist() -> String:
	var bar := Player.Crowbar.new()
	var worst := 0.0
	for kind in 2:
		bar._kind = kind
		for i in 45:
			var pose: Array = bar._swing_pose(i / 44.0)
			var hand := Transform3D(Basis.from_euler(pose[1] * (PI / 180.0)), pose[0])
			var arm: Vector3 = pose[2] - hand * Player.Crowbar.WRIST
			worst = maxf(worst, rad_to_deg(hand.basis.z.angle_to(arm)))
	bar.free()
	return "" if worst < 60.0 else "it bends by %d degrees" % worst
