class_name StationFx
extends Node3D
## Smoke, sparks and dust of a workstation. Built when first needed. Origin: the back of the tube, where it hurts.

signal sparked()

var burning := false

var _smoke: GPUParticles3D
var _sparks: GPUParticles3D
var _flash: OmniLight3D
var _next := 0.0
var _dark := 0.0
var _rng := RandomNumberGenerator.new()

static var _puff_material: StandardMaterial3D
static var _spark_material: StandardMaterial3D

func burn(on: bool) -> void:
	if on == burning:
		return
	burning = on
	if on and _smoke == null:
		_build()
	if _smoke:
		_smoke.emitting = on
	_next = 0.15
	set_process(on)

func _ready() -> void:
	set_process(burning)

func _process(delta: float) -> void:
	_next -= delta
	_dark -= delta
	# In calm mode it smokes, and that is all.
	if _next <= 0.0 and not Settings.calm:
		_next = _rng.randf_range(0.7, 3.2)
		_dark = _rng.randf_range(0.05, 0.14)
		_sparks.position = Vector3(_rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.05, 0.06), 0.06)
		_sparks.restart()
		_flash.position = _sparks.position + Vector3(0, 0.1, 0.05)
		Sfx.play_at("spark", self, -6.0)
		sparked.emit()
	_flash.visible = _dark > 0.0
	if _flash.visible:
		_flash.light_energy = _rng.randf_range(1.5, 5.0)
	if not burning:
		_flash.visible = false
		set_process(false)

func _build() -> void:
	_smoke = GPUParticles3D.new()
	_smoke.amount = 26
	_smoke.lifetime = 3.4
	_smoke.preprocess = 1.5
	_smoke.randomness = 0.5
	_smoke.visibility_aabb = AABB(Vector3(-1.2, -0.3, -1.2), Vector3(2.4, 3.2, 2.4))
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.16, 0.01, 0.06)
	p.direction = Vector3(0, 1, 0)
	p.spread = 12.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.5
	p.gravity = Vector3(0.03, 0.10, 0.05)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -22.0
	p.angular_velocity_max = 22.0
	p.scale_min = 0.7
	p.scale_max = 1.25
	p.scale_curve = _curve([Vector2(0, 0.22), Vector2(0.4, 0.8), Vector2(1, 1.7)])
	p.color_ramp = _ramp([Color(0.13, 0.12, 0.12, 0.0), Color(0.16, 0.15, 0.145, 0.62), Color(0.26, 0.25, 0.25, 0.30), Color(0.35, 0.35, 0.36, 0.0)], [0.0, 0.12, 0.55, 1.0])
	p.turbulence_enabled = true
	p.turbulence_noise_strength = 0.35
	p.turbulence_noise_scale = 1.6
	p.turbulence_influence_min = 0.04
	p.turbulence_influence_max = 0.12
	_smoke.process_material = p
	_smoke.draw_pass_1 = _puff_quad(0.30)
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke)

	_sparks = GPUParticles3D.new()
	_sparks.amount = 34
	_sparks.lifetime = 0.85
	_sparks.one_shot = true
	_sparks.emitting = false
	_sparks.explosiveness = 0.92
	_sparks.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_sparks.visibility_aabb = AABB(Vector3(-2, -1.5, -2), Vector3(4, 3.5, 4))
	var q := ParticleProcessMaterial.new()
	q.direction = Vector3(0, 0.8, 0.6)
	q.spread = 62.0
	q.initial_velocity_min = 0.9
	q.initial_velocity_max = 3.2
	q.gravity = Vector3(0, -6.5, 0)
	q.damping_min = 0.4
	q.damping_max = 1.2
	q.scale_min = 0.5
	q.scale_max = 1.2
	q.scale_curve = _curve([Vector2(0, 1), Vector2(0.6, 0.7), Vector2(1, 0)])
	q.color_ramp = _ramp([Color(1, 0.95, 0.75), Color(1, 0.62, 0.2), Color(1, 0.18, 0.03, 0.0)], [0.0, 0.45, 1.0])
	_sparks.process_material = q
	var streak := QuadMesh.new()
	streak.size = Vector2(0.0048, 0.052)
	if _spark_material == null:
		_spark_material = StandardMaterial3D.new()
		_spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_spark_material.vertex_color_use_as_albedo = true
		_spark_material.albedo_color = Moods.added(Color(6, 6, 6))
		_spark_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak.material = _spark_material
	_sparks.draw_pass_1 = streak
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sparks)

	_flash = OmniLight3D.new()
	_flash.light_color = Color("#BFD8FF")
	_flash.omni_range = 3.2
	_flash.visible = false
	add_child(_flash)

