class_name Switchboard
extends Node3D
## The exchange behind the manager's desk. One field for each session: a jewel that lights when somebody there needs you
## (and a shutter that falls, for those who do not go by colour), and a jack with a small lamp for each window.
## Cords from the shelf go to everybody who is at work. A cord between two jacks is mail that went that way lately.
##
## Origin: floor, at the wall. +Z into the room.

const Shell := preload("res://level/office_shell.gd")

const WIDE := 3.0
const SHELF := 0.78
const FACE_Z := 0.20             ## the front of the black panel
const LOW := 0.98
const HIGH := 2.12
const JACKS := 8                 ## most that a field shows
const LAMP := 0.034              ## how far over its jack the lamp of a window sits
const BLACK := Color("#15110E")
const LONGEST := 6               ## cords of mail that hang at one time
const CORDS: Array[Color] = [Color(0.45, 0.06, 0.04), Color(0.10, 0.22, 0.14), Color(0.52, 0.33, 0.10), Color(0.08, 0.10, 0.22)]

class Field extends RefCounted:
	var session := ""
	var origin := Vector2.ZERO    ## the middle of the field on the panel
	var jewel: StandardMaterial3D
	var shine := 0.0
	var flap: Node3D
	var windows: Array[String] = []
	var calls := false

var _fields := {}                 ## session -> Field
var _shape := []                  ## what the fields were built for
var _built := Node3D.new()        ## fields, thrown away with a change of the sessions
var _cords := Node3D.new()
var _lamps := MultiMesh.new()
var _lamp_of: Array[String] = []
var _mail: Array[Array] = []      ## [from window, to window], the newest last
var _drawn_cords := []
var _time := 0.0

func build() -> void:
	name = "Switchboard"
	_case()
	add_child(_built)
	add_child(_cords)
	_lamps.transform_format = MultiMesh.TRANSFORM_3D
	_lamps.use_colors = true
	var bead := SphereMesh.new()
	bead.radius = 0.0085
	bead.height = 0.017
	bead.radial_segments = 8
	bead.rings = 4
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://keeper/bead.gdshader")
	bead.material = glow
	_lamps.mesh = bead
	var many := MultiMeshInstance3D.new()
	many.multimesh = _lamps
	many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(many)
	Bus.mail_received.connect(_on_mail)
	refresh()

