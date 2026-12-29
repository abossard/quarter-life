class_name SoftSprite
extends RefCounted
## Round, soft particle cards: dust, steam, motes, embers. One texture for all of them.

static var _dot: Texture2D
static var _cache := {}

static func dot() -> Texture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.35))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_dot = t
	return _dot

## glow > 0 gives additive specks that shine; 0 gives smoke that takes the light of the place.
static func quad(size: float, glow := 0.0) -> QuadMesh:
	var key := "%.3f|%.2f" % [size, glow]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = dot()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	if glow > 0.0:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_fog = true
		m.albedo_color = Moods.added(Color(glow, glow, glow, 1))
	else:
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 0.5
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	_cache[key] = q
	return q

## In quickly, out slowly.
static func fade(color: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(color, 0.0))
	g.set_color(1, Color(color, 0.0))
	g.add_point(0.2, color)
	g.add_point(0.6, Color(color, color.a * 0.6))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t
