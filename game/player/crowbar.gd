extends Node3D
## The crowbar in the person's hand: a view model with a swing. It moves loose props (rigid bodies) and nothing else.

const REACH := 1.9
const SWING := 0.44       ## seconds
const STRIKE_AT := 0.30   ## of the swing
const RECOVER := 0.26
const VIEW_FOV := 58.0
const VIEW_LAYER := 1 << 19      ## the hand's own light shines on nothing else
const WRIST := Vector3(0.013, -0.038, 0.049)

## Poses in camera space: the hand, its rotation in degrees (x tips the bar away, z leans it to the left), the elbow.
const REST := [Vector3(0.20, -0.175, -0.47), Vector3(-10, 16, 17), Vector3(0.33, -0.50, 0.12)]
const AWAY := [Vector3(0.30, -0.62, -0.34), Vector3(34, 10, -10), Vector3(0.42, -0.95, 0.15)]
const SWINGS := [
	[[0.0, REST], [0.16, [Vector3(0.30, -0.06, -0.42), Vector3(30, -10, -34), Vector3(0.46, -0.42, 0.12)]], [0.30, [Vector3(0.05, -0.12, -0.62), Vector3(-44, 22, 26), Vector3(0.36, -0.20, 0.10)]], [0.48, [Vector3(-0.13, -0.27, -0.55), Vector3(-62, 34, 44), Vector3(0.34, -0.16, 0.10)]], [1.0, REST]],
	[[0.0, REST], [0.18, [Vector3(0.17, 0.02, -0.40), Vector3(46, 6, 8), Vector3(0.36, -0.34, 0.10)]], [0.30, [Vector3(0.12, -0.10, -0.62), Vector3(-44, 10, 10), Vector3(0.36, -0.16, 0.10)]], [0.48, [Vector3(0.12, -0.31, -0.55), Vector3(-68, 6, 8), Vector3(0.36, -0.14, 0.10)]], [1.0, REST]],
]
const HIT := {"wood": "wood", "carpet": "wood", "metal": "metal", "grate": "metal", "glass": "glass"}   ## surface -> sound
const REFUSALS := ["STRIKING STAFF IS NOT A MANAGEMENT TECHNIQUE", "PLEASE USE WORDS", "FACILITIES HAS BEEN NOTIFIED", "HAVE YOU TRIED TALKING"]

var player: Player
var drawn := false

var _hand := Node3D.new()
var _sleeve := Node3D.new()
var _arm := Skeleton3D.new()   ## two bones: the hand, and the end of the wrist that goes into the cuff
var _lamp := OmniLight3D.new()
var _time := -1.0         ## into the swing, below 0 when not swinging
var _kind := 0
var _hit := false
var _recover := 0.0
var _from := REST
var _raise := 0.0
var _lag := Vector2.ZERO
var _last_look := Vector2.ZERO
var _sparks: GPUParticles3D
var _flash: OmniLight3D
var _refusal := 0

func _ready() -> void:
	add_child(_hand)
	add_child(_sleeve)
	build_arm(_hand, _sleeve, _arm)
	var bar := Props.make("crowbar_01")
	_hand.add_child(bar)
	bar.position = Vector3(0.004, 0.125, 0)
	bar.rotation_degrees.y = 180
	for mi: MeshInstance3D in _hand.find_children("*", "MeshInstance3D", true, false) + _sleeve.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.layers = 1 | VIEW_LAYER
		mi.lod_bias = 100.0   # its coarse versions tear at the seams, and it always fills the view
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, view_material(mi.get_active_material(i)))
	# A dim light of its own, so that the hand is never a black shape in a dark room.
	_lamp.light_cull_mask = VIEW_LAYER
	_lamp.position = Vector3(-0.35, 0.40, 0.05)
	_lamp.omni_range = 2.2
	_lamp.light_energy = 0.55
	_lamp.light_color = Color("#FFD9B0")
	_lamp.light_volumetric_fog_energy = 0.0
	add_child(_lamp)
	_show(false)
	_make_sparks()

func _show(on: bool) -> void:
	_hand.visible = on
	_sleeve.visible = on
	_lamp.visible = on

func toggle() -> void:
	drawn = not drawn
	Sfx.play("crowbar_draw" if drawn else "crowbar_stow")

