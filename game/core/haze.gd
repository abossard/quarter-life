class_name Haze
extends Node3D
## Mist that the lamps light up, for the renderer of browsers, which has none of its own (see Moods.plain()). Every lamp gets a
## ball or a cone of shining air, all of them in two draw calls, and only the ones that matter most. Moods.make() starts it;
## from then on it finds every lamp by itself. A lamp says how much it takes part as ever: light_volumetric_fog_energy.

const MOST: Array[int] = [5, 9, 14]      ## balls and cones at the same time, by Settings.quality
const REACH := 0.75                      ## of what the lamp reaches; the rest is too thin to see
const LONGEST := 30.0
const LOOK_ROUND := 14                   ## frames between two looks at all the lamps of the castle

static var _material: ShaderMaterial
static var _one: Haze

var _lamps: Array[Light3D] = []          ## all there are
var _close: Array[Light3D] = []          ## those that burn and could be seen from here
var _balls := MultiMesh.new()
var _cones := MultiMesh.new()
var _tick := 0

static func begin() -> void:
	if not Moods.plain() or is_instance_valid(_one):
		return
	_one = Haze.new()
	_one.name = "Haze"
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_one)

## How thick the mist is, times its colour. Moods sets it.
static var air: Color:
	set(to):
		air = to
		material().set_shader_parameter("air", Vector3(to.r, to.g, to.b))

static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://core/haze.gdshader")
		# Before everything else that is transparent: it has no place in the order from far to near.
		_material.render_priority = -10
	return _material

func _init() -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.04
	ball.height = 2.08
	ball.radial_segments = 14
	ball.rings = 7
	# The tip at the origin, the open end at -Z.
	var cone := MeshKit.new()
	cone.push(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
	cone.lathe(material(), PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.05, 1.0), Vector2(0.0, 1.25)]), 14)
	for m: Array in [[_balls, ball], [_cones, cone.bake()]]:
		var mm: MultiMesh = m[0]
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = m[1]
		mm.instance_count = MOST[2]
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-200, -200, -200), Vector3(400, 400, 400))
		mi.top_level = true
		add_child(mi)

func _ready() -> void:
	for l: Light3D in get_tree().root.find_children("*", "Light3D", true, false):
		_take(l)
	get_tree().node_added.connect(_take)

## Not those of the small worlds in which portraits are taken. A lamp that is put somewhere else comes by twice.
func _take(node: Node) -> void:
	if (node is OmniLight3D or node is SpotLight3D) and node.get_viewport() == get_viewport() and not _lamps.has(node):
		_lamps.append(node)

func _process(_delta: float) -> void:
	_tick += 1
	var cam := get_viewport().get_camera_3d()
	if cam == null or _tick % 2 == 0:
		return
	if _tick % LOOK_ROUND == 1:
		_look_round(cam.global_position)
	_draw(cam)

func _look_round(eye: Vector3) -> void:
	_close.clear()
	for i in range(_lamps.size() - 1, -1, -1):
		var l: Variant = _lamps[i]
		if not is_instance_valid(l):
			_lamps.remove_at(i)
			continue
		var lamp: Light3D = l
		var reach := _reach(lamp)
		if lamp.light_volumetric_fog_energy < 0.05 or not lamp.is_inside_tree() or not lamp.is_visible_in_tree():
			continue
		var away := lamp.global_position.distance_to(eye)
		if reach < 2.5 or away > reach + 45.0 or (lamp.distance_fade_enabled and away > lamp.distance_fade_begin + lamp.distance_fade_length):
			continue
		_close.append(lamp)

func _draw(cam: Camera3D) -> void:
	var eye := cam.global_position
	var ahead := -cam.global_basis.z
	var list: Array[Array] = []
	for l: Variant in _close:
		if not is_instance_valid(l):
			continue
		var lamp: Light3D = l
		if lamp.light_energy <= 0.01 or not lamp.is_inside_tree() or not lamp.is_visible_in_tree():
			continue
		var reach := minf(_reach(lamp), LONGEST) * REACH
		var to := lamp.global_position - eye
		if to.dot(ahead) < -reach:
			continue
		var away := to.length()
		var strength := lamp.light_energy * lamp.light_volumetric_fog_energy
		if lamp.distance_fade_enabled:
			strength *= clampf(1.0 - (away - lamp.distance_fade_begin) / maxf(lamp.distance_fade_length, 0.01), 0.0, 1.0)
		if strength > 0.02:
			list.append([strength * lamp.light_color.get_luminance() * reach / maxf(away, reach * 0.5), lamp, strength, reach])
	var most := MOST[clampi(Settings.quality, 0, 2)]
	if list.size() > most:
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var balls := 0
	var cones := 0
	for i in mini(list.size(), most):
		var lamp: Light3D = list[i][1]
		var reach: float = list[i][3]
		var strength: float = list[i][2]
		# The last of those shown fade out, so that none is seen to go when another takes its place.
		if list.size() > most and i >= most - 3:
			strength *= clampf((float(list[i][0]) / maxf(list[most][0], 0.0001) - 1.0) * 3.0, 0.0, 1.0)
		if lamp is SpotLight3D:
			var angle := deg_to_rad((lamp as SpotLight3D).spot_angle)
			var wide := tan(angle) * reach
			_cones.set_instance_transform(cones, Transform3D(lamp.global_basis.orthonormalized() * Basis.from_scale(Vector3(wide, wide, reach)), lamp.global_position))
			_cones.set_instance_color(cones, lamp.light_color.srgb_to_linear())
			_cones.set_instance_custom_data(cones, Color(cos(angle), strength, 0, 0))
			cones += 1
		else:
			_balls.set_instance_transform(balls, Transform3D(Basis.from_scale(Vector3.ONE * reach), lamp.global_position))
			_balls.set_instance_color(balls, lamp.light_color.srgb_to_linear())
			_balls.set_instance_custom_data(balls, Color(2.0, strength, 0, 0))
			balls += 1
	_balls.visible_instance_count = balls
	_cones.visible_instance_count = cones

## Mist that lies on the floor, as a FogVolume does it elsewhere. shine: its colour in the light of the lamps near it.
static func bank(at: Vector3, size: Vector3, shine: Color, density: float) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var m := ShaderMaterial.new()
	m.shader = preload("res://core/mist_bank.gdshader")
	m.render_priority = -9
	m.set_shader_parameter("shine", shine)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("density", density)
	var mi := MeshInstance3D.new()
	mi.name = "Mist"
	mi.mesh = box
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	return mi

static func _reach(l: Light3D) -> float:
	return (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range if l is SpotLight3D else 0.0
