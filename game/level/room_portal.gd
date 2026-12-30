class_name RoomPortal
extends Node3D
## One of the eight places for a room on a storey: the arch, what closes it, and the signs round it.
## Origin: the threshold of the room, on the floor. The gallery is at +Z, its wall face at z = FACE; the room is at -Z.

signal opened()
signal closed()
## The leaves are somewhere else now: 0 shut … 1 open. The back of the door belongs to the room, which follows.
signal moved(amount: float)

const FACE := 0.6
const HALF := 1.2
const HEIGHT := 3.0
const LINGER := 1.1
const TRAVEL := 0.85      ## seconds from shut to open

enum Mode { FREE, SHUT, LIVE }

var mode := Mode.FREE
var storey := 0
var slot := ""
var session_id := ""
var accent := Palette.ORANGE
var theme := ""
## 0 shut … 1 open. What the level needs to know to draw the room behind it.
var open_amount := 0.0
## Set by the level for a camera without a body.
var hailed := false
## The storey has the stones of the frame in its own wall.
var framed := false
## Keeps the door open, whatever else happens: during the ceremony, and while a room is being cleared.
var held_open := false
var link := NavigationLink3D.new()

var _seal: Node3D
var _leaves: Array[Node3D] = []
var _veil: MeshInstance3D
var _spill: MeshInstance3D
var _style := "lift"
var _blocker := CollisionShape3D.new()
var _sensor := Area3D.new()
var _bodies := 0
var _linger := 0.0
var _signs := Node3D.new()
var _neon: StandardMaterial3D
var _glow := OmniLight3D.new()
var _beacon: Node3D
var _lamps := {}
var _counts := {}

func _init(at_storey := 0, at_slot := "N1") -> void:
	storey = at_storey
	slot = at_slot
	name = "Portal_%d_%s" % [at_storey, at_slot]

## "104": the storey, then the place on it.
func number() -> String:
	return "%d%02d" % [storey, _slot_index(slot) + 1]

static func _slot_index(s: String) -> int:
	return ["N1", "N2", "E1", "E2", "S1", "S2", "W1", "W2"].find(s)

func _ready() -> void:
	if not framed:
		var stones := MeshInstance3D.new()
		stones.name = "Frame"
		stones.mesh = KeepParts.shared("portal_frame", frame)
		add_child(stones)
	_colliders()
	add_child(_signs)
	_glow.position = Vector3(0, 3.35, 1.5)
	_glow.omni_range = 4.2
	_glow.light_energy = 0.0
	_glow.light_specular = 0.6
	_glow.distance_fade_enabled = true
	_glow.distance_fade_begin = 22.0
	_glow.distance_fade_length = 6.0
	add_child(_glow)
	add_child(link)
	link.start_position = Vector3(0, 0.05, 1.7)
	link.end_position = Vector3(0, 0.05, -1.0)
	link.enabled = false
	set_process(false)
	if mode == Mode.FREE:
		_set_seal(true)

# --- what stays -------------------------------------------------------------------------------------------------------

