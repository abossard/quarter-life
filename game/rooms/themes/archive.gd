extends RoomTheme
## A two-storey library that keeps everything, including the noise. The clock at the back tells the real time.

var _face: StandardMaterial3D
var _pendulum := Node3D.new()
var _hands: Array[Node3D] = []
var _gears: Array = []        ## [node, turns per second]
var _capsules: Array[Node3D] = []
var _tube := Curve3D.new()
var _clock_light: OmniLight3D
var _pages: GPUParticles3D
var _nook_z := -10.0
var _level := 0.3
var _t := 0.0
var _run := 0.0
var _books: BookWall

func shell() -> Dictionary:
	return {
		"wall": Mats.get_mat("medieval_wall_02", 2.6, Color("#8F8068")),
		"floor": Mats.get_mat("old_wooden_floor_02", 2.4, Color("#A89C94"), 0.62),
		"ceiling": RoomKit.uv_mat("dark_wooden_planks", 2.2, Color("#6B4C34")),
		"trim": _wood(),
		"ceiling_kind": "flat", "height": 5.5, "windows": 0, "layout": "rows",
		"caption": "PLEASE RETURN ALL POINTERS", "rule": "Silence. The logs are sleeping.",
	}

func mood() -> Dictionary:
	return {"ambient": Color("#5C4C40"), "ambient_energy": 1.1, "fog": Color("#B08A5C"), "fog_density": 0.022, "fog_emission": Color("#0E0A07"), "exposure": 1.05}

static func _wood() -> Material:
	return RoomKit.oak(Color("#7A4E30"))

func dress(focal: AABB, strips: Array[AABB]) -> void:
	_books = BookWall.new(Palette.hash_of(str(room.session.get("name", ""))))
	_nook_z = focal.end.z - 1.5
	var b := MeshBatch.new()
	_clock(b, focal.position.z)
	await Breath.take()
	_side_cases(b, focal, strips)
	await Breath.take()
	_back_cases(b, focal)
	await Breath.take()
	_stairs(b, focal)
	await Breath.take()
	_nook(b, focal)
	await Breath.take()
	_pneumatic(b, focal)
	await Breath.take()
	_lamps(b)
	await Breath.take()
	_front(b)
	await Breath.take()
	_runner(focal)
	await Breath.take()
	b.commit(self, "Joinery")
	await Breath.take()
	_books.commit(self)
	RoomKit.dust(self, AABB(Vector3(-5, 0.3, room.size.z * -0.92), Vector3(10, 4.6, room.size.z * 0.85)), 260, Color(1.0, 0.82, 0.55, 0.6))
	set_activity(_level)

func set_activity(level: float) -> void:
	_level = level
	_face.emission_energy_multiplier = Mats.energy(0.9 + 0.9 * level)
	_pages.amount_ratio = clampf((level - 0.35) * 1.5, 0.0, 1.0)
	_pages.emitting = level > 0.4

func idle_spots() -> Array:
	var x := room.layout.inner_x
	return [
		{"transform": Transform3D(Basis(Vector3.UP, deg_to_rad(205.0)), Vector3(-x + 2.0, 0, _nook_z - 0.25)), "anim": "sit"},
		{"transform": Transform3D(Basis(Vector3.UP, 0.3), Vector3(-1.0, 0, _nook_z - 1.0)), "anim": "look"},
		{"transform": Transform3D(Basis(Vector3.UP, 1.2), Vector3(-x + 3.2, 0, _nook_z + 0.4)), "anim": "stand"},
	]

func _process(delta: float) -> void:
	_t += delta
	# A two second beat, as tall clocks have.
	_pendulum.rotation.z = sin(_t * PI) * 0.17
	var now := Time.get_time_dict_from_system()
	var s: float = now["second"] + now["minute"] * 60.0 + now["hour"] * 3600.0
	_hands[0].rotation.z = -TAU * s / 43200.0
	_hands[1].rotation.z = -TAU * fposmod(s, 3600.0) / 3600.0
	for g: Array in _gears:
		(g[0] as Node3D).rotation.z += delta * TAU * (g[1] as float) * (0.6 + 1.8 * _level)
	_clock_light.light_energy = 3.6 + 1.8 * _level
	_run += delta * (0.7 + 3.6 * _level)
	var length := _tube.get_baked_length()
	for i in _capsules.size():
		var at := fposmod(_run + length * i / _capsules.size(), length)
		_capsules[i].transform = Transform3D(Basis.IDENTITY, _tube.sample_baked(at)).looking_at(_tube.sample_baked(minf(at + 0.1, length)) + Vector3(0, 0.0001, 0.0001), Vector3(0.1, 0.99, 0.1))

