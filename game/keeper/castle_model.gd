class_name CastleModel
extends Node3D
## The keep on a round table, small enough to look into. Every room is a box with windows: dark when nobody is up, warm
## when there is work, and a pennant on the roof of a room where somebody needs you. A bead of glass is you.
##
## Origin: floor, the middle of the table.

const Shell := preload("res://level/office_shell.gd")
const TOP := 0.86               ## height of the table
const STOREY := 0.115
const CORE := 0.150             ## half the width of the galleries
const ROOM := Vector3(0.112, 0.088, 0.130)
const SIDES := {"N": 0, "E": 1, "S": 2, "W": 3}

var plan: FloorPlan

var _rooms := {}                ## session -> {glow, flag}
var _said := []
var _built := Node3D.new()
var _bead := MeshInstance3D.new()
var _halo := OmniLight3D.new()
var _time := 0.0

func build() -> void:
	name = "CastleModel"
	var k := MeshKit.new()
	var wood := Shell.oak()
	var brass := StationKit.surface("brass")
	k.lathe(wood, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.30, 0.0), Vector2(0.31, 0.05), Vector2(0.14, 0.10), Vector2(0.075, 0.18), Vector2(0.07, 0.42), Vector2(0.11, 0.50), Vector2(0.075, 0.58), Vector2(0.12, 0.76), Vector2(0.50, 0.80), Vector2(0.56, 0.82), Vector2(0.56, TOP), Vector2(0.53, TOP + 0.006), Vector2(0.0, TOP + 0.006)]), 40)
	k.push(Transform3D(Basis.IDENTITY, Vector3(0, TOP + 0.004, 0)))
	k.torus(brass, 0.525, 0.006, 48, 6)
	k.pop()
	# The rock it stands on, and the ravine in front.
	var rock := PackedVector2Array([Vector2(0.50, 0.0), Vector2(0.485, 0.022), Vector2(0.43, 0.030), Vector2(0.40, 0.050), Vector2(0.0, 0.052)])
	k.push(Transform3D(Basis.IDENTITY, Vector3(0, TOP, 0)))
	k.lathe(LevelMats.stone("mossy_stone_wall", 0.35, Color(0.55, 0.58, 0.48), {}), rock, 26)
	k.pop()
	add_child(k.instance("Table"))
	add_child(_built)
	var glass := SphereMesh.new()
	glass.radius = 0.011
	glass.height = 0.022
	glass.radial_segments = 12
	glass.rings = 6
	_bead.mesh = glass
	_bead.material_override = Mats.glow(Color("#FF3A1E"), 5.0)
	_bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bead.visible = false
	add_child(_bead)
	_halo.light_color = Color("#FFB868")
	_halo.light_energy = 0.0
	_halo.omni_range = 1.1
	_halo.position = Vector3(0, TOP + 0.35, 0.5)
	add_child(_halo)

## The middle of a room, on the table.
static func room_place(storey: int, slot: String) -> Transform3D:
	var side := Basis(Vector3.UP, -PI * 0.5 * int(SIDES.get(slot.left(1), 0)))
	var along := (-1.0 if slot.ends_with("1") else 1.0) * 0.074
	return Transform3D(side, Vector3(0, TOP + 0.052 + storey * STOREY, 0) + side * Vector3(along, 0, -CORE - ROOM.z * 0.5))

func refresh() -> void:
	if plan == null:
		return
	var says := plan.storeys.map(func(s: FloorPlan.Storey) -> Dictionary: return s.slots.duplicate())
	if says != _said:
		_said = says
		_raise()
	var busy := 0
	for id: String in _rooms:
		var state := KeepRoll.state_of(Store.session(id))
		var on := {"needs_input": 3.6, "errored": 2.4, "working": 2.8, "process": 1.8, "done": 1.2}.get(state, 0.0) as float
		var glow: StandardMaterial3D = _rooms[id]["glow"]
		glow.emission = {"errored": Color("#FF5030"), "done": Color("#7FB8FF")}.get(state, Color("#FFB45A"))
		glow.emission_energy_multiplier = Mats.energy(on)
		(_rooms[id]["flag"] as Node3D).visible = state == "needs_input"
		busy += 1 if on > 0.0 else 0
	_halo.light_energy = minf(busy * 0.10, 0.6)

