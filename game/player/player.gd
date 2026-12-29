class_name Player
extends CharacterBody3D
## First-person controller. Owner: player module.
##
## The body moves in physics ticks. The camera is drawn between two ticks, so it is smooth at any frame rate; on a lift
## it is drawn in the frame of the platform. Looking is applied at once and never waits for a tick.

## surface: "stone" | "wood" | "metal" | "tile" | "carpet" | "concrete" | "grate"
signal footstep(surface: String, strength: float)
signal landed(speed: float)
signal flashlight_changed(on: bool)
## The crowbar met something. material is a footstep surface, or "person" when it was refused.
signal crowbar_struck(material: String, point: Vector3)

const Interactor := preload("res://player/interactor.gd")
const Crowbar := preload("res://player/crowbar.gd")
const Walkie := preload("res://player/walkie.gd")
const Surfaces := preload("res://player/surfaces.gd")

const RADIUS := 0.32
const HEIGHT := 1.8
const HEIGHT_LOW := 1.05
const EYE := 1.65
const EYE_LOW := 0.92

const WALK := 4.5
const SPRINT := 7.2
const CRAWL := 2.1
const ACCEL := 11.0
const AIR_ACCEL := 14.0
const AIR_CAP := 1.1      ## how much speed the air lets you add in one direction
const FRICTION := 7.0
const STOP_SPEED := 1.8
const GRAVITY := 18.5
const JUMP := 6.1         ## about 1.0 m
const STEP := 0.45
const TERMINAL_FALL := 28.0

var camera := Camera3D.new()
var frozen := false   ## no movement or look (menus, terminal, cutscene)

var interactor: Interactor
var crowbar: Crowbar
var walkie: Walkie
var flashlight := SpotLight3D.new()
var yaw := 0.0
var pitch := 0.0
var stride := 0.0     ## steps taken; the bob and the footsteps follow it
var bob := 0.0        ## 0 at rest, 1 at a sprint

var _holds := {}
var _latched := {}            ## action -> true: pressed once instead of held (Settings.holds)
var _shape := CollisionShape3D.new()
var _capsule := CapsuleShape3D.new()
var _low := false
var _eye := EYE

var _prev := Vector3.ZERO     ## place at the last tick and at this one, in the world
var _cur := Vector3.ZERO
var _platform: Node3D         ## what moves under the feet, and the same two places in its frame
var _prev_on := Vector3.ZERO
var _cur_on := Vector3.ZERO
var _catch_up := Vector3.ZERO ## what the camera still has to cover after a stair
var _airborne := 0.0
var _fall := 0.0
var _coyote := 0.0
var _jump_wish := 0.0

var _roll := 0.0
var _dip := 0.0
var _dip_speed := 0.0
var _fov_kick := 0.0
var _kick := Vector2.ZERO
var _key_look := Vector2.ZERO

var _view_from := Transform3D.IDENTITY
var _view_to := Transform3D.IDENTITY
var _view_fov := 70.0
var _view_weight := 0.0
var _view_goal := 0.0
var _view_seconds := 0.6

func _init() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = STEP
	floor_max_angle = deg_to_rad(47)
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_ADD_VELOCITY
	add_to_group("player")
	_capsule.radius = RADIUS
	_capsule.height = HEIGHT
	_shape.shape = _capsule
	_shape.position.y = HEIGHT / 2.0
	add_child(_shape)
	add_child(camera)
	camera.top_level = true
	camera.position.y = EYE
	camera.near = 0.04
	camera.far = 260.0
	flashlight.top_level = true
	flashlight.visible = false
	flashlight.light_color = Color("#FFF1D6")
	flashlight.light_energy = 15.0
	flashlight.spot_range = 26.0
	flashlight.spot_angle = 27.0
	flashlight.spot_angle_attenuation = 0.7
	flashlight.spot_attenuation = 0.85
	flashlight.light_projector = preload("res://player/assets/flashlight_cookie.webp")
	flashlight.light_volumetric_fog_energy = 0.35
	flashlight.shadow_enabled = true
	flashlight.shadow_bias = 0.04
	add_child(flashlight)
	interactor = Interactor.new()
	interactor.player = self
	add_child(interactor)
	crowbar = Crowbar.new()
	crowbar.player = self
	camera.add_child(crowbar)
	walkie = Walkie.new()
	walkie.player = self
	camera.add_child(walkie)

func _ready() -> void:
	camera.fov = Settings.fov
	camera.make_current()
	_settle()

