class_name Moods
extends RefCounted
## One Environment for the whole game, and how it changes from place to place.
## Dev scenes use make() too, so that a module looks the same alone as in the keep.

const KEEP := {"ambient": Color("#33425E"), "ambient_energy": 0.55, "fog": Color("#6F86A8"), "fog_density": 0.018, "fog_emission": Color("#0B1220"), "exposure": 1.0}
const STONE := Color("#6B5A48")      ## the light that walls of stone give back

## Browsers, and machines that are old, draw with OpenGL. That renderer has no mist with light in it, and no light that comes
## back from the walls. There the ambient light does the work of the walls, plain fog gives depth, and Haze shines round the lamps.
static func plain() -> bool:
	return _plain

static var _plain := RenderingServer.get_current_rendering_method() == "gl_compatibility"

## Whether the graphics chip can do the mist, for which many threads count in one picture. A virtual Mac cannot, and maybe others,
## and Godot does not leave the mist out then, but draws everything black that has light on it.
static func misty() -> bool:
	return _misty

static var _misty := _can_count()

## By name only: the engine for browsers does not know the class, and a script that says its name does not load there.
static func _can_count() -> bool:
	if not ClassDB.class_exists(&"RenderingDevice"):
		return false
	var chip: Object = RenderingServer.call(&"get_rendering_device")
	if chip == null:
		return false
	var number := func(what: StringName) -> int: return ClassDB.class_get_integer_constant(&"RenderingDevice", what)
	return chip.call(&"texture_is_format_supported_for_usage", number.call(&"DATA_FORMAT_R32_UINT"),
		number.call(&"TEXTURE_USAGE_STORAGE_BIT") | number.call(&"TEXTURE_USAGE_STORAGE_ATOMIC_BIT"))

## For counting without a display, before anything is built.
static func pretend() -> void:
	_plain = true

## A colour of something that adds light (BLEND_MODE_ADD), so that it looks the same with every renderer: see plain.gdshaderinc.
static func added(c: Color) -> Color:
	if not plain():
		return c
	var light := c.srgb_to_linear()
	var out := Color(0, 0, 0, c.a)
	for i in 3:
		var u := pow(light[i], 0.65)
		out[i] = u / (0.92 * u + 0.747)
	return out

static func make(mood: Dictionary = KEEP) -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#05070B")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_white = 6.0
	e.glow_enabled = true
	e.glow_intensity = 0.7
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 1.1
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	tune(e)
	e.ssao_radius = 1.2
	e.ssao_intensity = 2.2
	e.volumetric_fog_length = 40.0
	e.volumetric_fog_anisotropy = 0.35
	e.volumetric_fog_ambient_inject = 0.15
	# Mist takes its share from the sky unless told otherwise, and then the moon hangs as a pale patch inside every room.
	e.ambient_light_sky_contribution = 0.0
	e.fog_enabled = plain()
	e.fog_sky_affect = 0.0
	e.fog_sun_scatter = 0.0
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.0 if plain() else 1.08     # without mist in the way brick and red wood glare
	set_mood(e, mood)
	Haze.begin()
	Thrift.begin()
	return e

## What the quality decides about the air.
static func tune(e: Environment) -> void:
	e.ssao_enabled = Settings.quality >= (2 if plain() else 1)
	e.ssil_enabled = Settings.quality >= 2
	e.volumetric_fog_enabled = Settings.quality >= 1 and misty()

static func set_mood(e: Environment, mood: Dictionary, seconds := 0.0, owner: Node = null) -> void:
	var m := KEEP.merged(mood, true)
	var values := {"ambient_light_color": m["ambient"], "ambient_light_energy": m["ambient_energy"], "volumetric_fog_albedo": m["fog"], "volumetric_fog_density": m["fog_density"], "volumetric_fog_emission": m["fog_emission"], "tonemap_exposure": m["exposure"]}
	# The share of a lamp's light that air of this density sends to the eye.
	var mist := (m["fog"] as Color).srgb_to_linear()
	mist = mist.lerp(Color.WHITE * mist.get_luminance(), 0.5) * float(m["fog_density"]) * 0.4
	if plain():
		var fog: Color = m["fog"]
		var stone: float = m.get("stone", 0.0)       # how much of what one sees are bare walls in the light of lamps
		values["ambient_light_color"] = (m["ambient"] as Color).lerp(fog, 0.2).lerp(STONE, stone)
		values["ambient_light_energy"] = m["ambient_energy"] * 1.25
		values["tonemap_exposure"] = m["exposure"] * lerpf(1.08, 0.88, stone)
		values["fog_light_color"] = fog
		values["fog_light_energy"] = 0.12
		values["fog_density"] = m["fog_density"] * 0.45
	if seconds <= 0.0 or owner == null:
		for k: String in values:
			e.set(k, values[k])
		if plain():
			Haze.air = mist
		return
	var t := owner.create_tween().set_parallel()
	if plain():
		t.tween_method(func(c: Color) -> void: Haze.air = c, Haze.air, mist, seconds)
	for k: String in values:
		t.tween_property(e, k, values[k], seconds)