func _raise() -> void:
	for c in _built.get_children():
		c.queue_free()
	_rooms.clear()
	var k := MeshKit.new()
	var wall := LevelMats.stone("castle_brick_01", 0.34, Color(0.78, 0.74, 0.70), {"grime": 0.5})
	var trim := LevelMats.stone("concrete_wall_006", 0.4, Color(1.1, 1.05, 0.98), {})
	var roof := LevelMats.stone("grey_roof_tiles", 0.22, Color(0.30, 0.37, 0.48), {})
	var brass := StationKit.surface("brass")
	var floors := plan.storeys.size()
	var base := TOP + 0.052
	for i in floors:
		var y := base + i * STOREY
		_ring(k, trim, y, 0.010)
		# The arcade round the well, so that one sees through to the Core.
		for side in 4:
			k.push(Transform3D(Basis(Vector3.UP, PI * 0.5 * side), Vector3(0, y, 0)))
			for n in 5:
				k.cylinder(trim, Vector3((n - 2) * 0.062, 0.010, -CORE + 0.008), 0.0052, STOREY - 0.022, 7)
			k.block(trim, Vector3(-CORE, STOREY - 0.014, -CORE), Vector3(CORE, STOREY, -CORE + 0.018), 0.002)
			k.pop()
		for slot: String in FloorPlan.slots_of(i):
			var id := str(plan.storeys[i].slots.get(slot, ""))
			_room(k, room_place(i, slot), id, wall, trim, roof, i == floors - 1 or not _above(i, slot))
	var top := base + floors * STOREY
	_ring(k, trim, top, 0.012)
	for side in 4:
		k.push(Transform3D(Basis(Vector3.UP, PI * 0.5 * side), Vector3(0, top + 0.012, 0)))
		for n in 9:
			k.box(trim, Vector3((n - 4) * 0.0375, 0.010, -CORE + 0.006), Vector3(0.020, 0.020, 0.012), 0.001)
		k.pop()
	# Towers in the corners, two of them with the stairs.
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at := Vector3(s.x * (CORE + 0.012), base, s.y * (CORE + 0.012))
		var tall := floors * STOREY + (0.075 if s.x == s.y else 0.035)
		k.cylinder(wall, at, 0.034, tall, 14)
		k.cylinder(trim, at + Vector3(0, tall, 0), 0.040, 0.012, 14, 0.002)
		k.lathe_at(roof, at + Vector3(0, tall + 0.012, 0), PackedVector2Array([Vector2(0.043, 0.0), Vector2(0.028, 0.035), Vector2(0.010, 0.080), Vector2(0.0, 0.105)]), 14)
		k.sphere(brass, at + Vector3(0, tall + 0.121, 0), 0.005, 8)
	# The Core, and the hall of the gate towards the visitor.
	k.cylinder(Mats.glow(Color("#FF9A3A"), 2.6), Vector3(0, base, 0), 0.012, floors * STOREY + 0.03, 10)
	for i in floors + 1:
		k.push(Transform3D(Basis.IDENTITY, Vector3(0, base + i * STOREY * 0.96 + 0.01, 0)))
		k.torus(brass, 0.030, 0.003, 18, 5)
		k.pop()
	k.block(wall, Vector3(-0.055, base, CORE), Vector3(0.055, base + 0.085, CORE + 0.215), 0.002)
	k.prism(roof, PackedVector2Array([Vector2(-0.062, base + 0.083), Vector2(0.062, base + 0.083), Vector2(0.0, base + 0.135)]), CORE - 0.002, CORE + 0.222)
	for s: float in [-1.0, 1.0]:
		k.cylinder(wall, Vector3(s * 0.056, base, CORE + 0.205), 0.022, 0.125, 12)
		k.lathe_at(roof, Vector3(s * 0.056, base + 0.125, CORE + 0.205), PackedVector2Array([Vector2(0.027, 0.0), Vector2(0.0, 0.055)]), 12)
	k.prism(Mats.glow(Color("#FFAA50"), 1.6), MeshKit.opening(0.018, base + 0.026, 0.018, base), CORE + 0.216, CORE + 0.2175)
	k.block(wall, Vector3(-0.024, base - 0.012, CORE + 0.215), Vector3(0.024, base, 0.515), 0.002)
	_built.add_child(k.instance("Keep"))

static func _ring(k: MeshKit, mat: Material, y: float, high: float) -> void:
	for side in 4:
		k.push(Transform3D(Basis(Vector3.UP, PI * 0.5 * side), Vector3(0, y, 0)))
		k.block(mat, Vector3(-CORE - 0.006, 0, -CORE - 0.006), Vector3(CORE + 0.006, high, -CORE + 0.062), 0.0)
		k.pop()

func _above(i: int, slot: String) -> bool:
	return i + 1 < plan.storeys.size() and slot in FloorPlan.slots_of(i + 1)