# --- the clock ---------------------------------------------------------------

func _clock(b: MeshBatch, back: float) -> void:
	var wood := RoomKit.oak(Color("#6A3F26"))
	var brass := RoomKit.brass()
	var old := RoomKit.old_brass()
	var top := room.shell.height
	var w := 1.18     # half the width of the case
	var deep := 0.75
	var face_y := top - 1.3
	var front := back + deep
	# Case: plinth, stiles, a dark inside, and a round head for the dial.
	b.box(wood, Vector3(0, 0.24, back + deep * 0.5 + 0.06), Vector3(w * 2.0 + 0.3, 0.48, deep + 0.12), 0.03)
	b.box(wood, Vector3(0, 0.52, back + deep * 0.5 + 0.03), Vector3(w * 2.0 + 0.16, 0.1, deep + 0.06), 0.03)
	b.box(Mats.plain(Color("#120B07"), 0.9), Vector3(0, top * 0.5, back + 0.06), Vector3(w * 2.0, top, 0.1))
	for s: float in [-1.0, 1.0]:
		b.box(wood, Vector3(s * (w - 0.09), top * 0.5, back + deep * 0.5), Vector3(0.22, top, deep), 0.02)
		b.lathe_at(old, Vector3(s * (w - 0.09), 0.57, front + 0.06), PackedVector2Array([Vector2(0.08, 0), Vector2(0.08, 0.06), Vector2(0.045, 0.1), Vector2(0.045, 2.05), Vector2(0.08, 2.1), Vector2(0.08, 2.18), Vector2(0, 2.18)]), 14)
	b.box(wood, Vector3(0, 2.82, back + deep * 0.5 + 0.05), Vector3(w * 2.0 + 0.34, 0.16, deep + 0.14), 0.03)
	# Frame of the head: a square with a round hole, as four corner pieces.
	var hole := 1.02
	for q in 4:
		var pts := PackedVector2Array([Vector2(w + 0.02, 0), Vector2(w + 0.02, 1.32), Vector2(0, 1.32)])
		for i in 13:
			var a := PI / 2 - PI / 2 * i / 12.0
			pts.append(Vector2(cos(a), sin(a)) * hole)
		b.xf = Transform3D(Basis(Vector3.RIGHT if q % 2 == 0 else Vector3.LEFT, Vector3.UP if q < 2 else Vector3.DOWN, Vector3.BACK if q == 0 or q == 3 else Vector3.FORWARD), Vector3(0, face_y, front - 0.06 if q == 0 or q == 3 else front + 0.06))
		b.extrude(wood, pts, 0.12)
	b.home()
	b.ring(brass, Vector3(0, face_y, front + 0.06), hole + 0.02, 0.05, Vector3.BACK, 64, 10)
	b.ring(old, Vector3(0, face_y, front + 0.04), 0.52, 0.025, Vector3.BACK, 48, 8)
	# Milk glass between the two hoops; the middle is open and shows the works.
	_face = StandardMaterial3D.new()
	_face.albedo_color = Color("#F2DDB0")
	_face.emission_enabled = true
	_face.emission = Color("#FFCB82")
	_face.roughness = 0.35
	b.xf = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, face_y, front - 0.02))
	b.lathe(_face, PackedVector2Array([Vector2(1.03, 0.02), Vector2(0.5, 0.02)]), 64)
	b.lathe(_face, PackedVector2Array([Vector2(0.5, 0.0), Vector2(1.03, 0.0)]), 64)
	b.home()
	var ink := Mats.plain(Color("#1A120C"), 0.6)
	for i in 60:
		var turn := Basis(Vector3.BACK, -TAU * i / 60.0)
		var five := i % 5 == 0
		b.box(ink, Vector3(0, face_y, front + 0.004) + turn * Vector3(0, 0.955, 0), Vector3(0.022 if five else 0.008, 0.055, 0.008), 0.0, turn)
	var roman := ["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
	for i in 12:
		var a := -TAU * i / 12.0
		var n := RoomKit.letters(self, roman[i], Vector3(0, face_y, front + 0.004) + Basis(Vector3.BACK, a) * Vector3(0, 0.75, 0), 0.23, ink, RoomKit.CINZEL, 0.3, 0.008)
		n.rotation.z = a
	# The works.
	var inside := RoomKit.omni(self, Vector3(0, face_y - 0.9, back + 0.5), Color("#FFB55A"), 2.2, 3.0)
	inside.light_volumetric_fog_energy = 0.0
	for g: Array in [[Vector3(-0.17, 0.12, 0.34), 0.3, 26, 0.06, brass], [Vector3(0.24, -0.06, 0.4), 0.2, 18, -0.09, RoomKit.copper()], [Vector3(-0.08, -0.3, 0.44), 0.17, 15, -0.11, old], [Vector3(0.3, 0.3, 0.3), 0.16, 14, 0.12, brass]]:
		var node := Node3D.new()
		add_child(node)
		node.position = Vector3(0, face_y, back) + (g[0] as Vector3)
		var gb := MeshBatch.new()
		RoomKit.gear(gb, g[4], Vector3.ZERO, g[1], g[2], 0.045)
		gb.commit(node, "Gear", false)
		_gears.append([node, g[3]])
	for i in 2:
		var hand := Node3D.new()
		add_child(hand)
		hand.position = Vector3(0, face_y, front + 0.05 + 0.025 * i)
		var hb := MeshBatch.new()
		var long: float = [0.56, 0.86][i]
		var wide: float = [0.05, 0.034][i]
		hb.extrude(ink, PackedVector2Array([Vector2(-wide * 0.4, -0.16), Vector2(wide * 0.4, -0.16), Vector2(wide, long * 0.62), Vector2(0, long), Vector2(-wide, long * 0.62)]), 0.012)
		hb.ring(ink, Vector3(0, long * 0.55, 0.006), wide * 1.7, 0.012, Vector3.BACK, 20, 6)
		hb.cylinder(brass, Vector3(0, 0, 0.01), 0.045, 0.04, 16, 0.008, Basis(Vector3.RIGHT, PI / 2))
		hb.commit(hand, "Hand", false)
		_hands.append(hand)
	# Pendulum behind the glass door, with two weights on chains.
	add_child(_pendulum)
	_pendulum.position = Vector3(0, 3.0, back + 0.4)
	var pb := MeshBatch.new()
	pb.box(old, Vector3(0, -0.95, 0), Vector3(0.035, 1.9, 0.014), 0.004)
	pb.lathe_at(brass, Vector3(0, -1.95, 0), PackedVector2Array([Vector2(0, -0.05), Vector2(0.2, -0.035), Vector2(0.3, 0), Vector2(0.2, 0.035), Vector2(0, 0.05)]), 40, Basis(Vector3.RIGHT, PI / 2))
	pb.ring(old, Vector3(0, -1.95, 0), 0.3, 0.014, Vector3.BACK, 40, 6)
	pb.commit(_pendulum, "Bob")
	for s: float in [-1.0, 1.0]:
		var hang := 1.45 if s < 0.0 else 1.05
		RoomKit.chain(b, old, Vector3(s * 0.62, 2.8, back + 0.3), Vector3(s * 0.62, 2.8 - hang + 0.3, back + 0.3), 0.05)
		b.cylinder(brass, Vector3(s * 0.62, 2.8 - hang, back + 0.3), 0.085, 0.55, 18, 0.02)
	var pane := MeshBatch.new()
	pane.box(RoomKit.glass(Color(0.9, 0.85, 0.7, 0.07)), Vector3(0, 1.66, front - 0.05), Vector3(w * 2.0 - 0.4, 2.2, 0.01))
	pane.commit(self, "ClockDoor", false)
	b.box(wood, Vector3(0, 1.66, front - 0.04), Vector3(0.05, 2.2, 0.04), 0.01)
	_clock_light = RoomKit.omni(self, Vector3(0, face_y - 0.1, front + 1.0), Color("#FFC47A"), 4.0, 10.0, true)
	RoomKit.collider(self, Vector3(0, 1.5, back + deep * 0.5), Vector3(w * 2.0 + 0.2, 3.0, deep + 0.1))
	RoomKit.sign(self, Vector3(0, 0.27, front + 0.13), Vector2(1.7, 0.24), Color("#4A3513"), [["TEMPUS FUGIT, STDOUT MANET", 0.075, Color("#FFE9B0"), RoomKit.CINZEL], ["TIME FLIES. STDOUT REMAINS.", 0.045, Color("#F0D69A")]])
	# Loose leaves that rise when the room is busy.
	_pages = GPUParticles3D.new()
	_pages.amount = 36
	_pages.lifetime = 6.0
	_pages.visibility_aabb = AABB(Vector3(-4, -1, -3), Vector3(8, 6, 6))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 1.9
	pm.emission_ring_inner_radius = 1.2
	pm.emission_ring_height = 0.4
	pm.gravity = Vector3(0, 0.12, 0)
	pm.orbit_velocity_min = 0.0
	pm.tangential_accel_min = 0.25
	pm.tangential_accel_max = 0.5
	pm.radial_accel_min = -0.35
	pm.radial_accel_max = -0.2
	pm.direction = Vector3.UP
	pm.spread = 40.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.5
	pm.angle_max = 360.0
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	pm.particle_flag_rotate_y = true
	_pages.process_material = pm
	var leaf := QuadMesh.new()
	leaf.size = Vector2(0.15, 0.21)
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color("#E9DDC0")
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.emission_enabled = true
	paper.emission = Color("#5A4A30")
	paper.emission_energy_multiplier = Mats.energy(0.5)
	leaf.material = paper
	_pages.draw_pass_1 = leaf
	add_child(_pages)
	_pages.position = Vector3(0, 0.9, back + 2.6)

# --- cases, gallery, stairs --------------------------------------------------

const GALLERY := 2.68
const WALK := 0.95

func _side_cases(b: MeshBatch, focal: AABB, strips: Array[AABB]) -> void:
	var wood := _wood()
	var x := room.layout.inner_x
	var edges := room.shell.bay_edges
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, -s * PI / 2)
		for i in edges.size() - 1:
			var z := (edges[i] + edges[i + 1]) * 0.5
			var wide := room.shell.bay_length - 0.5
			var at := Transform3D(turn, Vector3(s * (x - 0.01), 0, z))
			_books.case_at(b, wood, at, Vector3(wide, GALLERY - 0.12, 0.42), 6)
			_books.case_at(b, wood, at * Transform3D(Basis.IDENTITY, Vector3(0, GALLERY, 0)), Vector3(wide, room.shell.height - GALLERY - 0.3, 0.36), 6)
			RoomKit.collider(self, at * Vector3(0, 1.3, 0.24), Vector3(0.5, 2.6, wide))
			# A little brass lamp under the gallery for every case.
			var lamp := Vector3(s * (x - 0.72), GALLERY - 0.14, z)
			b.lathe_at(RoomKit.old_brass(), lamp + Vector3(0, -0.07, 0), PackedVector2Array([Vector2(0.1, 0), Vector2(0.09, 0.03), Vector2(0.03, 0.06), Vector2(0.03, 0.1), Vector2(0, 0.1)]), 14)
			b.sphere(Mats.glow(Color("#FFC27A"), 3.0), lamp + Vector3(0, -0.06, 0), 0.05, 10)
			RoomKit.halo(self, Vector3(s * (x - 0.46), GALLERY - 0.75, z), Vector2(2.4, 1.6), Color("#FFB060") * 0.1, false).rotation.y = -s * PI / 2
		_gallery(b, Vector3(s * x, 0, -RoomLayout.WALL), Vector3(s * x, 0, focal.position.z), -s)
	# The rolling ladder, on its brass rail.
	var side := -1.0
	var rail_y := GALLERY - 0.32
	b.tube(RoomKit.brass(), PackedVector3Array([Vector3(side * (x - 0.52), rail_y, -1.6), Vector3(side * (x - 0.52), rail_y, focal.end.z)]), 0.016, 8)
	_ladder(b, Vector3(side * (x - 0.55), 0, minf(-3.2, room.layout.slots[0]["pos"].z + 2.2)), -side)

