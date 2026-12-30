class_name KeepFloor
extends Node3D
## One storey of the keep: gallery, portals, turrets, lamps, signs, things that people left there. Origin: axis of the well,
## on its floor. `near` is drawn only while the person is on this storey; the stones also show across the well.

const S := KeepParts.STOREY

var index := 0
var title := ""
var portals := {}                  ## slot -> RoomPortal
var near := Node3D.new()
var directory: DirectoryBoard
var region := NavigationRegion3D.new()

var _far := Node3D.new()           ## a few cheap lights for those who look from another storey; the flames and tubes that go with them always show
var _titles := Node3D.new()
var _guides := Node3D.new()
var _outer: Array[Node3D] = []     ## the outer wall of each side, with the floor before it
var _pieces := {}                  ## node -> its box in the world; only with the renderer of browsers, see show_as()
var _looked := []                  ## what show_as() went by the last time
var _banners := Node3D.new()
var _top := false
var _turrets: Array[StairTurret] = []
var _stair_texts: Array[Label3D] = []
var _tubes: Array[OmniLight3D] = []
var _flicker_mat: StandardMaterial3D
var _clock := 0.0
var _news := []                     ## a directory that nobody has read yet

func _init(at := 0) -> void:
	index = at
	name = "Floor%d" % at
	position.y = at * S

## top: nothing above yet, so the turrets end here.
func build(floor_title: String, top: bool) -> void:
	title = floor_title
	_top = top
	add_child(near)
	add_child(_far)
	add_child(_banners)
	await _stones()
	_occlude()
	_collide()
	await Breath.take()
	_build_turrets()
	await Breath.take()
	for slot in FloorPlan.slots_of(index):
		var p := RoomPortal.new(index, slot)
		p.transform = slot_transform(slot)
		p.framed = true
		add_child(p)
		portals[slot] = p
		await Breath.take()
	_lamps()
	await Breath.take()
	_probe()
	await _furnish()
	near.add_child(_titles)
	near.add_child(_guides)
	set_title(floor_title)

## Place of a slot on its storey: the threshold, the room towards -Z.
static func slot_transform(slot: String) -> Transform3D:
	var side := "NESW".find(slot[0])
	var x := -KeepParts.SLOT_X if slot[1] == "1" else KeepParts.SLOT_X
	return Transform3D(KeepParts.side_basis(side), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(x, 0, -KeepParts.OUTER))

func _centre_of(side: int) -> String:
	if side == 3:
		return "plain"
	if side == 2 and index == 0:
		return "gate"
	if side == 0:
		return "window"
	return "window" if (side + index) % 4 < 2 else "niche"

func _stones() -> void:
	for side in 4:
		var b := KeepParts.side_basis(side)
		var rail := "none" if index == 0 else ("lift" if side == 3 else "full")
		var doors: Array = FloorPlan.slots_of(index).filter(func(slot: String) -> bool: return slot[0] == "NESW"[side]).map(func(slot: String) -> float: return -KeepParts.SLOT_X if slot[1] == "1" else KeepParts.SLOT_X)
		# In few pieces, but one for each side: a renderer that gives a mesh only its best lamps then finds the right ones.
		_put(self, KeepParts.upper(rail, side % 2 == 0), b)
		await Breath.take()
		_outer.append(_put(self, KeepParts.lower(_centre_of(side), doors, index > 0 and side % 2 == 0), b))
		_put(near, KeepParts.tech(), b)
		await Breath.take()

func _put(to: Node3D, mesh: Mesh, b: Basis) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.basis = b
	to.add_child(mi)
	return mi

## What hides things: the gallery floors, and the outer wall between the portals.
func _occlude() -> void:
	var k := MeshKit.new()
	for side in 4:
		k.push(Transform3D(KeepParts.side_basis(side), Vector3.ZERO))
		k.quad(null, Vector3(-8.2, -0.15, -8.2), Vector3(8.2, -0.15, -8.2), Vector3(8.2, -0.15, -14.0), Vector3(-8.2, -0.15, -14.0))
		if side != 2 or index > 0:
			for x: Vector2 in [Vector2(-14.0, -8.7), Vector2(-5.3, -2.3), Vector2(2.3, 5.3), Vector2(8.7, 14.0)]:
				k.quad(null, Vector3(x.x, 0.0, -13.8), Vector3(x.y, 0.0, -13.8), Vector3(x.y, 6.8, -13.8), Vector3(x.x, 6.8, -13.8))
		k.pop()
	var arrays := k.bake().surface_get_arrays(0)
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX])
	var o := OccluderInstance3D.new()
	o.occluder = shape
	add_child(o)

## What the wet floors and the brass mirror. Taken once, when somebody first comes to this storey.
func _probe() -> void:
	if Settings.quality == 0:
		return
	var p := ReflectionProbe.new()
	p.size = Vector3(28.6, S + 0.6, 28.6)
	p.position = Vector3(0, S * 0.5, 0)
	p.origin_offset = Vector3(4.6, -1.4, 6.2)
	p.box_projection = true
	p.interior = true
	p.intensity = 0.85
	p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	p.max_distance = 45.0
	near.add_child(p)