static func frame(k: MeshKit) -> void:
	var trim := LevelMats.trim()
	var ashlar := LevelMats.ashlar()
	var iron := LevelMats.steel()
	# Tympanum: the arch, filled down to a square door.
	var line := MeshKit.arch(1.62, KeepParts.DOOR_SPRING, KeepParts.DOOR_RISE)
	var fill := PackedVector2Array([Vector2(-1.62, 0)])
	fill.append_array(line)
	fill.append_array([Vector2(1.62, 0), Vector2(HALF + 0.12, 0), Vector2(HALF + 0.12, HEIGHT + 0.1), Vector2(-HALF - 0.12, HEIGHT + 0.1), Vector2(-HALF - 0.12, 0)])
	k.prism(ashlar, fill, 0.03, 0.32, 0.0, trim)
	# Three orders of moulding, stepping out to the gallery.
	var full := MeshKit.opening(KeepParts.DOOR_HALF, KeepParts.DOOR_SPRING, KeepParts.DOOR_RISE)
	k.moulding(trim, full, PackedVector2Array([Vector2(0, 0), Vector2(0.1, 0), Vector2(0.1, 0.1), Vector2(0.04, 0.15), Vector2(0.04, 0.22), Vector2(0.12, 0.27), Vector2(0.12, 0.34), Vector2(0, 0.42)]), FACE)
	var inner := MeshKit.opening(KeepParts.DOOR_HALF - 0.13, KeepParts.DOOR_SPRING, KeepParts.DOOR_RISE - 0.15)
	var roll := PackedVector3Array()
	for q in inner:
		roll.append(Vector3(q.x, q.y, 0.44))
	k.tube(trim, roll, 0.075, 8, 0.0, false)
	# Bases where the mouldings meet the floor.
	for s: float in [-1.0, 1.0]:
		k.box(trim, Vector3(s * 1.76, 0.2, FACE + 0.02), Vector3(0.52, 0.4, 0.34), 0.04)
		k.box(iron, Vector3(s * (HALF + 0.07), HEIGHT * 0.5, 0.25), Vector3(0.14, HEIGHT, 0.5), 0.02)
		# Rails that the leaf runs in.
		k.box(LevelMats.iron(), Vector3(s * (HALF + 0.005), HEIGHT * 0.5, 0.14), Vector3(0.05, HEIGHT, 0.24), 0.01)
		k.box(LevelMats.hazard(0.12), Vector3(s * (HALF + 0.07), 0.62, 0.505), Vector3(0.12, 1.2, 0.02), 0.004)
	k.box(iron, Vector3(0, HEIGHT + 0.07, 0.25), Vector3(HALF * 2.0 + 0.28, 0.14, 0.5), 0.02)
	# Rivets on the lintel.
	for i in 9:
		k.box(iron, Vector3(-1.2 + i * 0.3, HEIGHT + 0.07, 0.505), Vector3(0.035, 0.035, 0.02), 0.008)
	# Threshold: grating, and stripes on either side of it.
	k.block(LevelMats.grate(), Vector3(-HALF, 0.0, 0.0), Vector3(HALF, 0.014, 0.5), 0.004)
	k.block(LevelMats.hazard(0.18), Vector3(-1.55, 0.0, 0.62), Vector3(1.55, 0.01, 0.9), 0.0)
	# Conduit from the lamp panel up over the arch.
	k.tube(LevelMats.steel(), PackedVector3Array([Vector3(2.16, 1.9, FACE + 0.05), Vector3(2.16, 3.5, FACE + 0.05), Vector3(1.6, 4.55, FACE + 0.05), Vector3(0.35, 5.45, FACE + 0.05), Vector3(0.35, 6.2, FACE + 0.05)]), 0.022, 6, 0.2)

func _colliders() -> void:
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	for r: Array in [[Vector3(-1.45, 1.6, 0.3), Vector3(0.5, 3.2, 0.62)], [Vector3(1.45, 1.6, 0.3), Vector3(0.5, 3.2, 0.62)], [Vector3(0, 4.0, 0.3), Vector3(3.4, 2.0, 0.6)]]:
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = r[1]
		c.shape = b
		c.position = r[0]
		body.add_child(c)
	var plug := BoxShape3D.new()
	plug.size = Vector3(HALF * 2.0, HEIGHT, 0.5)
	_blocker.shape = plug
	_blocker.position = Vector3(0, HEIGHT * 0.5, 0.25)
	body.add_child(_blocker)
	_sensor.name = "Sensor"
	_sensor.collision_layer = 0
	_sensor.collision_mask = 2 | 4
	var zone := CollisionShape3D.new()
	var z := BoxShape3D.new()
	z.size = Vector3(3.4, 2.6, 5.4)
	zone.shape = z
	zone.position = Vector3(0, 1.3, 0.35)
	_sensor.add_child(zone)
	_sensor.body_entered.connect(func(_b: Node3D) -> void: _bodies += 1; _wake())
	_sensor.body_exited.connect(func(_b: Node3D) -> void: _bodies = maxi(_bodies - 1, 0); _wake())
	add_child(_sensor)

# --- free ---------------------------------------------------------------------------------------------------------------

