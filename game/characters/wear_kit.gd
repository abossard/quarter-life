class_name WearKit
extends RefCounted
## Materials and hard parts of what people wear and sit in. The models carry only names (see tools/characters/models.py);
## "accent" and "strap" are filled in with a colour. Everything is made once and shared.

const DIR := "res://characters/wear/"
const STRAP: Shader = preload("wear/strap.gdshader")
const CAP: Shader = preload("wear/cap.gdshader")

static var _surfaces := {}
static var _parts := {}          ## name -> [mesh, names of the surfaces]

static func surface(name: String, paint: Color) -> Material:
	var key := "%s|%s" % [name, paint.to_html()] if name in ["accent", "strap", "brim"] else name
	if _surfaces.has(key):
		return _surfaces[key]
	var m: Material
	match name:
		"accent": m = StationKit.aged("bench_frame", paint, paint.lightened(0.45))
		"strap": m = StationKit.aged("cloth", paint.darkened(0.25), paint)
		"leather": m = StationKit.aged("bakelite", Color("#3A2114"), Color("#7A5232"))
		"foam": m = Mats.plain(Color("#121214"), 1.0)
		"lens":
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color("#07140E")
			glass.roughness = 0.04
			glass.metallic_specular = 0.9
			glass.clearcoat_enabled = true
			glass.emission_enabled = true
			glass.emission = Color("#0E3B28")
			glass.emission_energy_multiplier = Mats.energy(0.35)
			m = glass
		"lamp": m = Mats.glow(Color("#FFE2B0"), 3.2)
		"brim":
			var film := StandardMaterial3D.new()
			film.albedo_color = Color(paint.darkened(0.12), 0.62)
			film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			film.cull_mode = BaseMaterial3D.CULL_DISABLED
			film.roughness = 0.12
			film.backlight_enabled = true
			film.backlight = paint * 0.6
			m = film
		_: m = StationKit.surface(name)
	_surfaces[key] = m
	return m

## Woven cloth in the colour of a harness, with another colour along its edges.
static func strap(paint: Color, edge: Color, along := 1.0, band := false) -> ShaderMaterial:
	var key := "strap|%s|%s|%.1f|%s" % [paint.to_html(), edge.to_html(), along, band]
	if not _surfaces.has(key):
		var m := ShaderMaterial.new()
		m.shader = STRAP
		m.set_shader_parameter("paint", paint.darkened(0.14))
		m.set_shader_parameter("edge", edge.darkened(0.08))
		m.set_shader_parameter("along", along)
		m.set_shader_parameter("band", band)
		_surfaces[key] = m
	return _surfaces[key]

## Cloth of a cap: its crown with the seams, or its peak.
static func cap(paint: Color, crown: bool) -> ShaderMaterial:
	var key := "cap|%s|%s" % [paint.to_html(), crown]
	if not _surfaces.has(key):
		var m := ShaderMaterial.new()
		m.shader = CAP
		m.set_shader_parameter("paint", paint.darkened(0.16 if crown else 0.55))
		m.set_shader_parameter("crown", crown)
		_surfaces[key] = m
	return _surfaces[key]

## One node of a model as a MeshInstance3D of its own, in colour.
static func part(model: String, name: String, paint: Color) -> MeshInstance3D:
	var key := model + "/" + name
	if not _parts.has(key):
		var root := (load(model) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var names := PackedStringArray()
			for i in mi.mesh.get_surface_count():
				names.append((mi.mesh.surface_get_material(i) as Material).resource_name)
			_parts[model + "/" + mi.name] = [mi.mesh, names]
		root.free()
	var made := MeshInstance3D.new()
	made.name = name
	made.mesh = _parts[key][0]
	for i in made.mesh.get_surface_count():
		made.set_surface_override_material(i, surface(_parts[key][1][i], paint))
	return made
