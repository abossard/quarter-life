class_name LevelMats
extends RefCounted
## The keep's own materials: textures of `assets/materials` in the stone shader. Cached and shared, so that batches stay few.

const STONE := preload("res://level/shaders/stone.gdshader")
const STENCIL := preload("res://level/shaders/stencil.gdshader")
const GLASS := preload("res://level/shaders/glass.gdshader")
const FLAME := preload("res://level/shaders/flame.gdshader")

static var _cache := {}
static var _macro: Texture2D

## Soft noise that every shader here uses for patches, wear, clouds and fire.
static func macro() -> Texture2D:
	if _macro == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.seed = 25
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		_macro = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	return _macro

## opts: any uniform of stone.gdshader.
static func stone(id: String, metres := 2.0, tint := Color.WHITE, opts := {}) -> ShaderMaterial:
	var key := "%s|%.2f|%s|%s" % [id, metres, tint.to_html(), opts]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = STONE
	var dir := "res://assets/materials/%s/" % id
	m.set_shader_parameter("albedo_tex", load(dir + "diff.webp"))
	m.set_shader_parameter("normal_tex", load(dir + "nor.webp"))
	m.set_shader_parameter("orm_tex", load(dir + "arm.webp"))
	m.set_shader_parameter("macro_tex", macro())
	m.set_shader_parameter("metres", metres)
	m.set_shader_parameter("tint", tint)
	for k: String in opts:
		m.set_shader_parameter(k, opts[k])
	_cache[key] = m
	return m

static func wall() -> ShaderMaterial: return stone("castle_brick_01", 2.6, Color(0.74, 0.72, 0.73), {"recolor": 0.6, "grime": 0.9, "bump": 1.2})
static func ashlar() -> ShaderMaterial: return stone("medieval_blocks_05", 3.0, Color(0.70, 0.68, 0.67), {"recolor": 0.6, "grime": 0.9, "bump": 1.2})
static func trim() -> ShaderMaterial: return stone("concrete_wall_006", 2.2, Color(1.15, 1.12, 1.08), {"recolor": 0.4, "grime": 0.8, "bump": 0.8, "macro_amount": 0.45})
static func web() -> ShaderMaterial: return stone("old_stone_wall", 2.2, Color(0.74, 0.75, 0.80), {"recolor": 0.6, "grime": 0.6})
static func paving() -> ShaderMaterial: return stone("large_grey_tiles", 2.8, Color(0.62, 0.61, 0.63), {"damp": 0.9, "bump": 0.8})
static func paving_dark() -> ShaderMaterial: return stone("patterned_slate_tiles", 1.6, Color(1.3, 1.28, 1.26), {"damp": 0.8})
static func concrete() -> ShaderMaterial: return stone("hangar_concrete_floor", 3.0, Color(1.1, 1.08, 1.05), {"damp": 0.7})
static func iron(moves := false) -> ShaderMaterial: return stone("blue_metal_plate", 1.3, Color(0.085, 0.088, 0.095), {"recolor": 1.0, "metallic_add": 0.75, "rough": 0.8, "local_space": moves})
static func steel(moves := false) -> ShaderMaterial: return stone("blue_metal_plate", 1.5, Color(0.50, 0.52, 0.54), {"recolor": 1.0, "metallic_add": 0.5, "rough": 0.7, "local_space": moves})
static func brass(moves := false) -> ShaderMaterial: return stone("concrete_wall_006", 1.2, Color(0.72, 0.43, 0.14), {"recolor": 1.0, "metallic_add": 1.0, "rough": 0.42, "bump": 0.35, "local_space": moves})
static func copper() -> ShaderMaterial: return stone("green_metal_rust", 1.4, Color(0.62, 0.30, 0.17), {"recolor": 0.75, "metallic_add": 0.85, "rough": 0.6})
static func painted(color: Color, moves := false) -> ShaderMaterial: return stone("green_metal_rust", 1.6, color, {"recolor": 0.9, "metallic_add": 0.1, "rough": 0.8, "local_space": moves})
static func hazard(width := 0.16, moves := false) -> ShaderMaterial: return stone("blue_metal_plate", 1.2, Color(0.2, 0.2, 0.21), {"recolor": 1.0, "metallic_add": 0.4, "hazard": width, "local_space": moves})
static func grate() -> ShaderMaterial: return stone("metal_plate", 1.0, Color(0.5, 0.48, 0.46), {"recolor": 0.7, "metallic_add": 0.7, "rough": 0.8})
static func wood(moves := false) -> ShaderMaterial: return stone("medieval_wood", 1.4, Color(0.55, 0.42, 0.33), {"local_space": moves})
static func planks() -> ShaderMaterial: return stone("dark_wooden_planks", 1.6, Color(0.55, 0.45, 0.38), {})
static func roof() -> ShaderMaterial: return stone("grey_roof_tiles", 2.4, Color(0.42, 0.46, 0.55), {"rough": 0.8})
static func rubber() -> StandardMaterial3D: return Mats.plain(Color("#0E0F11"), 0.6)

## Heavy cloth in the colour of a session.
static func cloth(color: Color) -> ShaderMaterial:
	return stone("quatrefoil_jacquard_fabric", 0.7, color.lerp(Color(0.12, 0.10, 0.12), 0.35), {"recolor": 0.75, "macro_amount": 0.3, "local_space": true})

## Gilded letters: they catch light like brass and stay legible where there is none.
static func gilt() -> StandardMaterial3D:
	if not _cache.has("gilt"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.95, 0.66, 0.26)
		m.metallic = 0.55
		m.roughness = 0.38
		m.emission_enabled = true
		m.emission = Color(1.0, 0.58, 0.18)
		m.emission_energy_multiplier = Mats.energy(0.5)
		_cache["gilt"] = m
	return _cache["gilt"]

static func paint(color: Color, wear := 0.45, glow := 0.0) -> ShaderMaterial:
	var key := "paint|%s|%.2f|%.2f" % [color.to_html(), wear, glow]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = STENCIL
		m.set_shader_parameter("paint", color)
		m.set_shader_parameter("wear", wear)
		m.set_shader_parameter("glow", glow)
		m.set_shader_parameter("macro_tex", macro())
		_cache[key] = m
	return _cache[key]

static func window(accent: Color, sky := Color(0.30, 0.47, 0.80), energy := 1.6) -> ShaderMaterial:
	var key := "window|%s|%s|%.2f" % [accent.to_html(), sky.to_html(), energy]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = GLASS
		m.set_shader_parameter("accent", accent)
		m.set_shader_parameter("sky", sky)
		m.set_shader_parameter("energy", energy)
		m.set_shader_parameter("macro_tex", macro())
		_cache[key] = m
	return _cache[key]

## A material of its own, for a neon sign that is switched and flickers.
static func neon(color: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color * 0.25
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = Mats.energy(energy)
	return m