## Shows or removes what closes an unused arch.
func _set_seal(on: bool) -> void:
	if _seal:
		_seal.queue_free()
		_seal = null
	if not on:
		return
	var h := Palette.hash_of("%d%s" % [storey, slot])
	# Neighbours differ: the kind goes round with the slot.
	var kinds: Array[String] = ["brick", "shutter", "boards", "plate", "gate", "crates"]
	var kind: String = kinds[(_slot_index(slot) * 5 + storey * 3 + 1) % kinds.size()]
	_seal = SealedArch.make(kind, h)
	add_child(_seal)

# --- live ---------------------------------------------------------------------------------------------------------------

## Dresses the arch for a session. The door stays shut until go_live().
func assign(session: Dictionary, room_theme: String) -> void:
	session_id = session["id"]
	theme = room_theme
	_choose_style()
	accent = Looks.accent_of(session)
	_build_leaves()
	_build_signs(session)
	refresh(session)
	if mode == Mode.FREE:
		mode = Mode.SHUT
		_power(0.0)

func _choose_style() -> void:
	_style = RoomDoor.way_of(theme)

func go_live() -> void:
	mode = Mode.LIVE
	_set_seal(false)
	link.enabled = true
	_place_leaves()
	_power(1.0)
	_wake()

## A new name, colour or theme on the same room.
func restyle(session: Dictionary, room_theme := theme) -> void:
	theme = room_theme
	_choose_style()
	accent = Looks.accent_of(session)
	_build_leaves()
	_build_signs(session)
	refresh(session)
	_place_leaves()
	_power(1.0 if mode == Mode.LIVE else 0.0)

func _build_leaves() -> void:
	for l in _leaves:
		l.queue_free()
	_leaves.clear()
	var tint := accent.lerp(Color(0.16, 0.17, 0.18), 0.72)
	for i in (1 if _style == "lift" else 2):
		var kit := MeshKit.new()
		if _style == "lift":
			_blast_leaf(kit, tint)
		elif _style == "split":
			_slide_leaf(kit, tint, -1.0 if i == 0 else 1.0)
		else:
			_oak_leaf(kit, -1.0 if i == 0 else 1.0)
		var leaf := kit.instance("Leaf%d" % i)
		add_child(leaf)
		_leaves.append(leaf)
		if _style != "wood":
			var n := KeepSigns.letters(number(), "sign", 0.62 if _style == "lift" else 0.42, LevelMats.paint(Color(0.86, 0.84, 0.78), 0.4), 0.0)
			n.position = Vector3(0, 1.32, 0.236) if _style == "lift" else Vector3(-0.62 if i == 0 else 0.62, 2.55, 0.226)
			leaf.add_child(n)
	_place_leaves()

## A slab that rises, with a slit window and a striped foot.
func _blast_leaf(k: MeshKit, tint: Color) -> void:
	var paint := LevelMats.painted(tint, true)
	var steel := LevelMats.steel(true)
	k.box(paint, Vector3(0, 1.5, 0.14), Vector3(2.44, 3.0, 0.13), 0.02)
	for x: float in [-0.98, 0.98]:
		k.box(steel, Vector3(x, 1.5, 0.215), Vector3(0.2, 2.9, 0.05), 0.02)
	for y: float in [0.62, 2.0, 2.86]:
		k.box(steel, Vector3(0, y, 0.215), Vector3(1.78, 0.14, 0.05), 0.02)
	k.box(LevelMats.hazard(0.13, true), Vector3(0, 0.3, 0.213), Vector3(1.74, 0.42, 0.03), 0.01)
	k.box(steel, Vector3(0, 2.42, 0.21), Vector3(1.1, 0.3, 0.06), 0.03)
	k.box(Mats.glow(accent, 1.6), Vector3(0, 2.42, 0.235), Vector3(0.94, 0.14, 0.02), 0.0)
	for x: float in [-0.7, 0.7]:
		k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 1.32, 0.2)))
		k.cylinder(steel, Vector3.ZERO, 0.11, 0.07, 14, 0.02)
		k.pop()

