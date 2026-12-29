class_name OfficeShell
extends Node3D
## Walls, floor, ceiling and door of the manager's office, behind the middle arch on the left of the gate hall. Only the
## shell: what stands and hangs in it belongs to game/keeper.
##
## Its own space: the middle of the doorway is the origin, -Z leads into the room, +X is towards the gallery.

const PLACE := Vector3(-5.1, 0, 22.5)
const HALF := 4.5                ## half the width
const DEPTH := 8.0
const HIGH := 4.35               ## underside of the beams
const PANEL := 1.12              ## height of the wainscot
const DOOR_HALF := 0.92
const DOOR_HIGH := 2.42
const WINDOW_Z := -3.7           ## the middle of the window, on the left wall
const WINDOW_HALF := 0.82
const WINDOW_SILL := 0.62

const ARCH := [1.9, 2.7, 2.1]    ## the arch of the hall: half width, spring, rise

var _solids: Array = []          ## [centre, size, basis] in the space of the office

## Where the office stands in the world.
static func place() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI * 0.5), PLACE)

func build() -> void:
	name = "OfficeShell"
	transform = place()
	for part: Callable in [_floor_and_ceiling, _walls, _screen, _window, _collide]:
		part.call()
		await Breath.take()

## Walls of the room, for whoever hangs something on them: +Z into the room, X to the right as one looks at the wall.
static func wall_frame(which: String) -> Transform3D:
	match which:
		"back": return Transform3D(Basis.IDENTITY, Vector3(0, 0, -DEPTH))
		"left": return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-HALF, 0, -DEPTH * 0.5))
		"right": return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(HALF, 0, -DEPTH * 0.5))
	return Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)

static func oak() -> Material: return StationKit.surface("wood_oak")
static func damask() -> Material: return LevelMats.stone("quatrefoil_jacquard_fabric", 0.62, Color(0.17, 0.36, 0.265), {"recolor": 0.92, "rough": 0.95, "macro_amount": 0.35, "bump": 0.5})

func _floor_and_ceiling() -> void:
	var k := MeshKit.new()
	KeepParts.floor_rect(k, LevelMats.stone("old_wooden_floor_02", 2.0, Color(0.78, 0.58, 0.42), {"rough": 0.72, "bump": 0.8}), Rect2(-HALF, -DEPTH, HALF * 2.0, DEPTH))
	# The threshold, worn hollow, between the tiles of the hall and the boards.
	k.block(LevelMats.trim(), Vector3(-ARCH[0], -0.05, 0.0), Vector3(ARCH[0], 0.015, 0.62), 0.01)
	k.block(StationKit.surface("brass"), Vector3(-DOOR_HALF, 0.0, 0.10), Vector3(DOOR_HALF, 0.022, 0.18), 0.004)
	# A border of darker wood, and the carpet.
	var dark := LevelMats.wood()
	for s: float in [-1.0, 1.0]:
		k.block(dark, Vector3(s * (HALF - 0.42) - 0.05, 0, -DEPTH + 0.35), Vector3(s * (HALF - 0.42) + 0.05, 0.004, -0.35), 0.0)
	for z: float in [-0.42, -DEPTH + 0.42]:
		k.block(dark, Vector3(-HALF + 0.35, 0, z - 0.05), Vector3(HALF - 0.35, 0.004, z + 0.05), 0.0)
	_carpet(k, Rect2(-2.0, -5.0, 4.4, 4.0))
	# Beams with boards on them.
	k.quad(LevelMats.planks(), Vector3(-HALF, HIGH + 0.42, -DEPTH), Vector3(HALF, HIGH + 0.42, -DEPTH), Vector3(HALF, HIGH + 0.42, 0), Vector3(-HALF, HIGH + 0.42, 0))
	for z: float in [-1.3, -4.0, -6.7]:
		k.block(dark, Vector3(-HALF, HIGH, z - 0.17), Vector3(HALF, HIGH + 0.34, z + 0.17), 0.03)
		for s: float in [-1.0, 1.0]:
			# Braces on corbels.
			k.push(Transform3D(Basis(Vector3.BACK, -s * 0.85), Vector3(s * (HALF - 0.42), HIGH - 0.30, z)))
			k.box(dark, Vector3.ZERO, Vector3(0.13, 1.05, 0.17), 0.02)
			k.pop()
			k.block(dark, Vector3(s * HALF - 0.17, HIGH - 0.74, z - 0.13), Vector3(s * HALF + 0.17, HIGH - 0.60, z + 0.13), 0.03)
			k.block(dark, Vector3(s * HALF - 0.11, HIGH - 0.90, z - 0.10), Vector3(s * HALF + 0.11, HIGH - 0.74, z + 0.10), 0.05)
	for i in 11:
		var x := -HALF + 0.45 + i * 0.81
		k.block(dark, Vector3(x - 0.06, HIGH + 0.24, -DEPTH), Vector3(x + 0.06, HIGH + 0.42, 0), 0.01)
	add_child(k.instance("Boards"))

