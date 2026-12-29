extends Node3D
## Walls, floor and ceiling from a theme's shell(), plain desks where the stations go, and the light of the level.
## Only for looking at the themes alone; the real shell is in Room.

const W := 13.0
const D := 16.0
const FOCAL := 5.0

var theme: RoomTheme

func build(id: String, desks := true, size := Vector3(W, 0, D)) -> void:
	theme = (load("res://rooms/themes/%s.gd" % id) as GDScript).new()
	var room := Room.new()
	room.accent = {"reactor_crypt": Color("#4FC3F7"), "signals_room": Color("#FF5A3C"), "foundry": Color("#FFC247"), "glasshouse": Color("#E86BFF")}[id]
	room.theme = id
	theme.room = room
	add_child(room)
	var s := theme.shell()
	var h: float = s["height"]
	var w := size.x
	var d := size.z
	_shell(s, w, d, h)
	room.add_child(theme)
	var strips: Array[AABB] = [
		AABB(Vector3(-w / 2, 0, -d + FOCAL), Vector3(1, h, d - FOCAL - 1.5)),
		AABB(Vector3(w / 2 - 1, 0, -d + FOCAL), Vector3(1, h, d - FOCAL - 1.5))]
	theme.set_process(false)   # as Room does: it is not complete yet
	await theme.dress(AABB(Vector3(-w / 2, 0, -d), Vector3(w, h, FOCAL)), strips)
	theme.set_process(true)
	if desks:
		for x: float in [-3.4, 0.0, 3.4]:
			for z: float in [-4.6, -8.6]:
				if x == 0.0 and z > -6.0:
					continue
				desk(self, Vector3(x, 0, z))

func _shell(s: Dictionary, w: float, d: float, h: float) -> void:
	var b := KitTech.Build.new()
	var wall: Material = s["wall"]
	var trim: Material = s["trim"]
	var kind: String = s["ceiling_kind"]
	b.box(s["floor"], KitTech.at(0, -0.1, -d / 2), Vector3(w, 0.2, d))
	b.box(wall, KitTech.at(0, h / 2, -d - 0.15), Vector3(w + 0.6, h, 0.3))
	for side: float in [-1.0, 1.0]:
		b.box(wall, KitTech.at(side * (w / 2 + 0.15), h / 2, -d / 2), Vector3(0.3, h, d))
		b.box(wall, KitTech.at(side * (w / 4 + 0.6), h / 2, 0.15), Vector3(w / 2 - 1.2, h, 0.3))
		b.box(trim, KitTech.at(side * (w / 2 - 0.02), 0.12, -d / 2), Vector3(0.06, 0.24, d))
		for i in int(s["windows"]):
			_window(b, trim, side, w, -d + FOCAL * 0.5 + (i + 0.5) * (d - FOCAL * 0.5 - 1.5) / int(s["windows"]), h)
	b.box(wall, KitTech.at(0, (h + 3.0) / 2, 0.15), Vector3(2.4, h - 3.0, 0.3))
	var ceiling: Material = s["ceiling"]
	match kind:
		"beams", "flat":
			b.box(ceiling, KitTech.at(0, h + 0.1, -d / 2), Vector3(w, 0.2, d))
			if kind == "beams":
				for i in 6:
					b.box(trim, KitTech.at(0, h - 0.14, -d * (i + 0.5) / 6), Vector3(w, 0.28, 0.24), 0.02)
		"glass":
			for i in 8:
				var z := -d * i / 7.0
				for side: float in [-1.0, 1.0]:
					b.rod(trim, Vector3(side * w / 2, h - 0.75, z), Vector3(0, h, z), 0.045, 6)
			for k in 7:
				var x := -w / 2 + w * k / 6.0
				var y := h - 0.75 * absf(x) / (w / 2)
				b.rod(trim, Vector3(x, y, 0), Vector3(x, y, -d), 0.03, 6)
			b.commit(self, "Roof", false)
		_:
			var n := 5
			for i in n:
				var z1 := -d * i / n
				var z0 := -d * (i + 1) / n
				var arc := PackedVector3Array()
				for k in 13:
					var a := PI * k / 12.0
					arc.append(Vector3(cos(a) * w / 2, h - 1.3 + sin(a) * 1.3, 0))
				for k in 12:
					var p := arc[k]
					var q := arc[k + 1]
					var out := Vector3(-(p.x + q.x), -(p.y + q.y - 2 * h + 2.6) * 6.0, 0).normalized()
					b.face(ceiling, PackedVector3Array([Vector3(p.x, p.y, z1), Vector3(q.x, q.y, z1), Vector3(q.x, q.y, z0), Vector3(p.x, p.y, z0)]), out)
				var rib := PackedVector3Array()
				for p in arc:
					rib.append(Vector3(p.x, p.y, z1))
				b.sweep(trim, rib, PackedVector2Array([Vector2(-0.14, 0), Vector2(0.14, 0), Vector2(0.14, 0.18), Vector2(-0.14, 0.18)]), Vector3.BACK)
	b.commit(self, "Shell")

func _window(b: KitTech.Build, trim: Material, side: float, w: float, z: float, h: float) -> void:
	var x := side * (w / 2 - 0.01)
	var glass := Mats.glow(Color("#5F83C4"), 0.7)
	b.box(glass, KitTech.at(x, h * 0.55, z), Vector3(0.02, h * 0.5, 0.9))
	for k in 4:
		b.box(trim, KitTech.at(x, h * (0.3 + 0.5 * k / 3.0), z), Vector3(0.08, 0.05, 0.95))
	for k: float in [-0.46, 0.0, 0.46]:
		b.box(trim, KitTech.at(x, h * 0.55, z + k), Vector3(0.09, h * 0.5, 0.05))
	KitTech.spot(self, Vector3(side * (w / 2 - 0.05), h * 0.75, z), Vector3(side * 0.5, 0, z), Palette.MOON, 2.5, 26.0)

static func desk(parent: Node3D, p: Vector3) -> void:
	KitTech.prop(parent, "metal_office_desk", Transform3D(Basis(Vector3.UP, PI), p + Vector3(0, 0, -0.45)))
	KitTech.prop(parent, "television_02", Transform3D(Basis.IDENTITY, p + Vector3(0, 0.79, -0.5)))
	KitTech.prop(parent, "schoolchair_01", Transform3D(Basis(Vector3.UP, PI), p + Vector3(0, 0, 0.6)))
	var q := QuadMesh.new()
	q.size = Vector2(0.27, 0.2)
	var m := MeshInstance3D.new()
	m.mesh = q
	m.material_override = Mats.glow(Color("#7FE0A0"), 0.8)
	m.position = p + Vector3(0, 1.03, -0.365)
	parent.add_child(m)