## One half of a sliding door: panels, a round light on the seam side, a pull.
func _slide_leaf(k: MeshKit, tint: Color, side: float) -> void:
	var paint := LevelMats.painted(tint, true)
	var steel := LevelMats.steel(true)
	k.box(paint, Vector3(side * 0.61, 1.5, 0.14), Vector3(1.22, 3.0, 0.11), 0.015)
	k.box(steel, Vector3(side * 0.035, 1.5, 0.15), Vector3(0.07, 3.0, 0.15), 0.015)
	k.box(LevelMats.hazard(0.1, true), Vector3(side * 0.11, 1.5, 0.198), Vector3(0.08, 2.9, 0.012), 0.004)
	for y: float in [0.5, 2.2]:
		k.box(steel, Vector3(side * 0.66, y, 0.2), Vector3(0.96, 0.09, 0.03), 0.012)
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(side * 0.66, 1.62, 0.2)))
	k.torus(steel, 0.27, 0.045, 24, 8)
	k.cylinder(Mats.glow(accent, 1.4), Vector3(0, -0.012, 0), 0.25, 0.02, 24)
	k.pop()
	for a: float in [0.0, PI * 0.5]:
		k.push(Transform3D(Basis(Vector3.BACK, a), Vector3(side * 0.66, 1.62, 0.225)))
		k.box(steel, Vector3.ZERO, Vector3(0.54, 0.025, 0.02), 0.005)
		k.pop()
	k.box(steel, Vector3(side * 0.24, 1.1, 0.235), Vector3(0.05, 0.5, 0.05), 0.015)

## Old oak on new rails.
func _oak_leaf(k: MeshKit, side: float) -> void:
	var oak := LevelMats.wood(true)
	var iron := LevelMats.iron(true)
	for i in 5:
		k.box(oak, Vector3(side * (0.122 + i * 0.244), 1.5, 0.14 + (0.008 if i % 2 == 0 else 0.0)), Vector3(0.238, 2.98, 0.1), 0.014)
	for y: float in [0.4, 1.5, 2.6]:
		k.box(iron, Vector3(side * 0.61, y, 0.205), Vector3(1.2, 0.13, 0.03), 0.012)
		for i in 5:
			k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(side * (0.122 + i * 0.244), y, 0.215)))
			k.lathe(iron, PackedVector2Array([Vector2(0.034, 0), Vector2(0.026, 0.02), Vector2(0, 0.032)]), 8)
			k.pop()
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(side * 0.24, 1.08, 0.25)))
	k.torus(iron, 0.1, 0.016, 20, 6)
	k.pop()
	k.box(LevelMats.brass(true), Vector3(side * 0.61, 2.05, 0.2), Vector3(0.34, 0.34, 0.02), 0.01)

## 0: one sees into the room, 1: a picture of any room, in the colours of this one. The level draws no room behind that.
func veil(thick: float, shine := Color.BLACK, lamps := Color.BLACK) -> void:
	if thick <= 0.0:
		if _veil:
			_veil.hide()
		return
	if _veil == null:
		var quad := QuadMesh.new()
		quad.size = Vector2(HALF * 2.0, HEIGHT)
		_veil = MeshInstance3D.new()
		_veil.name = "Veil"
		_veil.mesh = quad
		_veil.position = Vector3(0, HEIGHT * 0.5, -0.12)
		_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = preload("res://level/shaders/veil.gdshader")
		_veil.material_override = m
		add_child(_veil)
	_veil.show()
	var cloth := _veil.material_override as ShaderMaterial
	cloth.set_shader_parameter("thick", thick)
	cloth.set_shader_parameter("shine", shine)
	cloth.set_shader_parameter("lamps", lamps)
	cloth.set_shader_parameter("accent", accent)