## Puts the person somewhere at once: no drift, no camera glide.
func place(t: Transform3D) -> void:
	yaw = t.basis.get_euler().y
	pitch = 0.0
	velocity = Vector3.ZERO
	if is_inside_tree():
		global_transform = Transform3D(Basis(Vector3.UP, yaw), t.origin)
		reset_physics_interpolation()
	else:
		transform = Transform3D(Basis(Vector3.UP, yaw), t.origin)
	_settle()

## Turns the view to a point.
func look_toward(point: Vector3) -> void:
	var d := point - (_cur + Vector3(0, _eye, 0))
	if d.length_squared() < 0.0001:
		return
	yaw = atan2(-d.x, -d.z)
	pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.5, 1.5)

## Stops movement and look for as long as `reason` holds. Several can hold at once; `frozen` is separate.
func hold(reason: StringName, on: bool) -> void:
	if on:
		_holds[reason] = true
	else:
		_holds.erase(reason)

func is_held() -> bool:
	return frozen or not _holds.is_empty()

## Glides the camera to a place in the world, for the terminal and for cutscenes.
func view_to(where: Transform3D, fov: float, seconds := 0.6) -> void:
	if _view_goal == 0.0 and _view_weight <= 0.0:
		_view_from = camera.global_transform
	_view_to = where
	_view_fov = fov
	_view_seconds = maxf(seconds, 0.01)
	_view_goal = 1.0

func view_back(seconds := 0.45) -> void:
	_view_seconds = maxf(seconds, 0.01)
	_view_goal = 0.0

func view_settled() -> bool:
	return is_equal_approx(_view_weight, _view_goal)

func set_flashlight(on: bool) -> void:
	if flashlight.visible == on:
		return
	flashlight.visible = on
	flashlight.global_transform = _torch_goal()
	Sfx.play("flashlight")
	flashlight_changed.emit(on)

## A push on the view, from a blow or a landing.
func kick(amount: Vector2) -> void:
	if not Settings.calm:
		_kick += amount

func eye_position() -> Vector3:
	return camera.global_position

func is_crouching() -> bool:
	return _low

func _unhandled_input(event: InputEvent) -> void:
	if is_held():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := (event as InputEventMouseMotion).screen_relative * Settings.mouse_sensitivity
		yaw = wrapf(yaw - m.x, -PI, PI)
		pitch = clampf(pitch - m.y, -1.54, 1.54)
	elif event.is_action_pressed("crouch") and not Settings.holds("crouch") and not event.is_echo():
		_latched["crouch"] = not _latched.get("crouch", false)
	elif event.is_action_pressed("sprint") and not Settings.holds("sprint") and not event.is_echo():
		_latched["sprint"] = not _latched.get("sprint", false)
	elif event.is_action_pressed("jump"):
		_jump_wish = 0.12
	elif event.is_action_pressed("flashlight"):
		set_flashlight(not flashlight.visible)
	elif event.is_action_pressed("crowbar"):
		crowbar.toggle()
	elif event.is_action_pressed("swing"):
		crowbar.swing()
	elif event.is_action_pressed("use"):
		interactor.use()

## Whether an action is on: its key is down, or was pressed once.
func _is_on(action: String) -> bool:
	return Input.is_action_pressed(action) if Settings.holds(action) else _latched.get(action, false)

# --- movement -------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	rotation.y = yaw
	if not global_position.is_equal_approx(_cur):
		_settle()   # someone else moved the body
	_prev = _cur
	_prev_on = _cur_on
	var held := is_held()
	var keys := Vector2.ZERO if held else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if keys == Vector2.ZERO:
		_latched.erase("sprint")   # standing still ends a run that was switched on
	var wish := Basis(Vector3.UP, yaw) * Vector3(keys.x, 0, keys.y)
	_crouch(not held and _is_on("crouch"))
	var speed := WALK
	if _low:
		speed = CRAWL
	elif not held and _is_on("sprint") and keys.y < 0.1:
		speed = SPRINT
	var grounded := is_on_floor()
	_jump_wish = maxf(_jump_wish - delta, 0.0)
	if grounded:
		_coyote = 0.1
		velocity.y = 0.0
		_friction(delta)
		_accelerate(wish, speed, ACCEL, delta)
	else:
		_coyote = maxf(_coyote - delta, 0.0)
		_accelerate(wish, minf(speed, AIR_CAP), AIR_ACCEL * speed / AIR_CAP, delta)
		velocity.y = maxf(velocity.y - GRAVITY * delta, -TERMINAL_FALL)
	if _jump_wish > 0.0 and _coyote > 0.0 and not held:
		footstep.emit(surface_below(), 0.7)
		velocity.y = JUMP + maxf(get_platform_velocity().y, 0.0)
		Sfx.play("jump")
		_jump_wish = 0.0
		_coyote = 0.0
		grounded = false
	var fall := velocity.y
	if grounded and _step_up(delta):
		# The step already moved the body. An empty slide refreshes what it stands on.
		var keep := velocity
		velocity = Vector3.ZERO
		move_and_slide()
		velocity = keep
	else:
		move_and_slide()
	_cur = global_position
	_after_move(grounded, fall, delta)

