class_name RoomSigns
extends RefCounted
## The writing on the walls: the session's name, bay signs, vacant places, the board for windows that got no desk.

static var _faces := {}

## What people call the session.
static func title_of(session: Dictionary) -> String:
	var label: String = session.get("label", "")
	return label if label != "" else str(session.get("name", "session"))

## The name in glass tube on a dark board, hung on chains, readable from both sides. pos is its middle.
static func neon(parent: Node3D, text: String, sub: String, accent: Color, pos: Vector3, ceiling: float, width := 3.4) -> Node3D:
	var root := Node3D.new()
	root.name = "NameSign"
	parent.add_child(root)
	root.position = pos
	var tube := StandardMaterial3D.new()
	tube.albedo_color = accent
	tube.emission_enabled = true
	tube.emission = accent
	tube.emission_energy_multiplier = 2.2
	var probe := RoomKit.letters(root, text.to_upper(), Vector3.ZERO, 0.4, tube, RoomKit.RAJDHANI, width - 0.5)
	var w := maxf(1.7, probe.mesh.get_aabb().size.x * probe.scale.x + 0.55)
	probe.free()
	var h := 0.74 if sub == "" else 0.88
	var b := MeshBatch.new()
	var iron := RoomKit.iron()
	b.box(Mats.plain(Color("#0D1013"), 0.5, 0.4), Vector3.ZERO, Vector3(w, h, 0.05), 0.012)
	for s: float in [-1.0, 1.0]:
		b.box(iron, Vector3(0, s * h * 0.5, 0), Vector3(w + 0.08, 0.05, 0.09), 0.012)
		b.box(iron, Vector3(s * w * 0.5, 0, 0), Vector3(0.05, h, 0.09), 0.012)
		RoomKit.chain(b, iron, Vector3(s * w * 0.38, h * 0.5, 0), Vector3(s * w * 0.38, ceiling - pos.y, 0), 0.08)
		b.box(RoomKit.metal(Color("#4A4E52"), 0.5), Vector3(s * w * 0.3, h * 0.5 + 0.05, 0), Vector3(0.22, 0.09, 0.08), 0.01)
	b.commit(root, "Board", true)
	for face in 2:
		var side := Node3D.new()
		root.add_child(side)
		side.rotation.y = PI * face
		RoomKit.letters(side, text.to_upper(), Vector3(0, 0.0 if sub == "" else 0.09, 0.055), 0.4, tube, RoomKit.RAJDHANI, width - 0.5, 0.022)
		RoomKit.halo(side, Vector3(0, 0.05, 0.03), Vector2(w * 1.05, h * 1.25), Color(accent, 1.0) * 0.32, false)
		if sub != "":
			RoomKit.letters(side, sub, Vector3(0, -0.29, 0.03), 0.11, RoomKit.sign_paint(Color("#C9BFA8")), RoomKit.RAJDHANI, w - 0.3, 0.006)
	return root

## Heavy cloth with the name in gold, on a pole. pos is the middle of the pole.
static func name_banner(parent: Node3D, text: String, accent: Color, pos: Vector3, ceiling: float) -> Node3D:
	var size := Vector2(4.4, 1.25)
	var root := Node3D.new()
	root.name = "NameSign"
	parent.add_child(root)
	root.position = pos
	var face: Texture2D = await _paint(parent, "name|%s|%s" % [text, accent.to_html()], Vector2i(1408, 400), _draw_name.bind(text, accent))
	cloth(root, face, size, 0.03)
	var b := MeshBatch.new()
	_pole(b, size.x)
	for s: float in [-1.0, 1.0]:
		RoomKit.chain(b, RoomKit.iron(), Vector3(s * size.x * 0.42, 0.03, 0), Vector3(s * size.x * 0.42, ceiling - pos.y, 0), 0.1)
	b.commit(root, "Pole")
	return root

