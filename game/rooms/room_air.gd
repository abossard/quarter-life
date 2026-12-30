class_name RoomAir
extends Node
## Light and air of one room on top of what its theme does: brightness, warmth and fog of its look, the light-out while a
## theme changes, and the night when everybody sleeps.
##
## Themes write the energy of their lamps whenever they like, many of them on every frame. So this runs after them: a value
## that is not the one it wrote itself is the theme's, and that times the factor of the room is what shines.

const WARM := Color(1.0, 0.76, 0.5)
const COLD := Color(0.62, 0.82, 1.0)
const MOONLIT := Color(0.5, 0.68, 1.0)
const NIGHT_LAMPS := 0.2         ## of a lamp at night
const NIGHT_BLUE := Color("#6288C4")
const LAST := 100                ## process priority

## What the look asks for. The lamps are on their way there.
var brightness := 1.0
var warmth := 0.0
var fog := 1.0
var is_night := false

## As shown now.
var lit := 1.0
var tint := Color.WHITE
var night := 0.0
var out := 0.0                   ## 0 as usual … 1 light-out
var _shown := -1.0               ## of the cones

var _lamps := {}                 ## Light3D -> [own energy, own colour, written energy, written colour]
var _cones := {}                 ## MeshInstance3D -> own strength: the visible light under a lamp
var _fades := {}

func _init() -> void:
	name = "Air"
	process_priority = LAST

## Takes over every lamp under a node.
func adopt(root: Node) -> void:
	for l: Light3D in root.find_children("*", "Light3D", true, false):
		_lamps[l] = [l.light_energy, l.light_color, l.light_energy, l.light_color]
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as ShaderMaterial
		if m and m.shader.resource_path.ends_with("/cone.gdshader"):
			_cones[mi] = m.get_shader_parameter("strength")
	_shown = -1.0
	_shine()

func take(look: Dictionary, seconds: float) -> void:
	brightness = look["brightness"]
	warmth = look["warmth"]
	fog = look["fog"]
	_fade("lit", brightness, seconds)
	_fade("tint", _tint_of(warmth), seconds)

func set_night(on: bool, seconds: float) -> void:
	is_night = on
	_fade("night", 1.0 if on else 0.0, seconds)

func set_out(level: float) -> void:
	out = level
	_shine()

## What becomes of a theme's mood. These are the goals; the environment has its own way of getting there.
func mood_of(own: Dictionary) -> Dictionary:
	var m := Moods.KEEP.merged(own, true)
	var t := _tint_of(warmth)
	m["ambient"] = _times(m["ambient"], t)
	m["ambient_energy"] *= lerpf(1.0, brightness, 0.85)
	m["exposure"] *= pow(brightness, 0.4)
	m["fog"] = _times(m["fog"], t)
	m["fog_density"] *= fog
	m["fog_emission"] = (m["fog_emission"] as Color) * lerpf(1.0, fog, 0.5)
	if is_night:
		# The lamps go down and the moon comes up. Whoever walks through must still see where the desks stand.
		m["ambient"] = (m["ambient"] as Color).lerp(NIGHT_BLUE, 0.85)
		m["ambient_energy"] *= 1.25
		m["exposure"] *= 0.92
		m["fog"] = (m["fog"] as Color).lerp(MOONLIT, 0.6)
	return m

## Of the lamps, against what the theme has.
func brightness_now() -> float:
	return lit * lerpf(1.0, NIGHT_LAMPS, night) * pow(1.0 - out, 2.0)

func _process(_delta: float) -> void:
	_shine()

func _fade(what: String, to: Variant, seconds: float) -> void:
	if _fades.has(what):
		(_fades[what] as Tween).kill()
		_fades.erase(what)
	if seconds <= 0.0 or not is_inside_tree():
		set(what, to)
		_shine()
		return
	var t := create_tween()
	t.tween_property(self, what, to, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fades[what] = t

func _shine() -> void:
	var energy := brightness_now()
	var colour := tint.lerp(MOONLIT, night * 0.6)
	for l: Variant in _lamps.keys():
		if not is_instance_valid(l):
			_lamps.erase(l)
			continue
		var lamp: Light3D = l
		var was: Array = _lamps[lamp]
		if lamp.light_energy != was[2]:
			was[0] = lamp.light_energy
		if lamp.light_color != was[3]:
			was[1] = lamp.light_color
		lamp.light_energy = was[0] * energy
		lamp.light_color = _times(was[1], colour)
		was[2] = lamp.light_energy
		was[3] = lamp.light_color
	if energy == _shown:
		return
	_shown = energy
	for mi: Variant in _cones.keys():
		if is_instance_valid(mi):
			((mi as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("strength", _cones[mi] * energy)
		else:
			_cones.erase(mi)

## Changes the hue and leaves the strength of the light alone.
static func _tint_of(w: float) -> Color:
	return Color.WHITE.lerp(WARM if w > 0.0 else COLD, absf(w))

static func _times(a: Color, b: Color) -> Color:
	var c := a * b
	var k := a.get_luminance() / maxf(c.get_luminance(), 0.001)
	return Color(minf(c.r * k, 1.0), minf(c.g * k, 1.0), minf(c.b * k, 1.0), a.a)