func swing() -> void:
	if not drawn or _raise < 0.8 or _time >= 0.0:
		return
	_time = 0.0
	_hit = false
	_kind = 1 - _kind
	Sfx.play("crowbar_swing")

func is_swinging() -> bool:
	return _time >= 0.0

func _process(delta: float) -> void:
	# Nobody likes to talk to a crowbar: it goes down while a panel, a terminal or a person has the stage.
	_raise = move_toward(_raise, 1.0 if drawn and not player.is_held() else 0.0, delta * 3.6)
	if _hand.visible != (_raise > 0.0):
		_show(_raise > 0.0)
	if not _hand.visible:
		return
	var pose := REST
	if _time >= 0.0:
		_time += delta
		if not _hit and _time >= SWING * STRIKE_AT:
			_hit = true
			_strike()
		pose = _swing_pose(_time / SWING if _time >= 0.0 else STRIKE_AT)
		if _time >= SWING:
			_time = -1.0
	elif _recover > 0.0:
		_recover = maxf(_recover - delta / RECOVER, 0.0)
		pose = _mix(REST, _from, ease(_recover, 2.2))
	pose = _mix(AWAY, pose, smoothstep(0.0, 1.0, _raise))
	# The hand trails the view a little and moves with the steps.
	var look := Vector2(player.yaw, player.pitch)
	var turn := Vector2(wrapf(look.x - _last_look.x, -PI, PI), look.y - _last_look.y) / maxf(delta, 0.001)
	_last_look = look
	_lag = _lag.lerp(turn.limit_length(5.0), 1.0 - exp(-11.0 * delta))
	var phase := player.stride * PI
	var step := Vector3(cos(phase) * 0.013, -absf(cos(phase)) * 0.016, 0) * player.bob
	var breath := 0.0 if Settings.calm else sin(Time.get_ticks_msec() * 0.0014) * 0.0025
	var where: Vector3 = pose[0]
	var turned: Vector3 = pose[1]
	_hand.position = where + step + Vector3(_lag.x * 0.011, -_lag.y * 0.011 + breath, 0)
	_hand.rotation_degrees = turned + Vector3(_lag.y * 1.4, _lag.x * 2.2, _lag.x * 1.2)
	_bend_wrist(pose[2])

## The sleeve runs from the wrist to the elbow, whatever the hand does.
func _bend_wrist(elbow: Vector3) -> void:
	var wrist := _hand.transform * WRIST
	var z := (elbow - wrist).normalized()
	var x := _hand.basis.y.cross(z).normalized()
	_sleeve.transform = Transform3D(Basis(x, z.cross(x), z * 1.8), wrist - z * 0.012)
	_arm.set_bone_pose_rotation(1, Quaternion(Vector3.BACK, z * _hand.basis))

func _swing_pose(t: float) -> Array:
	var keys: Array = SWINGS[_kind]
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var a: float = keys[i - 1][0]
			var w := (t - a) / (float(keys[i][0]) - a)
			# Slow into the wind-up, fast through the blow, slow back to rest.
			w = ease(w, 1.7) if i == 2 else smoothstep(0.0, 1.0, w)
			return _mix(keys[i - 1][1], keys[i][1], w)
	return REST

static func _mix(a: Array, b: Array, w: float) -> Array:
	return [(a[0] as Vector3).lerp(b[0], w), (a[1] as Vector3).lerp(b[1], w), (a[2] as Vector3).lerp(b[2], w)]

func _strike() -> void:
	var eye := player.camera.global_transform
	var dir := -eye.basis.z.normalized()
	var space := player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye.origin, eye.origin + dir * REACH, 1 | 4)
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		var ball := SphereShape3D.new()
		ball.radius = 0.22
		var s := PhysicsShapeQueryParameters3D.new()
		s.shape = ball
		s.transform = Transform3D(Basis.IDENTITY, eye.origin + dir * (REACH - 0.6))
		s.collision_mask = 1
		s.exclude = [player.get_rid()]
		var near := space.get_rest_info(s)
		if near.is_empty():
			return
		hit = {"position": near["point"], "normal": near["normal"], "collider": instance_from_id(near["collider_id"])}
	var node := hit["collider"] as Node
	var n := node
	while n:
		if n is Character:
			_refuse(hit["position"])
			return
		n = n.get_parent()
	var what := Player.Surfaces.of(node)
	if node is RigidBody3D:
		var body := node as RigidBody3D
		body.sleeping = false
		body.apply_impulse((dir + Vector3.UP * 0.25) * minf(body.mass * 4.5, 40.0), hit["position"] - body.global_position)
	Sfx.play_at("crowbar_hit_" + HIT.get(what, "stone"), player)
	_bounce(hit["position"], hit["normal"], not what in ["wood", "carpet"])
	player.crowbar_struck.emit(what, hit["position"])