## A walkway along a wall with a brass rail on its open edge. `open` points away from the wall along x, or along z at the back.
func _gallery(b: MeshBatch, from: Vector3, to: Vector3, open: float) -> void:
	var wood := _wood()
	var mid := (from + to) * 0.5
	var long := from.distance_to(to)
	b.box(wood, mid + Vector3(open * WALK * 0.5, GALLERY - 0.05, 0), Vector3(WALK, 0.07, long), 0.01)
	b.box(wood, mid + Vector3(open * WALK, GALLERY - 0.1, 0), Vector3(0.09, 0.2, long), 0.02)
	_rail(b, Vector3(from.x + open * (WALK - 0.02), GALLERY, from.z), Vector3(to.x + open * (WALK - 0.02), GALLERY, to.z))
	for z in room.shell.bay_edges:
		b.sweep(wood, PackedVector3Array([Vector3(from.x + open * 0.1, GALLERY - 0.75, z), Vector3(from.x + open * 0.2, GALLERY - 0.42, z), Vector3(from.x + open * 0.45, GALLERY - 0.2, z), Vector3(from.x + open * 0.9, GALLERY - 0.12, z)]),
			PackedVector2Array([Vector2(-0.05, -0.06), Vector2(0.05, -0.06), Vector2(0.05, 0.06), Vector2(-0.05, 0.06)]), Vector3.BACK)

