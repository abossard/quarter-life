class_name HandProps
extends RefCounted
## Things people hold or wear, built once and shared: mug, clipboard, headphones and a cordless handset.

static var _made := {}

static func make(id: String) -> Node3D:
	if not _made.has(id):
		var root := Node3D.new()
		root.name = id
		match id:
			"mug": _mug(root)
			"papers": _papers(root)
			"headphones": _headphones(root)
			"handset": _handset(root)
		for c in root.get_children():
			c.owner = root
		var packed := PackedScene.new()
		packed.pack(root)
		root.free()
		_made[id] = packed
	return (_made[id] as PackedScene).instantiate()

static func _add(root: Node3D, mesh: Mesh, material: Material, at := Vector3.ZERO, turn := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	mi.rotation = turn
	root.add_child(mi)
	return mi

static func _lathe(profile: PackedVector2Array, sides := 24) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sides + 1:
		var a := TAU * i / sides
		for p in profile:
			st.set_uv(Vector2(float(i) / sides, p.y))
			st.add_vertex(Vector3(cos(a) * p.x, p.y, sin(a) * p.x))
	var n := profile.size()
	for i in sides:
		for j in n - 1:
			var q := i * n + j
			for k: int in [q, q + 1, q + n, q + 1, q + n + 1, q + n]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()

## The origin is the middle of the mug, its handle at +X.
static func _mug(root: Node3D) -> void:
	var glaze := Mats.plain(Color("#D9D2C2"), 0.25)
	var profile := PackedVector2Array([Vector2(0, -0.046), Vector2(0.036, -0.046), Vector2(0.040, -0.042), Vector2(0.041, 0.046), Vector2(0.0395, 0.048), Vector2(0.0375, 0.046), Vector2(0.036, -0.036), Vector2(0, -0.038)])
	_add(root, _lathe(profile), glaze)
	var band := CylinderMesh.new()
	band.top_radius = 0.0413
	band.bottom_radius = 0.0413
	band.height = 0.014
	band.cap_top = false
	band.cap_bottom = false
	_add(root, band, Mats.plain(Palette.ORANGE, 0.35), Vector3(0, 0.018, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.018
	ring.outer_radius = 0.027
	ring.rings = 20
	ring.ring_segments = 8
	_add(root, ring, glaze, Vector3(0.048, 0, 0), Vector3(PI / 2, 0, 0))
	var coffee := CylinderMesh.new()
	coffee.top_radius = 0.037
	coffee.bottom_radius = 0.037
	coffee.height = 0.002
	_add(root, coffee, Mats.plain(Color("#1C0F08"), 0.08), Vector3(0, 0.032, 0))

## A clipboard with a sheet. The origin is the middle of the board, the sheet faces +Y, its top is at -Z.
static func _papers(root: Node3D) -> void:
	var board := BoxMesh.new()
	board.size = Vector3(0.225, 0.004, 0.31)
	_add(root, board, Mats.plain(Color("#5A3A20"), 0.6))
	for i in 3:
		var sheet := BoxMesh.new()
		sheet.size = Vector3(0.205, 0.0006, 0.28)
		_add(root, sheet, _form() if i == 2 else Mats.plain(Color("#CFC8B8"), 0.9), Vector3(0.0015 * (i - 1), 0.0026 + 0.0008 * i, 0.008), Vector3(0, 0.012 * (i - 1), 0))
	var clip := BoxMesh.new()
	clip.size = Vector3(0.10, 0.010, 0.022)
	_add(root, clip, Mats.plain(Color("#8C9096"), 0.3, 0.9), Vector3(0, 0.006, -0.143))

## A printed form, drawn once: a title bar, lines of text and an orange stamp.
static func _form() -> StandardMaterial3D:
	var image := Image.create(128, 176, true, Image.FORMAT_RGB8)
	image.fill(Color("#DDD8CA"))
	var ink := Color("#33363D")
	image.fill_rect(Rect2i(12, 12, 64, 8), ink)
	var random := RandomNumberGenerator.new()
	random.seed = 7
	for y in range(30, 150, 7):
		var x := 12
		while x < 112:
			var w := random.randi_range(6, 20)
			image.fill_rect(Rect2i(x, y, mini(w, 114 - x), 2), ink.lightened(0.25))
			x += w + 4
	image.fill_rect(Rect2i(82, 148, 30, 14), Palette.ORANGE.darkened(0.15))
	image.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(image)
	m.roughness = 0.9
	m.uv1_scale = Vector3(3, 2, 1)
	return m

## Worn on the head. The origin is midway between the ears, +Y up, the wearer faces +Z.
static func _headphones(root: Node3D) -> void:
	var shell := Mats.plain(Color("#1B1C20"), 0.35)
	var pad := Mats.plain(Color("#2B2622"), 0.95)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 24
	for i in steps + 1:
		var a := PI * i / steps
		var c := Vector3(cos(a) * 0.088, sin(a) * 0.150, -0.012 * sin(a))
		var out := Vector3(cos(a), sin(a), 0).normalized()
		for o: Vector2 in [Vector2(0.004, -0.013), Vector2(0.004, 0.013), Vector2(-0.004, 0.013), Vector2(-0.004, -0.013), Vector2(0.004, -0.013)]:
			st.add_vertex(c + out * o.x + Vector3(0, 0, o.y))
	for i in steps:
		for j in 4:
			var q := i * 5 + j
			for k: int in [q, q + 5, q + 1, q + 1, q + 5, q + 6]:
				st.add_index(k)
	st.generate_normals()
	_add(root, st.commit(), shell)
	for side: float in [-1.0, 1.0]:
		var cup := _lathe(PackedVector2Array([Vector2(0, 0.024), Vector2(0.030, 0.022), Vector2(0.040, 0.012), Vector2(0.041, 0.0), Vector2(0, 0.0)]), 20)
		_add(root, cup, shell, Vector3(side * 0.082, -0.004, 0), Vector3(0, 0, -side * PI / 2))
		var soft := TorusMesh.new()
		soft.inner_radius = 0.018
		soft.outer_radius = 0.040
		soft.rings = 20
		soft.ring_segments = 8
		_add(root, soft, pad, Vector3(side * 0.078, -0.004, 0), Vector3(0, 0, PI / 2))
		var dot := CylinderMesh.new()
		dot.top_radius = 0.012
		dot.bottom_radius = 0.012
		dot.height = 0.002
		_add(root, dot, Mats.glow(Palette.state_color("limit_reached"), 1.2), Vector3(side * 0.1065, -0.004, 0), Vector3(0, 0, PI / 2))

## A handset for someone away from a desk. The origin is the middle of the grip, earpiece at +Y, both cups face -Z.
static func _handset(root: Node3D) -> void:
	var shell := Mats.plain(Color("#23211F"), 0.32)
	var grip := CapsuleMesh.new()
	grip.radius = 0.0145
	grip.height = 0.20
	_add(root, grip, shell)
	for side: float in [-1.0, 1.0]:
		var cup := _lathe(PackedVector2Array([Vector2(0, 0.0), Vector2(0.024, 0.0), Vector2(0.027, 0.006), Vector2(0.026, 0.024), Vector2(0.022, 0.028), Vector2(0, 0.028)]), 20)
		_add(root, cup, shell, Vector3(0, side * 0.085, 0.004), Vector3(-PI / 2, 0, 0))