func _case() -> void:
	var k := MeshKit.new()
	var wood := Shell.oak()
	var brass := StationKit.surface("brass")
	var black := Mats.plain(BLACK, 0.38)
	var h := WIDE * 0.5
	# The table: plinth, panels, a shelf that leans to the operator.
	k.block(wood, Vector3(-h, 0, 0), Vector3(h, 0.12, 0.46), 0.012)
	k.block(wood, Vector3(-h + 0.03, 0.12, 0), Vector3(h - 0.03, SHELF - 0.05, 0.40), 0.0)
	for i in 5:
		var x := lerpf(-h + 0.32, h - 0.32, i / 4.0)
		k.box(wood, Vector3(x, 0.43, 0.402), Vector3(0.46, 0.46, 0.03), 0.014)
		k.box(brass, Vector3(x, 0.43, 0.418), Vector3(0.10, 0.018, 0.012), 0.003)
	for i in 6:
		var x := lerpf(-h + 0.04, h - 0.04, i / 5.0)
		k.block(wood, Vector3(x - 0.035, 0.1, 0), Vector3(x + 0.035, SHELF - 0.05, 0.44), 0.012)
	k.push(Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, SHELF, 0.40)))
	k.block(wood, Vector3(-h - 0.03, -0.05, -0.24), Vector3(h + 0.03, 0.0, 0.26), 0.012)
	k.block(black, Vector3(-h + 0.08, 0.0, -0.20), Vector3(h - 0.08, 0.008, 0.20), 0.003)
	# Keys and the collars out of which the cords come.
	for i in 14:
		var x := lerpf(-h + 0.2, h - 0.2, i / 13.0)
		for z: float in [-0.12, -0.04]:
			k.cylinder(brass, Vector3(x, 0.006, z), 0.016, 0.012, 12, 0.002)
		k.cylinder(brass, Vector3(x, 0.006, 0.09), 0.013, 0.006, 12)
		k.push(Transform3D(Basis(Vector3.RIGHT, -0.35 if i % 3 else 0.3), Vector3(x, 0.01, 0.09)))
		k.cylinder(StationKit.surface("chrome"), Vector3.ZERO, 0.004, 0.03, 8)
		k.sphere(StationKit.surface("key_accent" if i % 5 == 1 else "key_light"), Vector3(0, 0.034, 0), 0.009, 10)
		k.pop()
	k.pop()
	# The upright: black panel in a frame, cornice, pilasters.
	k.block(wood, Vector3(-h, SHELF, 0), Vector3(h, 2.30, 0.14), 0.0)
	k.block(black, Vector3(-h + 0.10, SHELF + 0.06, 0.13), Vector3(h - 0.10, HIGH + 0.05, FACE_Z), 0.004)
	for s: float in [-1.0, 1.0]:
		k.block(wood, Vector3(s * (h - 0.05) - 0.06, SHELF, 0), Vector3(s * (h - 0.05) + 0.06, 2.30, 0.25), 0.014)
		for f: float in [-0.028, 0.0, 0.028]:
			k.box(wood, Vector3(s * (h - 0.05) + f, 1.55, 0.252), Vector3(0.012, 1.1, 0.012), 0.004)
	k.block(wood, Vector3(-h - 0.02, 2.17, 0), Vector3(h + 0.02, 2.36, 0.27), 0.014)
	k.block(wood, Vector3(-h - 0.06, 2.36, 0), Vector3(h + 0.06, 2.41, 0.33), 0.016)
	k.block(wood, Vector3(-h - 0.10, 2.41, 0), Vector3(h + 0.10, 2.45, 0.38), 0.012)
	k.block(wood, Vector3(-h, LOW - 0.13, FACE_Z - 0.02), Vector3(h, LOW - 0.09, FACE_Z + 0.02), 0.006)
	# A pair of bells on top, and the globe of a lamp on either side.
	for s: float in [-1.0, 1.0]:
		k.lathe_at(brass, Vector3(s * 0.075, 2.45, 0.2), PackedVector2Array([Vector2(0.0, 0.085), Vector2(0.03, 0.08), Vector2(0.058, 0.055), Vector2(0.066, 0.022), Vector2(0.06, 0.02), Vector2(0.01, 0.022), Vector2(0.01, 0.0)]), 20)
		k.cylinder(brass, Vector3(s * 1.28, 2.45, 0.2), 0.05, 0.03, 16, 0.006)
		k.cylinder(brass, Vector3(s * 1.28, 2.48, 0.2), 0.014, 0.05, 10)
		k.sphere(Mats.glow(Color("#FFDFA8"), 2.4), Vector3(s * 1.28, 2.60, 0.2), 0.082, 18)
	k.sphere(brass, Vector3(0, 2.515, 0.24), 0.014, 10)
	add_child(k.instance("Case"))
	var sign_text := KeepSigns.letters("EVERY ROOM IN THIS KEEP", "brass", 0.085, LevelMats.gilt(), 0.008)
	sign_text.position = Vector3(0, 2.262, 0.272)
	add_child(sign_text)

# --- fields ---------------------------------------------------------------------------------------------------------------

static func columns_for(count: int) -> int:
	return clampi(count, 3, 6) if count <= 18 else 8

## Where a field lies on the panel, and how large it is.
static func spot(i: int, count: int) -> Rect2:
	var cols := columns_for(count)
	var rows := clampi(ceili(count / float(cols)), 1, 4)
	var wide := (WIDE - 0.26) / cols
	var size := Vector2(wide, minf((HIGH - LOW) / rows, minf(wide, 0.58)))
	return Rect2(Vector2(-WIDE * 0.5 + 0.13 + (i % cols) * size.x, HIGH - (int(i / float(cols)) + 1) * size.y), size)