func _collide() -> void:
	var body := StaticBody3D.new()
	body.name = "Stone"
	body.collision_mask = 0
	body.set_meta("surface", "tile" if index % 2 == 0 else "stone")
	add_child(body)
	for side in 4:
		var b := KeepParts.side_basis(side)
		var box := func(centre: Vector3, size: Vector3) -> void: KeepParts.collide_box(body, b * centre, size, b)
		box.call(Vector3(0, -0.25, -11.0), Vector3(17.4, 0.5, 6.1))
		if side % 2 == 1 or index == 0:
			box.call(Vector3(11.35, -0.25, -11.35), Vector3(5.3, 0.5, 5.3))
		else:
			var kit := MeshKit.new()
			KeepParts.ring_plate(kit, null, KeepParts.rect_rim(Rect2(8.65, -14.0, 5.35, 5.35)), Vector2(KeepParts.TURRET, -KeepParts.TURRET), KeepParts.TURRET_R - 0.1, 0.0, false)
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(kit.bake().get_faces())
			var c := CollisionShape3D.new()
			c.shape = shape
			c.basis = b
			body.add_child(c)
		# Outer wall, open at the portals and at the gate.
		if side == 2 and index == 0:
			for s: float in [-1.0, 1.0]:
				box.call(Vector3(s * 8.3, 3.4, -13.7), Vector3(11.4, 6.8, 0.6))
		else:
			box.call(Vector3(0, 3.4, -13.7), Vector3(10.8, 6.8, 0.6))
			for s: float in [-1.0, 1.0]:
				box.call(Vector3(s * 11.3, 3.4, -13.7), Vector3(5.4, 6.8, 0.6))
		for s: float in [-1.0, 1.0]:
			for x: float in [KeepParts.RESPOND_X, KeepParts.CORNER_X]:
				box.call(Vector3(s * x, 1.7, -13.3), Vector3(0.76, 3.4, 0.5))
			box.call(Vector3(s * KeepParts.PIER_X, 2.5, -9.06), Vector3(0.42, 5.0, 0.24))
		for x: float in [-KeepParts.PIER_X, KeepParts.PIER_X, KeepParts.PIER]:
			var c := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.57
			cyl.height = 5.0
			c.shape = cyl
			c.position = b * Vector3(x, 2.5, -KeepParts.PIER)
			body.add_child(c)
		if index > 0:
			if side == 3:
				for s: float in [-1.0, 1.0]:
					box.call(Vector3(s * 4.85, 0.7, -8.22), Vector3(7.1, 1.4, 0.34))
			else:
				box.call(Vector3(0, 0.7, -8.22), Vector3(17.0, 1.4, 0.34))

func _build_turrets() -> void:
	for t in _turrets:
		t.queue_free()
	_turrets.clear()
	for side: int in [0, 2]:
		var t := StairTurret.new()
		t.transform = Transform3D(KeepParts.side_basis(side), Vector3.ZERO) * Transform3D(Basis(Vector3.UP, -PI * 0.25), Vector3(KeepParts.TURRET, 0, -KeepParts.TURRET))
		add_child(t)
		t.build(not _top, index > 0)
		_turrets.append(t)

## A storey was put on top of this one.
func continue_up() -> void:
	if _top:
		_top = false
		_build_turrets()
		_say_where_stairs_go()

# --- light ------------------------------------------------------------------------------------------------------------

func _omni(parent: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.2
	l.light_volumetric_fog_energy = 0.7
	parent.add_child(l)
	return l

func _lamps() -> void:
	var warm := Color("#FFC894")
	var glows := MeshKit.new()
	for side in 4:
		var b := KeepParts.side_basis(side)
		for x: float in [-6.45, 6.45]:
			_lantern(b * Vector3(x, 0, -11.0), b, glows)
			_omni(near, b * Vector3(x, 4.0, -10.9), warm, 3.2, 8.0)
		_far_light(b * Vector3(0, 4.4, -11.0), warm)
		# Tubes under the cable tray. The odd one is dying.
		for x: float in [-5.65, 5.65]:
			var dying := x == 5.65 and side == index % 4
			var mat := LevelMats.neon(Color("#CFE4FF"), 4.0) if dying else Mats.glow(Color("#CFE4FF"), 4.0)
			for z: float in [-0.05, 0.05]:
				glows.tube(mat, PackedVector3Array([b * Vector3(x - 0.62, 2.925, -9.38 + z), b * Vector3(x + 0.62, 2.925, -9.38 + z)]), 0.018, 6)
			if x < 0.0 or dying:
				var l := _omni(near, b * Vector3(x, 2.6, -9.6), Color("#BFD8FF"), 1.1, 5.0)
				if dying:
					_flicker_mat = mat
					_tubes.append(l)
		if _centre_of(side) == "window":
			_moonlight(b)
	var shine := glows.instance("Glows")
	shine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shine)
	set_process(true)

func _far_light(at: Vector3, color: Color) -> void:
	_omni(_far, at, color, 3.6, 10.5)

## A lantern on a chain from the boss of a vault.
func _lantern(at: Vector3, b: Basis, glows: MeshKit) -> void:
	var lamp := Props.make("lantern_chandelier_01")
	lamp.position = at + Vector3(0, 4.95, 0)
	lamp.basis = b
	near.add_child(lamp)
	near.add_child(CoreShaft.chain(at + Vector3(0, 4.93, 0), at + Vector3(0, 5.7, 0), 0.0))
	glows.lathe_at(Mats.glow(Color("#FFB35C"), 7.0), at + Vector3(0, 4.36, 0), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.03, 0.02), Vector2(0.035, 0.06), Vector2(0.012, 0.14), Vector2(0.0, 0.17)]), 8)

## Moon through a tall window: a slanted beam with the shadow of the tracery.
func _moonlight(b: Basis) -> void:
	var s := SpotLight3D.new()
	s.light_color = Palette.MOON
	s.light_energy = 14.0
	s.spot_range = 13.0
	s.spot_angle = 34.0
	s.spot_attenuation = 0.5
	s.light_volumetric_fog_energy = 2.0
	s.light_specular = 0.3
	s.position = b * Vector3(0.0, 6.6, -16.2)
	s.basis = b * Basis.looking_at(Vector3(0.0, -5.0, 7.0))
	Shades.wish(s, 1)
	s.shadow_caster_mask = 1
	s.light_projector = _window_cookie()
	near.add_child(s)
	_omni(near, b * Vector3(0, 3.0, -12.6), Palette.MOON, 1.0, 4.5)

static var _cookie: Texture2D