func _rail(b: MeshBatch, from: Vector3, to: Vector3) -> void:
	var brass := RoomKit.old_brass()
	var iron := RoomKit.iron()
	var up := Vector3(0, 0.88, 0)
	b.tube(brass, PackedVector3Array([from + up, to + up]), 0.024, 8)
	b.tube(iron, PackedVector3Array([from + Vector3(0, 0.12, 0), to + Vector3(0, 0.12, 0)]), 0.012, 6)
	var n := int(from.distance_to(to) / 0.16)
	for i in n + 1:
		var p := from.lerp(to, float(i) / n)
		if i % 8 == 0:
			b.lathe_at(brass, p, PackedVector2Array([Vector2(0.035, 0), Vector2(0.02, 0.05), Vector2(0.02, 0.84), Vector2(0.04, 0.9), Vector2(0.035, 0.96), Vector2(0, 0.99)]), 10)
		else:
			b.beam(iron, p, p + Vector3(0, 0.88, 0), 0.011, 0.011)

func _ladder(b: MeshBatch, foot: Vector3, open: float) -> void:
	var wood := RoomKit.oak(Color("#A06A3C"))
	var top := foot + Vector3(0, GALLERY - 0.22, 0)
	var base := foot + Vector3(open * 0.42, 0.06, 0)
	for s: float in [-0.22, 0.22]:
		b.beam(wood, base + Vector3(0, 0, s), top + Vector3(0, 0, s), 0.04, 0.075, 0.008)
		b.cylinder(RoomKit.iron(), base + Vector3(0, 0.0, s), 0.055, 0.03, 14, 0.006, Basis(Vector3.RIGHT, PI / 2))
	for i in 8:
		var p := base.lerp(top, (i + 0.7) / 8.4)
		b.box(wood, p, Vector3(0.09, 0.025, 0.42), 0.006)

