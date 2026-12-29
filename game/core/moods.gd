class_name Moods
extends RefCounted
## One Environment for the whole game, and how it changes from place to place.
## Dev scenes use make() too, so that a module looks the same alone as in the keep.

const KEEP := {"ambient": Color("#33425E"), "ambient_energy": 0.55, "fog": Color("#6F86A8"), "fog_density": 0.018, "fog_emission": Color("#0B1220"), "exposure": 1.0}

## Browsers, and machines that are old, draw with OpenGL. That renderer has no mist with light in it, and no light that comes
## back from the walls, so there the ambient light does the work of both, and plain fog gives depth.
static func plain() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"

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
	e.ssao_enabled = Settings.quality >= 1
	e.ssao_radius = 1.2
	e.ssao_intensity = 2.2
	e.ssil_enabled = Settings.quality >= 2
	e.volumetric_fog_enabled = Settings.quality >= 1
	e.volumetric_fog_length = 40.0
	e.volumetric_fog_anisotropy = 0.35
	e.volumetric_fog_ambient_inject = 0.15
	e.fog_enabled = plain()
	e.fog_sky_affect = 0.0
	e.fog_sun_scatter = 0.0
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 1.08
	set_mood(e, mood)
	return e

static func set_mood(e: Environment, mood: Dictionary, seconds := 0.0, owner: Node = null) -> void:
	var m := KEEP.merged(mood, true)
	var values := {"ambient_light_color": m["ambient"], "ambient_light_energy": m["ambient_energy"], "volumetric_fog_albedo": m["fog"], "volumetric_fog_density": m["fog_density"], "volumetric_fog_emission": m["fog_emission"], "tonemap_exposure": m["exposure"]}
	if plain():
		var fog: Color = m["fog"]
		values["ambient_light_color"] = (m["ambient"] as Color).lerp(fog, 0.25)
		values["ambient_light_energy"] = m["ambient_energy"] * 2.4
		values["tonemap_exposure"] = m["exposure"] * 1.25
		values["fog_light_color"] = fog
		values["fog_light_energy"] = 0.12
		values["fog_density"] = m["fog_density"] * 0.45
	if seconds <= 0.0 or owner == null:
		for k: String in values:
			e.set(k, values[k])
		return
	var t := owner.create_tween().set_parallel()
	for k: String in values:
		t.tween_property(e, k, values[k], seconds)