## Light through three lancets. Drawn once, small: it only ever lies on a floor.
static func _window_cookie() -> Texture2D:
	if _cookie == null:
		var img := Image.create_empty(128, 128, true, Image.FORMAT_RGB8)
		for y in 128:
			for x in 128:
				var u := (x - 64) / 40.0
				var v := (96 - y) / 74.0
				var lit := 0.0
				for i in 3:
					var c := (i - 1) * 0.68
					var h := 0.72 if i != 1 else 0.92
					var w := 0.27 * (1.0 if v < h - 0.24 else sqrt(maxf((h - v) / 0.24, 0.0)))
					if v > 0.0 and v < h and absf(u - c) < w:
						lit = 1.0
				var lead := 0.35 if (posmod(x + y, 9) == 0 or posmod(x - y, 9) == 0) else 1.0
				img.set_pixel(x, y, Color(0.8, 0.9, 1.0) * lit * lead)
		img.generate_mipmaps()
		_cookie = ImageTexture.create_from_image(img)
	return _cookie

func _process(delta: float) -> void:
	if _tubes.is_empty() or not near.visible:
		return
	_clock += delta
	var n := sin(_clock * 23.0) * sin(_clock * 7.3) + sin(_clock * 1.9)
	var on := 1.0 if n > -0.55 else 0.12
	for l in _tubes:
		l.light_energy = 1.1 * on
	_flicker_mat.emission_energy_multiplier = Mats.energy(4.0 * on + 0.05)

# --- signs --------------------------------------------------------------------------------------------------------------

func set_title(text: String) -> void:
	title = text
	for c in _titles.get_children():
		c.queue_free()
	var gilt := LevelMats.gilt()
	# Over the directory, opposite the lift.
	var b := KeepParts.side_basis(3)
	var name_plate := KeepSigns.letters(text.to_upper(), "stone", 0.62, gilt, 0.05, 6.4)
	name_plate.transform = Transform3D(b, b * Vector3(0, 4.55, -13.36))
	_titles.add_child(name_plate)
	var sub := KeepSigns.letters("FLOOR %s" % ("0  ·  GROUND" if index == 0 else str(index)), "stone", 0.3, gilt, 0.03, 4.0)
	sub.transform = Transform3D(b, b * Vector3(0, 5.12, -13.36))
	_titles.add_child(sub)
	# On the frieze, for the whole well to read.
	for side: int in ([0, 1, 2, 3] if index > 0 else [0, 1, 3]):
		var fb := KeepParts.side_basis(side)
		var f := KeepSigns.letters("%d  ·  %s" % [index, text.to_upper()], "stone", 0.34, gilt, 0.03, 9.0)
		f.transform = Transform3D(fb, fb * Vector3(0, 6.68, -7.985))
		add_child(f)
		f.add_to_group("frieze_%d" % get_instance_id())

func _clear_frieze() -> void:
	for n in get_tree().get_nodes_in_group("frieze_%d" % get_instance_id()):
		n.queue_free()

func retitle(text: String) -> void:
	if text != title:
		_clear_frieze()
		set_title(text)

## Who lives here, for those who look: lines on the floor and cloth over the balustrade, in the colour of each room.
func dress() -> void:
	draw_guides()
	_hang_banners()

## A banner for every room, on the well side of the balustrade in front of it. One sees from below which floors live.
func _hang_banners() -> void:
	for c in _banners.get_children():
		c.queue_free()
	if index == 0:
		return
	for slot: String in portals:
		var p: RoomPortal = portals[slot]
		if p.session_id == "":
			continue
		var k := MeshKit.new()
		var cloth := LevelMats.cloth(p.accent)
		var rows: Array[PackedVector3Array] = []
		for i in 15:
			var t := i / 14.0
			var row := PackedVector3Array()
			for j in 9:
				var u := j / 8.0 * 2.0 - 1.0
				# Folds that open towards the foot, which ends in two tails.
				var drop := lerpf(0.98, -2.35 - 0.45 * absf(u), t)
				row.append(Vector3(u * 0.56, drop, 0.07 + 0.05 * t * sin(u * 5.2 + 0.7) + 0.03 * sin(t * 5.0 + u)))
			rows.append(row)
		k.grid(cloth, rows)
		k.grid(cloth, rows, true)
		for s: float in [-1.0, 1.0]:
			var hem := PackedVector3Array()
			for row in rows:
				hem.append(row[8 if s > 0.0 else 0])
			k.tube(LevelMats.gilt(), hem, 0.014, 4, 0.0, false)
		k.tube(LevelMats.gilt(), rows[14], 0.016, 4, 0.0, false)
		k.tube(LevelMats.brass(), PackedVector3Array([Vector3(-0.66, 1.0, 0.05), Vector3(0.66, 1.0, 0.05)]), 0.024, 8)
		var n := k.instance("Banner_" + slot)
		var turned := KeepParts.side_basis("NESW".find(slot[0]))
		n.transform = Transform3D(turned, turned * Vector3(-5.65 if slot[1] == "1" else 5.65, 0, -KeepParts.WELL + 0.12))
		_banners.add_child(n)
		var mark := KeepSigns.mark(0.24, LevelMats.gilt(), 0.02)
		mark.position = Vector3(0, 0.36, 0.14)
		n.add_child(mark)
		var number := KeepSigns.letters(p.number(), "stone", 0.42, LevelMats.gilt(), 0.02)
		number.position = Vector3(0, -0.55, 0.15)
		n.add_child(number)

## Painted lines on the floor, from the lift (or the gate) to every door.
func draw_guides() -> void:
	for c in _guides.get_children():
		c.queue_free()
	var lane := 0
	for slot: String in ["N1", "N2", "E1", "E2", "S1", "S2", "W1", "W2"]:
		if not portals.has(slot) or (portals[slot] as RoomPortal).session_id == "":
			continue
		var p: RoomPortal = portals[slot]
		var k := MeshKit.new()
		k.ribbon(LevelMats.paint(p.accent.lerp(Color.WHITE, 0.1), 0.4, 0.25), _route(slot, lane), 0.075)
		var line := k.instance("Guide_" + slot)
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_guides.add_child(line)
		lane += 1