func refresh() -> void:
	var shape := []
	for s in _sessions():
		shape.append([s["id"], str(s.get("label", s.get("name", ""))), (s.get("windows", []) as Array).map(func(w: Dictionary) -> String: return str(w.get("id", "")))])
	if shape != _shape:
		_shape = shape
		_lay_fields()
	_light()
	_hang_cords()

func _sessions() -> Array:
	return KeepRoll.sessions().slice(0, 32)

func _lay_fields() -> void:
	for c in _built.get_children():
		c.queue_free()
	_fields.clear()
	_lamp_of.clear()
	var k := MeshKit.new()
	var brass := StationKit.surface("brass")
	var hole := Mats.plain(Color("#020202"), 1.0)
	var card := Mats.plain(Color("#D9CFB2"), 0.85)
	var at: Array[Vector3] = []
	var bezel := Mats.plain(Color("#0A0908"), 0.6)
	var jewel_mesh := SphereMesh.new()
	jewel_mesh.radius = 0.026
	jewel_mesh.height = 0.052
	jewel_mesh.radial_segments = 14
	jewel_mesh.rings = 7
	var lowest := HIGH
	for i in _shape.size():
		var r := spot(i, _shape.size())
		# Everything grows with the field, so that few rooms are written large.
		var m := clampf(minf(r.size.x / 0.34, r.size.y / 0.36), 0.75, 1.6)
		var c := r.get_center()
		var f := Field.new()
		f.session = _shape[i][0]
		f.origin = c
		var z := FACE_Z
		var top := r.end.y - 0.050 * m
		# Thin brass lines keep the fields apart.
		k.block(brass, Vector3(r.end.x - 0.002, r.end.y - 0.36 * m, z), Vector3(r.end.x + 0.002, r.end.y - 0.02, z + 0.003), 0.0)
		_ring(k, brass, Vector3(c.x - 0.05 * m, top - 0.01, z), 0.031 * m, 0.008 * m)
		var jewel := MeshInstance3D.new()
		jewel.mesh = jewel_mesh
		f.jewel = StandardMaterial3D.new()
		f.jewel.albedo_color = Color(0.22, 0.05, 0.01)
		f.jewel.roughness = 0.12
		f.jewel.emission_enabled = true
		f.jewel.emission = Color("#FF7A18")
		jewel.material_override = f.jewel
		jewel.position = Vector3(c.x - 0.05 * m, top - 0.01, z + 0.002)
		jewel.scale = Vector3(m, m, m)
		jewel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_built.add_child(jewel)
		# The shutter: it falls when the line calls, and the mark behind it shows.
		k.block(bezel, Vector3(c.x + 0.016 * m, top - 0.042 * m, z), Vector3(c.x + 0.084 * m, top + 0.022 * m, z + 0.004), 0.0)
		var mark := KeepSigns.label("!", "sign", 0.062 * m, Color("#FFB040") * 1.6, false)
		mark.position = Vector3(c.x + 0.05 * m, top - 0.008 * m, z + 0.006)
		_built.add_child(mark)
		f.flap = Node3D.new()
		f.flap.position = Vector3(c.x + 0.05 * m, top - 0.042 * m, z + 0.008)
		f.flap.scale = Vector3(m, m, m)
		var leaf := MeshInstance3D.new()
		var leaf_mesh := BoxMesh.new()
		leaf_mesh.size = Vector3(0.066, 0.062, 0.003)
		leaf_mesh.material = Mats.plain(Color("#D9AC58"), 0.34, 0.45)
		leaf.mesh = leaf_mesh
		leaf.position.y = 0.031
		f.flap.add_child(leaf)
		_built.add_child(f.flap)
		# The card with the name of the room.
		var wide := r.size.x - 0.05
		var foot := top - 0.112 * m
		k.block(card, Vector3(c.x - wide * 0.5, foot, z), Vector3(c.x + wide * 0.5, foot + 0.052 * m, z + 0.004), 0.0)
		k.block(brass, Vector3(c.x - wide * 0.5 - 0.004, foot - 0.005, z), Vector3(c.x + wide * 0.5 + 0.004, foot + 0.002, z + 0.008), 0.0)
		var words := KeepSigns.label(KeepSigns.clean(_shape[i][1], 22).to_upper(), "sign", 0.043 * m, Color("#2A1D10"), true, wide - 0.02)
		words.position = Vector3(c.x, foot + 0.026 * m, z + 0.0055)
		_built.add_child(words)
		var ids: Array = _shape[i][2]
		var per := 4
		for j in mini(ids.size(), JACKS):
			var p := Vector3(c.x + ((j % per) - 1.5) * minf(wide / per, 0.092 * m), foot - 0.056 * m - (j / per) * 0.085 * m, z)
			if p.y < r.position.y + 0.02:
				break
			_ring(k, brass, p, 0.013 * m, 0.0045 * m)
			_disc(k, hole, p + Vector3(0, 0, 0.0012), 0.012 * m)
			f.windows.append(ids[j])
			_lamp_of.append(ids[j])
			at.append(p + Vector3(0, LAMP, 0.002))
			lowest = minf(lowest, p.y - 0.045)
		_fields[f.session] = f
	_trunks(k, lowest - 0.05, brass, hole, card)
	_built.add_child(k.instance("Fields"))
	_lamps.instance_count = 0
	_lamps.instance_count = at.size()
	for i in at.size():
		_lamps.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i]))