func _refuse(point: Vector3) -> void:
	_recoil()
	Bus.toast.emit(REFUSALS[_refusal % REFUSALS.size()], "warn")
	_refusal += 1
	player.crowbar_struck.emit("person", point)

func _bounce(point: Vector3, normal: Vector3, sparks: bool) -> void:
	_recoil()
	player.kick(Vector2(0.012, -0.02))
	if not sparks:
		return
	var up := Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT
	_sparks.global_transform = Transform3D(Basis.looking_at(-normal, up), point + normal * 0.02)
	_sparks.restart()
	_flash.global_position = point + normal * 0.12
	_flash.light_energy = 2.2
	create_tween().tween_property(_flash, "light_energy", 0.0, 0.14)

func _recoil() -> void:
	_from = _swing_pose(STRIKE_AT)
	_recover = 1.0
	_time = -1.0

## The right arm of the person: the hand below `hand`, the cuff below `sleeve`, and the two bones between them.
static func build_arm(hand: Node3D, sleeve: Node3D, arm: Skeleton3D) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = preload("res://player/assets/arm_diff.webp")
	m.albedo_color = Color(0.88, 0.87, 0.85)
	m.normal_enabled = true
	m.normal_texture = preload("res://player/assets/arm_nor.webp")
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var parts: Node3D = (preload("res://player/assets/arm.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in parts.find_children("*", "MeshInstance3D", true, false):
		mi.get_parent().remove_child(mi)
		mi.owner = null
		if mi.name.begins_with("sleeve"):
			sleeve.add_child(mi)
		else:
			hand.add_child(arm)
			_skin_hand(mi, arm)
		mi.set_surface_override_material(0, m)
	parts.free()

## The skin beyond the wrist follows the sleeve. Stiff, it would come out of the cuff's side in a swing.
static func _skin_hand(mi: MeshInstance3D, arm: Skeleton3D) -> void:
	arm.add_bone("hand")
	arm.add_bone("wrist")
	arm.set_bone_parent(1, 0)
	arm.set_bone_rest(1, Transform3D(Basis.IDENTITY, WRIST))
	arm.reset_bone_poses()
	var arrays := mi.mesh.surface_get_arrays(0)
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var w := smoothstep(WRIST.z - 0.012, WRIST.z + 0.030, v.z)
		bones.append_array([0, 1, 0, 0])
		weights.append_array([1.0 - w, w, 0.0, 0.0])
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = mesh
	mi.custom_aabb = mesh.get_aabb().grow(0.12)
	arm.add_child(mi)
	mi.skin = arm.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")

## Drawn in a thin slice of depth right before the eye, so the bar does not poke into walls, and with its own field of view.
static func view_material(from: Material) -> Material:
	var m := from.duplicate() as BaseMaterial3D
	m.use_z_clip_scale = true
	m.z_clip_scale = 0.12
	m.use_fov_override = true
	m.fov_override = VIEW_FOV
	return m

func _make_sparks() -> void:
	_sparks = GPUParticles3D.new()
	_sparks.top_level = true
	_sparks.amount = 22
	_sparks.lifetime = 0.5
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.emitting = false
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, 0, 1)
	p.spread = 62.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -11, 0)
	p.scale_min = 0.5
	p.scale_max = 1.3
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	var curve := CurveTexture.new()
	curve.curve = fade
	p.scale_curve = curve
	_sparks.process_material = p
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.006, 0.006, 0.022)
	mesh.material = Mats.glow(Color("#FFB05A"), 7.0)
	_sparks.draw_pass_1 = mesh
	add_child(_sparks)
	_flash = OmniLight3D.new()
	_flash.top_level = true
	_flash.light_color = Color("#FFB05A")
	_flash.light_energy = 0.0
	_flash.omni_range = 2.5
	add_child(_flash)
