extends RoomTheme
## A feasting hall that a research programme moved into: hammer-beam roof, wheel chandeliers, banners, a hearth you could park in.

const STONE := Color("#CDBBA2")
const HEARTH_DEEP := 1.3
const MANTEL := 2.44

var _flame := RoomKit.flame_mat(3.4, 1.1, 2.0)
var _candle := RoomKit.flame_mat(4.0, 0.9, 1.1)
var _embers: ShaderMaterial
var _sparks: GPUParticles3D
var _hearth: OmniLight3D
var _hearth_wash: SpotLight3D
var _wheels: Array[Node3D] = []
var _torches: Array = []    ## [light, how strong]
var _cloths: Array[ShaderMaterial] = []
var _seat_spots: Array = []
var _level := 0.3
var _wind := 0.0
var _t := 0.0

func shell() -> Dictionary:
	return {
		"wall": Mats.get_mat("old_stone_wall", 2.6, Color("#C9BCA8")),
		"floor": Mats.get_mat("large_grey_tiles", 2.4, Color("#B0A392"), 0.6),
		"ceiling": RoomKit.uv_mat("dark_wooden_planks", 2.6, Color("#8A7058")),
		"trim": RoomKit.oak(Color("#8E6A4A")),
		"ceiling_kind": "beams", "height": 5.6, "windows": 2, "sill": 2.0, "window_energy": 1.15, "shaft": 0.2,
		"layout": "nave", "sign": "banner", "rule": "The hearth is load-bearing.",
	}

func mood() -> Dictionary:
	return {"ambient": Color("#3E4A6B"), "ambient_energy": 0.8, "fog": Color("#A08C78"), "fog_density": 0.02, "fog_emission": Color("#0C0E16"), "exposure": 1.05}

func dress(focal: AABB, strips: Array[AABB]) -> void:
	var b := MeshBatch.new()
	_build_hearth(b, focal)
	await Breath.take()
	_runner(focal)
	await Breath.take()
	_chandeliers()
	await Breath.take()
	await _banners()
	_moonlight()
	_welcome(b)
	await Breath.take()
	_walls(b, strips)
	await Breath.take()
	b.commit(self, "Joinery")
	await Breath.take()
	RoomKit.dust(self, AABB(Vector3(-4, 0.4, room.size.z * -0.9), Vector3(8, 4.2, room.size.z * 0.8)), 160)
	set_activity(_level)

func set_activity(level: float) -> void:
	_level = level
	_flame.set_shader_parameter("heat", 0.45 + level * 0.8)
	_candle.set_shader_parameter("heat", 0.8 + level * 0.3)
	_embers.set_shader_parameter("heat", 0.5 + level)
	_sparks.amount_ratio = 0.15 + 0.85 * level

func idle_spots() -> Array:
	return _seat_spots

func _process(delta: float) -> void:
	_t += delta
	var flicker := 0.86 + 0.1 * sin(_t * 9.1) * sin(_t * 5.3) + 0.08 * sin(_t * 17.7 + 1.0)
	_hearth.light_energy = (3.4 + 3.4 * _level) * flicker
	_hearth_wash.light_energy = (5.0 + 5.0 * _level) * flicker
	for i in _torches.size():
		(_torches[i][0] as OmniLight3D).light_energy = (_torches[i][1] as float) * (1.0 + 0.5 * _level) * (0.88 + 0.14 * sin(_t * 11.0 + i * 2.1) * sin(_t * 6.7 + i))
	for i in _wheels.size():
		_wheels[i].rotation = Vector3(sin(_t * 0.7 + i) * 0.012, sin(_t * 0.23 + i * 2.0) * 0.12, cos(_t * 0.6 + i) * 0.012)
	_wind += delta * (0.8 + 1.6 * _level)
	for m in _cloths:
		m.set_shader_parameter("phase", _wind)

# --- hearth ------------------------------------------------------------------