## Below the rooms: strips of jacks that lead to other keeps. Nobody has called there yet.
func _trunks(k: MeshKit, from: float, brass: Material, hole: Material, card: Material) -> void:
	var y := from
	while y > LOW + 0.03:
		k.block(card, Vector3(-WIDE * 0.5 + 0.16, y + 0.024, FACE_Z), Vector3(WIDE * 0.5 - 0.16, y + 0.036, FACE_Z + 0.002), 0.0)
		for i in 44:
			var p := Vector3(lerpf(-WIDE * 0.5 + 0.18, WIDE * 0.5 - 0.18, i / 43.0) + (0.008 if i % 4 < 2 else -0.008), y, FACE_Z)
			k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), p))
			k.torus(brass, 0.0115, 0.0038, 10, 4)
			k.pop()
			_disc(k, hole, p + Vector3(0, 0, 0.001), 0.0105)
		y -= 0.078

static func _ring(k: MeshKit, mat: Material, at: Vector3, radius: float, thick: float) -> void:
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at))
	k.torus(mat, radius, thick, 16, 6)
	k.pop()

static func _disc(k: MeshKit, mat: Material, at: Vector3, radius: float) -> void:
	for i in 12:
		var a := TAU * i / 12.0
		var b := TAU * (i + 1) / 12.0
		k.tri(mat, at, at + Vector3(cos(a), sin(a), 0) * radius, at + Vector3(cos(b), sin(b), 0) * radius)