## Light of the room on the floor before its open door. It asks one in, and no lamp of the room has to reach that far for it.
func spill(shine: Color) -> void:
	if _spill == null:
		_spill = RoomKit.halo(self, Vector3(0, 0.022, 0.45 + 1.7), Vector2(5.4, 3.4), shine, false)
		_spill.name = "Spill"
		_spill.rotation.x = -PI * 0.5
		var half := _spill.material_override as StandardMaterial3D
		half.uv1_scale = Vector3(1, 0.5, 1)      # the round spot from its middle on
		half.uv1_offset = Vector3(0, 0.5, 0)
		half.render_priority = -9
	_spill.visible = true
	(_spill.material_override as StandardMaterial3D).albedo_color = Moods.added(Color(shine, (0.6 if Moods.plain() else 0.24) * open_amount))

func _place_leaves() -> void:
	RoomDoor.place(_leaves, _style, open_amount)
	if _spill and open_amount <= 0.0:
		_spill.hide()
	moved.emit(open_amount)

# --- signs --------------------------------------------------------------------------------------------------------------

func _build_signs(session: Dictionary) -> void:
	for c in _signs.get_children():
		c.queue_free()
	_lamps.clear()
	_counts.clear()
	_neon = LevelMats.neon(accent.lerp(Color.WHITE, 0.12), 3.2)
	var title := KeepSigns.clean(Looks.name_of(session))
	var line := KeepSigns.clean(Looks.small_line(session), 60)
	var kit := MeshKit.new()
	var iron := LevelMats.iron()
	var steel := LevelMats.steel()
	var brass := LevelMats.brass()
	# Sign box in the arch.
	kit.box(iron, Vector3(0, 3.6, 0.44), Vector3(2.62, 0.68, 0.24), 0.03)
	kit.box(steel, Vector3(0, 3.6, 0.555), Vector3(2.5, 0.56, 0.02), 0.008)
	kit.box(LevelMats.rubber(), Vector3(0, 3.6, 0.567), Vector3(2.4, 0.46, 0.012), 0.0)
	for s: float in [-1.0, 1.0]:
		kit.box(brass, Vector3(s * 1.31, 3.6, 0.5), Vector3(0.05, 0.74, 0.3), 0.012)
	# A thin tube of the session's colour round the arch.
	var arch := MeshKit.arch(1.36, KeepParts.DOOR_SPRING + 0.12, 1.55)
	var tube := PackedVector3Array()
	for q in arch:
		if q.y > 3.98:
			tube.append(Vector3(q.x, q.y, 0.37))
	kit.tube(_neon, tube, 0.018, 6)
	for q: Vector3 in [tube[0], tube[tube.size() - 1]]:
		kit.box(iron, q, Vector3(0.07, 0.07, 0.09), 0.01)
	# Lamp panel.
	kit.box(steel, Vector3(2.16, 1.62, FACE + 0.05), Vector3(0.36, 0.56, 0.1), 0.02)
	kit.box(LevelMats.rubber(), Vector3(2.16, 1.62, FACE + 0.103), Vector3(0.3, 0.5, 0.01), 0.0)
	# Brass plate with the number.
	kit.box(brass, Vector3(-2.16, 1.66, FACE + 0.03), Vector3(0.44, 0.34, 0.03), 0.012)
	# A pub sign for those who walk along the wall.
	kit.tube(iron, PackedVector3Array([Vector3(-1.98, 3.66, FACE), Vector3(-1.98, 3.66, FACE + 0.95)]), 0.022, 6)
	kit.tube(iron, PackedVector3Array([Vector3(-1.98, 3.2, FACE), Vector3(-1.98, 3.42, FACE + 0.3), Vector3(-1.98, 3.64, FACE + 0.62)]), 0.016, 6, 0.3)
	kit.box(iron, Vector3(-1.98, 3.36, FACE + 0.56), Vector3(0.07, 0.44, 0.66), 0.02)
	for z: float in [0.32, 0.8]:
		kit.tube(iron, PackedVector3Array([Vector3(-1.98, 3.56, FACE + z), Vector3(-1.98, 3.66, FACE + z)]), 0.009, 5)
	_signs.add_child(kit.instance("Fittings"))
	var neon := KeepSigns.letters(title, "sign", 0.46 if line == "" else 0.36, _neon, 0.03, 2.2)
	neon.position = Vector3(0, 3.6 if line == "" else 3.67, 0.6)
	_signs.add_child(neon)
	if line != "":
		var small := KeepSigns.letters(line, "text", 0.125, Mats.glow(Palette.BONE, 1.3), 0.004, 2.24)
		small.position = Vector3(0, 3.435, 0.58)
		_signs.add_child(small)
	for s: float in [-1.0, 1.0]:
		var side := KeepSigns.letters(number(), "sign", 0.3, _neon, 0.01, 0.5)
		side.position = Vector3(-1.98 + s * 0.042, 3.42, FACE + 0.56)
		side.rotation.y = PI * 0.5 * s
		_signs.add_child(side)
		var small := KeepSigns.letters(KeepSigns.clean(title, 16), "text", 0.105, _neon, 0.004, 0.58)
		small.position = Vector3(-1.98 + s * 0.042, 3.21, FACE + 0.56)
		small.rotation.y = PI * 0.5 * s
		_signs.add_child(small)
	var plate := KeepSigns.label(number(), "stone", 0.17, Color("#1A1208"))
	plate.position = Vector3(-2.16, 1.73, FACE + 0.05)
	_signs.add_child(plate)
	var kind := KeepSigns.label(theme.replace("_", " ").to_upper(), "stone", 0.05, Color("#1A1208"), true, 0.4)
	kind.position = Vector3(-2.16, 1.58, FACE + 0.05)
	_signs.add_child(kind)
	var i := 0
	for state: String in ["working", "needs_input", "errored"]:
		var y := 1.78 - i * 0.16
		var lamp := MeshInstance3D.new()
		var k2 := MeshKit.new()
		var mat := LevelMats.neon(Palette.state_color(state), 0.0)
		k2.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
		k2.lathe(mat, PackedVector2Array([Vector2(0.04, 0), Vector2(0.04, 0.015), Vector2(0.028, 0.035), Vector2(0, 0.045)]), 14)
		k2.lathe(LevelMats.steel(), PackedVector2Array([Vector2(0.052, 0), Vector2(0.052, 0.012), Vector2(0.038, 0.014)]), 14)
		k2.pop()
		lamp.mesh = k2.bake()
		lamp.position = Vector3(2.08, y, FACE + 0.108)
		_signs.add_child(lamp)
		_lamps[state] = mat
		var count := KeepSigns.label("0", "crt", 0.13, Palette.state_color(state) * 1.6, false)
		count.position = Vector3(2.22, y, FACE + 0.112)
		_signs.add_child(count)
		_counts[state] = count
		i += 1
	StationPack.weld(_signs)