## Way round the gallery from the start to a door, shifted by the lane so that lines run side by side.
func _route(slot: String, lane: int) -> PackedVector3Array:
	var o := (lane - 3.5) * 0.115
	var start_side := 2 if index == 0 else 3
	var side := "NESW".find(slot[0])
	var steps := posmod(side - start_side, 4)
	var x := -KeepParts.SLOT_X if slot[1] == "1" else KeepParts.SLOT_X
	var hand := 1.0 if steps == 1 or steps == 2 or (steps == 0 and x > 0.0) else -1.0   # clockwise is +1
	var r := 10.75 + o
	var pts := PackedVector3Array()
	var b := KeepParts.side_basis(start_side)
	pts.append(b * Vector3(o * 1.2, 0, -8.95 if index > 0 else -13.2))
	pts.append(b * Vector3(o * 1.2, 0, -r))
	var turns := (steps if hand > 0.0 else posmod(-steps, 4))
	var at := start_side
	for t in turns:
		var bb := KeepParts.side_basis(at)
		var q := 9.62 + o * 0.7
		pts.append(bb * Vector3(hand * 6.0, 0, -r))
		pts.append(bb * Vector3(hand * q, 0, -q))
		at = posmod(at + int(hand), 4)
		pts.append(KeepParts.side_basis(at) * Vector3(-hand * 6.0, 0, -r))
	var last := KeepParts.side_basis(at)
	pts.append(last * Vector3(x + o * 0.6 * hand, 0, -r))
	pts.append(last * Vector3(x + o * 0.6 * hand, 0, -13.0))
	for i in pts.size():
		pts[i].y = 0.006 + lane * 0.0004
	return pts

# --- things ---------------------------------------------------------------------------------------------------------------

var _solids: Array = []   ## [centre, size, basis] of furniture, for collision and navigation

func _prop(id: String, at: Vector3, b := Basis.IDENTITY, turn := 0.0, solid := true) -> Node3D:
	var p := Props.make(id)
	p.transform = Transform3D(b * Basis(Vector3.UP, turn), b * at)
	near.add_child(p)
	if solid:
		var box := Props.bounds(id)
		_solid(p.transform * box.get_center(), box.size, p.basis)
	return p

func _solid(centre: Vector3, size: Vector3, b := Basis.IDENTITY) -> void:
	_solids.append([centre, size, b])

func _furnish() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4096 + index * 17
	_west_wall()
	await Breath.take()
	for side in 4:
		var b := KeepParts.side_basis(side)
		match _centre_of(side):
			"niche": _niche(b, side)
			"window":
				if side != 2:
					_notices(b, rng)
		if not (side == 2 and index == 0):
			_wall_kit(b, side)
		await Breath.take()
	var sets: Array[Callable] = [_coffee, _stores, _machine, _library]
	sets[index % 4].call(KeepParts.side_basis(3))
	await Breath.take()
	sets[(index + 2) % 4].call(KeepParts.side_basis(1))
	await Breath.take()
	for side: int in [0, 2]:
		_stair_signs(KeepParts.side_basis(side))
	_say_where_stairs_go()
	var body := get_node("Stone") as StaticBody3D
	for f: Array in _solids:
		KeepParts.collide_box(body, f[0], f[1], f[2])
	Contact.spread(near, _solids)

## Opposite the lift: the directory, a clock, a big number.
func _west_wall() -> void:
	var b := KeepParts.side_basis(3)
	directory = DirectoryBoard.new(index)
	directory.transform = Transform3D(b, b * Vector3(0, 1.95, -13.4))
	near.add_child(directory)
	var n := KeepSigns.letters(str(index), "sign", 2.6, LevelMats.paint(Palette.ORANGE, 0.42), 0.0)
	n.transform = Transform3D(b, b * Vector3(2.95, 1.75, -13.385))
	near.add_child(n)
	var word := KeepSigns.letters("FLOOR", "sign", 0.42, LevelMats.paint(Palette.ORANGE, 0.42), 0.0)
	word.transform = Transform3D(b, b * Vector3(2.95, 3.0, -13.385))
	near.add_child(word)
	var clock := Props.make("wall_clock")
	clock.transform = Transform3D(b.scaled(Vector3.ONE * 1.6), b * Vector3(-2.6, 3.1, -13.39))
	near.add_child(clock)
	var phone := Props.make("korean_public_payphone_01")
	phone.transform = Transform3D(b, b * Vector3(-2.6, 1.05, -13.3))
	near.add_child(phone)
	_solid(b * Vector3(-2.6, 1.4, -13.25), Vector3(0.45, 0.8, 0.35), b)
	var l := _omni(near, b * Vector3(0, 3.35, -12.3), Color("#FFD9A0"), 1.6, 4.0)
	l.light_specular = 0.2