func _carpet(k: MeshKit, r: Rect2) -> void:
	var red := LevelMats.stone("quatrefoil_jacquard_fabric", 0.7, Color(0.50, 0.11, 0.085), {"recolor": 0.7, "macro_amount": 0.6, "rough": 1.0})
	var blue := LevelMats.stone("quatrefoil_jacquard_fabric", 0.34, Color(0.08, 0.12, 0.24), {"recolor": 0.85, "rough": 1.0})
	var gold := LevelMats.stone("quatrefoil_jacquard_fabric", 0.2, Color(0.62, 0.40, 0.15), {"recolor": 0.9, "rough": 1.0})
	for l: Array in [[0.0, 0.010, blue], [0.22, 0.012, gold], [0.27, 0.014, red], [0.62, 0.016, gold], [0.65, 0.018, blue], [0.95, 0.020, red]]:
		var q := r.grow(-l[0])
		k.block(l[2], Vector3(q.position.x, 0.0, q.position.y), Vector3(q.end.x, l[1], q.end.y), 0.0)
	# Fringes at the short ends.
	for i in 88:
		var x := r.position.x + 0.025 + i * (r.size.x - 0.05) / 87.0
		for z: float in [r.position.y - 0.03, r.end.y + 0.03]:
			k.box(gold, Vector3(x, 0.006, z), Vector3(0.016, 0.006, 0.09), 0.0)

func _walls() -> void:
	var k := MeshKit.new()
	for which: String in ["back", "left", "right", "front"]:
		var half := HALF if which in ["back", "front"] else DEPTH * 0.5
		k.push(wall_frame(which))
		var holes: Array = {"left": [[_window_at(), WINDOW_HALF, WINDOW_SILL]], "front": [[0.0, ARCH[0], 0.0]]}.get(which, [])
		_wall(k, half, holes)
		k.pop()
	add_child(k.instance("Walls"))

static func _window_at() -> float:
	return -(WINDOW_Z + DEPTH * 0.5)

## Damask over a wainscot, with a frieze and a cornice. A hole is [middle, half width, foot]: the window and the door.
func _wall(k: MeshKit, half: float, holes: Array) -> void:
	var cloth := damask()
	var wood := oak()
	var top := HIGH + 0.42
	var spans: Array[Vector2] = [Vector2(-half, half)]
	if holes:
		var h: Array = holes[0]
		spans = [Vector2(-half, h[0] - h[1]), Vector2(h[0] + h[1], half)]
		var line := PackedVector2Array([Vector2(-half, PANEL)])
		if h[2] > 0.0:
			line = PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(half, top), Vector2(-half, top)])
			_with_arched_hole(k, cloth, line, h)
		else:
			line = PackedVector2Array([Vector2(-half, 0)])
			# A little lower than the arch of the hall, whose tip is higher than the ceiling here.
			line.append_array(MeshKit.opening(ARCH[0], ARCH[1], ARCH[2] - 0.16))
			line.append_array([Vector2(half, 0), Vector2(half, top), Vector2(-half, top)])
			k.prism(cloth, line, -0.05, 0.0, 0.0, null, false)
	else:
		k.quad(cloth, Vector3(-half, 0, 0), Vector3(half, 0, 0), Vector3(half, top, 0), Vector3(-half, top, 0))
	for s in spans:
		_wainscot(k, wood, s.x, s.y)
	# Picture rail, frieze, cornice.
	for s in ([Vector2(-half, half)] if holes.is_empty() or holes[0][2] > 0.0 else spans):
		k.block(wood, Vector3(s.x, 3.42, 0), Vector3(s.y, 3.49, 0.045), 0.012)
		k.block(StationKit.surface("brass"), Vector3(s.x, 3.49, 0), Vector3(s.y, 3.505, 0.05), 0.004)
	for s in ([Vector2(-half, half)] if holes.is_empty() or holes[0][2] > 0.0 else [Vector2(-half, -0.95), Vector2(0.95, half)]):
		k.block(wood, Vector3(s.x, top - 0.30, 0), Vector3(s.y, top - 0.12, 0.10), 0.03)
		k.block(wood, Vector3(s.x, top - 0.12, 0), Vector3(s.y, top, 0.17), 0.03)