## A room of a session is a house of its own; a free place is only a frame.
func _room(k: MeshKit, at: Transform3D, id: String, wall: Material, trim: Material, roof: Material, is_top: bool) -> void:
	var h := ROOM * 0.5
	k.push(at)
	if id == "":
		for x: float in [-1.0, 1.0]:
			k.box(trim, Vector3(x * (h.x - 0.004), STOREY * 0.5, -h.z + 0.004), Vector3(0.006, STOREY, 0.006), 0.0)
		k.block(trim, Vector3(-h.x, 0, -h.z), Vector3(h.x, 0.006, h.z), 0.0)
		k.block(trim, Vector3(-h.x, STOREY - 0.006, -h.z), Vector3(h.x, STOREY, -h.z + 0.008), 0.0)
		k.pop()
		return
	k.block(wall, Vector3(-h.x, 0, -h.z), Vector3(h.x, STOREY - 0.004, h.z), 0.002)
	k.block(trim, Vector3(-h.x - 0.003, STOREY - 0.010, -h.z - 0.003), Vector3(h.x + 0.003, STOREY - 0.002, h.z), 0.001)
	if is_top:
		k.push(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, STOREY - 0.002, 0)))
		k.prism(roof, PackedVector2Array([Vector2(-h.z - 0.004, 0), Vector2(h.z + 0.004, 0), Vector2(h.z * 0.3, 0.042), Vector2(-h.z * 0.3, 0.042)]), -h.x - 0.004, h.x + 0.004)
		k.pop()
	k.pop()
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("#10151C")
	glow.roughness = 0.15
	glow.emission_enabled = true
	glow.emission_energy_multiplier = Mats.energy(0.0)
	var g := MeshKit.new()
	for n in 3:
		g.prism(glow, _moved(MeshKit.opening(0.0105, 0.040, 0.012, 0.024), (n - 1) * 0.034), h.z, h.z + 0.0015)
	for s: float in [-1.0, 1.0]:
		g.push(Transform3D(Basis(Vector3.UP, PI * 0.5 * s), Vector3(0, 0, 0)))
		for n in 2:
			g.prism(glow, _moved(MeshKit.opening(0.0105, 0.040, 0.012, 0.024), (n - 0.5) * 0.052), h.x, h.x + 0.0015)
		g.pop()
	var windows := g.instance("Windows")
	windows.transform = at * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	windows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_built.add_child(windows)
	var f := MeshKit.new()
	f.cylinder(StationKit.surface("brass"), Vector3.ZERO, 0.0016, 0.090, 6)
	f.prism(Mats.glow(Color("#FFA020"), 2.6), PackedVector2Array([Vector2(0.0, 0.058), Vector2(0.046, 0.073), Vector2(0.0, 0.088)]), -0.0008, 0.0008)
	var flag := f.instance("Flag")
	flag.transform = Transform3D(Basis.IDENTITY, at * Vector3(0.0, STOREY * (1.0 if is_top else 0.5) + (0.036 if is_top else 0.0), -h.z if not is_top else 0.0))
	flag.visible = false
	_built.add_child(flag)
	_rooms[id] = {"glow": glow, "flag": flag}

static func _moved(line: PackedVector2Array, by: float) -> PackedVector2Array:
	return Transform2D(0.0, Vector2(by, 0)) * line

func rooms_lit() -> int:
	return _rooms.values().filter(func(r: Dictionary) -> bool: return (r["glow"] as StandardMaterial3D).emission_energy_multiplier > 0.0).size()

## The bead: where the person is. storey -1 is the hall of the gate.
func show_person(storey: int, session: String) -> void:
	_bead.visible = plan != null
	if plan == null:
		return
	var w := plan.place_of(session)
	if not w.is_empty():
		var t := room_place(w[0], w[1])
		_bead.position = t * Vector3(0, STOREY * 0.5, -ROOM.z * 0.5 - 0.012)
	elif storey < 0:
		_bead.position = Vector3(0, TOP + 0.052 + 0.15, CORE + 0.12)
	else:
		_bead.position = Vector3(0.0, TOP + 0.052 + storey * STOREY + 0.05, CORE - 0.03)

func _process(delta: float) -> void:
	if Settings.calm:
		return
	_time += delta
	for r: Dictionary in _rooms.values():
		var flag: Node3D = r["flag"]
		if flag.visible:
			flag.rotation.y = sin(_time * 3.0) * 0.35
	_bead.scale = Vector3.ONE * (1.0 + 0.18 * sin(_time * 4.0))
