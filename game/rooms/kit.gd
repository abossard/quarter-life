class_name RoomKit
extends RefCounted
## What the shell and the themes build with: materials for turned and moving parts, prop placement, letters, lamps, fire.

const CINZEL := "res://assets/fonts/Cinzel.ttf"
const RAJDHANI := "res://assets/fonts/Rajdhani-Bold.ttf"
const VT323 := "res://assets/fonts/VT323.ttf"

static var _mats := {}
static var _parts := {}
static var _shaders := {}
static var _textures := {}

# --- materials ---------------------------------------------------------------

## Like Mats.get_mat, but with the UVs of MeshBatch (metres, u along the grain) in place of world space. For woodwork, and
## for everything that moves: a world-space texture would swim over it.
static func uv_mat(id: String, metres := 2.0, tint := Color.WHITE, roughness := 1.0) -> ORMMaterial3D:
	var key := "uv|%s|%.2f|%s|%.2f" % [id, metres, tint.to_html(), roughness]
	if not _mats.has(key):
		var m: ORMMaterial3D = Mats.get_mat(id, metres, tint, roughness).duplicate()
		m.uv1_triplanar = false
		m.uv1_world_triplanar = false
		_mats[key] = m
	return _mats[key]

static func oak(tint := Color("#8A6A4C")) -> ORMMaterial3D:
	return uv_mat("dark_wooden_planks", 2.2, tint, 0.8)

static func metal(color: Color, roughness := 0.35, metallic := 0.85) -> StandardMaterial3D:
	return Mats.plain(color, roughness, metallic)

static func brass() -> StandardMaterial3D:
	return metal(Color("#B98A3E"), 0.3, 0.9)

static func old_brass() -> StandardMaterial3D:
	return metal(Color("#7A5A2C"), 0.42, 0.85)

static func copper() -> StandardMaterial3D:
	return metal(Color("#B4623A"), 0.32, 0.9)

static func iron() -> StandardMaterial3D:
	return metal(Color("#26282B"), 0.55, 0.7)

static func glass(tint := Color(0.75, 0.9, 0.95, 0.12), roughness := 0.05) -> StandardMaterial3D:
	var key := "glass|%s|%.2f" % [tint.to_html(), roughness]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = tint
		m.roughness = roughness
		m.metallic_specular = 0.8
		m.rim_enabled = true
		m.rim = 0.6
		m.rim_tint = 0.3
		m.cull_mode = BaseMaterial3D.CULL_BACK
		_mats[key] = m
	return _mats[key]

## A new material each time: its parameters belong to one room.
static func shader(file: String, params := {}) -> ShaderMaterial:
	if not _shaders.has(file):
		_shaders[file] = load("res://rooms/shaders/%s.gdshader" % file)
	var m := ShaderMaterial.new()
	m.shader = _shaders[file]
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

static func normal_map(id: String) -> Texture2D:
	return load("res://assets/materials/%s/nor.webp" % id)

# --- props -------------------------------------------------------------------

## Places a prop with its lowest point on pos.
static func put(parent: Node3D, id: String, pos: Vector3, yaw_deg := 0.0, collide := "", scale := 1.0) -> Node3D:
	var p := Props.make(id, collide, true)
	parent.add_child(p)
	p.position = pos
	p.rotation.y = deg_to_rad(yaw_deg)
	p.scale = Vector3.ONE * scale
	return p

