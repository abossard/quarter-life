class_name Mats
extends RefCounted
## PBR materials from assets/materials, world-space triplanar so geometry needs no UVs. Cached and shared.

static var _cache := {}

## id is a folder in assets/materials. metres is the size of one texture tile.
static func get_mat(id: String, metres := 2.0, tint := Color.WHITE, roughness := 1.0) -> ORMMaterial3D:
	var key := "%s|%.2f|%s|%.2f" % [id, metres, tint.to_html(), roughness]
	if _cache.has(key):
		return _cache[key]
	var m := ORMMaterial3D.new()
	var dir := "res://assets/materials/%s/" % id
	m.albedo_texture = load(dir + "diff.webp")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(dir + "nor.webp")
	if ResourceLoader.exists(dir + "arm.webp"):
		m.orm_texture = load(dir + "arm.webp")
		m.ao_enabled = true
	m.roughness = roughness
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m

## For emission_energy_multiplier. The renderer of browsers multiplies in the curve of a screen, where 4 times is 20 times the
## light: see plain.gdshaderinc.
static func energy(times: float) -> float:
	return pow(maxf(times, 0.0), 1.0 / 2.3) if Moods.plain() else times

static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var key := "glow|%s|%.2f" % [color.to_html(), energy]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color * 0.2
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = Mats.energy(energy)
	_cache[key] = m
	return m

static func plain(color: Color, roughness := 0.7, metallic := 0.0) -> StandardMaterial3D:
	var key := "plain|%s|%.2f|%.2f" % [color.to_html(), roughness, metallic]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	_cache[key] = m
	return m