func _back_cases(b: MeshBatch, focal: AABB) -> void:
	var wood := _wood()
	var x := room.layout.inner_x
	var back := focal.position.z
	for s: float in [-1.0, 1.0]:
		var from := 1.32
		var to := x - 0.44
		var at := Vector3(s * (from + to) * 0.5, 0, back)
		_books.case_at(b, wood, Transform3D(Basis.IDENTITY, at), Vector3(to - from, GALLERY - 0.12, 0.42), 6, 0.9)
		_books.case_at(b, wood, Transform3D(Basis.IDENTITY, at + Vector3(0, GALLERY, 0)), Vector3(to - from, room.shell.height - GALLERY - 0.3, 0.36), 6)
		RoomKit.collider(self, at + Vector3(0, 1.3, 0.24), Vector3(to - from, 2.6, 0.5))
		b.box(wood, Vector3(s * (1.2 + x - WALK) * 0.5, GALLERY - 0.05, back + WALK * 0.5), Vector3(x - WALK - 1.2, 0.07, WALK), 0.01)
		b.box(wood, Vector3(s * (1.2 + x - WALK) * 0.5, GALLERY - 0.1, back + WALK), Vector3(x - WALK - 1.2, 0.2, 0.09), 0.02)
		_rail(b, Vector3(s * 1.28, GALLERY, back + WALK - 0.02), Vector3(s * (x - WALK), GALLERY, back + WALK - 0.02))
		RoomKit.put(self, "marble_bust_01", Vector3(s * 1.62, GALLERY, back + 0.7), 12.0 * -s, "", 1.1)

## Iron spiral up to the gallery.
func _stairs(b: MeshBatch, focal: AABB) -> void:
	var iron := RoomKit.metal(Color("#2B2A2A"), 0.5, 0.75)
	var r := 0.92
	var c := Vector3(room.layout.inner_x - WALK - r - 0.02, 0, focal.position.z + WALK + r + 0.1)
	b.lathe_at(iron, c, PackedVector2Array([Vector2(0.16, 0), Vector2(0.14, 0.05), Vector2(0.06, 0.12), Vector2(0.055, GALLERY + 1.0), Vector2(0.09, GALLERY + 1.06), Vector2(0.0, GALLERY + 1.2)]), 16)
	var steps := 13
	var sweep := TAU * 0.78
	var end := PI * 0.5     # the last step meets the back walkway
	var hand := PackedVector3Array()
	for i in steps:
		var a := end - sweep * (1.0 - (i + 1.0) / steps)
		var y := GALLERY * (i + 1.0) / steps - 0.02
		var wedge := PackedVector2Array([Vector2(0.04, -0.03), Vector2(r, -0.2), Vector2(r + 0.02, 0.0), Vector2(r, 0.2), Vector2(0.04, 0.03)])
		# The wedge lies in the xy plane; tip it over and turn it round the pole.
		b.xf = Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -PI / 2), c + Vector3(0, y - 0.03, 0))
		b.extrude(iron, wedge, 0.035)
		b.home()
		var rim := c + Basis(Vector3.UP, a) * Vector3(r - 0.04, 0, 0)
		b.beam(iron, rim + Vector3(0, y, 0), rim + Vector3(0, y + 0.9, 0), 0.016, 0.016)
		hand.append(rim + Vector3(0, y + 0.9, 0))
	b.tube(RoomKit.old_brass(), hand, 0.022, 8)
	RoomKit.collider(self, c + Vector3(0, 1.0, 0), Vector3(r * 1.7, 2.0, r * 1.7))