func _build_hearth(b: MeshBatch, focal: AABB) -> void:
	var back := focal.position.z
	var stone := Mats.get_mat("medieval_blocks_05", 1.9, STONE)
	var carved := Mats.get_mat("concrete_wall_006", 1.4, Color("#C9B79C"))
	var soot := Mats.get_mat("castle_brick_07", 1.2, Color("#2C2420"))
	var deep := HEARTH_DEEP
	var half := 1.62      # of the opening
	var jamb := half + 0.33
	# Firebox: back, cheeks, jambs with a column and a lion each.
	b.box(soot, Vector3(0, 1.1, back + 0.05), Vector3(half * 2.0 + 0.1, 2.2, 0.1))
	for s: float in [-1.0, 1.0]:
		b.box(soot, Vector3(s * half, 1.1, back + deep * 0.45), Vector3(0.12, 2.2, deep * 0.9))
		b.box(stone, Vector3(s * jamb, 1.1, back + deep * 0.5), Vector3(0.62, 2.2, deep), 0.03)
		b.box(carved, Vector3(s * jamb, 0.14, back + deep * 0.5 + 0.1), Vector3(0.78, 0.28, deep + 0.3), 0.03)
		b.lathe_at(carved, Vector3(s * jamb, 0.28, back + deep + 0.14), PackedVector2Array([Vector2(0.17, 0), Vector2(0.17, 0.06), Vector2(0.13, 0.12), Vector2(0.11, 0.2), Vector2(0.1, 1.2), Vector2(0.12, 1.27), Vector2(0.12, 1.31), Vector2(0.18, 1.4), Vector2(0.2, 1.46), Vector2(0.2, 1.52), Vector2(0, 1.52)]), 20)
		RoomKit.put(self, "lion_head", Vector3(s * jamb, 1.8, back + deep + 0.14), 0.0, "", 0.9)
	# Lintel with a shallow arch cut out of it.
	var arch := PackedVector2Array([Vector2(-half - 0.3, 2.22), Vector2(-half - 0.3, 1.9), Vector2(-half, 1.9), Vector2(-half, 1.5)])
	for i in 15:
		var x := lerpf(-half, half, i / 14.0)
		arch.append(Vector2(x, 1.5 + 0.38 * (1.0 - pow(x / half, 2.0))))
	arch.append_array([Vector2(half, 1.9), Vector2(half + 0.3, 1.9), Vector2(half + 0.3, 2.22)])
	b.xf.origin = Vector3(0, 0, back + deep - 0.34)
	b.extrude(stone, arch, 0.36)
	b.home()
	b.box(carved, Vector3(0, 1.98, back + deep + 0.04), Vector3(0.34, 0.5, 0.12), 0.03)
	RoomKit.letters(self, "MMXXVI", Vector3(0, 2.0, back + deep + 0.102), 0.085, Mats.plain(Color("#4A3E30"), 0.9), RoomKit.CINZEL, 0.28, 0.006)
	# Mantel.
	b.box(carved, Vector3(0, 2.25, back + deep * 0.5 + 0.08), Vector3(5.0, 0.1, deep + 0.3), 0.03)
	b.box(carved, Vector3(0, MANTEL - 0.07, back + deep * 0.5 + 0.12), Vector3(5.25, 0.14, deep + 0.44), 0.03)
	# Hood, narrowing to the roof.
	var top := room.shell.height
	var from := MANTEL - 0.01
	var w0 := Vector2(1.95, deep - 0.1)
	var w1 := Vector2(0.85, 0.5)
	var low := [Vector3(-w0.x, from, back), Vector3(-w0.x, from, back + w0.y), Vector3(w0.x, from, back + w0.y), Vector3(w0.x, from, back)]
	var high := [Vector3(-w1.x, top, back), Vector3(-w1.x, top, back + w1.y), Vector3(w1.x, top, back + w1.y), Vector3(w1.x, top, back)]
	for i in 3:
		b.quad_out(stone, low[i], low[i + 1], high[i + 1], high[i], [Vector3.LEFT, Vector3.BACK, Vector3.RIGHT][i])
	for i: int in [1, 2]:
		b.beam(carved, low[i], high[i], 0.16, 0.16, 0.03)
	RoomKit.collider(self, Vector3(0, 1.4, back + deep * 0.5 + 0.1), Vector3(4.7, 2.8, deep + 0.3))
	# The mark on the hood, leaning back with it.
	var lean := atan2(w0.y - w1.y, top - from)
	var mark := RoomKit.mark(self, Vector3(0, 3.45, back + lerpf(w0.y, w1.y, (3.45 - from) / (top - from)) + 0.05), 0.56, RoomKit.brass(), 0.06)
	mark.rotation.x = -lean
	# Blades crossed behind it.
	for s: float in [-1.0, 1.0]:
		var sword := RoomKit.put(self, "antique_estoc", Vector3(0, 0, 0))
		sword.transform = Transform3D(Basis(Vector3.RIGHT, -lean) * Basis(Vector3.BACK, s * 0.82), mark.position + Vector3(s * 0.66, -0.66, 0.01))
	# Fire: logs on irons over a bed of embers.
	_embers = RoomKit.shader("embers")
	RoomKit.coals(b, _embers, Vector3(0, 0.07, back + 0.52), Vector2(1.12, 0.34), 70)
	var bark := Mats.plain(Color("#0D0907"), 0.98)
	var log_end := RoomKit.uv_mat("dark_wooden_planks", 0.7, Color("#2E2016"))
	for l: Array in [[Vector3(-0.95, 0.28, 0.38), Vector3(0.9, 0.26, 0.44), 0.12], [Vector3(-0.82, 0.27, 0.72), Vector3(1.0, 0.3, 0.66), 0.105], [Vector3(-0.55, 0.47, 0.42), Vector3(0.66, 0.5, 0.68), 0.095], [Vector3(-0.72, 0.22, 0.84), Vector3(0.1, 0.62, 0.5), 0.07]]:
		var o := Vector3(0, 0, back)
		b.tube(bark, PackedVector3Array([o + l[0], o + (l[0] + l[1]) * 0.5 + Vector3(0, 0.02, 0), o + l[1]]), l[2], 9)
		b.sphere(log_end, o + l[1], (l[2] as float) * 0.98, 9, 0.9)
		b.sphere(log_end, o + l[0], (l[2] as float) * 0.98, 9, 0.9)
	var iron := RoomKit.iron()
	for s: float in [-1.0, 1.0]:
		b.beam(iron, Vector3(s * 0.72, 0.17, back + 0.15), Vector3(s * 0.72, 0.17, back + 1.0), 0.04, 0.04, 0.006)
		b.lathe_at(iron, Vector3(s * 0.72, 0.02, back + 1.0), PackedVector2Array([Vector2(0.07, 0), Vector2(0.03, 0.05), Vector2(0.025, 0.4), Vector2(0.05, 0.45), Vector2(0.055, 0.5), Vector2(0.0, 0.56)]), 12)
	var tongues: Array = []
	for i in 17:
		var x := -1.04 + i * 0.13
		tongues.append([Vector3(x, 0.17, back + 0.48 + 0.18 * sin(i * 2.4)), 0.62 + 0.16 * sin(i * 1.9), (0.8 + 0.5 * (1.0 - absf(x))) * (0.85 + 0.25 * sin(i * 3.1))])
	RoomKit.flames(self, tongues, _flame)
	_sparks = RoomKit.sparks(self, Vector3(0, 0.4, back + 0.6), Vector3(0.95, 0.05, 0.2), 70, 1.1)
	_hearth = RoomKit.omni(self, Vector3(0, 0.85, back + 0.95), Color("#FF9850"), 4.0, 11.0, true)
	_hearth.light_volumetric_fog_energy = 1.6
	_hearth_wash = RoomKit.spot(self, Vector3(0, 1.0, back + 1.15), Vector3(0, 0.0, back + 7.0), Color("#FF9048"), 5.0, 11.0, 62.0)
	# Hearthstone with a brass fender.
	b.box(carved, Vector3(0, 0.045, back + deep + 0.45), Vector3(5.2, 0.09, 1.1), 0.02)
	b.tube(RoomKit.old_brass(), PackedVector3Array([Vector3(-1.9, 0.12, back + deep + 0.02), Vector3(-1.9, 0.16, back + deep + 0.72), Vector3(-1.8, 0.16, back + deep + 0.82), Vector3(1.8, 0.16, back + deep + 0.82), Vector3(1.9, 0.16, back + deep + 0.72), Vector3(1.9, 0.12, back + deep + 0.02)]), 0.022, 8)
	# On the mantel, and the people of the house round the fire.
	RoomKit.put(self, "concrete_cat_statue", Vector3(-1.35, MANTEL, back + 1.25), 12.0)
	RoomKit.put(self, "alarm_clock_01", Vector3(1.3, MANTEL, back + 1.35), -14.0)
	for s: float in [-1.0, 1.0]:
		RoomKit.candelabrum(self, Vector3(s * 2.25, MANTEL, back + 1.05), 20.0 * s, _candle)
	var glow := RoomKit.omni(self, Vector3(0, 3.3, back + 2.4), Color("#FFB765"), 1.6, 4.5)
	glow.light_volumetric_fog_energy = 0.3
	RoomKit.put(self, "garden_gnome", Vector3(2.2, 0.09, back + deep + 0.62), 205.0)
	_fireside(b, focal, back + deep)
	_flanks(b, focal, back)

