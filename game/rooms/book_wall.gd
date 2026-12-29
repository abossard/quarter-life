class_name BookWall
extends RefCounted
## Bookcases and their books. The woodwork goes into a MeshBatch, all books of a room into one MultiMesh.

const LEATHERS := ["#5A2A1C", "#3C2417", "#6E3B22", "#23372B", "#1F2C40", "#4B1A1E", "#7A5A34", "#2B2420", "#51402A", "#3A1F2C", "#8A7450", "#26413F"]

var _where: Array[Transform3D] = []
var _custom: Array[Color] = []
var _rng := RandomNumberGenerator.new()

func _init(seed_value: int) -> void:
	_rng.seed = seed_value

## A case whose back stands at `origin`, front to its local +Z. Rows are filled from 0 to `fill`.
func case_at(b: MeshBatch, wood: Material, origin: Transform3D, size: Vector3, rows: int, fill := 0.94, plinth := 0.14) -> void:
	var keep := b.xf
	b.xf = keep * origin
	var t := 0.035
	b.box(wood, Vector3(0, size.y * 0.5, 0.012), Vector3(size.x, size.y, 0.024))
	for s: float in [-1.0, 1.0]:
		b.box(wood, Vector3(s * (size.x - 0.05) * 0.5, size.y * 0.5, size.z * 0.5), Vector3(0.05, size.y, size.z), 0.008)
		b.box(wood, Vector3(s * (size.x - 0.08) * 0.5, size.y * 0.5, size.z + 0.01), Vector3(0.09, size.y, 0.03), 0.01)
	b.box(wood, Vector3(0, plinth * 0.5, size.z * 0.5 + 0.015), Vector3(size.x + 0.03, plinth, size.z + 0.03), 0.012)
	b.box(wood, Vector3(0, size.y - 0.03, size.z * 0.5 + 0.03), Vector3(size.x + 0.05, 0.06, size.z + 0.07), 0.015)
	b.box(wood, Vector3(0, size.y - 0.1, size.z * 0.5 + 0.015), Vector3(size.x + 0.02, 0.08, size.z + 0.03), 0.01)
	var clear := size.y - plinth - 0.14
	var pitch := clear / rows
	for r in rows:
		var y := plinth + pitch * r
		if r > 0:
			b.box(wood, Vector3(0, y, size.z * 0.5 - 0.01), Vector3(size.x - 0.06, t, size.z - 0.02), 0.005)
		row(origin * Transform3D(Basis.IDENTITY, Vector3(-size.x * 0.5 + 0.07, y + (t * 0.5 if r > 0 else 0.0), 0.03)), size.x - 0.14, pitch - t - 0.02, size.z - 0.07, fill)
	b.xf = keep

## One row of books from the origin along +X, spines to +Z.
func row(origin: Transform3D, length: float, room: float, depth: float, fill: float) -> void:
	var x := 0.0
	var leather := Color(LEATHERS[_rng.randi() % LEATHERS.size()])
	var tall := _rng.randf_range(0.7, 0.92) * room
	var left := 0
	while x < length - 0.02:
		if left <= 0:
			# A run of volumes that belong together, or a gap.
			left = _rng.randi_range(2, 11)
			leather = Color(LEATHERS[_rng.randi() % LEATHERS.size()])
			tall = _rng.randf_range(0.62, 0.94) * room
			if _rng.randf() > fill:
				if _rng.randf() < 0.5 and length - x > 0.34:
					_pile(origin * Transform3D(Basis.IDENTITY, Vector3(x + 0.15, 0, depth * 0.5)), room)
					x += 0.33
				else:
					x += _rng.randf_range(0.05, 0.22)
				continue
		var thick := _rng.randf_range(0.022, 0.062)
		if x + thick > length:
			break
		var h := tall * _rng.randf_range(0.97, 1.03)
		var d := minf(depth, h * 0.72)
		var lean := 0.0
		if left == 1 and _rng.randf() < 0.3 and x + thick + h * 0.2 < length:
			lean = _rng.randf_range(0.08, 0.2)
		var basis := Basis(Vector3.BACK, lean) * Basis.IDENTITY.scaled(Vector3(thick, h, d))
		_add(origin * Transform3D(basis, Vector3(x + thick * 0.5 + (h * 0.5 * sin(lean)), h * 0.5 * cos(lean) + thick * 0.5 * sin(lean), depth - d * 0.5 - _rng.randf() * 0.012)), leather)
		x += thick + h * sin(lean) + 0.0015
		left -= 1

func _pile(at: Transform3D, room: float) -> void:
	var y := 0.0
	for i in _rng.randi_range(2, 6):
		var t := _rng.randf_range(0.025, 0.055)
		if y + t > room:
			break
		stacked(at * Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.15, 0.15)), Vector3(0, y, 0)), t, 0.27)
		y += t

## A book that lies flat, spine to +Z.
func stacked(at: Transform3D, thick: float, long: float) -> void:
	var basis := Basis(Vector3.BACK, PI / 2) * Basis.IDENTITY.scaled(Vector3(thick, long, long * 0.7))
	_add(at * Transform3D(basis, Vector3(0, thick * 0.5, 0)), Color(LEATHERS[_rng.randi() % LEATHERS.size()]))

## A leaning tower of books on the floor or on a table.
func tower(at: Vector3, count: int, long := 0.3) -> float:
	var y := 0.0
	for i in count:
		var t := _rng.randf_range(0.03, 0.065)
		stacked(Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.5, 0.5)), at + Vector3(_rng.randf_range(-0.02, 0.02), y, _rng.randf_range(-0.02, 0.02))), t, long * _rng.randf_range(0.8, 1.05))
		y += t
	return y

func _add(at: Transform3D, leather: Color) -> void:
	_where.append(at)
	var c := leather.lightened(_rng.randf() * 0.1).darkened(_rng.randf() * 0.2).srgb_to_linear()
	_custom.append(Color(c.r, c.g, c.b, _rng.randf() * 50.0))

func commit(parent: Node3D) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = _where.size()
	for i in _where.size():
		mm.set_instance_transform(i, _where[i])
		mm.set_instance_custom_data(i, _custom[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Books"
	mi.multimesh = mm
	mi.material_override = RoomKit.shader("book")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