func _niche(b: Basis, side: int) -> void:
	var k := MeshKit.new()
	k.block(LevelMats.trim(), Vector3(-0.8, 0.8, -13.98), Vector3(0.8, 1.15, -13.0), 0.04)
	k.block(LevelMats.ashlar(), Vector3(-1.05, 0.0, -13.5), Vector3(1.05, 0.82, -12.75), 0.05)
	var base := k.instance("Plinth")
	base.basis = b
	near.add_child(base)
	_solid(b * Vector3(0, 0.6, -13.2), Vector3(2.1, 1.2, 0.95), b)
	var which := (index + side) % 3
	var text: String
	match which:
		0:
			var p := Props.make("gothic_statue")
			p.transform = Transform3D(b, b * Vector3(0.04, 1.16, -13.05))
			near.add_child(p)
			text = "THE DAEMON\nKEEPER OF THINGS THAT NEVER STOP"
		1:
			var p := Props.make("marble_bust_01")
			p.transform = Transform3D(b.scaled(Vector3.ONE * 2.3), b * Vector3(0, 1.15, -13.35))
			near.add_child(p)
			text = "THE FIRST ADMINISTRATOR\nHE LEFT NO PASSWORD"
		_:
			var p := Props.make("concrete_cat_statue")
			p.transform = Transform3D(b.scaled(Vector3.ONE * 4.2), b * Vector3(0, 1.15, -13.4))
			near.add_child(p)
			text = "HEAD OF SECURITY"
	var plate := MeshKit.new()
	plate.box(LevelMats.brass(), Vector3(0, 0.45, -12.735), Vector3(1.3, 0.34, 0.03), 0.012)
	var pm := plate.instance("Plate")
	pm.basis = b
	near.add_child(pm)
	var l := KeepSigns.label(text, "stone", 0.075, Color("#1A1208"), true, 1.2)
	l.transform = Transform3D(b, b * Vector3(0, 0.45, -12.715))
	near.add_child(l)
	var spot := SpotLight3D.new()
	spot.light_color = Color("#FFC48A")
	spot.light_energy = 9.0
	spot.spot_range = 5.0
	spot.spot_angle = 32.0
	spot.transform = Transform3D(b * Basis.looking_at(Vector3(0, -2.2, -1.3)), b * Vector3(0, 4.3, -11.9))
	near.add_child(spot)
	for s: float in [-1.0, 1.0]:
		var c := Props.make("brass_candleholders")
		c.transform = Transform3D(b, b * Vector3(s * 3.0, 0.0, -13.05))
		var bench := Props.make("woodentable_01")
		bench.transform = Transform3D(b, b * Vector3(s * 3.0, 0.0, -13.02))
		near.add_child(bench)
		c.position = b * Vector3(s * 3.0 - 0.1, 0.55, -13.02)
		near.add_child(c)
		_solid(b * Vector3(s * 3.0, 0.5, -13.05), Vector3(1.8, 1.0, 0.7), b)
	_omni(near, b * Vector3(0, 1.7, -12.4), Color("#FFA040"), 0.8, 4.0)

## A cork board on either side of a window.
func _notices(b: Basis, rng: RandomNumberGenerator) -> void:
	var board := Node3D.new()
	board.transform = Transform3D(b, b * Vector3(3.35, 1.75, -13.385))
	near.add_child(board)
	var k := MeshKit.new()
	k.box(LevelMats.wood(), Vector3(0, 0, 0.02), Vector3(1.62, 1.12, 0.05), 0.012)
	k.box(LevelMats.stone("dirty_carpet", 0.8, Color(1.9, 1.35, 0.85), {}), Vector3(0, 0, 0.044), Vector3(1.5, 1.0, 0.01), 0.0)
	board.add_child(k.instance("Cork"))
	var from := rng.randi() % KeepSigns.NOTICES.size()
	for i in 7:
		var paper := KeepSigns.paper(KeepSigns.NOTICES[(from + i * 3) % KeepSigns.NOTICES.size()], rng.randi())
		paper.position = Vector3(-0.56 + (i % 4) * 0.36 + rng.randf_range(-0.03, 0.03), 0.22 - int(i / 4.0) * 0.46 + rng.randf_range(-0.04, 0.04), 0.05 + 0.004 * (i % 3))
		board.add_child(paper)
	var sign_text := KeepSigns.FACILITY[(index * 2 + rng.randi() % 2) % KeepSigns.FACILITY.size()]
	_facility_sign(b, Vector3(-3.35, 2.1, -13.38), sign_text)
	var bench := Props.make("woodentable_01")
	bench.transform = Transform3D(b, b * Vector3(0, 0, -12.95))
	near.add_child(bench)
	_solid(b * Vector3(0, 0.3, -12.95), Vector3(1.8, 0.6, 0.66), b)