func _fireside(b: MeshBatch, focal: AABB, front: float) -> void:
	var z := front + 2.05
	var rug := RoomKit.shader("carpet", {"size": Vector2(4.2, 2.3), "figure": Color("#B98C48"), "weave": RoomKit.normal_map("quatrefoil_jacquard_fabric"), "wear": 0.3})
	dye(func(c: Color) -> void: rug.set_shader_parameter("ground", RoomSigns.dye(c).darkened(0.35)))
	_rug(rug, Vector3(0, 0.008, z), Vector2(4.2, 2.3), 0.0)
	var wide := minf(2.05, focal.size.x * 0.5 - 2.4)
	RoomKit.put(self, "armchair_01", Vector3(-wide, 0, z + 0.1), 62.0, "box")
	RoomKit.put(self, "greenchair_01", Vector3(-wide + 0.15, 0, z + 1.35), 118.0, "box")
	RoomKit.put(self, "sofa_01", Vector3(wide + 0.15, 0, z + 0.45), -90.0, "box")
	RoomKit.put(self, "gothic_coffee_table", Vector3(0, 0, z + 0.25), 0.0, "box", 0.78)
	RoomKit.put(self, "chess_set", Vector3(-0.12, 0.437, z + 0.3), 18.0, "", 0.85)
	RoomKit.put(self, "modified_thermos", Vector3(0.38, 0.437, z + 0.05), 40.0)
	_seat_spots.append({"transform": Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(wide + 0.1, 0, z + 0.45)), "anim": "sit"})
	_seat_spots.append({"transform": Transform3D(Basis(Vector3.UP, deg_to_rad(242.0)), Vector3(-wide, 0, z + 0.1)), "anim": "sit"})
	_seat_spots.append({"transform": Transform3D(Basis(Vector3.UP, 0.35), Vector3(0.95, 0, front + 1.35)), "anim": "look"})