## A long narrow banner in the session's colour with the mark. pos is the middle of the pole; it hangs in the xy plane.
static func wall_banner(parent: Node3D, accent: Color, pos: Vector3, yaw: float, size := Vector2(0.95, 2.6)) -> ShaderMaterial:
	var root := Node3D.new()
	root.name = "Banner"
	parent.add_child(root)
	root.position = pos
	root.rotation.y = yaw
	var face: Texture2D = await _paint(parent, "wall|" + accent.to_html(), Vector2i(320, 880), _draw_wall.bind(accent))
	var mat := cloth(root, face, size, 0.035)
	var b := MeshBatch.new()
	_pole(b, size.x)
	for s: float in [-1.0, 1.0]:
		b.beam(RoomKit.iron(), Vector3(s * size.x * 0.4, 0, 0), Vector3(s * size.x * 0.4, 0.02, -0.16), 0.025, 0.04, 0.004)
	b.commit(root, "Pole")
	return mat

static func cloth(parent: Node3D, face: Texture2D, size: Vector2, amplitude: float) -> ShaderMaterial:
	var mat := RoomKit.shader("cloth", {"face": face, "weave": RoomKit.normal_map("quatrefoil_jacquard_fabric"), "size": size, "amplitude": amplitude})
	var mi := MeshInstance3D.new()
	mi.name = "Cloth"
	var q := PlaneMesh.new()
	q.orientation = PlaneMesh.FACE_Z
	q.size = size
	q.subdivide_width = 28
	q.subdivide_depth = 22
	q.center_offset = Vector3(0, -size.y * 0.5, 0)
	mi.mesh = q
	mi.material_override = mat
	parent.add_child(mi)
	return mat

static func _pole(b: MeshBatch, width: float) -> void:
	var turn := Basis(Vector3.BACK, PI / 2)
	b.cylinder(RoomKit.oak(), Vector3.ZERO, 0.028, width + 0.16, 10, 0.004, turn)
	for s: float in [-1.0, 1.0]:
		b.sphere(RoomKit.brass(), Vector3(s * (width * 0.5 + 0.1), 0, 0), 0.05, 12)

## A bay sign over a named workspace, on two rods.
static func bay(parent: Node3D, number: int, text: String, pos: Vector3, ceiling: float, accent: Color) -> Node3D:
	var root := RoomKit.sign(parent, pos, Vector2(1.25, 0.4), Color("#15181C"), [["BAY %d" % number, 0.075, accent.lerp(Color.WHITE, 0.25)], [text.to_upper(), 0.17, Color("#EDE6D6")]], true)
	root.name = "BaySign"
	var b := MeshBatch.new()
	b.box(RoomKit.sign_paint(accent), Vector3(-0.595, 0, 0), Vector3(0.03, 0.36, 0.03), 0.003)
	b.box(RoomKit.sign_paint(accent), Vector3(0.595, 0, 0), Vector3(0.03, 0.36, 0.03), 0.003)
	for s: float in [-1.0, 1.0]:
		b.beam(RoomKit.iron(), Vector3(s * 0.48, 0.2, 0), Vector3(s * 0.48, ceiling - pos.y, 0), 0.014, 0.014)
	b.commit(root, "Rods")
	return root