func _with_arched_hole(k: MeshKit, cloth: Material, _line: PackedVector2Array, h: Array) -> void:
	var half := DEPTH * 0.5
	var top := HIGH + 0.42
	var a: float = h[0] - h[1]
	var b: float = h[0] + h[1]
	k.quad(cloth, Vector3(-half, 0, 0), Vector3(a, 0, 0), Vector3(a, top, 0), Vector3(-half, top, 0))
	k.quad(cloth, Vector3(b, 0, 0), Vector3(half, 0, 0), Vector3(half, top, 0), Vector3(b, top, 0))
	k.quad(cloth, Vector3(a, 0, 0), Vector3(b, 0, 0), Vector3(b, h[2], 0), Vector3(a, h[2], 0))
	var over := PackedVector2Array([Vector2(a, 2.3)])
	over.append_array(MeshKit.arch(h[1], 2.3, 0.95, 10, h[0]))
	over.append_array([Vector2(b, top), Vector2(a, top)])
	k.prism(cloth, over, -0.02, 0.0, 0.0, null, false)

## Skirting, framed panels with a raised field, and a rail to lean on.
func _wainscot(k: MeshKit, wood: Material, a: float, b: float) -> void:
	var wide := b - a
	if wide < 0.2:
		return
	k.block(wood, Vector3(a, 0, 0), Vector3(b, PANEL, 0.02), 0.0)
	k.block(wood, Vector3(a, 0, 0), Vector3(b, 0.16, 0.055), 0.012)
	k.block(wood, Vector3(a, PANEL - 0.12, 0), Vector3(b, PANEL - 0.03, 0.045), 0.008)
	k.block(wood, Vector3(a, PANEL - 0.03, 0), Vector3(b, PANEL + 0.02, 0.085), 0.015)
	var n := maxi(roundi(wide / 0.62), 1)
	var w := wide / n
	for i in n + 1:
		var x := clampf(a + i * w, a + 0.045, b - 0.045)
		k.block(wood, Vector3(x - 0.045, 0.16, 0), Vector3(x + 0.045, PANEL - 0.12, 0.042), 0.008)
	for i in n:
		var c := Vector3(a + (i + 0.5) * w, (0.16 + PANEL - 0.12) * 0.5, 0.024)
		k.box(wood, c, Vector3(w - 0.20, PANEL - 0.50, 0.026), 0.012)