func _friction(delta: float) -> void:
	var s := Vector2(velocity.x, velocity.z).length()
	if s < 0.001:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var k := maxf(s - maxf(s, STOP_SPEED) * FRICTION * delta, 0.0) / s
	velocity.x *= k
	velocity.z *= k

func _accelerate(wish: Vector3, speed: float, rate: float, delta: float) -> void:
	var push := speed * wish.length() - velocity.dot(wish.normalized())
	if push > 0.0 and wish != Vector3.ZERO:
		velocity += wish.normalized() * minf(rate * speed * delta, push)

func _crouch(want: bool) -> void:
	if want == _low:
		return
	if not want and test_move(global_transform, Vector3.UP * (HEIGHT - HEIGHT_LOW)):
		return
	_low = want
	_capsule.height = HEIGHT_LOW if want else HEIGHT
	_shape.position.y = _capsule.height / 2.0

## Puts the body on a ledge that is low enough, instead of letting it run into the riser. True when it did.
func _step_up(delta: float) -> bool:
	var move := Vector3(velocity.x, 0, velocity.z) * delta
	if move.length_squared() < 1e-6:
		return false
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, move, hit) or hit.get_normal().y > cos(floor_max_angle):
		return false
	var gap := hit.get_travel().length()
	if test_move(global_transform, Vector3.UP * STEP):
		return false
	var raised := Transform3D(global_basis, global_position + Vector3.UP * STEP)
	# Far enough onto the tread that the round foot rests on it and does not slide off the edge.
	var ahead := move.normalized() * maxf(gap + 0.1, move.length())
	if test_move(raised, ahead):
		return false
	raised.origin += ahead
	if not test_move(raised, Vector3.DOWN * STEP, hit):
		return false
	var rise := STEP - hit.get_travel().length()
	if rise < 0.02 or not _walkable(hit.get_position() + move.normalized() * 0.03):
		return false
	global_position = raised.origin + Vector3.DOWN * (STEP - rise)
	_absorb(Vector3.UP * rise + ahead - move)
	return true

## The body has just been put elsewhere by `by`. The camera covers that way later: it leaves the tick as if the body
## had not moved, and `_catch_up` brings it there.
func _absorb(by: Vector3) -> void:
	_catch_up -= by
	_prev += by
	if is_instance_valid(_platform):
		_prev_on += _platform.global_basis.inverse() * by

func _walkable(point: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.12, point + Vector3.DOWN * 0.12, 1)
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return r.is_empty() or (r["normal"] as Vector3).y > cos(floor_max_angle)

func _after_move(was_grounded: bool, fall: float, delta: float) -> void:
	_ride(_moving_floor(), delta)
	if not is_on_floor():
		_airborne += delta
		_fall = fall
		return
	var drop := _cur.y - _prev.y
	if was_grounded and _platform == null and drop < -0.075:
		_absorb(Vector3.UP * drop)   # going down stairs the body snaps from tread to tread; the camera glides
	if _airborne > 0.12:
		var speed := maxf(-_fall, 0.0)
		landed.emit(speed)
		if _moves_head():
			_dip_speed -= clampf(speed * 0.22, 0.2, 2.4)
		footstep.emit(surface_below(), clampf(speed / 7.0, 0.5, 1.5))
		stride = 0.0
	_airborne = 0.0
	_walk_cycle(Vector2(velocity.x, velocity.z).length(), delta)

## Keeps the two last places in the frame of a moving floor.
func _ride(floor_body: Node3D, delta: float) -> void:
	if floor_body:
		var into := floor_body.global_transform.affine_inverse()
		_cur_on = into * _cur
		if floor_body != _platform:
			_prev_on = _cur_on - into.basis * (velocity * delta)
	_platform = floor_body

func _moving_floor() -> Node3D:
	if not is_on_floor():
		return null
	if get_platform_velocity().is_zero_approx():
		return _platform
	var hit := KinematicCollision3D.new()
	if test_move(global_transform, Vector3.DOWN * 0.1, hit):
		return hit.get_collider() as Node3D
	return _platform

