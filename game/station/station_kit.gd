class_name StationKit
extends RefCounted
## Loads the models of this module and gives their surfaces real materials. The models carry only material names;
## the looks live here, shared, so that forty desks cost few materials.

const DIR := "res://station/"
const SHADER: Shader = preload("res://station/aged.gdshader")

## base, worn, roughness, worn roughness, metallic, worn metallic, wear, grime, tile
const AGED := {
	"shell": ["#C9BFA2", "#E6DEC8", 0.55, 0.5, 0.0, 0.0, 0.35, 0.6, 2.6],
	"shell_dark": ["#3B3A3A", "#77736C", 0.55, 0.45, 0.0, 0.0, 0.45, 0.5, 2.6],
	"plastic_dark": ["#1C1C1E", "#4C4A47", 0.5, 0.4, 0.0, 0.0, 0.4, 0.45, 4.0],
	"plastic_grey": ["#6F6E69", "#A8A59C", 0.6, 0.5, 0.0, 0.0, 0.4, 0.6, 3.0],
	"bakelite": ["#120E0C", "#4A3A2E", 0.22, 0.35, 0.0, 0.0, 0.35, 0.35, 6.0],
	"phone": ["#17110E", "#5A4636", 0.2, 0.35, 0.0, 0.0, 0.3, 0.3, 5.0],
	"rubber": ["#141414", "#2E2C2A", 0.85, 0.7, 0.0, 0.0, 0.3, 0.5, 6.0],
	"cable_grey": ["#77756F", "#9A978F", 0.75, 0.7, 0.0, 0.0, 0.2, 0.6, 6.0],
	"cable_orange": ["#B8500F", "#D8782F", 0.7, 0.7, 0.0, 0.0, 0.2, 0.5, 6.0],
	"iron": ["#2B2B2D", "#8A8178", 0.62, 0.38, 0.55, 0.9, 0.6, 0.55, 3.2],
	"steel": ["#8C8C8A", "#C9C7C2", 0.42, 0.28, 0.85, 1.0, 0.5, 0.45, 4.0],
	"chrome": ["#C4C6C8", "#E4E4E2", 0.16, 0.12, 1.0, 1.0, 0.3, 0.3, 5.0],
	"brass": ["#A6782F", "#F0CB7A", 0.36, 0.18, 0.95, 1.0, 0.7, 0.6, 4.5],
	"brass_plate": ["#4A3216", "#D9AE62", 0.46, 0.26, 0.6, 1.0, 0.6, 0.4, 3.0],
	"copper": ["#8E4A2A", "#E59A6C", 0.38, 0.2, 0.95, 1.0, 0.7, 0.6, 5.0],
	"horn": ["#B7B39F", "#6B4A34", 0.5, 0.8, 0.1, 0.4, 0.55, 0.65, 2.4],
	"hazard": ["#E8820F", "#C8B8A0", 0.5, 0.5, 0.0, 0.5, 0.4, 0.4, 5.0],
	"machine": ["#4F6357", "#A9A690", 0.5, 0.4, 0.25, 0.8, 0.55, 0.55, 2.4],
	"reel": ["#A8ABAD", "#E0E0DC", 0.24, 0.2, 0.95, 1.0, 0.4, 0.25, 6.0],
	"tape": ["#2A1710", "#4A2C1E", 0.32, 0.3, 0.0, 0.0, 0.1, 0.2, 6.0],
	"bench_top": ["#3E4A46", "#77807A", 0.45, 0.6, 0.0, 0.0, 0.45, 0.5, 1.6],
	"bench_frame": ["#6B7276", "#B4B0A6", 0.5, 0.4, 0.3, 0.85, 0.55, 0.6, 1.8],
	"key_light": ["#D8D0BA", "#EFE9DA", 0.6, 0.4, 0.0, 0.0, 0.2, 0.55, 7.0],
	"key_dark": ["#7C776C", "#A39E92", 0.6, 0.4, 0.0, 0.0, 0.2, 0.5, 7.0],
	"key_accent": ["#E8670C", "#F2A05A", 0.5, 0.4, 0.0, 0.0, 0.2, 0.4, 7.0],
	"sticky": ["#F2D84A", "#F2D84A", 0.9, 0.9, 0.0, 0.0, 0.0, 0.2, 7.0],
	"paper": ["#C4BDA8", "#D2CBB8", 0.92, 0.92, 0.0, 0.0, 0.0, 0.35, 4.0],
	"mug": ["#E3DDD0", "#C9BCA6", 0.22, 0.4, 0.0, 0.0, 0.1, 0.4, 6.0],
	"coffee": ["#170B05", "#170B05", 0.08, 0.08, 0.0, 0.0, 0.0, 0.0, 6.0],
	"binder_a": ["#20344E", "#7C8794", 0.6, 0.6, 0.0, 0.0, 0.5, 0.5, 3.0],
	"binder_b": ["#7A2318", "#B48878", 0.6, 0.6, 0.0, 0.0, 0.5, 0.5, 3.0],
	"binder_c": ["#2C2C2C", "#807A70", 0.6, 0.6, 0.0, 0.0, 0.5, 0.5, 3.0],
	"shade_green": ["#0C5A34", "#2F9A66", 0.12, 0.1, 0.0, 0.0, 0.1, 0.2, 5.0],
	"cloth": ["#27333F", "#4C5661", 0.95, 0.95, 0.0, 0.0, 0.35, 0.5, 5.0],
	"wood_oak": ["#4A2E18", "#94683C", 0.62, 0.5, 0.0, 0.0, 0.7, 0.6, 1.4],
}
const GLOW := {
	"lens_white": ["#FFE9C4", 0.5], "led_green": ["#4CFF8A", 2.5], "lamp_red": ["#FF3A20", 0.25],
}