func _light() -> void:
	for i in _lamp_of.size():
		var a := Store.agent(_lamp_of[i])
		var c := Color(0.10, 0.09, 0.08, 0.0)
		if not a.is_empty():
			c = Palette.state_color(str(a.get("state", "idle")))
			c.a = 0.12 if People.is_asleep(a) or a.get("state", "") == "idle" else 1.0
		_lamps.set_instance_color(i, c)
	for f: Field in _fields.values():
		var was := f.calls
		f.calls = f.windows.any(func(w: String) -> bool: return Store.agent(w).get("state", "") == "needs_input")
		if f.calls != was and is_inside_tree():
			Sfx.play_at("relay", f.flap, -8.0)
			create_tween().tween_property(f.flap, "rotation:x", 1.75 if f.calls else 0.0, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		elif f.calls != was:
			f.flap.rotation.x = 1.75 if f.calls else 0.0

func is_calling(session: String) -> bool:
	return _fields.has(session) and (_fields[session] as Field).calls

func fields() -> int:
	return _fields.size()

func _process(delta: float) -> void:
	_time += delta
	for f: Field in _fields.values():
		var on := 0.0
		if f.calls:
			on = 4.2 if Settings.calm else 2.6 + 2.6 * sin(_time * 5.0)
		f.shine = lerpf(f.shine, on, 1.0 - exp(-12.0 * delta))
		f.jewel.emission_energy_multiplier = Mats.energy(f.shine)

# --- cords ----------------------------------------------------------------------------------------------------------------

func _on_mail(mail: Dictionary) -> void:
	var line := [party(mail.get("from")), party(mail.get("to"))]
	if "" in line:
		return
	_mail.erase(line)
	_mail.append(line)
	if _mail.size() > LONGEST:
		_mail.pop_front()
	_hang_cords()

## The window at one end of a mail; "" for the person, TUIOS and other machines.
static func party(end: Variant) -> String:
	return str(end.get("window", "")) if end is Dictionary and end.get("window") != null else ""

## The jack of a window, in the space of the switchboard; Vector3.INF when it has none.
func jack(window: String) -> Vector3:
	var i := _lamp_of.find(window)
	return _lamps.get_instance_transform(i).origin - Vector3(0, LAMP, 0.002) if i >= 0 else Vector3.INF

func _hang_cords() -> void:
	var want := []
	var n := 0
	for w in _lamp_of:
		if Store.agent(w).get("state", "") == "working" and n < 10:
			want.append(["", w])
			n += 1
	want.append_array(_mail)
	if want == _drawn_cords:
		return
	_drawn_cords = want.duplicate(true)
	for c in _cords.get_children():
		c.queue_free()
	var k := MeshKit.new()
	var used := 0
	for line: Array in want:
		var b := jack(line[1])
		if b == Vector3.INF:
			continue
		var seed := Palette.hash_of(str(line[0]) + str(line[1]))
		var mat := Mats.plain(CORDS[seed % CORDS.size()], 0.85)
		if line[0] == "":
			# Out of the shelf, up in front of the panel, into the jack.
			var x := lerpf(-WIDE * 0.5 + 0.2, WIDE * 0.5 - 0.2, _nearest_collar(b.x, used) / 13.0)
			used += 1
			_cord(k, mat, Vector3(x, SHELF + 0.03, 0.30), b, 0.10 + (seed % 7) * 0.012, true)
		else:
			var a := jack(line[0])
			if a != Vector3.INF:
				_cord(k, mat, a, b, 0.0, false)
	_cords.add_child(k.instance("Cords"))

static func _nearest_collar(x: float, nudge: int) -> int:
	return clampi(roundi((x + WIDE * 0.5 - 0.2) / (WIDE - 0.4) * 13.0) + (nudge % 3 - 1) * 2, 0, 13)

func _cord(k: MeshKit, mat: Material, a: Vector3, b: Vector3, out: float, from_shelf: bool) -> void:
	var brass := StationKit.surface("brass")
	var path := PackedVector3Array()
	var tip_b := b + Vector3(0, -0.004, 0.075)
	if from_shelf:
		_plug(k, brass, mat, b)
		k.cylinder(brass, a - Vector3(0, 0.03, 0), 0.012, 0.03, 10)
		for i in 17:
			var t := i / 16.0
			var p := a.lerp(tip_b, t)
			p.z = lerpf(a.z, tip_b.z, t) + sin(PI * t) * out
			p.y = lerpf(a.y, tip_b.y, 1.0 - pow(1.0 - t, 1.7)) if t < 1.0 else tip_b.y
			path.append(p)
	else:
		_plug(k, brass, mat, a)
		_plug(k, brass, mat, b)
		var tip_a := a + Vector3(0, -0.004, 0.075)
		var sag := 0.10 + tip_a.distance_to(tip_b) * 0.32
		for i in 21:
			var t := i / 20.0
			var p := tip_a.lerp(tip_b, t)
			p.y -= sag * 4.0 * t * (1.0 - t)
			p.z += 0.05 * sin(PI * t)
			path.append(p)
	k.tube(mat, path, 0.0062, 7, 0.0, true)

func _plug(k: MeshKit, brass: Material, mat: Material, at: Vector3) -> void:
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5 + 0.05), at))
	k.cylinder(brass, Vector3.ZERO, 0.0085, 0.022, 10)
	k.cylinder(mat, Vector3(0, 0.022, 0), 0.0115, 0.048, 12, 0.003)
	k.cylinder(brass, Vector3(0, 0.070, 0), 0.0085, 0.008, 10)
	k.pop()