## Oak and glass in the arch of the hall: a doorway in the middle that is never shut, lights beside it, a fan above.
func _screen() -> void:
	var k := MeshKit.new()
	var wood := oak()
	var brass := StationKit.surface("brass")
	var lead := StationKit.surface("iron")
	var glass := lit_glass()
	var z := 0.24
	# The stone of the arch between the hall and the room.
	var rows: Array[PackedVector3Array] = []
	for q in MeshKit.opening(ARCH[0], ARCH[1], ARCH[2]):
		rows.append(PackedVector3Array([Vector3(q.x, q.y, 0.0), Vector3(q.x, q.y, 0.62)]))
	k.grid(LevelMats.ashlar(), rows, true)
	k.push(wall_frame("front"))
	k.moulding(wood, MeshKit.opening(ARCH[0], ARCH[1], ARCH[2]), PackedVector2Array([Vector2(0, 0), Vector2(0, 0.05), Vector2(0.05, 0.07), Vector2(0.13, 0.05), Vector2(0.16, 0)]), 0.0)
	k.pop()
	for s: float in [-1.0, 1.0]:
		k.block(wood, Vector3(s * (DOOR_HALF + 0.07) - 0.07, 0, z - 0.09), Vector3(s * (DOOR_HALF + 0.07) + 0.07, DOOR_HIGH + 0.02, z + 0.09), 0.015)
		k.block(wood, Vector3(s * 1.86 - 0.05, 0, z - 0.07), Vector3(s * 1.86 + 0.05, DOOR_HIGH, z + 0.07), 0.01)
		var a := s * (DOOR_HALF + 0.14)
		var b := s * 1.81
		var lo := minf(a, b)
		var hi := maxf(a, b)
		k.block(wood, Vector3(lo, 0, z - 0.03), Vector3(hi, 0.95, z + 0.03), 0.0)
		k.block(wood, Vector3(lo, 0, z - 0.06), Vector3(hi, 0.18, z + 0.06), 0.01)
		k.block(wood, Vector3(lo, 0.88, z - 0.07), Vector3(hi, 0.98, z + 0.07), 0.012)
		for f: float in [-1.0, 1.0]:
			k.box(wood, Vector3((lo + hi) * 0.5, 0.53, z + f * 0.035), Vector3(hi - lo - 0.20, 0.50, 0.03), 0.013)
		k.quad(glass, Vector3(lo, 0.98, z), Vector3(hi, 0.98, z), Vector3(hi, DOOR_HIGH, z), Vector3(lo, DOOR_HIGH, z))
		_leading(k, lead, Rect2(lo, 0.98, hi - lo, DOOR_HIGH - 0.98), z)
	# The transom carries the name of the room.
	k.block(wood, Vector3(-1.9, DOOR_HIGH, z - 0.10), Vector3(1.9, DOOR_HIGH + 0.40, z + 0.10), 0.02)
	k.block(wood, Vector3(-1.9, DOOR_HIGH + 0.40, z - 0.13), Vector3(1.9, DOOR_HIGH + 0.46, z + 0.13), 0.015)
	k.block(wood, Vector3(-1.9, DOOR_HIGH - 0.03, z - 0.12), Vector3(1.9, DOOR_HIGH + 0.02, z + 0.12), 0.012)
	# The fan: glass, and rays of oak from a half rose.
	var foot := DOOR_HIGH + 0.46
	var fan := PackedVector2Array([Vector2(-1.9, foot)])
	var arch := MeshKit.arch(ARCH[0], ARCH[1], ARCH[2])
	for q in arch:
		if q.y > foot:
			fan.append(q)
	fan.append(Vector2(1.9, foot))
	k.prism(glass, fan, z - 0.006, z + 0.006)
	for i in 7:
		var d := Vector2.from_angle(PI * (i + 0.5) / 7.0)
		var out := _to_arch(Vector2(0, foot), d)
		k.push(Transform3D(Basis(Vector3.BACK, d.angle() - PI * 0.5), Vector3(0, foot, z)))
		k.box(wood, Vector3(0, (0.42 + out) * 0.5, 0), Vector3(0.05, out - 0.40, 0.09), 0.012)
		k.pop()
	for r: float in [0.42, 0.98, 1.5]:
		var ring := PackedVector3Array()
		for i in 25:
			var d := Vector2.from_angle(PI * i / 24.0)
			ring.append(Vector3(d.x * r, foot + d.y * minf(r, _to_arch(Vector2(0, foot), d)), z))
		k.tube(wood if r < 0.5 else lead, ring, 0.035 if r < 0.5 else 0.012, 8, 0.0, false)
	k.cylinder(brass, Vector3(0, foot, z - 0.05), 0.09, 0.0, 8)
	add_child(k.instance("Screen"))
	_leaves(glass, wood, lead, brass)
	var sign_text := KeepSigns.letters("THE OFFICE", "brass", 0.29, LevelMats.gilt(), 0.02)
	sign_text.position = Vector3(0, DOOR_HIGH + 0.205, z + 0.105)
	add_child(sign_text)