func _walk_cycle(speed: float, delta: float) -> void:
	if speed < 0.4:
		stride = move_toward(stride, roundf(stride), delta)
		return
	var length := lerpf(1.35, 2.15, clampf((speed - WALK) / (SPRINT - WALK), 0.0, 1.0)) if not _low else 1.1
	var was := floori(stride + 0.5)
	stride += speed * delta / length
	if floori(stride + 0.5) != was:
		footstep.emit(surface_below(), clampf(speed / SPRINT, 0.25, 1.0) * (0.45 if _low else 1.0))

func surface_below() -> String:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, global_position + Vector3.DOWN * 0.4, 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return Surfaces.of(hit.get("collider"))

func _settle() -> void:
	_cur = global_position if is_inside_tree() else position
	_prev = _cur
	_platform = null
	_catch_up = Vector3.ZERO
	_airborne = 0.0

# --- view -----------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_look_with_keys(delta)
	_eye = lerpf(_eye, EYE_LOW if _low else EYE, 1.0 - exp(-14.0 * delta))
	_catch_up = _catch_up.lerp(Vector3.ZERO, 1.0 - exp(-13.0 * delta)).limit_length(1.2)
	_spring(delta)
	var v := velocity
	var flat := Vector2(v.x, v.z).length() if is_on_floor() else 0.0
	var want := clampf(flat / SPRINT, 0.0, 1.0) if _moves_head() else 0.0
	bob = lerpf(bob, want, 1.0 - exp(-9.0 * delta))
	var side := v.dot(Basis(Vector3.UP, yaw).x) / SPRINT
	_roll = lerpf(_roll, -side * 0.022 if _moves_head() else 0.0, 1.0 - exp(-10.0 * delta))
	var running := flat > WALK + 0.8
	_fov_kick = lerpf(_fov_kick, 5.0 if running and not Settings.calm else 0.0, 1.0 - exp(-7.0 * delta))

	var phase := stride * PI
	var sway := Vector3(cos(phase) * 0.022, -absf(cos(phase)) * 0.045 + 0.02, 0) * bob
	var look := Basis.from_euler(Vector3(clampf(pitch + _kick.y, -1.56, 1.56), yaw + _kick.x, _roll))
	var body := _drawn_position()
	var rig := Transform3D(look, body + _catch_up + Vector3(0, _eye + _dip, 0) + look * sway)
	_blend_view(rig, delta)
	if flashlight.visible:
		var goal := _torch_goal()
		var k := 1.0 - exp(-16.0 * delta)
		flashlight.global_basis = flashlight.global_basis.orthonormalized().slerp(goal.basis, k)
		flashlight.global_position = goal.origin

## Everything can be done without a mouse. The turn starts gently, so that a tap is a small correction.
func _look_with_keys(delta: float) -> void:
	var keys := Vector2.ZERO if is_held() else Input.get_vector("look_left", "look_right", "look_up", "look_down")
	_key_look = _key_look.move_toward(keys, delta * 6.0) if keys != Vector2.ZERO else Vector2.ZERO
	if _key_look == Vector2.ZERO:
		return
	yaw = wrapf(yaw - _key_look.x * Settings.look_speed * delta, -PI, PI)
	pitch = clampf(pitch - _key_look.y * Settings.look_speed * 0.75 * delta, -1.54, 1.54)

func _drawn_position() -> Vector3:
	var f := Engine.get_physics_interpolation_fraction()
	if is_instance_valid(_platform):
		return _platform.global_transform * _prev_on.lerp(_cur_on, f)
	return _prev.lerp(_cur, f)

static func _moves_head() -> bool:
	return Settings.head_bob and not Settings.calm

func _spring(delta: float) -> void:
	# In small steps, so that a long frame does not blow it up.
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, 0.008)
		_dip_speed += (-_dip * 150.0 - _dip_speed * 17.0) * h
		_dip += _dip_speed * h
		left -= h
	_kick = _kick.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))

func _blend_view(rig: Transform3D, delta: float) -> void:
	_view_weight = move_toward(_view_weight, _view_goal, delta / _view_seconds)
	if _view_weight <= 0.0:
		camera.global_transform = rig
		camera.fov = Settings.fov + _fov_kick
		return
	var w := smoothstep(0.0, 1.0, _view_weight)
	camera.global_transform = rig.interpolate_with(_view_to, w)
	camera.fov = lerpf(Settings.fov + _fov_kick, _view_fov, w)

func _torch_goal() -> Transform3D:
	var t := camera.global_transform
	return Transform3D(t.basis.orthonormalized(), t.origin + t.basis * Vector3(0.16, -0.2, 0.05))