## Lamps: how many people in there work, wait for you, or failed.
func refresh(session: Dictionary) -> void:
	var n := {"working": 0, "needs_input": 0, "errored": 0}
	for w: Dictionary in session.get("windows", []):
		var a: Variant = w.get("agent")
		if a is Dictionary and n.has(a.get("state", "")):
			n[a["state"]] += 1
	for state: String in _lamps:
		var on: bool = n[state] > 0
		(_lamps[state] as StandardMaterial3D).emission_energy_multiplier = Mats.energy(4.0 if on else 0.03)
		var label: Label3D = _counts[state]
		label.text = str(n[state])
		label.modulate.a = 1.0 if on else 0.25

func counts() -> Dictionary:
	var out := {}
	for state: String in _counts:
		out[state] = int((_counts[state] as Label3D).text)
	return out

func _power(level: float) -> void:
	if _neon:
		_neon.emission_energy_multiplier = Mats.energy(3.2 * level + 0.05)
	_glow.light_color = accent
	_glow.light_energy = 1.5 * level

func _flicker_on() -> void:
	var t := create_tween()
	for step: Array in [[0.7, 0.05], [0.0, 0.12], [1.2, 0.04], [0.1, 0.2], [0.8, 0.06], [0.2, 0.09], [1.0, 0.2]]:
		t.tween_callback(_power.bind(step[0]))
		t.tween_interval(step[1])

# --- the door -----------------------------------------------------------------------------------------------------------

func wants_open() -> bool:
	return mode == Mode.LIVE and (held_open or hailed or _bodies > 0)