## One piece out of a prop that is a set (pipes, bottles, sconces), with its origin where the modeller put it.
static func part(id: String, piece: String) -> MeshInstance3D:
	if not _parts.has(id):
		var meshes := {}
		var root: Node = (load("res://assets/props/%s/%s.gltf" % [id, id]) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			meshes[str(mi.name)] = mi.mesh
		root.free()
		_parts[id] = meshes
	var out := MeshInstance3D.new()
	out.name = piece
	out.mesh = _parts[id][piece]
	return out

static func put_part(parent: Node3D, id: String, piece: String, pos: Vector3, yaw_deg := 0.0, scale := 1.0) -> MeshInstance3D:
	var mi := part(id, piece)
	parent.add_child(mi)
	mi.position = pos
	mi.rotation.y = deg_to_rad(yaw_deg)
	mi.scale = Vector3.ONE * scale
	return mi

static func collider(parent: Node3D, center: Vector3, size: Vector3, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	body.position = center
	body.rotation.y = yaw
	return body

## Small things need no shadow of their own.
static func no_shadow(node: Node) -> void:
	for g: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# --- light -------------------------------------------------------------------

static func omni(parent: Node3D, pos: Vector3, color: Color, energy: float, reach: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.omni_range = reach
	l.omni_attenuation = 1.4
	_light(l, parent, pos, color, energy, shadow)
	return l

static func spot(parent: Node3D, pos: Vector3, look: Vector3, color: Color, energy: float, reach: float, angle: float, shadow := false) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.spot_range = reach
	l.spot_angle = angle
	l.spot_angle_attenuation = 0.8
	l.spot_attenuation = 1.0
	_light(l, parent, pos, color, energy, shadow)
	var dir := (look - pos).normalized()
	l.basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.BACK)
	return l

static func _light(l: Light3D, parent: Node3D, pos: Vector3, color: Color, energy: float, shadow: bool) -> void:
	l.light_color = color
	l.light_energy = energy
	if shadow:
		Shades.wish(l)
	l.shadow_bias = 0.04
	l.shadow_normal_bias = 1.2
	l.shadow_blur = 1.4
	l.light_specular = 0.6
	parent.add_child(l)
	l.position = pos

## The pattern that a leaded window throws on the floor.
static func window_gobo() -> Texture2D:
	if not _textures.has("gobo"):
		var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
		for y in 128:
			for x in 128:
				var p := Vector2(x - 63.5, y - 63.5) / 64.0
				var on := 0.0
				if absf(p.x) < 0.42 and p.y < 0.85 and p.y > -0.85 + maxf(0.0, absf(p.x) - 0.05) * 0.9:
					var f := Vector2(p.x / 0.14 + p.y / 0.2, p.x / 0.14 - p.y / 0.2)
					var d := maxf(absf(f.x - floorf(f.x) - 0.5), absf(f.y - floorf(f.y) - 0.5))
					on = 1.0 - smoothstep(0.38, 0.47, d) * 0.85
				img.set_pixel(x, y, Color(on, on, on))
		img.generate_mipmaps()
		_textures["gobo"] = ImageTexture.create_from_image(img)
	return _textures["gobo"]

## Dust that hangs in the light of a box-shaped volume.
static func dust(parent: Node3D, box: AABB, count: int, color := Color(1.0, 0.85, 0.6, 0.5)) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.visibility_aabb = AABB(-box.size * 0.5 - Vector3.ONE, box.size + Vector3.ONE * 2.0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = box.size * 0.5
	m.gravity = Vector3(0, -0.012, 0)
	m.initial_velocity_min = 0.01
	m.initial_velocity_max = 0.06
	m.spread = 180.0
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.12
	m.turbulence_noise_scale = 2.0
	m.scale_min = 0.5
	m.scale_max = 1.6
	m.color_ramp = fade_ramp()
	p.process_material = m
	p.draw_pass_1 = _speck(color, 0.011)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.position = box.get_center()
	return p

## Glowing bits that fly up from a fire.
static func sparks(parent: Node3D, pos: Vector3, spread: Vector3, count: int, rise: float, color := Color("#FF9A3C")) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = 2.6
	p.randomness = 0.6
	p.visibility_aabb = AABB(Vector3(-2, -0.5, -2), Vector3(4, 5, 4))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = spread
	m.direction = Vector3.UP
	m.spread = 22.0
	m.initial_velocity_min = rise * 0.4
	m.initial_velocity_max = rise
	m.gravity = Vector3(0, 0.15, 0)
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.2
	m.turbulence_noise_scale = 1.6
	m.scale_min = 0.5
	m.scale_max = 1.4
	m.color_ramp = fade_ramp()
	p.process_material = m
	p.draw_pass_1 = _speck(color * 5.0, 0.016)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.position = pos
	return p

static func fade_ramp() -> GradientTexture1D:
	if not _textures.has("fade"):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		var t := GradientTexture1D.new()
		t.gradient = g
		_textures["fade"] = t
	return _textures["fade"]

## A soft round dot, white on transparent.
static func dot() -> Texture2D:
	if not _textures.has("dot"):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_textures["dot"] = t
	return _textures["dot"]

static func _speck(color: Color, size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = dot()
	m.albedo_color = Moods.added(color)
	m.disable_receive_shadows = true
	q.material = m
	return q

## A soft light spill on a surface or round a lamp, for halos that need no real light. Faces +Z.
static func halo(parent: Node3D, pos: Vector3, size: Vector2, color: Color, billboard := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Halo"
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_fog = Moods.plain()
	m.albedo_texture = dot()
	m.albedo_color = Moods.added(color)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = pos
	return mi

## Many flames in one draw call. Each entry is [position of the wick, width, height].
static func flames(parent: Node3D, list: Array, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.center_offset = Vector3(0, 0.5, 0)
	mm.mesh = q
	mm.instance_count = list.size()
	for i in list.size():
		var f: Array = list[i]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(f[1], f[2], f[1])), f[0]))
		mm.set_instance_custom_data(i, Color(fposmod(i * 0.618, 1.0), 0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## A seven-armed brass candelabrum with its candles lit.
static func candelabrum(parent: Node3D, pos: Vector3, yaw_deg: float, mat: ShaderMaterial, scale := 1.0) -> void:
	var stand := put_part(parent, "brass_candleholders", "brass_candleholder_03", pos, yaw_deg, scale)
	var list: Array = []
	for tip: Vector3 in [Vector3(0, 0.835, 0), Vector3(-0.095, 0.758, 0.15), Vector3(0.092, 0.756, 0.156), Vector3(-0.092, 0.756, -0.157), Vector3(0.085, 0.756, -0.152), Vector3(0.164, 0.75, 0), Vector3(-0.166, 0.75, 0)]:
		list.append([tip - Vector3(0, 0.012, 0), 0.05, 0.1])
	flames(stand, list, mat)

static func flame_mat(energy := 3.0, speed := 1.4, detail := 2.2) -> ShaderMaterial:
	return shader("flame", {"energy": energy, "speed": speed, "detail": detail})

# --- letters and signs -------------------------------------------------------

## Solid letters, centred on pos and readable from +Z. They shrink to fit max_width.
static func letters(parent: Node3D, text: String, pos: Vector3, height: float, mat: Material, font := RAJDHANI, max_width := 0.0, depth := 0.02) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var t := TextMesh.new()
	t.text = text
	t.font = load(font)
	t.font_size = 64
	t.pixel_size = height / 46.0
	t.depth = depth
	t.curve_step = 1.5
	mi.mesh = t
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if max_width > 0.0:
		var w := t.get_aabb().size.x
		if w > max_width:
			mi.scale = Vector3(max_width / w, max_width / w, 1.0)
	parent.add_child(mi)
	mi.position = pos
	return mi

## An enamel sign: a plate with bolts and one or more lines. Lines are [text, height, Color, font].
## Both sides carry the text when double is true. Returns a node whose origin is the middle of the plate.
static func sign(parent: Node3D, pos: Vector3, size: Vector2, plate: Color, lines: Array, double := false) -> Node3D:
	var root := Node3D.new()
	root.name = "Sign"
	parent.add_child(root)
	root.position = pos
	var b := MeshBatch.new()
	b.box(Mats.plain(plate, 0.42, 0.25), Vector3.ZERO, Vector3(size.x, size.y, 0.024), 0.006)
	var steel := metal(Color("#8C8F92"), 0.4)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			b.cylinder(steel, Vector3(sx * (size.x * 0.5 - 0.035), sy * (size.y * 0.5 - 0.035), 0), 0.009, 0.034, 8, 0.0, Basis(Vector3.RIGHT, PI / 2))
	b.commit(root, "Plate", false)
	var total := 0.0
	for l: Array in lines:
		total += l[1]
	var gap := (size.y - total) / (lines.size() + 1.0)
	for face in (2 if double else 1):
		var side := Node3D.new()
		root.add_child(side)
		side.rotation.y = PI * face
		var y := size.y * 0.5
		for l: Array in lines:
			y -= gap + (l[1] as float) * 0.5
			var c: Color = l[2]
			letters(side, l[0], Vector3(0, y, 0.0125), l[1], sign_paint(c), l[3] if l.size() > 3 else RAJDHANI, size.x - 0.12, 0.004)
			y -= (l[1] as float) * 0.5
	return root

## Paint that can still be read in a dark corner.
static func sign_paint(c: Color) -> StandardMaterial3D:
	var key := "paint|" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.6
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = Mats.energy(0.22)
		_mats[key] = m
	return _mats[key]

## A chain between two points: twisted links would be thousands of triangles, so every link is a small flat hoop.
static func chain(b: MeshBatch, mat: Material, from: Vector3, to: Vector3, link := 0.07) -> void:
	var n := maxi(1, int(from.distance_to(to) / (link * 0.72)))
	var dir := (to - from).normalized()
	var side := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.UP).normalized()
	var other := dir.cross(side)
	for i in n:
		var c := from.lerp(to, (i + 0.5) / n)
		var w := side if i % 2 == 0 else other
		var path := PackedVector3Array()
		for k in 6:
			var a := TAU * k / 6.0
			path.append(c + dir * cos(a) * link * 0.5 + w * sin(a) * link * 0.28)
		b.tube(mat, path, link * 0.09, 4, true)

## A steel conduit with clamps along a polyline that hugs a wall.
static func conduit(b: MeshBatch, path: PackedVector3Array, radius := 0.022, mat: Material = null) -> void:
	var steel: Material = mat if mat else metal(Color("#6E7477"), 0.45, 0.75)
	b.tube(steel, path, radius, 8)
	for i in path.size() - 1:
		var n := int(path[i].distance_to(path[i + 1]) / 1.1)
		for k in range(1, n + 1):
			var p := path[i].lerp(path[i + 1], k / (n + 1.0))
			var d := (path[i + 1] - path[i]).normalized()
			b.beam(steel, p - d * 0.018, p + d * 0.018, radius * 2.9, radius * 2.9, 0.004)

## A toothed wheel in the xy plane: rim, spokes, hub.
static func gear(b: MeshBatch, mat: Material, center: Vector3, radius: float, teeth: int, width := 0.05, spokes := 5) -> void:
	var keep := b.xf
	b.xf = keep * Transform3D(Basis(Vector3.RIGHT, PI / 2), center)
	var rim := radius * 0.2
	b.lathe(mat, PackedVector2Array([Vector2(radius - rim, -width * 0.5), Vector2(radius, -width * 0.5), Vector2(radius, width * 0.5), Vector2(radius - rim, width * 0.5), Vector2(radius - rim, -width * 0.5)]), maxi(24, teeth))
	b.cylinder(mat, Vector3.ZERO, radius * 0.2, width * 1.5, 14, width * 0.2)
	b.xf = keep * Transform3D(Basis.IDENTITY, center)
	var tooth := TAU * radius / teeth * 0.5
	for i in teeth:
		var a := TAU * i / teeth
		var turn := Basis(Vector3.BACK, a)
		b.box(mat, turn * Vector3(radius + tooth * 0.4, 0, 0), Vector3(tooth * 1.0, tooth, width * 0.96), tooth * 0.2, turn)
	for i in spokes:
		var turn := Basis(Vector3.BACK, TAU * i / spokes)
		b.box(mat, turn * Vector3(radius * 0.5, 0, 0), Vector3(radius * 0.68, radius * 0.1, width * 0.7), 0.0, turn)
	b.xf = keep

## A heap of coals: `size` is its half width and half depth.
static func coals(b: MeshBatch, mat: Material, pos: Vector3, size: Vector2, count: int) -> void:
	b.lathe_at(Mats.plain(Color("#17130F"), 1.0), pos, PackedVector2Array([Vector2(minf(size.x, size.y) * 1.05, 0), Vector2(0, 0.03)]), 24)
	for i in count:
		# A sunflower's order fills the ellipse evenly, without a dice.
		var far := sqrt((i + 0.5) / count)
		var at := Vector3(cos(i * 2.4) * size.x, 0, sin(i * 2.4) * size.y) * far
		at.y = 0.03 + 0.11 * (1.0 - far * far) + 0.02 * sin(i * 5.1)
		b.xf = Transform3D(Basis.from_euler(Vector3(i * 1.7, i * 2.9, 0)), pos + at)
		b.sphere(mat, Vector3.ZERO, 0.07 + 0.03 * sin(i * 3.7), 7, 0.7)
	b.home()

## A glowing cone under a lamp. It opens downwards from pos.
static func light_cone(parent: Node3D, pos: Vector3, top: float, bottom: float, height: float, color: Color, strength := 0.2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Cone"
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.cap_top = false
	c.cap_bottom = false
	c.radial_segments = 28
	c.rings = 1
	mi.mesh = c
	mi.material_override = shader("cone", {"color": color, "strength": strength})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = pos - Vector3(0, height * 0.5, 0)
	return mi

## Another colour for one copy of a prop.
static func tint(prop: Node3D, color: Color, roughness := -1.0, metallic := -1.0) -> void:
	for mi: MeshInstance3D in prop.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i).duplicate() as BaseMaterial3D
			m.albedo_color = color
			if roughness >= 0.0:
				m.roughness = roughness
			if metallic >= 0.0:
				m.metallic = metallic
			mi.set_surface_override_material(i, m)

## The mark of the place: a quarter inside a ring. Faces +Z.
static func mark(parent: Node3D, pos: Vector3, radius: float, mat: Material, depth := 0.03) -> Node3D:
	var root := Node3D.new()
	root.name = "Mark"
	parent.add_child(root)
	root.position = pos
	var b := MeshBatch.new()
	b.ring(mat, Vector3(0, 0, depth * 0.5), radius * 0.92, radius * 0.075, Vector3.BACK, 40, 8)
	b.commit(root, "Ring", false)
	letters(root, "¼", Vector3(0, 0, depth * 0.5), radius * 1.15, mat, RAJDHANI, 0.0, depth)
	return root