func _facility_sign(b: Basis, at: Vector3, text: String) -> void:
	var k := MeshKit.new()
	k.box(LevelMats.painted(Color(0.80, 0.33, 0.04)), Vector3(0, 0, 0.015), Vector3(1.6, 0.62, 0.03), 0.012)
	k.box(LevelMats.rubber(), Vector3(0, 0, 0.032), Vector3(1.5, 0.52, 0.004), 0.0)
	var n := k.instance("Sign")
	n.transform = Transform3D(b, b * at)
	near.add_child(n)
	var l := KeepSigns.label(text, "sign", 0.15, Palette.AMBER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.width = 1.4 / l.pixel_size
	l.position.z = 0.038
	n.add_child(l)

## By every portal: extinguisher, alarm, wall lamp, a camera that watches the door.
func _wall_kit(b: Basis, side: int) -> void:
	for s: float in [-1.0, 1.0]:
		var ext := Props.make("korean_fire_extinguisher_01")
		ext.transform = Transform3D(b, b * Vector3(s * 9.95, 0, -13.12))
		near.add_child(ext)
		var alarm := Props.make("fire_alarm")
		alarm.transform = Transform3D(b.scaled(Vector3.ONE * 1.5), b * Vector3(s * 9.95, 1.5, -13.39))
		near.add_child(alarm)
	var cam := Props.make("security_camera_01")
	cam.transform = Transform3D(b * Basis(Vector3.UP, -0.7), b * Vector3(4.72, 3.75, -13.0))
	near.add_child(cam)
	if (side + index) % 2 == 0:
		var bin := Props.make("metal_trash_can")
		bin.transform = Transform3D(b.scaled(Vector3.ONE * 0.8), b * Vector3(-4.05, 0, -13.05))
		near.add_child(bin)
		_solid(b * Vector3(-4.1, 0.4, -13.05), Vector3(1.4, 0.8, 0.5), b)

func _say_where_stairs_go() -> void:
	for l in _stair_texts:
		l.text = "STAIRS UP" if index == 0 else ("STAIRS DOWN" if _top else "UP AND DOWN")

func _stair_signs(b: Basis) -> void:
	var t := b * Basis(Vector3.UP, -PI * 0.25)
	var at := b * Vector3(KeepParts.TURRET, 0, -KeepParts.TURRET)
	var k := MeshKit.new()
	k.box(LevelMats.painted(Color(0.80, 0.33, 0.04)), Vector3(0, 3.02, KeepParts.TURRET_R + 0.06), Vector3(1.2, 0.26, 0.05), 0.015)
	var n := k.instance("StairSign")
	n.transform = Transform3D(t, at)
	near.add_child(n)
	var l := KeepSigns.label("", "sign", 0.18, Color("#140E08"))
	l.position = Vector3(0, 3.02, KeepParts.TURRET_R + 0.09)
	n.add_child(l)
	_stair_texts.append(l)
	var num := KeepSigns.letters(str(index), "sign", 1.05, LevelMats.paint(Palette.ORANGE, 0.42), 0.0)
	num.position = Vector3(0, 4.3, KeepParts.TURRET_R + 0.012)
	n.add_child(num)

# --- corner sets, drawn for the north-east corner ---------------------------------------------------------------------------

func _coffee(b: Basis) -> void:
	_prop("coffeecart_01", Vector3(11.5, 0, -12.85), b)
	_vending(b, Vector3(12.95, 0, -10.35))
	_prop("sofa_01", Vector3(12.9, 0, -12.2), b, -PI * 0.5)
	_prop("coffee_table_round_01", Vector3(11.7, 0, -11.35), b)
	_prop("modern_arm_chair_01", Vector3(10.45, 0, -11.0), b, 1.9)
	_prop("boombox", Vector3(11.75, 0.49, -11.4), b, 0.5, false)
	_prop("modified_thermos", Vector3(11.35, 0.49, -11.15), b, 1.0, false)
	_prop("potted_plant_02", Vector3(9.95, 0, -12.95), b)
	_prop("rubber_duck_toy", Vector3(11.95, 0.49, -11.05), b, 2.6, false)
	_facility_sign(b, Vector3(11.4, 2.7, -13.38), "CAFFEINE. LEVEL 4 CLEARANCE OR EXACT CHANGE")
	_omni(near, b * Vector3(11.4, 3.2, -11.6), Color("#FFC078"), 2.2, 5.0)
	_omni(near, b * Vector3(12.0, 1.4, -10.4), Color("#7FD8FF"), 1.4, 3.2)

func _stores(b: Basis) -> void:
	_prop("worn_metal_rack", Vector3(11.0, 0, -13.05), b)
	_prop("worn_metal_rack", Vector3(12.1, 0, -13.05), b)
	for i in 6:
		_prop(["cardboard_box_01", "metal_toolbox", "wooden_crate_01", "book_encyclopedia_set_01", "old_gas_mask", "cardboard_box_01"][i], Vector3(10.85 + (i % 2) * 1.2, [0.13, 0.13, 0.72, 0.72, 2.3, 1.3][i], -13.0), b, 0.1 * i, false)
	_prop("wine_barrel_01", Vector3(12.95, 0, -12.1), b)
	_prop("wine_barrel_01", Vector3(12.95, 0, -11.3), b, 1.0)
	_prop("wine_barrel_01", Vector3(12.95, 0.87, -11.7), b, 2.0)
	_prop("wooden_military_crate", Vector3(12.75, 0, -10.3), b, 1.45)
	_prop("wooden_military_crate", Vector3(12.8, 0.465, -10.35), b, 1.65)
	_prop("hand_truck", Vector3(11.75, 0, -11.9), b, -0.8)
	_prop("wooden_ladder", Vector3(9.95, 0, -12.6), b, 0.3)
	_prop("concrete_cat_statue", Vector3(12.8, 0.93, -10.35), b, -1.2, false)
	_omni(near, b * Vector3(11.6, 3.4, -11.6), Color("#FFB066"), 2.2, 5.5)

func _machine(b: Basis) -> void:
	_prop("utility_box_02", Vector3(11.1, 0, -13.1), b)
	_prop("utility_box_01", Vector3(12.0, 0, -13.1), b)
	_prop("power_box_01", Vector3(10.0, 1.6, -13.33), b, 0.0, false)
	_prop("portable_generator", Vector3(12.75, 0, -10.6), b, 1.4)
	_prop("propane_tank", Vector3(12.95, 0, -11.35), b)
	_prop("propane_tank", Vector3(12.55, 0, -11.65), b, 1.0)
	_prop("wetfloorsign_01", Vector3(10.6, 0, -11.2), b, 0.6, false)
	_prop("metal_tool_chest", Vector3(11.1, 1.12, -13.05), b, 0.1, false)
	# Risers go on through floor and vault.
	var k := MeshKit.new()
	var pipe := LevelMats.painted(Color(0.30, 0.36, 0.36))
	for i in 3:
		var at := Vector3(12.7 + 0.28 * (i % 2), 0, -12.95 + i * 0.36)
		k.cylinder([pipe, LevelMats.copper(), pipe][i], at, 0.12 - 0.02 * i, 6.6, 12)
		for y: float in [0.9, 3.1, 5.0]:
			k.cylinder(LevelMats.steel(), at + Vector3(0, y, 0), 0.17 - 0.02 * i, 0.06, 12, 0.01)
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(12.7, 1.5, -12.78)))
	k.torus(LevelMats.painted(Color(0.6, 0.06, 0.04)), 0.16, 0.018, 20, 6)
	for i in 3:
		k.push(Transform3D(Basis(Vector3.UP, PI * i / 3.0), Vector3.ZERO))
		k.box(LevelMats.painted(Color(0.6, 0.06, 0.04)), Vector3.ZERO, Vector3(0.3, 0.02, 0.02), 0.0)
		k.pop()
	k.pop()
	k.box(LevelMats.hazard(0.2), Vector3(11.55, 0.003, -12.6), Vector3(2.4, 0.006, 0.12), 0.0)
	var n := k.instance("Risers")
	n.basis = b
	near.add_child(n)
	_solid(b * Vector3(12.85, 1.5, -12.6), Vector3(0.7, 3.0, 1.2), b)
	_facility_sign(b, Vector3(11.55, 2.4, -13.38), "CAUTION: LIVE PROCESSES")
	_steam(b * Vector3(12.7, 3.2, -12.5))
	_omni(near, b * Vector3(11.4, 3.0, -11.4), Color("#FFB04A"), 2.0, 5.0)