## Left and right of the hearth.
func _flanks(b: MeshBatch, focal: AABB, back: float) -> void:
	var carved := Mats.get_mat("concrete_wall_006", 1.4, Color("#C9B79C"))
	var ix := focal.end.x
	var mid := (2.55 + ix) * 0.5
	for s: float in [-1.0, 1.0]:
		# A queen on a plinth, lit from her feet.
		b.box(carved, Vector3(s * mid, 0.06, back + 0.85), Vector3(1.9, 0.12, 1.5), 0.02)
		b.box(carved, Vector3(s * mid, 0.4, back + 0.85), Vector3(1.25, 0.62, 1.25), 0.03)
		b.box(carved, Vector3(s * mid, 0.74, back + 0.85), Vector3(1.4, 0.1, 1.4), 0.03)
		RoomKit.collider(self, Vector3(s * mid, 0.9, back + 0.85), Vector3(1.4, 1.8, 1.4))
		RoomKit.tint(RoomKit.put(self, "gothic_statue", Vector3(s * mid, 0.79, back + 1.15), 14.0 * -s, "", 0.92), Color("#8A7A58"), 0.75, 0.55)
		RoomKit.put(self, "portable_searchlight", Vector3(s * (mid - 0.45), 0.79, back + 1.45), 180.0 + 20.0 * s)
		var torch := _torch(b, Vector3(s * (ix - 0.02), 2.35, back + 2.9), s)
		_torches.append([torch, 1.0])
	var up := RoomKit.spot(self, Vector3(-mid + 0.4, 0.9, back + 1.7), Vector3(-mid, 2.1, back + 0.6), Color("#FFD9A0"), 2.6, 4.0, 40.0)
	up.light_volumetric_fog_energy = 0.4
	var name_plate := RoomKit.sign(self, Vector3(mid, 0.42, back + 1.49), Vector2(0.7, 0.2), Color("#5C4520"), [["HER MAJESTY, KEEPER OF THE SOCKET", 0.04, Color("#E8D19A")], ["c. 1987, bronze over FORTRAN", 0.03, Color("#C9B074")]])
	name_plate.rotation.x = 0.0