static func _to_arch(from: Vector2, d: Vector2) -> float:
	var t := 0.0
	while t < 3.0:
		var q := from + d * t
		if absf(q.x) >= ARCH[0] or (q.y > ARCH[1] and q.y >= ARCH[1] + MeshKit.arch_height(q.x, ARCH[0], ARCH[2])):
			return t
		t += 0.02
	return t

func _leading(k: MeshKit, lead: Material, r: Rect2, z: float) -> void:
	var n := 3
	var w := r.size.x / n
	for i in range(1, n):
		k.box(lead, Vector3(r.position.x + i * w, r.get_center().y, z), Vector3(0.012, r.size.y, 0.016), 0.0)
	for i in range(1, 6):
		k.box(lead, Vector3(r.get_center().x, r.position.y + i * r.size.y / 6.0, z), Vector3(r.size.x, 0.012, 0.016), 0.0)

## Two leaves, folded back against the wall inside. A wedge of brass keeps each where it is: this door does not shut.
func _leaves(glass: Material, wood: Material, lead: Material, brass: Material) -> void:
	var k := MeshKit.new()
	for s: float in [-1.0, 1.0]:
		k.push(Transform3D(Basis(Vector3.UP, s * 0.10), Vector3(s * (DOOR_HALF + 0.06), 0, -0.07)))
		var a := minf(0.0, s * 0.92)
		for x: float in [a + 0.055, a + 0.865]:
			k.block(wood, Vector3(x - 0.055, 0.02, -0.025), Vector3(x + 0.055, DOOR_HIGH - 0.03, 0.025), 0.01)
		for y: Array in [[0.02, 0.24], [0.92, 1.06], [DOOR_HIGH - 0.17, DOOR_HIGH - 0.03]]:
			k.block(wood, Vector3(a + 0.1, y[0], -0.024), Vector3(a + 0.82, y[1], 0.024), 0.008)
		k.block(wood, Vector3(a + 0.1, 0.24, -0.012), Vector3(a + 0.82, 0.92, 0.012), 0.0)
		k.box(wood, Vector3(a + 0.46, 0.58, -0.014), Vector3(0.54, 0.48, 0.024), 0.012)
		k.quad(glass, Vector3(a + 0.1, 1.06, 0), Vector3(a + 0.82, 1.06, 0), Vector3(a + 0.82, DOOR_HIGH - 0.17, 0), Vector3(a + 0.1, DOOR_HIGH - 0.17, 0))
		_leading(k, lead, Rect2(a + 0.11, 1.06, 0.70, DOOR_HIGH - 1.23), 0.0)
		k.block(brass, Vector3(s * 0.865 - 0.04, 0.96, -0.032), Vector3(s * 0.865 + 0.04, 1.16, 0.032), 0.004)
		k.tube(brass, PackedVector3Array([Vector3(s * 0.865, 1.06, -0.03), Vector3(s * 0.865, 1.06, -0.075), Vector3(s * 0.76, 1.06, -0.075)]), 0.011, 8, 0.02)
		k.pop()
		k.push(Transform3D(Basis(Vector3.UP, s * 0.1), Vector3(s * 1.7, 0, -0.2)))
		k.prism(brass, PackedVector2Array([Vector2(-0.08, 0), Vector2(0.08, 0), Vector2(0.08, 0.05)]) if s > 0.0 else PackedVector2Array([Vector2(-0.08, 0), Vector2(0.08, 0), Vector2(-0.08, 0.05)]), -0.03, 0.03, 0.003)
		k.pop()
	add_child(k.instance("Leaves"))

## Warm antique glass: the light of the room stands in it, and one still sees through.
static func lit_glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.86, 0.60, 0.28, 0.20)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.62, 0.24)
	m.emission_energy_multiplier = Mats.energy(0.16)
	m.roughness = 0.12
	m.metallic = 0.2
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## Leaded panes, and behind them the square, the ravine and the moor by night.
static func _night() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://level/shaders/office_night.gdshader")
	m.set_shader_parameter("panorama", load("res://assets/hdri/kloppenheim_02_puresky.hdr"))
	m.set_shader_parameter("middle", Vector2(WINDOW_Z, WINDOW_SILL))
	return m