func _library(b: Basis) -> void:
	_prop("wooden_bookshelf_worn", Vector3(10.6, 0, -13.1), b)
	_prop("wooden_bookshelf_worn", Vector3(12.02, 0, -13.1), b)
	for i in 6:
		_prop("book_encyclopedia_set_01", Vector3(10.35 + (i % 2) * 1.42 - 0.1 * (i % 3), [0.44, 0.44, 0.86, 0.86, 1.28, 1.28][i], -13.05), b, 0.0, false)
	_prop("armchair_01", Vector3(12.75, 0, -10.9), b, -PI * 0.5 - 0.3)
	_prop("greenchair_01", Vector3(10.55, 0, -11.1), b, 1.3)
	_prop("gothic_coffee_table", Vector3(11.7, 0, -11.2), b, 0.2)
	_prop("chess_set", Vector3(11.7, 0.56, -11.2), b, 0.35, false)
	_prop("vintage_grandfather_clock_01", Vector3(13.1, 0, -12.6), b, -PI * 0.5)
	_prop("fancy_picture_frame_02", Vector3(11.3, 2.75, -13.38), b, 0.0, false)
	_omni(near, b * Vector3(11.6, 2.6, -11.6), Color("#FFC078"), 2.4, 5.0)

## The machine that sells a quarter of a drink.
func _vending(b: Basis, at: Vector3) -> void:
	var k := MeshKit.new()
	var red := LevelMats.painted(Color(0.55, 0.05, 0.04))
	k.box(red, Vector3(0, 0.98, 0), Vector3(0.98, 1.9, 0.76), 0.04)
	k.box(LevelMats.iron(), Vector3(0, 0.05, 0), Vector3(0.9, 0.1, 0.7), 0.0)
	k.box(Mats.glow(Color("#FFE7C4"), 2.2), Vector3(0, 1.72, 0.386), Vector3(0.88, 0.32, 0.02), 0.0)
	k.box(LevelMats.rubber(), Vector3(-0.11, 1.0, 0.384), Vector3(0.66, 1.0, 0.012), 0.0)
	k.box(Mats.glow(Color("#BFE8FF"), 1.2), Vector3(-0.11, 1.495, 0.40), Vector3(0.62, 0.02, 0.02), 0.0)
	var cans: Array[Color] = [Color("#E0451B"), Color("#2C8FD6"), Color("#3FAF55"), Color("#E3B11D"), Color("#8A4FD0")]
	for r in 4:
		k.box(LevelMats.steel(), Vector3(-0.11, 0.57 + r * 0.235, 0.40), Vector3(0.62, 0.012, 0.03), 0.0)
		for c in 6:
			k.cylinder(Mats.glow(cans[(r + int(c / 2.0)) % 5], 0.55), Vector3(-0.36 + c * 0.1, 0.578 + r * 0.235, 0.405), 0.034, 0.125, 10, 0.008)
	k.box(LevelMats.rubber(), Vector3(-0.11, 0.3, 0.384), Vector3(0.5, 0.18, 0.012), 0.0)
	k.box(LevelMats.steel(), Vector3(0.35, 1.18, 0.39), Vector3(0.16, 0.34, 0.03), 0.01)
	k.box(Mats.glow(Palette.ORANGE, 3.0), Vector3(0.35, 1.29, 0.41), Vector3(0.11, 0.05, 0.01), 0.0)
	k.box(LevelMats.rubber(), Vector3(0.35, 1.12, 0.407), Vector3(0.05, 0.012, 0.01), 0.0)
	var n := k.instance("Vending")
	n.transform = Transform3D(b * Basis(Vector3.UP, -PI * 0.5), b * at)
	near.add_child(n)
	var l := KeepSigns.label("¼ COLA", "crt", 0.3, Color("#7A0F08"), false)
	l.position = Vector3(0, 1.735, 0.40)
	n.add_child(l)
	var small := KeepSigns.label("NOW WITH 25% COLA", "crt", 0.085, Color("#7A0F08"), false)
	small.position = Vector3(0, 1.6, 0.40)
	n.add_child(small)
	_solid(n.transform * Vector3(0, 0.98, 0), Vector3(0.98, 1.96, 0.76), n.basis)