func hail(on: bool) -> void:
	if hailed != on:
		hailed = on
		_wake()

func _wake() -> void:
	set_process(true)

func _process(delta: float) -> void:
	var before := open_amount
	if wants_open():
		_linger = LINGER
	else:
		_linger -= delta
	var goal := 1.0 if _linger > 0.0 and mode != Mode.FREE else 0.0
	open_amount = move_toward(open_amount, goal, delta / TRAVEL)
	if open_amount != before:
		_place_leaves()
		_blocker.disabled = open_amount > 0.55
		if before == 0.0:
			Sfx.play_at("door_open", self)
			opened.emit()
		elif before == 1.0:
			Sfx.play_at("door_close", self)
	if open_amount == 0.0 and before > 0.0:
		closed.emit()
	if open_amount == goal and _linger <= 0.0:
		set_process(false)

## Shuts at once and stays shut, for work behind the door.
func lock() -> void:
	mode = Mode.SHUT
	held_open = false
	_linger = 0.0
	link.enabled = false
	_wake()

# --- ceremonies ---------------------------------------------------------------------------------------------------------

## Tears down what closed the arch, lights the sign and opens up. Await it.
func open_with_ceremony() -> void:
	_warn(true)
	var klaxon := Sfx.play_at("klaxon", self, -4.0, true)
	var dust := _dust()
	await get_tree().create_timer(0.9).timeout
	if _seal:
		var t := create_tween()
		for i in 6:
			t.tween_property(_seal, "position:x", 0.02 if i % 2 == 0 else -0.02, 0.05)
		t.tween_callback(Sfx.play_at.bind("shutter", self))
		t.tween_property(_seal, "position:y", -3.3, 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(_seal, "scale:y", 0.6, 2.4)
		await t.finished
	dust.emitting = false
	_set_seal(false)
	_flicker_on()
	Sfx.play_at("neon_on", self)
	await get_tree().create_timer(0.8).timeout
	go_live()
	held_open = true
	_wake()
	await get_tree().create_timer(3.0).timeout
	held_open = false
	_wake()
	_warn(false)
	Sfx.stop(klaxon, 0.4)
	get_tree().create_timer(3.0).timeout.connect(dust.queue_free)

## Shuts the door for good and closes the arch again. Await it; the room may go after it.
func seal_with_ceremony() -> void:
	_warn(true)
	lock()
	while open_amount > 0.0:
		await get_tree().process_frame
	Sfx.play_at("shutter", self)
	_power(0.0)
	_set_seal(true)
	_seal.position.y = -3.3
	var t := create_tween()
	t.tween_property(_seal, "position:y", 0.0, 1.8).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await t.finished
	_release()
	_warn(false)

## Back to an unused arch, at once.
func free_now() -> void:
	open_amount = 0.0
	_blocker.disabled = false
	_set_seal(true)
	_release()

func _release() -> void:
	mode = Mode.FREE
	session_id = ""
	link.enabled = false
	for l in _leaves:
		l.queue_free()
	_leaves.clear()
	for c in _signs.get_children():
		c.queue_free()
	_lamps.clear()
	_counts.clear()

func _warn(on: bool) -> void:
	if _beacon:
		_beacon.queue_free()
		_beacon = null
	if on:
		_beacon = WarnBeacon.new()
		_beacon.position = Vector3(0, 4.28, 0.44)
		add_child(_beacon)

func _dust() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 60
	p.lifetime = 3.2
	p.position = Vector3(0, 0.2, 0.7)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(1.4, 0.1, 0.1)
	m.direction = Vector3(0, 0.5, 1)
	m.spread = 40.0
	m.initial_velocity_min = 0.5
	m.initial_velocity_max = 1.6
	m.gravity = Vector3(0, 0.12, 0)
	m.damping_min = 0.5
	m.damping_max = 1.0
	m.scale_min = 0.6
	m.scale_max = 1.9
	m.color_ramp = SoftSprite.fade(Color(0.55, 0.5, 0.45, 0.22))
	p.process_material = m
	p.draw_pass_1 = SoftSprite.quad(0.7)
	add_child(p)
	return p