## A torch beside the first desk whose person looks over the hall. It lights them from the side, or a dark suit and dark hair
## would be lost in the corner. The longest halls have three wheels of candles, and with those as many lights as a room may have.
func _welcome(b: MeshBatch) -> void:
	if _wheels.size() > 2:
		return
	for slot in room.layout.slots:
		if slot["open"]:
			var side: int = slot["side"]
			var at := Vector3(side * (room.layout.inner_x - 0.02), 2.3, (room.shell.bay_edges[0] + room.shell.bay_edges[1]) * 0.5)
			if room.shell.windows.any(func(w: Dictionary) -> bool: return absf(w["pos"].z - at.z) < 0.1):
				# In a short hall that is a window, so it hangs on the pillar in the corner.
				at = Vector3(side * (room.layout.inner_x - RoomLayout.PILASTER), 2.3, room.shell.bay_edges[0] - 0.15)
			var torch := _torch(b, at, side)
			torch.omni_range = 6.5
			_torches.append([torch, 2.0])
			return

func _torch(b: MeshBatch, pos: Vector3, side: float) -> OmniLight3D:
	var iron := RoomKit.iron()
	var tip := pos + Vector3(-side * 0.26, 0.12, 0)
	b.box(iron, pos, Vector3(0.05, 0.34, 0.12), 0.008)
	b.tube(iron, PackedVector3Array([pos + Vector3(-side * 0.02, -0.1, 0), pos + Vector3(-side * 0.16, -0.12, 0), tip + Vector3(0, -0.1, 0)]), 0.018, 8)
	b.lathe_at(iron, tip + Vector3(0, -0.1, 0), PackedVector2Array([Vector2(0.03, 0), Vector2(0.06, 0.06), Vector2(0.1, 0.16), Vector2(0.105, 0.18), Vector2(0.08, 0.18), Vector2(0.0, 0.12)]), 14)
	RoomKit.flames(self, [[tip + Vector3(0, 0.02, 0), 0.24, 0.42], [tip + Vector3(0.02, 0.02, 0.02), 0.17, 0.3]], _candle)
	return RoomKit.omni(self, tip + Vector3(-side * 0.1, 0.3, 0), Palette.TORCH, 1.2, 5.0)