# --- the reader's corner -----------------------------------------------------

func _nook(b: MeshBatch, focal: AABB) -> void:
	var x := room.layout.inner_x
	var c := Vector3(-x + 2.0, 0, focal.end.z - 1.9)
	var rug := RoomKit.shader("carpet", {"size": Vector2(2.9, 2.3), "ground": Color("#3A1310"), "figure": Color("#B08848"), "weave": RoomKit.normal_map("quatrefoil_jacquard_fabric"), "wear": 0.35})
	_rug(rug, c + Vector3(0.35, 0.008, -0.1), Vector2(2.9, 2.3), 0.15)
	RoomKit.tint(RoomKit.put(self, "armchair_01", c, 25.0, "box"), Color("#7A2A20"))
	RoomKit.put(self, "coffee_table_round_01", c + Vector3(1.1, 0, 0.35), 0.0, "", 0.55)
	var h := _books.tower(c + Vector3(1.05, 0.27, 0.3), 3, 0.26)
	RoomKit.put(self, "vintage_binocular", c + Vector3(1.05, 0.27 + h, 0.3), 50.0)
	# Towers of books that nobody has shelved since the merger.
	var tall := _books.tower(c + Vector3(-0.75, 0, 0.55), 17)
	RoomKit.put(self, "concrete_cat_statue", c + Vector3(-0.75, tall, 0.55), 40.0)
	_books.tower(c + Vector3(-0.42, 0, 0.95), 9)
	_books.tower(c + Vector3(-0.95, 0, 1.0), 12)
	_books.tower(c + Vector3(0.95, 0, -0.95), 7)
	RoomKit.put(self, "rubber_duck_toy", c + Vector3(-0.42, 0.44, 0.95), 160.0, "", 0.5)
	# Standard lamp with a green shade.
	var lamp := c + Vector3(-0.75, 0, -0.55)
	b.lathe_at(RoomKit.old_brass(), lamp, PackedVector2Array([Vector2(0.17, 0), Vector2(0.16, 0.03), Vector2(0.04, 0.07), Vector2(0.018, 0.14), Vector2(0.018, 1.55), Vector2(0.03, 1.58), Vector2(0, 1.6)]), 18)
	_shade(b, lamp + Vector3(0, 1.62, 0), 0.24)
	var l := RoomKit.spot(self, lamp + Vector3(0, 1.62, 0), lamp + Vector3(0.45, 0, 0.35), Color("#FFC888"), 7.0, 4.5, 58.0, true)
	l.light_volumetric_fog_energy = 1.2
	_globe(b, c + Vector3(2.35, 0, -0.9))

## A globe in a wooden cradle. The land is where the texture is dark.
func _globe(b: MeshBatch, at: Vector3) -> void:
	var wood := RoomKit.oak(Color("#7A4E30"))
	var brass := RoomKit.old_brass()
	b.sphere(RoomKit.uv_mat("dirty_carpet", 2.6, Color("#D6B070"), 0.6), at + Vector3(0, 0.82, 0), 0.38, 32)
	b.ring(brass, at + Vector3(0, 0.82, 0), 0.42, 0.014, Vector3(0.4, 0.0, 1.0), 48, 6)
	b.ring(wood, at + Vector3(0, 0.82, 0), 0.46, 0.035, Vector3.UP, 48, 6)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var d := Vector3(cos(a), 0, sin(a))
		b.lathe_at(wood, at + d * 0.45, PackedVector2Array([Vector2(0.02, 0), Vector2(0.035, 0.08), Vector2(0.02, 0.2), Vector2(0.035, 0.5), Vector2(0.025, 0.78), Vector2(0, 0.8)]), 10)
	b.ring(wood, at + Vector3(0, 0.2, 0), 0.44, 0.02, Vector3.UP, 32, 6)
	RoomKit.collider(self, at + Vector3(0, 0.6, 0), Vector3(0.95, 1.2, 0.95))

