class_name RoomChange
extends Node
## What one sees while a room takes another theme. The lights go, and with them the walls: desks and people sit in the dark
## on a surveyor's grid. When the new room stands, a wave runs through it from where the person is, and it is real.

const REACH := 21.0
static var _moves := RegEx.create_from_string("\\bVERTEX(\\.\\w+)?\\s*[-+*]?=[^=]")
var _void := ShaderMaterial.new()
var _air: RoomAir
var _calm := Settings.calm

func _init(air: RoomAir = null, ink := Color.ORANGE) -> void:
	name = "Change"
	_air = air
	_void.shader = preload("res://rooms/shaders/void.gdshader")
	_void.set_shader_parameter("ink", ink)

## Light-out over everything under these nodes. Await it.
func close(roots: Array[Node]) -> void:
	_cover(roots, true)
	var t := create_tween()
	if _calm:
		t.tween_method(_dim, 0.0, 1.0, 1.1).set_trans(Tween.TRANS_SINE)
	else:
		# The old lamps do not want to go.
		var was := 0.0
		for step: Array in [[0.8, 0.06], [0.25, 0.12], [0.95, 0.05], [0.55, 0.14], [1.0, 0.2]]:
			t.tween_method(_dim, was, step[0], step[1])
			was = step[0]
	await t.finished
	create_tween().tween_method(_draw_grid, 0.0, 0.6, 0.35)

## What has just been built starts out dark.
func hide_new(roots: Array[Node]) -> void:
	_cover(roots, false)

## The wave. from is a place in the world. Await it.
func open(from: Vector3, roots: Array[Node]) -> void:
	_void.set_shader_parameter("source", from)
	var seconds := 2.4 if _calm else 1.7
	var t := create_tween().set_parallel()
	t.tween_method(_draw_grid, 0.6, 1.0, 0.25)
	t.tween_method(func(w: float) -> void: _void.set_shader_parameter("wave", w), 0.0, REACH, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_method(_air.set_out, 1.0, 0.0, seconds * 0.8).set_delay(seconds * 0.1)
	t.tween_callback(_show_glow.bind(roots)).set_delay(seconds * 0.45)
	await t.finished
	for root in roots:
		for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			if g.material_overlay == _void:
				g.material_overlay = null
	_air.set_out(0.0)

func _draw_grid(strength: float) -> void:
	_void.set_shader_parameter("grid", strength)

func _dim(level: float) -> void:
	_void.set_shader_parameter("dark", level)
	_air.set_out(level)

## Solid things go under the void. Flames, halos, glass, dust and lettering have no surface to lay it on; they are put out.
func _cover(roots: Array[Node], late: bool) -> void:
	for root in roots:
		for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			if _is_airy(g):
				if g.visible:
					g.set_meta(&"out", true)
					if late:
						get_tree().create_timer(0.2).timeout.connect(g.hide)
					else:
						g.hide()
			else:
				g.material_overlay = _void

func _show_glow(roots: Array[Node]) -> void:
	for root in roots:
		for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			if g.has_meta(&"out"):
				g.remove_meta(&"out")
				g.show()

static func _is_airy(g: GeometryInstance3D) -> bool:
	if g is GPUParticles3D or g is CPUParticles3D or g is Label3D or g is SpriteBase3D:
		return true
	var m := g.material_override
	if m == null and g is MeshInstance3D and (g as MeshInstance3D).mesh and (g as MeshInstance3D).mesh.get_surface_count() > 0:
		m = (g as MeshInstance3D).get_active_material(0)
	if m is BaseMaterial3D:
		return (m as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or (m as BaseMaterial3D).billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED
	if m is ShaderMaterial and (m as ShaderMaterial).shader:
		# What moves its own points, like cloth in a draught, would stick out of the void.
		var code := (m as ShaderMaterial).shader.code
		return code.contains("ALPHA") or code.contains("blend_add") or _moves.search(code) != null
	return false