## Dust that something heavy throws up from the floor. at is in the space of `parent`.
static func dust(parent: Node3D, at: Vector3, extents: Vector3, amount := 18) -> void:
	var d := GPUParticles3D.new()
	d.amount = amount
	d.lifetime = 1.7
	d.one_shot = true
	d.explosiveness = 0.85
	d.position = at
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = Vector3(0, 0.35, 1)
	p.spread = 180.0
	p.flatness = 0.75
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.3
	p.damping_min = 0.9
	p.damping_max = 1.6
	p.gravity = Vector3(0, 0.08, 0)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_min = 0.8
	p.scale_max = 1.6
	p.scale_curve = _curve([Vector2(0, 0.35), Vector2(1, 1.6)])
	p.color_ramp = _ramp([Color(0.62, 0.56, 0.48, 0.0), Color(0.62, 0.56, 0.48, 0.42), Color(0.6, 0.56, 0.5, 0.0)], [0.0, 0.12, 1.0])
	d.process_material = p
	d.draw_pass_1 = _puff_quad(0.34)
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.visibility_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5, 2.5, 5))
	parent.add_child(d)
	d.finished.connect(d.queue_free)
	d.emitting = true

## A small cloud where something came down hard. at is in the space of `parent`.
static func puff(parent: Node3D, at: Vector3) -> void:
	var d := GPUParticles3D.new()
	d.amount = 9
	d.lifetime = 0.9
	d.one_shot = true
	d.explosiveness = 0.95
	d.position = at
	var p := ParticleProcessMaterial.new()
	p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.075
	p.emission_ring_inner_radius = 0.06
	p.emission_ring_height = 0.01
	p.direction = Vector3(0, 0.6, 1)
	p.spread = 70.0
	p.initial_velocity_min = 0.10
	p.initial_velocity_max = 0.28
	p.damping_min = 0.25
	p.damping_max = 0.4
	p.gravity = Vector3(0, 0.05, 0)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_curve = _curve([Vector2(0, 0.35), Vector2(1, 1.3)])
	p.color_ramp = _ramp([Color(0.66, 0.60, 0.52, 0.0), Color(0.66, 0.60, 0.52, 0.5), Color(0.6, 0.56, 0.5, 0.0)], [0.0, 0.1, 1.0])
	d.process_material = p
	d.draw_pass_1 = _puff_quad(0.085)
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	d.visibility_aabb = AABB(Vector3(-0.5, -0.1, -0.5), Vector3(1, 0.8, 1))
	parent.add_child(d)
	d.finished.connect(d.queue_free)
	d.emitting = true

## The glow of the works under the floor while the hatch is open.
static func furnace(parent: Node3D, at: Vector3, seconds: float) -> void:
	var o := OmniLight3D.new()
	o.light_color = Color("#FF8A2E")
	o.omni_range = 3.4
	o.light_energy = 0.0
	o.light_volumetric_fog_energy = 5.0
	o.position = at
	parent.add_child(o)
	var t := o.create_tween()
	t.tween_property(o, "light_energy", 6.0, seconds * 0.25).set_ease(Tween.EASE_OUT)
	t.tween_property(o, "light_energy", 0.0, seconds * 0.75).set_ease(Tween.EASE_IN)
	t.tween_callback(o.queue_free)

static func _puff_quad(size: float) -> QuadMesh:
	if _puff_material == null:
		_puff_material = StandardMaterial3D.new()
		_puff_material.albedo_texture = preload("res://station/textures/puff.png")
		_puff_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puff_material.vertex_color_use_as_albedo = true
		_puff_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_puff_material.billboard_keep_scale = true
		_puff_material.roughness = 1.0
		_puff_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_puff_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_puff_material.proximity_fade_enabled = true
		_puff_material.proximity_fade_distance = 0.12
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	q.material = _puff_material
	return q

static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 2.0
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t

static func _ramp(colours: Array, offsets: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.colors = PackedColorArray(colours)
	g.offsets = PackedFloat32Array(offsets)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t