## Tape on the floor where a desk could go.
static func vacant(parent: Node3D, slot: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Vacant"
	parent.add_child(root)
	root.position = slot["pos"]
	root.rotation.y = slot["yaw"]
	var tape := Mats.plain(Color("#B98A1C"), 0.9)
	var b := MeshBatch.new()
	for sx: float in [-1.0, 1.0]:
		for z: Array in [[-0.9, 1.0], [1.35, -1.0]]:
			b.quad_out(tape, Vector3(sx * 0.96, 0.006, z[0]), Vector3(sx * 0.6, 0.006, z[0]), Vector3(sx * 0.6, 0.006, z[0] + 0.06 * z[1]), Vector3(sx * 0.96, 0.006, z[0] + 0.06 * z[1]), Vector3.UP)
			b.quad_out(tape, Vector3(sx * 0.96, 0.006, z[0]), Vector3(sx * 0.9, 0.006, z[0]), Vector3(sx * 0.9, 0.006, z[0] + 0.36 * z[1]), Vector3(sx * 0.96, 0.006, z[0] + 0.36 * z[1]), Vector3.UP)
	b.commit(root, "Tape", false)
	var l := stencil(root, "RESERVED FOR\nA FUTURE PANE", Vector3(0, 0.007, 0.2), 0.15, Color("#C79A2E"))
	l.rotation.x = -PI / 2
	return root

## Flat lettering that takes the light of the room, for longer texts and for paint on floors and walls.
static func stencil(parent: Node3D, text: String, pos: Vector3, height: float, color: Color, font := RoomKit.RAJDHANI, width := 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load(font)
	l.font_size = 72
	l.pixel_size = height / 52.0
	l.modulate = color
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.line_spacing = -8.0
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if width > 0.0:
		l.width = width / l.pixel_size
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	l.position = pos
	return l

## The house rules by the door, with one that belongs to this room. Faces +Z.
static func rules(parent: Node3D, pos: Vector3, yaw: float, session: Dictionary, rule: String) -> void:
	var root := RoomKit.sign(parent, pos, Vector2(0.62, 0.86), Color("#DDD3BC"), [])
	root.rotation.y = yaw
	var ink := Color("#2A2119")
	RoomKit.letters(root, "HOUSE RULES", Vector3(0, 0.34, 0.014), 0.062, Mats.plain(Color("#8E2B1A"), 0.7), RoomKit.RAJDHANI, 0.5, 0.003)
	var where: String = session.get("dir", "")
	stencil(root, "1. Knock before you kill.\n2. Phones are for agents.\n3. %s\n4. Lost work is found in\n    the scrollback.\n\nWORKING DIR  %s" % [rule, where if where != "" else "unknown"], Vector3(0, -0.06, 0.0145), 0.036, ink, RoomKit.RAJDHANI, 0.54)

## Names of the windows for which there was no desk.
static func overflow(parent: Node3D, pos: Vector3, windows: Array) -> void:
	var board := RoomKit.put(parent, "standing_chalkboard_01", pos, 150.0, "box")
	var names := PackedStringArray()
	for w: Dictionary in windows.slice(0, 8):
		names.append(str(w.get("title", "?")).left(18))
	if windows.size() > 8:
		names.append("and %d more" % (windows.size() - 8))
	var l := stencil(board, "STANDING ROOM ONLY\n" + "\n".join(names), Vector3(0, 0.9, 0.2), 0.06, Color("#E8E4D8"), RoomKit.VT323, 0.7)
	l.rotation.x = deg_to_rad(-14.0)

# --- cloth faces: drawn once in a small viewport, then kept as a picture with mipmaps ---

static func _paint(host: Node, key: String, size: Vector2i, draw: Callable) -> Texture2D:
	if _faces.has(key):
		return _faces[key]
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var canvas := Control.new()
	canvas.size = size
	canvas.draw.connect(draw.bind(canvas, Vector2(size)))
	view.add_child(canvas)
	host.add_child(view)
	var img: Image = null
	if DisplayServer.get_name() != "headless":
		# The glyphs reach the font texture a frame after they are first asked for.
		for i in 3:
			await RenderingServer.frame_post_draw
		img = view.get_texture().get_image()
	view.queue_free()
	if img == null or img.is_empty():
		img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.GRAY)
	img.generate_mipmaps()
	_faces[key] = ImageTexture.create_from_image(img)
	return _faces[key]

const GOLD := Color("#D9A94A")

## The session's colour as dyed wool: deeper than on a screen.
static func dye(accent: Color) -> Color:
	return Color.from_hsv(accent.h, clampf(accent.s * 1.25, 0.0, 0.92), clampf(accent.v * 0.52, 0.18, 0.55))

static func _draw_name(c: Control, size: Vector2, text: String, accent: Color) -> void:
	var field := dye(accent)
	var hem := size.y * 0.8
	var outline := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, hem)])
	var teeth := 11
	for i in range(teeth, 0, -1):
		var x1 := size.x * i / teeth
		var x0 := size.x * (i - 1) / teeth
		outline.append_array([Vector2((x0 + x1) * 0.5 + 12, size.y - 6), Vector2((x0 + x1) * 0.5 - 12, size.y - 6), Vector2(x0, hem)])
	c.draw_colored_polygon(outline, field)
	c.draw_rect(Rect2(0, 0, size.x, 26), field.darkened(0.45))
	c.draw_line(Vector2(0, hem - 14), Vector2(size.x, hem - 14), GOLD, 7.0, true)
	c.draw_line(Vector2(0, hem - 26), Vector2(size.x, hem - 26), GOLD.darkened(0.3), 3.0, true)
	c.draw_line(Vector2(0, 40), Vector2(size.x, 40), GOLD, 7.0, true)
	for x: float in [110.0, size.x - 110.0]:
		_mark(c, Vector2(x, size.y * 0.43), 72.0, GOLD)
	_text(c, text.to_upper(), Rect2(210, 52, size.x - 420, hem - 90), 150, Color("#F2DFB4"))
	for i in teeth:
		c.draw_circle(Vector2(size.x * (i + 0.5) / teeth, size.y - 34), 8.0, GOLD, true, -1.0, true)