# --- the hall ----------------------------------------------------------------

func _runner(focal: AABB) -> void:
	var length := absf(focal.end.z) - 0.75
	var width := 1.7
	var mat := RoomKit.shader("carpet", {"size": Vector2(length, width), "figure": Color("#C79A52"), "weave": RoomKit.normal_map("quatrefoil_jacquard_fabric"), "wear": 0.55})
	dye(func(c: Color) -> void: mat.set_shader_parameter("ground", RoomSigns.dye(c).darkened(0.25)))
	_rug(mat, Vector3(0, 0.006, -0.75 - length * 0.5), Vector2(length, width), PI / 2)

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

func _chandeliers() -> void:
	var long := absf(room.layout.aabb_focal().end.z)
	var count := 1 if long < 8.0 else (2 if long < 12.5 else 3)
	for i in count:
		var z := -long * (i + 0.5) / count - 0.3
		var pivot := Node3D.new()
		pivot.name = "Chandelier"
		add_child(pivot)
		pivot.position = Vector3(0, room.shell.height - 0.2, z)
		_wheels.append(pivot)
		_wheel(pivot)
		var l := RoomKit.omni(self, Vector3(0, room.shell.height - 1.55, z), Color("#FFC27A"), 4.6, 9.0, i == 0)
		l.light_volumetric_fog_energy = 0.9

## A cartwheel of iron and oak with candles, high enough to leave the name banner free from the door.
func _wheel(pivot: Node3D) -> void:
	var b := MeshBatch.new()
	var iron := RoomKit.iron()
	var r := 0.82
	var y := -1.0
	b.ring(RoomKit.oak(Color("#59422E")), Vector3(0, y, 0), r, 0.045, Vector3.UP, 40, 6)
	b.ring(iron, Vector3(0, y + 0.045, 0), r, 0.014, Vector3.UP, 40, 5)
	b.ring(iron, Vector3(0, y - 0.045, 0), r, 0.014, Vector3.UP, 40, 5)
	b.lathe_at(iron, Vector3(0, y - 0.16, 0), PackedVector2Array([Vector2(0, -0.06), Vector2(0.03, -0.03), Vector2(0.09, 0.05), Vector2(0.1, 0.16), Vector2(0.06, 0.24), Vector2(0.03, 0.3), Vector2(0.03, 0.6), Vector2(0, 0.62)]), 16)
	var hub := Vector3(0, y + 0.42, 0)
	var list: Array = []
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color("#E9DCC0")
	wax.roughness = 0.6
	wax.emission_enabled = true
	wax.emission = Color("#FFB46A")
	wax.emission_energy_multiplier = Mats.energy(0.35)
	for i in 12:
		var a := TAU * i / 12.0
		var dir := Vector3(cos(a), 0, sin(a))
		var p := Vector3(0, y, 0) + dir * r
		if i % 3 == 0:
			b.beam(iron, Vector3(0, y, 0) + dir * 0.08, p, 0.03, 0.05, 0.005)
			RoomKit.chain(b, iron, p + Vector3(0, 0.05, 0), hub + dir * 0.04, 0.055)
		b.lathe_at(iron, p + Vector3(0, 0.05, 0), PackedVector2Array([Vector2(0.015, 0), Vector2(0.065, 0.03), Vector2(0.07, 0.04), Vector2(0.0, 0.035)]), 10)
		var tall := 0.11 + 0.05 * fposmod(i * 0.618, 1.0)
		b.cylinder(wax, p + Vector3(0, 0.08 + tall * 0.5, 0), 0.024, tall, 9, 0.005)
		list.append([p + Vector3(0, 0.075 + tall, 0), 0.075, 0.15])
	RoomKit.chain(b, iron, hub + Vector3(0, 0.02, 0), Vector3(0, 0.1, 0), 0.085)
	b.commit(pivot, "Wheel")
	RoomKit.flames(pivot, list, _candle)

