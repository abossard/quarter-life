class_name StationKit
extends RefCounted
## Loads the models of this module and gives their surfaces real materials. The models carry only material names;
## the looks live here, shared, so that forty desks cost few materials.
## All aged surfaces of a part are one surface in the end: each vertex carries the row of a table with the values of its material.

const DIR := "res://station/"
const SHADER: Shader = preload("res://station/aged.gdshader")
const TABLE_SHADER: Shader = preload("res://station/aged_table.gdshader")
const SIGN: Font = preload("res://station/fonts/sign.tres")      ## facility signs, with the marks of the Nerd Font
const ROWS := 160                    ## how many different aged materials can be drawn together; one more is drawn by itself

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
	"velvet": ["#7A0F16", "#A83A34", 0.95, 0.9, 0.0, 0.0, 0.15, 0.25, 9.0],
	"enamel_white": ["#E9E3D2", "#B9AE98", 0.22, 0.4, 0.0, 0.0, 0.25, 0.35, 5.0],
	"enamel_red": ["#A81E16", "#D86A54", 0.25, 0.4, 0.0, 0.0, 0.2, 0.3, 5.0],
	"register": ["#5B2A22", "#C48A6A", 0.38, 0.35, 0.1, 0.7, 0.55, 0.5, 3.6],
	"leather": ["#4B3322", "#8C6847", 0.72, 0.6, 0.0, 0.0, 0.55, 0.5, 5.0],
	"leather_dark": ["#1E1612", "#5A4434", 0.6, 0.55, 0.0, 0.0, 0.5, 0.4, 5.0],
	"machine_grey": ["#7D8178", "#C2BFB4", 0.45, 0.35, 0.35, 0.85, 0.5, 0.5, 3.0],
	"void": ["#050506", "#0A0A0B", 0.95, 0.9, 0.0, 0.0, 0.0, 0.0, 3.0],
	"slate": ["#22282B", "#3C4447", 0.85, 0.8, 0.0, 0.0, 0.2, 0.7, 1.5],
}
## Things that shine: colour and strength. They are aged like the rest, so that they are drawn with it.
const GLOW := {
	"lens_white": ["#FFE9C4", 0.5], "led_green": ["#4CFF8A", 2.5], "lamp_red": ["#FF3A20", 0.25], "bulb": ["#FFD9A0", 5.0],
}

static var _scenes := {}
static var _materials := {}
static var _merged := {}
static var _parts := {}
static var _table: Image
static var _table_texture: ImageTexture
static var _rows := 0
static var _papers := {}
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
		mi.mesh = _part(id, mi, tints)
	root.free()
	return holder

## The mesh of a part of a model with its materials in it, shared by all copies with the same tints.
static func _part(id: String, mi: MeshInstance3D, tints: Dictionary) -> Mesh:
	var key := "%s/%s" % [id, mi.name]
	for t: String in tints:
		key += "|%d" % (tints[t] as Object).get_instance_id()
	if not _parts.has(key):
		var pack := StationPack.new()
		for i in mi.mesh.get_surface_count():
			var name := (mi.mesh.surface_get_material(i) as Material).resource_name
			pack.add(mi.mesh, i, tints[name] if tints.has(name) else surface(name))
		_parts[key] = pack.commit()
	return _parts[key]

## A prop of many pieces (a chess set, a row of books) as one mesh with one surface per material, shared by all desks.
## It stands on the ground, unless ground = false leaves the origin where the model has it. without: a material to leave out.
static func prop(id: String, ground := true, without := "") -> Node3D:
	var key := id if ground else id + "*"
	if not _merged.has(key):
		var root := Props.make(id, "", ground)
		var pack := StationPack.new()
		pack.add_node(root, Transform3D.IDENTITY)
		pack.drop(without)
		root.free()
		_merged[key] = pack.commit()
	var one := MeshInstance3D.new()
	one.name = id
	one.mesh = _merged[key]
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
		"wood_oak": m = _wood("old_wooden_floor_02", 1.1, Color(0.78, 0.68, 0.6))
		"wood_plank": m = _wood("dark_wooden_planks", 1.6, Color(0.82, 0.7, 0.58))
		"slip": m = paper("", 0.9, 0.10)
		"valve": m = _valve()
		"dome", "eye": m = Mats.plain(Color("#202020"), 0.2)     # beacon and drone bring their own
		_: m = aged(name)
	_materials[name] = m
	return m

## A copy of a named surface in another colour. Shared: the same colour gives the same material.
static func aged(name: String, colour := Color.TRANSPARENT, worn := Color.TRANSPARENT) -> ShaderMaterial:
	var key := "%s|%s|%s" % [name, colour.to_html(), worn.to_html()]
	if _materials.has(key):
		return _materials[key]
	var a: Array = AGED[name] if AGED.has(name) else AGED["plastic_grey"]
	var shine := 0.0
	if GLOW.has(name):
		var c: Color = Color(GLOW[name][0]) * 0.2
		a = [c.to_html(false), c.to_html(false), 0.3, 0.3, 0.0, 0.0, 0.0, 0.0, 3.0]
		shine = float(GLOW[name][1]) / 0.0331      # the 0.2 above, in linear light
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var colours: Array[Color] = [Color(a[0]) if colour.a == 0.0 else colour, Color(a[1]) if worn.a == 0.0 else worn]
	m.set_shader_parameter("base", colours[0])
	m.set_shader_parameter("worn", colours[1])
	var names := ["roughness", "worn_roughness", "metallic", "worn_metallic", "wear", "grime", "tile"]
	for i in names.size():
		m.set_shader_parameter(names[i], a[i + 2])
	m.set_shader_parameter("noise", noise)
	m.set_shader_parameter("shine", shine)
	var row := _write_row(colours, a, shine)
	if row >= 0:
		m.set_meta("row", row)
	_materials[key] = m
	return m