static func _draw_wall(c: Control, size: Vector2, accent: Color) -> void:
	var field := dye(accent)
	var dark := field.darkened(0.5)
	c.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(size.x * 0.5, size.y * 0.87), Vector2(0, size.y)]), field)
	c.draw_colored_polygon(PackedVector2Array([Vector2(size.x * 0.5, size.y * 0.28), Vector2(size.x * 0.5, size.y * 0.87), Vector2(0, size.y), Vector2(0, size.y * 0.41)]), dark)
	c.draw_rect(Rect2(0, 0, size.x, 30), dark.darkened(0.2))
	for x: float in [14.0, size.x - 14.0]:
		c.draw_line(Vector2(x, 0), Vector2(x, size.y), GOLD, 6.0, true)
	c.draw_polyline(PackedVector2Array([Vector2(0, size.y - 14), Vector2(size.x * 0.5, size.y * 0.87 - 14), Vector2(size.x, size.y - 14)]), GOLD, 7.0, true)
	c.draw_line(Vector2(0, 44), Vector2(size.x, 44), GOLD, 6.0, true)
	_mark(c, Vector2(size.x * 0.5, size.y * 0.27), 104.0, GOLD)
	# Three prompts, as lesser houses have three lions.
	for i in 3:
		var y := size.y * (0.5 + 0.1 * i)
		c.draw_polyline(PackedVector2Array([Vector2(size.x * 0.32, y - 20), Vector2(size.x * 0.45, y), Vector2(size.x * 0.32, y + 20)]), GOLD, 10.0, true)
		c.draw_rect(Rect2(size.x * 0.52, y + 10, size.x * 0.17, 10), GOLD)

static func _mark(c: Control, at: Vector2, r: float, color: Color) -> void:
	c.draw_arc(at, r, 0, TAU, 64, color, r * 0.13, true)
	c.draw_arc(at, r * 0.82, 0, TAU, 64, color, r * 0.03, true)
	_text(c, "¼", Rect2(at.x - r * 0.8, at.y - r * 0.8, r * 1.6, r * 1.6), int(r * 1.35), color)

static func _text(c: Control, text: String, box: Rect2, size: int, color: Color) -> void:
	var font: Font = load(RoomKit.CINZEL)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var s := size if w <= box.size.x else int(size * box.size.x / w)
	w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
	var y := box.get_center().y + (font.get_ascent(s) - font.get_descent(s)) * 0.5
	c.draw_string(font, Vector2(box.get_center().x - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, color)