static var _scenes := {}
static var _materials := {}
static var _merged := {}
static var noise: Texture2D = preload("res://station/textures/noise.png")

## A model with its materials. `tints` replaces materials by name for this copy only: {"shell": material}.
static func make(id: String, tints := {}) -> Node3D:
	if not _scenes.has(id):
		_scenes[id] = load(DIR + "models/%s.glb" % id)
	var root := (_scenes[id] as PackedScene).instantiate() as Node3D
	# The importer keeps the exporter's scene node; the parts are what matters.
	var holder := Node3D.new()
	holder.name = id
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.owner = null
		mi.get_parent().remove_child(mi)
		holder.add_child(mi)
		for i in mi.mesh.get_surface_count():
			var name := (mi.mesh.surface_get_material(i) as Material).resource_name
			mi.set_surface_override_material(i, tints[name] if tints.has(name) else surface(name))
	root.free()
	return holder

## A prop of many pieces (a chess set, a row of books) as one mesh with one surface per material, shared by all desks.
static func prop(id: String) -> Node3D:
	if not _merged.has(id):
		var root := Props.make(id, "", true)
		var by := {}
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var t := Transform3D.IDENTITY
			var n: Node3D = mi
			while n != root:
				t = n.transform * t
				n = n.get_parent()
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i)
				if not by.has(m):
					by[m] = SurfaceTool.new()
				(by[m] as SurfaceTool).append_from(mi.mesh, i, t)
		root.free()
		var mesh := ArrayMesh.new()
		for m: Material in by:
			(by[m] as SurfaceTool).commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, m)
		_merged[id] = mesh
	var one := MeshInstance3D.new()
	one.name = id
	one.mesh = _merged[id]
	return one

## Small parts neither throw a shadow that anyone sees nor need to be drawn from the far end of a hall.
static func detail(root: Node3D, reach: float) -> void:
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if g.visibility_range_end == 0.0:
			g.visibility_range_end = reach
		if g.get_aabb().size.length() < 0.16:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func surface(name: String) -> Material:
	if _materials.has(name):
		return _materials[name]
	var m: Material
	match name:
		"void": m = Mats.plain(Color("#050506"), 0.95)
		"wood_oak": m = _wood("old_wooden_floor_02", 1.1, Color(0.78, 0.68, 0.6))
		"wood_plank": m = _wood("dark_wooden_planks", 1.6, Color(0.82, 0.7, 0.58))
		"bulb": m = Mats.glow(Color("#FFD9A0"), 5.0)
		"valve": m = _valve()
		"dome", "eye": m = Mats.plain(Color("#202020"), 0.2)     # beacon and drone bring their own
		_:
			if GLOW.has(name):
				m = Mats.glow(Color(GLOW[name][0]), GLOW[name][1])
			else:
				m = aged(name)
	_materials[name] = m
	return m

## A copy of a named surface in another colour. Shared: the same colour gives the same material.
static func aged(name: String, colour := Color.TRANSPARENT, worn := Color.TRANSPARENT) -> ShaderMaterial:
	var key := "%s|%s|%s" % [name, colour.to_html(), worn.to_html()]
	if _materials.has(key):
		return _materials[key]
	var a: Array = AGED[name] if AGED.has(name) else AGED["plastic_grey"]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("base", Color(a[0]) if colour.a == 0.0 else colour)
	m.set_shader_parameter("worn", Color(a[1]) if worn.a == 0.0 else worn)
	var names := ["roughness", "worn_roughness", "metallic", "worn_metallic", "wear", "grime", "tile"]
	for i in names.size():
		m.set_shader_parameter(names[i], a[i + 2])
	m.set_shader_parameter("noise", noise)
	_materials[key] = m
	return m

static func _wood(id: String, metres: float, tint: Color) -> Material:
	var m := Mats.get_mat(id, metres, tint).duplicate() as ORMMaterial3D
	m.uv1_world_triplanar = false
	m.vertex_color_use_as_albedo = false
	return m

static func _valve() -> Material:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.9, 0.7, 0.5, 0.22)
	m.roughness = 0.05
	m.emission_enabled = true
	m.emission = Color("#FF7A22")
	m.emission_energy_multiplier = 0.55
	m.rim_enabled = true
	return m