## They hang from the hammer beams across the room, so that whoever comes in sees all of them, one behind the other.
func _banners() -> void:
	var half := room.layout.inner_x * 0.17
	var x := room.layout.inner_x - RoomLayout.PILASTER - half
	for i in range(1, room.shell.bay_edges.size() - 1):
		for s: float in [-1.0, 1.0]:
			_cloths.append(await RoomSigns.wall_banner(self, room.accent, Vector3(s * x, room.shell.wall_height - 0.16, room.shell.bay_edges[i] + 0.2), 0.0, Vector2(half * 2.0 - 0.7, 1.95)))
	dye(func(c: Color) -> void:
		for cloth in _cloths:
			cloth.set_shader_parameter("dye", RoomSigns.dye(c)))

## The first window throws its pattern on the floor. A projector needs a shadow, so the others only colour the air.
func _moonlight() -> void:
	var first := true
	for w in room.shell.windows:
		if not w["moon"]:
			continue
		var p: Vector3 = w["pos"]
		var l := RoomKit.spot(self, p + Vector3(0.45, 0.3, 0), p + Vector3(6.2, -p.y - 0.6, -0.7), Palette.MOON, 30.0 if first else 9.0, 14.0, 24.0, first)
		if first:
			l.light_projector = RoomKit.window_gobo()
		l.light_volumetric_fog_energy = 0.6
		first = false

# --- along the walls ---------------------------------------------------------

func _walls(b: MeshBatch, strips: Array[AABB]) -> void:
	var sets: Array[Callable] = [_cellar, _armoury, _commode, _electrics, _treasury, _canteen]
	var k := Palette.hash_of(str(room.session.get("name", ""))) % sets.size()
	for s in 2:
		var side := -1.0 if s == 0 else 1.0
		for i in room.shell.bay_edges.size() - 1:
			var z := (room.shell.bay_edges[i] + room.shell.bay_edges[i + 1]) * 0.5
			if z - 1.0 < strips[s].position.z or z > -1.2:
				continue
			sets[k % sets.size()].call(b, side, Vector3(side * (room.layout.inner_x - 0.02), 0, z))
			k += 1

## All of these stand against a wall: `at` is on the wall at the floor, `s` is -1 on the left and 1 on the right.
func _cellar(b: MeshBatch, s: float, at: Vector3) -> void:
	for i in 3:
		RoomKit.put(self, "wine_barrel_01", at + Vector3(-s * 0.46, 0, -0.82 + i * 0.8), 37.0 * i, "box")
	RoomKit.put(self, "wine_barrel_01", at + Vector3(-s * 0.44, 0.87, -0.42), 70.0)
	RoomKit.put(self, "wooden_bucket_01", at + Vector3(-s * 0.46, 0.87, 0.36), 20.0)
	RoomKit.put(self, "street_rat", at + Vector3(-s * 0.36, 0.87, 0.78), 60.0 * s, "", 1.6)

func _armoury(b: MeshBatch, s: float, at: Vector3) -> void:
	var oak := RoomKit.oak(Color("#4F3B29"))
	b.box(oak, at + Vector3(-s * 0.03, 1.18, 0), Vector3(0.05, 1.05, 2.3), 0.012)
	b.box(RoomKit.iron(), at + Vector3(-s * 0.06, 1.62, 0), Vector3(0.02, 0.05, 2.2), 0.004)
	var face := 90.0 * -s
	RoomKit.put(self, "kite_shield", at + Vector3(-s * 0.13, 0.5, 0), face)
	for item: Array in [["ornate_war_hammer", -0.85, 0.85, 0.0], ["ornate_medieval_mace", -0.55, 0.88, 0.0], ["antique_estoc", 0.6, 0.72, 180.0], ["antique_estoc", 0.92, 0.72, 180.0]]:
		var p := RoomKit.put(self, item[0], Vector3.ZERO)
		var up: float = 1.49 if item[3] > 0.0 else 0.0
		p.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(face)) * Basis(Vector3.BACK, deg_to_rad(item[3])), at + Vector3(-s * 0.1, (item[2] as float) - 0.2 + up, item[1]))
	RoomKit.put(self, "wooden_military_crate", at + Vector3(-s * 0.42, 0, 0.1), 90.0, "box")