static func _shade(b: MeshBatch, at: Vector3, r: float) -> void:
	var green := Mats.plain(Color("#0E4A33"), 0.18, 0.1)
	b.lathe_at(green, at, PackedVector2Array([Vector2(r, 0), Vector2(r * 0.96, r * 0.22), Vector2(r * 0.7, r * 0.5), Vector2(r * 0.3, r * 0.64), Vector2(0.03, r * 0.68)]), 28)
	b.lathe_at(Mats.glow(Color("#FFDDA4"), 1.5), at, PackedVector2Array([Vector2(0.02, r * 0.6), Vector2(r * 0.68, r * 0.44), Vector2(r * 0.94, r * 0.18), Vector2(r * 0.985, 0)]), 28)
	b.sphere(Mats.glow(Color("#FFE9C4"), 5.0), at + Vector3(0, r * 0.22, 0), r * 0.24, 12)
	b.ring(RoomKit.brass(), at, r, 0.007, Vector3.UP, 28, 5)

# --- tubes, lamps, carpet ----------------------------------------------------

## A pneumatic post along the right gallery and over the door. Capsules carry the traffic of the session.
func _pneumatic(b: MeshBatch, focal: AABB) -> void:
	var x := room.layout.inner_x - WALK - 0.1
	var y := GALLERY - 0.3
	var front := -0.75
	var back := focal.position.z + WALK + 0.15
	var pts := PackedVector3Array([Vector3(-x, 1.25, focal.end.z + 0.4), Vector3(-x, y - 0.25, focal.end.z + 0.4), Vector3(-x, y, focal.end.z + 0.65), Vector3(-x, y, front - 0.3), Vector3(-x + 0.3, y + 0.0, front), Vector3(-1.9, y, front),
		Vector3(-1.55, y + 0.3, front), Vector3(-1.55, y + 0.75, front), Vector3(-1.25, y + 1.05, front), Vector3(1.25, y + 1.05, front), Vector3(1.55, y + 0.75, front), Vector3(1.55, y + 0.3, front), Vector3(1.9, y, front),
		Vector3(x - 0.3, y, front), Vector3(x, y, front - 0.3), Vector3(x, y, back + 0.3), Vector3(x - 0.3, y, back), Vector3(1.75, y, back), Vector3(1.45, y - 0.3, back), Vector3(1.45, 1.3, back)])
	for i in pts.size():
		var before := pts[maxi(i - 1, 0)]
		var after := pts[mini(i + 1, pts.size() - 1)]
		var d := (after - before).normalized() * minf(0.17, minf(before.distance_to(pts[i]), after.distance_to(pts[i])) * 0.4 + 0.02)
		_tube.add_point(pts[i], -d, d)
	var path := _tube.tessellate(4, 5)
	var glass := MeshBatch.new()
	glass.tube(RoomKit.glass(Color(0.85, 0.78, 0.55, 0.16)), path, 0.062, 12)
	glass.commit(self, "PostTube", false)
	var brass := RoomKit.brass()
	var length := _tube.get_baked_length()
	var n := int(length / 1.15)
	for i in n + 1:
		var at := length * i / n
		var p := _tube.sample_baked(at)
		var q := _tube.sample_baked(minf(at + 0.05, length)) if i < n else p * 2.0 - _tube.sample_baked(at - 0.05)
		b.ring(brass, p, 0.066, 0.011, q - p, 16, 6)
	for end: Vector3 in [pts[0], pts[pts.size() - 1]]:
		b.box(RoomKit.old_brass(), end + Vector3(0, -0.16, 0), Vector3(0.26, 0.34, 0.22), 0.02)
		b.box(Mats.plain(Color("#15100B"), 0.8), end + Vector3(0, -0.2, 0.1 if end.x > 0 else 0.0), Vector3(0.17, 0.16, 0.05 if end.x > 0 else 0.235))
		b.beam(RoomKit.iron(), end + Vector3(0, -0.33, 0), Vector3(end.x, 0, end.z), 0.05, 0.05, 0.006)
	var ring := accent_glow(1.4)
	for i in 7:
		var c := Node3D.new()
		c.name = "Capsule"
		add_child(c)
		var cb := MeshBatch.new()
		cb.xf = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)
		cb.lathe(RoomKit.copper(), PackedVector2Array([Vector2(0, -0.1), Vector2(0.035, -0.095), Vector2(0.044, -0.07), Vector2(0.044, 0.07), Vector2(0.035, 0.095), Vector2(0, 0.1)]), 12)
		cb.lathe(ring, PackedVector2Array([Vector2(0.044, -0.03), Vector2(0.048, -0.028), Vector2(0.048, 0.028), Vector2(0.044, 0.03)]), 12)
		cb.commit(c, "Shell", false)
		_capsules.append(c)