## A deep window with a seat in it. Behind it is the night over the ravine.
func _window() -> void:
	var k := MeshKit.new()
	var wood := oak()
	var stone := LevelMats.trim()
	var deep := -0.55
	k.push(wall_frame("left") * Transform3D(Basis.IDENTITY, Vector3(_window_at(), 0, 0)))
	var line := PackedVector2Array([Vector2(-WINDOW_HALF, WINDOW_SILL), Vector2(-WINDOW_HALF, 2.3)])
	line.append_array(MeshKit.arch(WINDOW_HALF, 2.3, 0.95))
	line.append_array([Vector2(WINDOW_HALF, 2.3), Vector2(WINDOW_HALF, WINDOW_SILL)])
	var rows: Array[PackedVector3Array] = []
	for q in line:
		rows.append(PackedVector3Array([Vector3(q.x, q.y, deep), Vector3(q.x, q.y, 0.0)]))
	k.grid(stone, rows, true)
	k.moulding(wood, line, PackedVector2Array([Vector2(0, 0), Vector2(0, 0.05), Vector2(0.05, 0.075), Vector2(0.14, 0.05), Vector2(0.17, 0)]), 0.0)
	# Seat and cushion.
	k.block(wood, Vector3(-WINDOW_HALF, WINDOW_SILL - 0.06, deep), Vector3(WINDOW_HALF, WINDOW_SILL, 0.10), 0.015)
	k.box(LevelMats.cloth(Color(0.33, 0.07, 0.06)), Vector3(0, WINDOW_SILL + 0.05, deep * 0.5 + 0.05), Vector3(WINDOW_HALF * 2.0 - 0.1, 0.10, 0.52), 0.035)
	var pane := PackedVector2Array(line)
	k.prism(_night(), pane, deep - 0.02, deep, 0.0, null, false)
	k.block(stone, Vector3(-0.05, WINDOW_SILL, deep), Vector3(0.05, 2.62, deep + 0.10), 0.02)
	k.block(stone, Vector3(-WINDOW_HALF, 2.24, deep), Vector3(WINDOW_HALF, 2.34, deep + 0.09), 0.02)
	for s: float in [-1.0, 1.0]:
		var small := PackedVector3Array()
		for q in MeshKit.arch(0.385, 2.3, 0.44, 8, s * 0.435):
			small.append(Vector3(q.x, q.y, deep + 0.05))
		k.tube(stone, small, 0.035, 8, 0.0, false)
	k.pop()
	add_child(k.instance("Window"))

func _collide() -> void:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	add_child(body)
	KeepParts.collide_box(body, Vector3(0, -0.25, -DEPTH * 0.5 + 0.35), Vector3(HALF * 2.0 + 0.6, 0.5, DEPTH + 0.7))
	for s: float in [-1.0, 1.0]:
		KeepParts.collide_box(body, Vector3(s * (HALF + 0.25), 2.4, -DEPTH * 0.5), Vector3(0.5, 4.8, DEPTH + 0.6))
		# The wall beside the arch, and the oak beside the doorway with the leaf that is folded against it.
		KeepParts.collide_box(body, Vector3(s * (HALF + ARCH[0]) * 0.5, 2.4, 0.3), Vector3(HALF - ARCH[0] + 0.1, 4.8, 0.6))
		KeepParts.collide_box(body, Vector3(s * (DOOR_HALF + 1.95) * 0.5, 1.3, 0.1), Vector3(1.95 - DOOR_HALF, 2.6, 0.5))
	KeepParts.collide_box(body, Vector3(0, 2.4, -DEPTH - 0.25), Vector3(HALF * 2.0 + 0.6, 4.8, 0.5))
	KeepParts.collide_box(body, Vector3(0, 3.6, 0.25), Vector3(3.9, 2.3, 0.5))

## Where one can walk, in the world: the room, and the doorway to the hall.
static func floor_faces() -> PackedVector3Array:
	var out := KeepFloor.rect_faces(Rect2(PLACE.x - DEPTH + 0.05, PLACE.z - HALF + 0.05, DEPTH - 0.1, HALF * 2.0 - 0.1), 0.0)
	out.append_array(KeepFloor.rect_faces(Rect2(PLACE.x - 0.3, PLACE.z - DOOR_HALF - 0.02, 1.2, DOOR_HALF * 2.0 + 0.04), 0.0))
	return out
