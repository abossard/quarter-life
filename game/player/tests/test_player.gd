extends Node3D
## The person walks over a course that is built here: stairs, ledges, a low ceiling, a lift.

const SPEEDUP := 3.0

## Looks at things after everything else has moved in a frame, as the renderer does.
class LastWord extends Node:
	var look: Callable
	var active := false
	var lowest := INF
	var highest := -INF
	func _init() -> void: process_priority = 1000
	func _process(_delta: float) -> void:
		if active: look.call()
	func note(value: float) -> void:
		lowest = minf(lowest, value)
		highest = maxf(highest, value)

var p: Player
var _made: Array[Node] = []

func _set_up(at := Vector3.ZERO, turn := 0.0) -> void:
	_speed_up(SPEEDUP)
	_block(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	p = Player.new()
	add_child(p)
	p.place(Transform3D(Basis(Vector3.UP, turn), at))
	await _ticks(4)

func _tear_down() -> void:
	for a: String in ["move_forward", "sprint", "crouch"]:
		Input.action_release(a)
	p.free()
	for n in _made:
		n.free()
	_made.clear()
	_speed_up(1.0)

## Faster than real time, with ticks of the same length: the engine stretches a tick by time_scale.
func _speed_up(by: float) -> void:
	Engine.time_scale = by
	Engine.physics_ticks_per_second = int(60 * by)

func _block(at: Vector3, size: Vector3, moving := false) -> PhysicsBody3D:
	var body: PhysicsBody3D = AnimatableBody3D.new() if moving else StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	add_child(body)
	_made.append(body)
	return body

func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	get_viewport().push_input(e, true)

func test_speeds() -> String:
	await _set_up()
	var out := ""
	for row: Array in [["", p.WALK], ["sprint", p.SPRINT], ["crouch", p.CRAWL]]:
		Input.action_press("move_forward")
		if row[0] != "": Input.action_press(row[0])
		await _ticks(70)
		var v := Vector2(p.velocity.x, p.velocity.z).length()
		if absf(v - row[1]) > row[1] * 0.12: out = "%s: %.2f m/s, not %.2f" % [row[0], v, row[1]]
		if row[0] != "": Input.action_release(row[0])
		Input.action_release("move_forward")
		await _ticks(50)
		if p.velocity.length() > 0.05: out = "does not come to rest"
	_tear_down()
	return out

func test_stairs_up_and_down_without_a_jolt() -> String:
	await _set_up(Vector3(0, 0, 2))
	for i in 10:
		_block(Vector3(0, 0.09 + i * 0.18 - 5.0, -0.28 * i - 0.14), Vector3(3, 0.18 + 10.0, 0.28))
	_block(Vector3(0, 0.9 - 5.0, -5.8), Vector3(3, 1.8 + 10.0, 6.0))
	await _ticks(3)
	var worst := 0.0
	for way in 2:
		Input.action_press("move_forward")
		var last := p.camera.global_position.y
		for i in 400:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			var y := p.camera.global_position.y
			if dt > 0.0: worst = maxf(worst, (absf(y - last) - 0.004) / dt)
			last = y
			if way == 0 and p.global_position.z < -4.5 or way == 1 and p.global_position.z > 1.0: break
		Input.action_release("move_forward")
		await _ticks(25)
		if way == 0:
			if absf(p.global_position.y - 1.8) > 0.03:
				_tear_down()
				return "stands at %.2f, not on the landing" % p.global_position.y
			p.yaw = PI
	var y_end := p.global_position.y
	_tear_down()
	if absf(y_end) > 0.03: return "back down at %.2f" % y_end
	return "" if worst < 7.0 else "the view jumps on stairs, %.1f m/s" % worst

func test_ledges() -> String:
	await _set_up(Vector3(-4, 0, 0))
	_block(Vector3(-4, 0.2, -3), Vector3(2, 0.4, 2))
	_block(Vector3(4, 0.35, -3), Vector3(2, 0.7, 2))
	Input.action_press("move_forward")
	await _ticks(36)
	var low := p.global_position.y
	p.place(Transform3D(Basis.IDENTITY, Vector3(4, 0, 0)))
	await _ticks(50)
	var high := p.global_position.y
	_press("jump")
	await _ticks(40)
	var jumped := p.global_position.y
	_tear_down()
	if absf(low - 0.4) > 0.03: return "a ledge of 0.4 m: at %.2f" % low
	if high > 0.05: return "climbs a ledge of 0.7 m"
	return "" if jumped > 0.6 else "cannot jump on a ledge of 0.7 m (%.2f)" % jumped

func test_jump_height_and_landing() -> String:
	await _set_up()
	var seen := [0.0, 0]
	p.landed.connect(func(_s: float) -> void: seen[1] += 1)
	_press("jump")
	for i in 60:
		await get_tree().physics_frame
		seen[0] = maxf(seen[0], p.global_position.y)
	_tear_down()
	if absf(seen[0] - 1.0) > 0.12: return "jumps %.2f m" % seen[0]
	return "" if seen[1] == 1 else "landed %d times" % seen[1]

func test_crouch_stays_low_under_a_ceiling() -> String:
	await _set_up(Vector3(0, 0, 2.2))
	_block(Vector3(0, 1.7, 0), Vector3(3, 1.0, 2.4))
	await _ticks(2)
	Input.action_press("move_forward")
	await _ticks(40)
	var stopped := p.global_position.z
	Input.action_press("crouch")
	await _ticks(55)
	var under := p.global_position.z
	Input.action_release("move_forward")
	Input.action_release("crouch")
	await _ticks(20)
	var low := p.is_crouching()
	Input.action_press("move_forward")
	await _ticks(100)
	Input.action_release("move_forward")
	await _ticks(20)
	var up := not p.is_crouching()
	_tear_down()
	if stopped < 1.4: return "walks upright under 1.2 m"
	if under > 1.0: return "cannot crouch under it (%.2f)" % under
	if not low: return "stands up into the ceiling"
	return "" if up else "stays low out in the open"

func test_a_lift_carries_the_eye_without_jitter() -> String:
	for synced: bool in [true, false]:
		for speed: float in [2.4, -2.4]:
			var out := await _lift(synced, speed)
			if out != "": return "%s (sync_to_physics %s, %.1f m/s)" % [out, synced, speed]
	return ""

func _lift(synced: bool, speed: float) -> String:
	await _set_up()
	var cab := _block(Vector3(0, 9.95, 0), Vector3(3, 0.2, 3), true) as AnimatableBody3D
	cab.sync_to_physics = synced
	p.place(Transform3D(Basis.IDENTITY, Vector3(0, 10.06, 0)))
	await _ticks(20)
	var lowest := INF
	var highest := -INF
	var last := LastWord.new()
	add_child(last)
	last.look = func() -> void: last.note(p.camera.global_position.y - cab.global_position.y)
	var t := 0
	for i in 90:
		last.active = i > 20
		cab.position.y += speed / 60.0
		await get_tree().physics_frame
		t += 1
		if t > 12:
			var d := p.global_position.y - cab.global_position.y
			lowest = minf(lowest, d)
			highest = maxf(highest, d)
	last.active = false
	var shake := last.highest - last.lowest
	last.free()
	var top := cab.position.y
	await _ticks(15)
	var stays := absf(p.global_position.y - top - 0.1)
	_tear_down()
	if absf(top - 9.95) < absf(speed) * 1.3: return "the cab hardly moved, so this shows nothing"
	if highest - lowest > 0.05: return "hops on the lift by %.3f m" % (highest - lowest)
	if is_inf(shake) or shake > 0.012: return "the eye shakes by %.1f mm in the cab" % (shake * 1000.0)
	return "" if stays < 0.05 else "ends %.2f m off the lift" % stays

func test_the_view_moves_evenly_at_any_frame_rate() -> String:
	await _set_up(Vector3(0, 0, 20))
	var bob := Settings.head_bob
	Settings.head_bob = false
	_speed_up(1.0)
	Input.action_press("move_forward")
	await _ticks(60)
	var out := ""
	for limit: int in [0, 144, 47]:
		Engine.max_fps = limit
		await _ticks(5)
		await get_tree().process_frame
		var v := Vector2(p.velocity.x, p.velocity.z).length()
		var from := p.camera.global_position.z
		var t := 0.0
		var lowest := INF
		var highest := -INF
		while t < 0.7:
			# process_frame comes before the nodes' turn: the camera still shows the frame that this delta belongs to.
			t += get_process_delta_time()
			await get_tree().process_frame
			var off := from - p.camera.global_position.z - v * t
			lowest = minf(lowest, off)
			highest = maxf(highest, off)
		if v < p.WALK * 0.9: out = "does not walk"
		elif highest - lowest > 0.002: out = "uneven by %.1f mm at a limit of %d" % [(highest - lowest) * 1000.0, limit]
	Engine.max_fps = 0
	Settings.head_bob = bob
	_tear_down()
	return out

func test_steps_name_the_floor() -> String:
	await _set_up(Vector3(0, 0, 0))
	_made[0].set_meta("surface", "tile")
	var heard := []
	p.footstep.connect(func(s: String, _v: float) -> void: heard.append(s))
	Input.action_press("move_forward")
	await _ticks(100)
	_tear_down()
	if heard.size() < 3 or heard.size() > 7: return "%d steps in 100 ticks" % heard.size()
	return "" if heard.all(func(s: String) -> bool: return s == "tile") else "%s" % [heard]

func test_frozen_and_held() -> String:
	await _set_up()
	Input.action_press("move_forward")
	p.frozen = true
	await _ticks(20)
	var a := p.global_position.length()
	p.frozen = false
	p.hold(&"x", true)
	p.hold(&"y", true)
	p.hold(&"x", false)
	await _ticks(20)
	var b := p.global_position.length()
	p.hold(&"y", false)
	await _ticks(20)
	var c := p.global_position.length()
	_tear_down()
	if a > 0.02 or b > 0.02: return "walks although frozen"
	return "" if c > 0.5 else "never walks again"