## The one material of all surfaces that StationPack has put together.
static func table_material() -> ShaderMaterial:
	if not _materials.has("table"):
		_ensure_table()
		var m := ShaderMaterial.new()
		m.shader = TABLE_SHADER
		m.set_shader_parameter("noise", noise)
		m.set_shader_parameter("table", _table_texture)
		_materials["table"] = m
	return _materials["table"]

## Is this a material that other parts of a desk have as well, so that it pays to draw them together?
static func is_shared(m: Material) -> bool:
	return m != null and (m == _materials.get("table") or m.has_meta("row") or m.has_meta("wood"))

static func _ensure_table() -> void:
	if _table == null:
		_table = Image.create_empty(4, ROWS, false, Image.FORMAT_RGBAH)
		_table_texture = ImageTexture.create_from_image(_table)

## The row that now holds these values, -1 when the table is full.
static func _write_row(colours: Array[Color], a: Array, shine: float) -> int:
	_ensure_table()
	if _rows >= ROWS:
		return -1
	var row := _rows
	_rows += 1
	for i in 2:
		var c := colours[i].srgb_to_linear()
		c.a = a[2 + i]
		_table.set_pixel(i, row, c)
	_table.set_pixel(2, row, Color(a[4], a[5], a[6], a[7]))
	_table.set_pixel(3, row, Color(a[8], shine, 0, 0))
	_table_texture.update(_table)
	return row

static func _wood(id: String, metres: float, tint: Color) -> Material:
	var m := Mats.get_mat(id, metres, tint).duplicate() as ORMMaterial3D
	m.uv1_world_triplanar = false
	m.vertex_color_use_as_albedo = false
	m.set_meta("wood", true)
	return m

static func _valve() -> Material:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.9, 0.7, 0.5, 0.22)
	m.roughness = 0.05
	m.emission_enabled = true
	m.emission = Color("#FF7A22")
	m.emission_energy_multiplier = Mats.energy(0.55)
	m.rim_enabled = true
	return m

# --- paper and writing ---

## A material for paper things. texture: a file in textures/, "" for a plain sheet. glow keeps it readable in a dark hall.
static func paper(texture: String, roughness := 0.95, glow := 0.06) -> Material:
	var key := "%s|%.2f|%.2f" % [texture, roughness, glow]
	if not _papers.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.82, 0.80, 0.76)
		m.roughness = roughness
		m.emission_enabled = true
		m.emission_energy_multiplier = Mats.energy(glow)
		if texture != "":
			m.albedo_texture = load(DIR + "textures/%s.png" % texture)
			m.emission_texture = m.albedo_texture
		m.emission = Color.BLACK if texture != "" else Color(0.95, 0.92, 0.84)
		m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_papers[key] = m
	return _papers[key]

## A sheet that lies on something: the picture on top, the colour of its edge all round. Origin: underside, middle; its head to -Z.
static func slab(size: Vector2, thick: float, material: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var at := func(i: int, y: float) -> Vector3: return Vector3(c[i].x * size.x * 0.5, y, c[i].y * size.y * 0.5)
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_uv((c[i] as Vector2) * 0.5 + Vector2(0.5, 0.5))
		st.add_vertex(at.call(i, thick))
	for i in 4:
		var j := (i + 1) % 4
		st.set_normal(Vector3(c[i].x + c[j].x, 0, c[i].y + c[j].y).normalized())
		st.set_uv(Vector2(0.03, 0.97))
		for p: Vector3 in [at.call(i, 0.0), at.call(j, 0.0), at.call(j, thick), at.call(i, 0.0), at.call(j, thick), at.call(i, thick)]:
			st.add_vertex(p)
	st.set_material(material)
	return st.commit()

## A strip of paper that stands on its lower edge and curls towards the reader at the top. Front to +Z.
static func strip(size: Vector2, curl: float) -> ArrayMesh:
	const N := 10
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in N + 1:
		var t := i / float(N)
		for s: float in [-0.5, 0.5]:
			st.set_uv(Vector2(s + 0.5, 1.0 - t))
			st.add_vertex(Vector3(s * size.x, t * size.y, curl * pow(maxf(t - 0.84, 0.0) / 0.16, 2.0)))
	for i in N:
		var a := i * 2
		for j: int in [a, a + 2, a + 1, a + 1, a + 2, a + 3]:
			st.add_index(j)
	st.generate_normals()
	return st.commit()

## Writing on a thing: high is the height of a line in metres. No outline, which would cost another surface.
static func label(font: Font, size: int, colour: Color, high: float) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = size
	l.modulate = colour
	l.outline_size = 0
	l.pixel_size = high / size
	l.shaded = true
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.visibility_range_end = 20.0
	return l

## The largest writing that fits, in metres.
static func fit(l: Label3D, wide: float, high: float) -> void:
	if l.text == "":
		return
	var size := l.font.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size)
	var lines := l.text.count("\n") + 1
	size.y += (lines - 1) * l.line_spacing
	l.pixel_size = minf(wide / maxf(size.x, 1.0), high / maxf(size.y, 1.0))

## Text of an agent or a program, in one line that is safe to show.
static func clean(text: String, most: int) -> String:
	text = text.strip_escapes().replace("\n", " ").strip_edges()
	return text if text.length() <= most else text.left(most - 1).strip_edges() + "\u2026"