## Green pendants over the desks. The real light of a row hangs over the aisle, where it reaches the books on both sides.
func _lamps(b: MeshBatch) -> void:
	var rows: Array = []   # [z, left xs, right xs]
	for slot in room.layout.slots:
		var p: Vector3 = slot["pos"]
		var mine: Array = []
		for r: Array in rows:
			if absf(r[0] - p.z) < 0.6:
				mine = r
		if mine.is_empty():
			mine = [p.z, [], []]
			rows.append(mine)
		(mine[1 if p.x < 0.0 else 2] as Array).append(p.x)
	var brass := RoomKit.old_brass()
	for i in rows.size():
		var z: float = rows[i][0] + 0.05
		for xs: Array in [rows[i][1], rows[i][2]]:
			var x: float = xs.reduce(func(sum: float, v: float) -> float: return sum + v, 0.0) / xs.size()
			var at := Vector3(x, 3.0, z)
			_shade(b, at, 0.36)
			b.beam(brass, at + Vector3(0, 0.22, 0), Vector3(x, room.shell.height, z), 0.016, 0.016)
			b.lathe_at(brass, Vector3(x, room.shell.height - 0.05, z), PackedVector2Array([Vector2(0.02, -0.05), Vector2(0.08, 0.0), Vector2(0.09, 0.05)]), 14)
			RoomKit.light_cone(self, at + Vector3(0, 0.02, 0), 0.33, 1.7, 2.8, Color("#FFC27A"), 0.12)
		var l := RoomKit.omni(self, Vector3(0, 2.9, z), Color("#FFC88C"), 3.4, 7.5, i == 0)
		l.light_volumetric_fog_energy = 0.5
	for k: float in [0.25, 0.72]:
		var high := RoomKit.omni(self, Vector3(0, 4.3, room.layout.aabb_focal().end.z * k), Color("#FFBE80"), 2.2, 8.5)
		high.light_volumetric_fog_energy = 0.2

func _runner(focal: AABB) -> void:
	var length := absf(focal.end.z) + 1.2
	var mat := RoomKit.shader("carpet", {"size": Vector2(length, 1.35), "ground": Color("#10291F"), "figure": Color("#A8823E"), "weave": RoomKit.normal_map("quatrefoil_jacquard_fabric"), "wear": 0.6})
	_rug(mat, Vector3(0, 0.006, -0.75 - length * 0.5), Vector2(length, 1.35), PI / 2)

func _rug(mat: Material, pos: Vector3, size: Vector2, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Rug"
	var q := PlaneMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = pos
	mi.rotation.y = yaw

## What hangs and stands on the wall with the door.
func _front(b: MeshBatch) -> void:
	var x := room.layout.inner_x
	var z := -RoomLayout.WALL - 0.02
	var a := RoomKit.put(self, "fancy_picture_frame_02", Vector3((x + 2.0) * 0.5, 1.45, z), 180.0, "", 1.15)
	a.name = "Founder"
	RoomKit.sign(self, Vector3((x + 2.0) * 0.5, 1.3, z), Vector2(0.5, 0.13), Color("#4A3513"), [["J. RANDOM DAEMON, FOUNDER", 0.034, Color("#E8CF92")], ["LAST SEEN: PID 1", 0.026, Color("#C9AE74")]]).rotation.y = PI
	RoomKit.sign(self, Vector3(-(x + 2.0) * 0.5 - 0.1, 2.05, z), Vector2(1.15, 0.5), Color("#1D3A2C"), [["OVERDUE", 0.13, Color("#F0E3C2")], ["OLDEST LOAN: 1 JAN 1970", 0.06, Color("#D9B56A")], ["FINES ACCRUE IN SECONDS", 0.05, Color("#C9C0A8")]]).rotation.y = PI
	RoomKit.put(self, "tool_cart", Vector3((x + 2.2) * 0.5, 0, -0.95), 90.0, "box", 0.85)
	var c := Vector3((x + 2.2) * 0.5, 0.82, -0.95)
	_books.tower(c + Vector3(0, 0, 0.22), 5, 0.28)
	_books.tower(c + Vector3(-0.02, 0, -0.15), 3, 0.3)