func _commode(_b: MeshBatch, s: float, at: Vector3) -> void:
	var face := 90.0 * -s
	RoomKit.put(self, "gothiccommode_01", at + Vector3(-s * 0.4, 0, 0), face, "box")
	RoomKit.put(self, "marble_bust_01", at + Vector3(-s * 0.4, 1.21, -0.36), face + 12.0)
	RoomKit.put(self, "vintage_radio_transceiver", at + Vector3(-s * 0.4, 1.21, 0.2), face - 8.0, "", 0.9)
	RoomKit.put(self, "wooden_crate_02", at + Vector3(-s * 0.5, 0, 1.0), 0.0, "box", 0.85)

func _electrics(b: MeshBatch, s: float, at: Vector3) -> void:
	var face := 90.0 * -s
	RoomKit.put(self, "utility_box_02", at + Vector3(-s * 0.3, 0, -0.35), face, "box")
	RoomKit.put(self, "power_box_01", at + Vector3(-s * 0.05, 1.35, 0.55), face)
	RoomKit.put(self, "korean_fire_extinguisher_01", at + Vector3(-s * 0.3, 0, 1.05), face, "box")
	var x := at.x - s * 0.035
	for i in 3:
		var z := at.z - 0.62 + i * 0.12
		RoomKit.conduit(b, PackedVector3Array([Vector3(x, 1.05, z), Vector3(x, 2.05 + i * 0.09, z), Vector3(x, 2.05 + i * 0.09, at.z + 0.5)]), 0.018)
	RoomKit.conduit(b, PackedVector3Array([Vector3(x, 1.8, at.z + 0.5), Vector3(x, 2.32, at.z + 0.5)]), 0.026)
	var plate := RoomKit.sign(self, at + Vector3(-s * 0.05, 1.45, 0.0), Vector2(0.44, 0.3), Color("#E8B21C"), [["DANGER", 0.075, Color("#17130C")], ["415 V AND A DRAUGHT", 0.036, Color("#17130C")]])
	plate.rotation.y = deg_to_rad(face)

func _treasury(_b: MeshBatch, s: float, at: Vector3) -> void:
	var face := 90.0 * -s
	RoomKit.put(self, "treasure_chest", at + Vector3(-s * 0.42, 0, -0.45), face, "box")
	RoomKit.put(self, "wooden_crate_01", at + Vector3(-s * 0.4, 0, 0.55), face + 4.0, "box")
	RoomKit.put(self, "wooden_crate_01", at + Vector3(-s * 0.38, 0.35, 0.5), face - 7.0)
	RoomKit.put(self, "wooden_lantern_01", at + Vector3(-s * 0.4, 0.7, 0.35), face)
	RoomKit.put(self, "bull_head", at + Vector3(-s * 0.42, 0.62, -0.45), face, "", 0.95)

func _canteen(_b: MeshBatch, s: float, at: Vector3) -> void:
	RoomKit.put(self, "wooden_table_02", at + Vector3(-s * 0.45, 0, -0.1), 90.0, "box", 1.0)
	RoomKit.put(self, "vintage_electric_kettle", at + Vector3(-s * 0.42, 0.8, -0.35), 30.0)
	RoomKit.put(self, "boombox", at + Vector3(-s * 0.4, 0.8, 0.2), 90.0 * -s + 6.0, "", 0.85)
	RoomKit.put_part(self, "metal_trash_can", "metal_trash_can", at + Vector3(-s * 0.45, 0, 1.0))