func _steam(at: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 24
	p.lifetime = 2.6
	p.position = at
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(-0.5, 0.6, 0.6)
	m.spread = 14.0
	m.initial_velocity_min = 0.6
	m.initial_velocity_max = 1.1
	m.gravity = Vector3(0, 0.35, 0)
	m.scale_min = 0.4
	m.scale_max = 1.4
	m.color_ramp = SoftSprite.fade(Color(0.8, 0.86, 0.95, 0.10))
	p.process_material = m
	p.draw_pass_1 = SoftSprite.quad(0.55)
	near.add_child(p)

# --- what is drawn ----------------------------------------------------------------------------------------------------------

## here: the person is on this storey. seen: some of it shows across the well.
## eye: where they look from, and hole: the door through which they do, if they are not in the keep itself. Both matter only
## to the renderer of browsers.
func show_as(here: bool, seen: bool, eye := Vector3.INF, hole: Peephole = null) -> void:
	visible = here or seen
	_far.visible = seen and not here
	if near.visible != here:
		near.visible = here
		_read_out()
	if visible and Moods.plain():
		_leave_out(here, eye, hole)

## Walls and doors behind the edge of a floor that is above the eye, and what one does not see through the door.
func _leave_out(here: bool, eye: Vector3, hole: Peephole) -> void:
	if not _looked.is_empty() and _looked[0] == here and _looked[2] == hole and (_looked[1] as Vector3).distance_to(eye) < float(_looked[3]):
		return
	_looked = [here, eye, hole, hole.step(eye) if hole else 0.2]
	if _pieces.is_empty():
		for n in get_children() + near.get_children():
			# A reflection would be painted again each time it comes back. Signs are made new now and then.
			if n is Node3D and not (n is ReflectionProbe or n is CollisionObject3D or n in [near, _far, _titles, _guides]):
				# The lamps of a turret stay between its walls.
				var box := Peephole.box_of(n, not n is StairTurret)
				if box.has_surface():
					_pieces[n] = box
	var from := eye - Vector3(0, index * S, 0)
	for n: Variant in _pieces:
		if not is_instance_valid(n) or (not here and (n as Node).get_parent() == near):
			continue
		var on := here
		if not on:
			var side := _outer.find(n)
			# As far out as the sign of a door hangs: what is that low there hides the top of the door as well.
			on = over_edge(from, side, KeepParts.OUTER, 6.6) if side >= 0 else over_edge(from, "NESW".find((n as RoomPortal).slot[0]), 12.4, 3.9) if n is RoomPortal else true
		(n as Node3D).visible = on and (hole == null or hole.shows(eye, _pieces[n]))

## Whether an eye sees something of what stands on a side of this storey, that far out from the middle and that high above the
## floor. All as the storey measures it, so an eye below has y < 0.
static func over_edge(eye: Vector3, side: int, out: float, high: float) -> bool:
	if not eye.is_finite() or eye.y >= 0.0:
		return true
	var before := (KeepParts.side_basis(side).inverse() * eye).z + KeepParts.WELL
	return before > 0.0 and -eye.y * (out - KeepParts.WELL) / before < high

## The board on the wall is written again when somebody is there to read it.
func set_directory(data: Array) -> void:
	_news = data
	_read_out()

func _read_out() -> void:
	if near.visible and _news:
		directory.refresh(_news)
		_news = []

# --- navigation -----------------------------------------------------------------------------------------------------------

func bake_navigation(extra: PackedVector3Array = PackedVector3Array(), holes: Array = []) -> void:
	var src := NavigationMeshSourceGeometryData3D.new()
	var faces := PackedVector3Array()
	var rects: Array[Rect2] = [Rect2(-13.4, -13.4, 26.8, 5.2), Rect2(-13.4, 8.2, 26.8, 5.2), Rect2(-13.4, -8.2, 5.2, 16.4), Rect2(8.2, -8.2, 5.2, 16.4)]
	if index == 0:
		rects.append(Rect2(-8.2, -8.2, 16.4, 16.4))
	for r in rects:
		faces.append_array(rect_faces(r, 0.0))
	faces.append_array(extra)
	for t in _turrets:
		var steps := StairTurret.ramp_faces(StairTurret.STEPS) if not _top else PackedVector3Array()
		if index > 0:
			steps.append_array(StairTurret.landing_faces())
		for v in steps:
			faces.append(t.transform * v)
	src.add_faces(faces, Transform3D.IDENTITY)
	for side in 4:
		var b := KeepParts.side_basis(side)
		for x: float in [-KeepParts.PIER_X, KeepParts.PIER_X, KeepParts.PIER]:
			_carve(src, b * Vector3(x, 0, -KeepParts.PIER), Vector2(1.1, 1.1), b)
		if side % 2 == 0:
			# The shell of a turret, but not its door.
			var t := _turrets[int(side / 2.0)].transform
			for i in range(1, 8):
				var fb := Basis(Vector3.UP, TAU * i / 8.0)
				_carve(src, t * (fb * Vector3(0, 0, KeepParts.TURRET_R - 0.1)), Vector2(1.6, 0.22), t.basis * fb, 1.6)
	for f: Array in _solids:
		if (f[0] as Vector3).y - (f[1] as Vector3).y * 0.5 < 1.0:
			_carve(src, f[0], Vector2(f[1].x, f[1].z), f[2])
	for h: Array in holes:
		_carve(src, h[0], h[1], h[2] if h.size() > 2 else Basis.IDENTITY)
	var nav := NavigationMesh.new()
	# The same cells as in the rooms: a map takes only one size.
	nav.cell_size = 0.1
	nav.cell_height = 0.1
	nav.agent_radius = 0.3
	nav.agent_height = 1.8
	nav.agent_max_climb = 0.3
	nav.agent_max_slope = 46.0
	NavigationServer3D.bake_from_source_geometry_data(nav, src)
	var map := get_world_3d().navigation_map
	if not is_equal_approx(NavigationServer3D.map_get_cell_size(map), nav.cell_size):
		NavigationServer3D.map_set_cell_size(map, nav.cell_size)
		NavigationServer3D.map_set_cell_height(map, nav.cell_height)
	region.navigation_mesh = nav
	if region.get_parent() == null:
		add_child(region)

static func rect_faces(r: Rect2, y: float) -> PackedVector3Array:
	var a := Vector3(r.position.x, y, r.position.y)
	var b := Vector3(r.end.x, y, r.position.y)
	var c := Vector3(r.end.x, y, r.end.y)
	var d := Vector3(r.position.x, y, r.end.y)
	return PackedVector3Array([a, b, c, a, c, d])

static func _carve(src: NavigationMeshSourceGeometryData3D, at: Vector3, size: Vector2, b: Basis, height := 1.8) -> void:
	var h := size * 0.5
	var pts := PackedVector3Array()
	for q: Vector2 in [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]:
		var p := at + b.orthonormalized() * Vector3(q.x, 0, q.y)
		pts.append(Vector3(p.x, 0, p.z))
	src.add_projected_obstruction(pts, -0.1, height, false)
