extends RoomTheme
## The room behind every theme that is missing: a barrel vault, a fire pit, racks and crates. Plain, but nobody is cold.

var _flame := RoomKit.flame_mat(3.2, 1.2, 2.0)
var _embers: ShaderMaterial
var _fire: OmniLight3D
var _t := 0.0
var _level := 0.3

func shell() -> Dictionary:
	return {
		"wall": Mats.get_mat("castle_brick_01", 2.4, Color("#9A9086")), "floor": Mats.get_mat("monastery_stone_floor", 2.5, Color("#9C9288")),
		"ceiling": Mats.get_mat("medieval_blocks_05", 2.5, Color("#8A8176")), "trim": Mats.get_mat("large_grey_tiles", 1.6, Color("#8D857A")),
		"ceiling_kind": "barrel", "height": 5.0, "windows": 0, "rule": "Boots off the brazier.",
	}

func mood() -> Dictionary:
	return {"ambient": Color("#4A5468"), "ambient_energy": 0.85, "fog": Color("#9A948C"), "fog_density": 0.018, "fog_emission": Color("#0C0B0A"), "exposure": 1.1}

func dress(focal: AABB, strips: Array[AABB]) -> void:
	var b := MeshBatch.new()
	var c := Vector3(0, 0, focal.position.z + 2.1)
	RoomKit.put(self, "stone_fire_pit", c, 0.0, "box", 1.25)
	_embers = RoomKit.shader("embers")
	RoomKit.coals(b, _embers, c + Vector3(0, 0.22, 0), Vector2(0.5, 0.5), 40)
	var tongues: Array = []
	for i in 9:
		var a := TAU * i * 0.382
		tongues.append([c + Vector3(cos(a), 0, sin(a)) * (0.06 + 0.035 * i) + Vector3(0, 0.3, 0), 0.5, 1.15 - 0.07 * i])
	RoomKit.flames(self, tongues, _flame)
	RoomKit.sparks(self, c + Vector3(0, 0.4, 0), Vector3(0.3, 0.05, 0.3), 40, 1.6)
	_fire = RoomKit.omni(self, c + Vector3(0, 1.15, 0), Color("#FFA35C"), 4.0, 11.0, true)
	_fire.light_volumetric_fog_energy = 1.5
	RoomKit.mark(self, Vector3(0, 2.5, focal.position.z + 0.02), 0.8, RoomKit.metal(Color("#3A3D40"), 0.5), 0.05)
	for s: float in [-1.0, 1.0]:
		var x := s * (focal.end.x - 0.5)
		RoomKit.put(self, "worn_metal_rack", Vector3(s * 2.6, 0, focal.position.z + 0.4), 0.0, "box")
		RoomKit.put(self, "cardboard_box_01", Vector3(s * 2.6, 1.04, focal.position.z + 0.4), 14.0 * s)
		RoomKit.put(self, "metal_toolbox", Vector3(s * 2.75, 1.45, focal.position.z + 0.4), -8.0 * s)
		RoomKit.put(self, "schoolchair_01", c + Vector3(s * 1.75, 0, 0.5), -100.0 * s, "box")
		for strip in strips:
			if signf(strip.get_center().x) != s:
				continue
			var i := 0
			var z := strip.end.z - 1.4
			while z > strip.position.z + 0.8:
				var id: String = ["wooden_crate_02", "barrel_03", "industrial_storage_cart", "wooden_military_crate"][(i + (1 if s > 0.0 else 0)) % 4]
				RoomKit.put(self, id, Vector3(x, 0, z), 90.0 if id != "wooden_crate_02" else 0.0, "box", 0.9)
				i += 1
				z -= 2.4
	for z in room.shell.bay_edges.slice(1, room.shell.bay_edges.size() - 1):
		RoomKit.put(self, "caged_hanging_light", Vector3(0, room.shell.height - 0.95, z))
	var bays := room.shell.bay_edges
	for i in mini(5, bays.size() - 2):
		RoomKit.omni(self, Vector3(0, room.shell.height - 1.35, bays[i + 1]), Color("#FFE0B0"), 3.6, 8.5, i == 0)
	b.commit(self, "Joinery")
	RoomKit.dust(self, AABB(Vector3(-4, 0.4, room.size.z * -0.9), Vector3(8, 3.5, room.size.z * 0.8)), 100)

func set_activity(level: float) -> void:
	_level = level
	_flame.set_shader_parameter("heat", 0.5 + level * 0.8)
	_embers.set_shader_parameter("heat", 0.5 + level)

func _process(delta: float) -> void:
	_t += delta
	_fire.light_energy = (2.4 + 3.0 * _level) * (0.88 + 0.12 * sin(_t * 9.1) * sin(_t * 5.3))
