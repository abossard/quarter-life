class_name ManagerOffice
extends Node3D
## The room of whoever runs the keep: what stands and hangs in it, all of it live from the Store. It is there from the
## first second on, whether anybody works in it or not. The manager themselves are the business of Keeper.
##
## Its space is that of OfficeShell: the doorway is the origin, -Z leads into the room.

const Shell := preload("res://level/office_shell.gd")
const Bookcase := preload("res://keeper/bookcase.gd")
const Moon := Color("#9DB8E8")
const Warm := Color("#FFC27E")

## Where the manager goes, and what they look at there. In the space of the office.
const SPOTS := {
	"switchboard": [Vector3(0.1, 0, -6.55), Vector3(0.1, 1.5, -8.0)],
	"names": [Vector3(3.35, 0, -2.9), Vector3(4.5, 1.6, -2.9)],
	"window": [Vector3(-3.55, 0, -3.35), Vector3(-6.0, 1.7, -4.0)],
	"monitors": [Vector3(-3.0, 0, -6.55), Vector3(-3.0, 1.7, -8.0)],
	"model": [Vector3(-1.45, 0, -4.35), Vector3(-2.35, 0.95, -3.55)],
	"kettle": [Vector3(-3.0, 0, -1.40), Vector3(-3.05, 1.0, 0.0)],
	"keys": [Vector3(3.35, 0, -6.15), Vector3(4.5, 1.6, -6.15)],
}

var desk: Workstation            ## where the manager sits. The person can sit down there, too
var switchboard := Switchboard.new()
var name_board := NameBoard.new()
var key_cabinet := KeyCabinet.new()
var monitors := MonitorWall.new()
var model := CastleModel.new()
var cat := OfficeCat.new()

var _solids: Array = []          ## [centre, size, turn]
var _lamps := {}                 ## light -> its energy while somebody is in
var _plate: Array[Label3D] = []
var _away := Node3D.new()        ## the card that says so
var _open_sign: StandardMaterial3D
var _stale := true
var _steam: GPUParticles3D
var _kettle: Node3D
var _on := 1.0

func build(plan: FloorPlan = null) -> void:
	name = "Office"
	transform = Shell.place()
	set_process(false)     # until all of it is there
	monitors.plan = plan
	model.plan = plan
	_put(switchboard, Shell.wall_frame("back") * Transform3D(Basis.IDENTITY, Vector3(0.0, 0, 0)))
	await Breath.take()
	_put(monitors, Shell.wall_frame("back") * Transform3D(Basis.IDENTITY, Vector3(-3.0, 1.86, 0.05)))
	await Breath.take()
	_put(name_board, Shell.wall_frame("right") * Transform3D(Basis.IDENTITY, Vector3(1.15, 2.12, 0.02)))
	await Breath.take()
	_put(key_cabinet, Shell.wall_frame("right") * Transform3D(Basis.IDENTITY, Vector3(-2.15, 1.86, 0.02)))
	await Breath.take()
	_put(model, Transform3D(Basis(Vector3.UP, 0.5), Vector3(-2.35, 0, -3.55)))
	await Breath.take()
	_big_desk()
	await Breath.take()
	_workstation()
	await Breath.take()
	_furniture()
	await Breath.take()
	_kettle_corner()
	await Breath.take()
	_door_signs()
	await Breath.take()
	_lights()
	await Breath.take()
	_collide()
	refresh()
	for s: Signal in [Bus.world_changed, Bus.agent_changed, Bus.session_added, Bus.session_removed, Bus.session_changed, Bus.window_added, Bus.window_removed, Bus.window_changed, Bus.look_changed]:
		s.connect(_note_change.unbind(_arguments(s)))
	Bus.manager_changed.connect(func(_m: Dictionary) -> void: _write_plate())
	Bus.room_entered.connect(key_cabinet.swing)
	set_process(true)

static func _arguments(s: Signal) -> int:
	for d: Dictionary in Bus.get_signal_list():
		if d["name"] == s.get_name():
			return (d["args"] as Array).size()
	return 0

func _put(n: Node3D, at: Transform3D) -> void:
	add_child(n)
	n.call("build")
	n.transform = at

func _note_change() -> void:
	_stale = true

func refresh() -> void:
	_stale = false
	switchboard.refresh()
	name_board.refresh()
	key_cabinet.refresh()
	model.refresh()
	_write_plate()

func _process(delta: float) -> void:
	if _stale and is_visible_in_tree():
		refresh()
	var goal := 1.0 if is_manned() else 0.42
	if not is_equal_approx(_on, goal):
		_on = move_toward(_on, goal, delta * 0.8)
		for l: Light3D in _lamps:
			l.light_energy = _lamps[l] * _on

static func is_manned() -> bool:
	return Store.manager.get("mode", "off") != "off"

## A spot of SPOTS in the world, facing what is to be looked at there.
func spot(id: String) -> Transform3D:
	var at: Vector3 = SPOTS[id][0]
	var to: Vector3 = SPOTS[id][1]
	var local := Transform3D(Basis.looking_at(Vector3(to.x - at.x, 0, to.z - at.z)), at)
	return (global_transform if is_inside_tree() else transform) * local

func sight(id: String) -> Vector3:
	return (global_transform if is_inside_tree() else transform) * (SPOTS[id][1] as Vector3)

## True for a point in the room. margin makes it larger, so that the hall in front of the door counts, too.
static func holds(at: Vector3, margin := 0.0) -> bool:
	var p := Shell.place().affine_inverse() * at
	return absf(p.x) < Shell.HALF + margin and p.z < 0.3 + margin and p.z > -Shell.DEPTH - margin and p.y > -0.5 and p.y < 5.0

# --- things ---------------------------------------------------------------------------------------------------------------

func _prop(id: String, at: Vector3, turn := 0.0, size := 1.0, solid := true) -> Node3D:
	var p := Props.make(id)
	p.position = at
	p.rotation.y = turn
	p.scale = Vector3.ONE * size
	add_child(p)
	if solid:
		var box := Props.bounds(id)
		_solids.append([p.transform * box.get_center(), box.size * size, turn])
	return p

const DESK := Vector3(0.35, 0, -3.62)
const DESK_TOP := 0.80

## A partners' desk: two pedestals, a top with leather, a rail of brass.
func _big_desk() -> void:
	var k := MeshKit.new()
	var wood := Shell.oak()
	var brass := StationKit.surface("brass")
	k.push(Transform3D(Basis.IDENTITY, DESK))
	for s: float in [-1.0, 1.0]:
		var c := s * 0.96
		k.block(wood, Vector3(c - 0.32, 0, -0.44), Vector3(c + 0.32, 0.09, 0.44), 0.012)
		k.block(wood, Vector3(c - 0.29, 0.09, -0.41), Vector3(c + 0.29, DESK_TOP - 0.06, 0.41), 0.0)
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			k.cylinder(wood, Vector3(c + q.x * 0.285, 0.09, q.y * 0.405), 0.032, DESK_TOP - 0.15, 12)
		for f: float in [-1.0, 1.0]:
			for d in 3:
				var y := 0.21 + d * 0.205
				k.box(wood, Vector3(c, y, f * 0.415), Vector3(0.46, 0.17, 0.026), 0.012)
				if f < 0.0:
					k.sphere(brass, Vector3(c, y, f * 0.437), 0.015, 10)
				else:
					k.box(wood, Vector3(c, y, f * 0.43), Vector3(0.34, 0.075, 0.014), 0.006)
	# The middle towards the visitor: a panel with the mark.
	k.block(wood, Vector3(-0.66, 0.16, 0.30), Vector3(0.66, DESK_TOP - 0.06, 0.34), 0.0)
	k.box(wood, Vector3(0, 0.45, 0.345), Vector3(1.10, 0.42, 0.024), 0.012)
	k.block(wood, Vector3(-1.32, DESK_TOP - 0.065, -0.48), Vector3(1.32, DESK_TOP - 0.03, 0.48), 0.008)
	k.block(wood, Vector3(-1.36, DESK_TOP - 0.03, -0.52), Vector3(1.36, DESK_TOP, 0.52), 0.014)
	k.block(LevelMats.stone("dirty_carpet", 0.7, Color(0.045, 0.115, 0.075), {"recolor": 1.0, "rough": 0.62, "macro_amount": 0.3}), Vector3(-1.22, DESK_TOP - 0.004, -0.40), Vector3(1.22, DESK_TOP + 0.002, 0.40), 0.0)
	for e: float in [-1.0, 1.0]:
		k.block(brass, Vector3(-1.23, DESK_TOP, e * 0.405 - 0.004), Vector3(1.23, DESK_TOP + 0.003, e * 0.405 + 0.004), 0.0)
		k.block(brass, Vector3(e * 1.226 - 0.004, DESK_TOP, -0.405), Vector3(e * 1.226 + 0.004, DESK_TOP + 0.003, 0.405), 0.0)
	_ledger(k)
	k.pop()
	add_child(k.instance("Desk"))
	_solids.append([DESK + Vector3(0, 0.4, 0), Vector3(2.72, 0.8, 1.04), 0.0])
	var mark := KeepSigns.mark(0.115, LevelMats.gilt(), 0.008)
	mark.position = DESK + Vector3(0, 0.45, 0.362)
	add_child(mark)
	add_child(cat)
	cat.build()
	cat.position = DESK + Vector3(-0.72, DESK_TOP + 0.052, 0.02)
	cat.rotation.y = 0.35
	cat.scale = Vector3.ONE * 1.18
	var lamp := StationKit.make("bankers_lamp")
	lamp.position = DESK + Vector3(0.18, DESK_TOP, 0.24)
	lamp.rotation.y = PI
	add_child(lamp)
	for p: Array in [["office_notepads", Vector3(0.26, DESK_TOP + 0.002, -0.14), 0.22, 0.8], ["stationery_supplies", Vector3(0.60, DESK_TOP + 0.076, 0.16), 0.6, 1.0], ["vintage_radio_transceiver", Vector3(1.02, DESK_TOP + 0.002, 0.10), PI - 0.35, 0.9]]:
		var n := StationKit.prop(p[0])
		n.position = DESK + p[1]
		n.rotation.y = p[2]
		n.scale = Vector3.ONE * float(p[3])
		add_child(n)
	# The plate that says who sits here, towards the visitor.
	var bar := MeshKit.new()
	bar.push(Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3.ZERO))
	bar.box(wood, Vector3(0, 0.028, 0), Vector3(0.50, 0.066, 0.022), 0.006)
	bar.box(brass, Vector3(0, 0.030, 0.011), Vector3(0.47, 0.050, 0.004), 0.001)
	bar.pop()
	var holder := bar.instance("Nameplate")
	holder.position = DESK + Vector3(0.70, DESK_TOP + 0.004, 0.40)
	add_child(holder)
	for l: Array in [[0.026, 0.0385, Color("#1B0F05")], [0.0145, 0.0165, Color("#3A2410")]]:
		var words := KeepSigns.label("", "sign", l[0], l[2])
		words.transform = Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, l[1], 0.0138))
		holder.add_child(words)
		_plate.append(words)

## Open at today, as large as a paving stone. The cat has the left page.
func _ledger(k: MeshKit) -> void:
	var paper := Mats.plain(Color("#D8CDAE"), 0.92)
	var leather := LevelMats.cloth(Color(0.16, 0.055, 0.035))
	k.push(Transform3D(Basis(Vector3.UP, 0.05), Vector3(-0.60, DESK_TOP + 0.002, 0.0)))
	k.block(leather, Vector3(-0.42, 0.0, -0.28), Vector3(0.42, 0.012, 0.28), 0.004)
	for s: float in [-1.0, 1.0]:
		var rows: Array[PackedVector3Array] = []
		for i in 11:
			var t := i / 10.0
			var y := 0.014 + 0.036 * pow(sin(PI * minf(0.08 + t * 0.62, 1.0)), 0.8)
			var x := s * t * 0.395
			rows.append(PackedVector3Array([Vector3(x, y, -0.262), Vector3(x, y, 0.262)]))
		k.grid(paper, rows, s > 0.0)
		k.block(paper, Vector3(minf(0, s * 0.395), 0.012, -0.262), Vector3(maxf(0, s * 0.395), 0.026, 0.262), 0.0)
		var ink := Mats.plain(Color("#33302E"), 0.9)
		for line in 15:
			if s > 0.0:
				var long := 0.18 + 0.12 * fposmod(line * 0.618, 1.0)
				var z := -0.21 + line * 0.028
				for part in 4:
					var x0 := 0.06 + part * long / 4.0
					var y0 := 0.0155 + 0.036 * pow(sin(PI * minf(0.08 + (x0 + 0.02) / 0.395 * 0.62, 1.0)), 0.8)
					k.box(ink, Vector3(x0 + long * 0.11, y0, z), Vector3(long * 0.20, 0.0006, 0.004), 0.0)
	k.box(LevelMats.cloth(Color(0.55, 0.08, 0.05)), Vector3(0.01, 0.050, 0.20), Vector3(0.018, 0.001, 0.24), 0.0)
	k.pop()

func _workstation() -> void:
	desk = Workstation.new()
	desk.name = "ManagerStation"
	desk.style_hint = "castle"
	desk.transform = Transform3D(Basis(Vector3.UP, 1.86), Vector3(1.62, 0, -5.12))
	add_child(desk)
	desk.setup(desk_window(), Palette.ORANGE)
	desk.receive(-1, true)

## The manager's pane as a window like any other, for the station and the person that sits at it.
static func desk_window() -> Dictionary:
	var m := Store.manager
	return {"id": "manager", "session": "", "index": 0, "title": "the office", "kind": "agent", "command": "", "cwd": "", "agent": person(m)}

static func person(m: Dictionary) -> Dictionary:
	return {"name": str(m.get("name", "Manager")), "display_name": str(m.get("name", "Manager")), "title": str(m.get("title", "Runs the keep")), "pronouns": str(m.get("pronouns", "")), "avatar": str(m.get("avatar", "")), "voice": int(m.get("voice", -1)),
		"harness": str(m.get("harness", "")), "state": str(m.get("state", "idle")), "state_since": Store.now_ms(), "context_percent": -1, "queued": 0, "unread": 0, "subagents": []}

func _furniture() -> void:
	# Beside the switchboard: books, the clock, a plant. Before the desk: a chair for whoever has come to talk.
	var books := Bookcase.build()
	books.position = Vector3(3.05, 0, -Shell.DEPTH + 0.03)
	add_child(books)
	_solids.append([books.position + Vector3(0, 1.2, Bookcase.DEEP * 0.5), Vector3(Bookcase.WIDE, 2.4, Bookcase.DEEP + 0.06), 0.0])
	_prop("vintage_grandfather_clock_01", Vector3(4.18, 0, -0.42), -PI * 0.5 - 0.35)
	_prop("greenchair_01", Vector3(1.55, 0, -1.95), PI + 0.45)
	_prop("potted_plant_01", Vector3(-4.02, 0, -5.75), 0.6, 1.0)
	_prop("potted_plant_04", Vector3(-4.72, 0.63, -4.36), 0.4, 1.0, false)
	_prop("vintage_binocular", Vector3(-4.60, 0.655, -3.12), 1.2, 1.0, false)
	_prop("fancy_picture_frame_01", Vector3(-3.2, 2.35, -0.03), PI, 1.0, false)
	_prop("gothiccommode_01", Vector3(3.05, 0, -0.34), PI, 0.95)
	_prop("marble_bust_01", Vector3(3.05, 0.0, -0.34), PI + 0.3, 0.8, false).position.y = Props.bounds("gothiccommode_01").end.y * 0.95
	_light_up(_prop("chandelier_01", Vector3(0.1, 3.35, -4.0), 0.4, 1.25, false))
	_prop("fancy_picture_frame_02", Vector3(3.05, 2.15, -0.03), PI, 0.9, false)
	_prop("fancy_picture_frame_02", Vector3(-4.47, 2.0, -6.95), PI * 0.5, 0.75, false)
	add_child(CoreShaft.chain(Vector3(0.1, 3.30, -4.0), Vector3(0.1, Shell.HIGH, -4.0), 0.0))

## The model comes with its bulbs dark.
static func _light_up(chandelier: Node3D) -> void:
	for mi: MeshInstance3D in chandelier.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null:
				continue
			if "lamps" in m.resource_name:
				mi.set_surface_override_material(i, LevelMats.neon(Color("#FFC98A"), 2.4))
			else:
				# Light comes through the cloth of the shades.
				var lit := m.duplicate() as BaseMaterial3D
				lit.emission_enabled = true
				lit.emission = Color("#FFD9A8")
				lit.emission_texture = m.albedo_texture
				lit.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				lit.emission_energy_multiplier = 1.4
				mi.set_surface_override_material(i, lit)

## Where everybody ends up sooner or later.
func _kettle_corner() -> void:
	var at := Vector3(-3.05, 0, -0.42)
	_prop("classicconsole_01", at, PI)
	var top := Props.bounds("classicconsole_01").end.y
	_kettle = _prop("vintage_electric_kettle", at + Vector3(0.18, top, 0.0), 2.4, 1.0, false)
	for i in 4:
		var mug := StationKit.make("mug")
		mug.position = at + Vector3(-0.32 + i * 0.105, top, 0.05 * (i % 2) - 0.02)
		mug.rotation.y = i * 1.3
		add_child(mug)
	_steam = GPUParticles3D.new()
	_steam.amount = 14
	_steam.lifetime = 2.2
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0.2, 1, 0)
	p.spread = 9.0
	p.initial_velocity_min = 0.10
	p.initial_velocity_max = 0.20
	p.gravity = Vector3(0, 0.04, 0)
	p.scale_min = 0.5
	p.scale_max = 1.2
	var fade := GradientTexture1D.new()
	fade.gradient = Gradient.new()
	fade.gradient.set_color(0, Color(1, 1, 1, 0.0))
	fade.gradient.set_color(1, Color(1, 1, 1, 0.0))
	fade.gradient.add_point(0.25, Color(1, 1, 1, 0.16))
	p.color_ramp = fade
	_steam.process_material = p
	var puff := QuadMesh.new()
	puff.size = Vector2(0.10, 0.10)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	puff.material = m
	_steam.draw_pass_1 = puff
	_steam.position = at + Vector3(0.18, top + 0.23, 0.0)
	_steam.visibility_aabb = AABB(Vector3(-0.4, -0.1, -0.4), Vector3(0.8, 1.2, 0.8))
	add_child(_steam)

static func _soft_dot() -> GradientTexture2D:
	var t := GradientTexture2D.new()
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	t.gradient = Gradient.new()
	t.gradient.set_color(0, Color(1, 1, 1, 1))
	t.gradient.set_color(1, Color(1, 1, 1, 0))
	return t

func boil(on: bool) -> void:
	_steam.emitting = on

## Towards the hall: a lamp that says "open", and for when nobody is in, the card.
func _door_signs() -> void:
	_open_sign = LevelMats.neon(Color("#FF7A20"), 3.2)
	var words := KeepSigns.letters("COME IN", "sign", 0.15, _open_sign, 0.012)
	words.position = Vector3(1.42, 1.98, 0.30)
	add_child(words)
	add_child(_away)
	_away.position = Vector3(-1.42, 1.62, 0.29)
	var k := MeshKit.new()
	k.box(Mats.plain(Color("#E6DDC4"), 0.9), Vector3.ZERO, Vector3(0.68, 0.52, 0.006), 0.0)
	k.tube(StationKit.surface("cable_grey"), PackedVector3Array([Vector3(-0.27, 0.25, 0), Vector3(0, 0.42, 0.0), Vector3(0.27, 0.25, 0)]), 0.003, 5, 0.0)
	_away.add_child(k.instance("Card"))
	# Two short lines, because this has to be read from across the hall.
	var card := KeepSigns.label("BACK IN\n5 MINUTES", "sign", 0.17, Color("#2A2620"), true, 0.60)
	card.position = Vector3(0, 0.055, 0.005)
	_away.add_child(card)
	var since := KeepSigns.label("SINCE 05:00", "crt", 0.07, Color("#7A4A2A"), true, 0.4)
	since.position = Vector3(0, -0.195, 0.005)
	_away.add_child(since)

func _write_plate() -> void:
	var manned := is_manned()
	_plate[0].text = KeepSigns.clean(str(Store.manager.get("name", "")), 34).to_upper() if manned else "NOBODY IS IN"
	_plate[1].text = "RUNS THE KEEP" if manned else "THE CAT IS IN CHARGE"
	_plate[0].pixel_size = minf(0.026 / 64.0, 0.44 / maxf(_plate[0].font.get_string_size(_plate[0].text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x, 1.0))
	_away.visible = not manned
	_open_sign.emission_energy_multiplier = Mats.energy(3.2 if manned else 0.0)
	if desk:
		desk.apply(desk_window())
	if _steam:
		boil(manned)

func _lights() -> void:
	_omni(Vector3(0.1, 2.55, -4.0), Warm, 11.0, 10.5, true)
	_omni(Vector3(0.0, 3.1, -4.2), Color("#FFC890"), 2.6, 9.0, false).light_specular = 0.0    # what the walls give back
	_omni(DESK + Vector3(0.18, 1.12, 0.12), Color("#FFCB86"), 1.6, 2.8, false)
	_omni(Vector3(0.0, 2.55, -6.9), Color("#FFD6A0"), 3.6, 3.8, false)
	_omni(Vector3(-3.0, 1.9, -6.6), Color("#8FC8C8"), 1.4, 3.0, false)
	for s: Array in SCONCES:
		_sconce(s[0], s[1])
	var over := SpotLight3D.new()
	over.light_color = Color("#FFDCAC")
	over.light_energy = 6.0
	over.spot_range = 4.2
	over.spot_angle = 62.0
	over.spot_attenuation = 0.8
	over.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.RIGHT, -0.62), Vector3(3.15, 3.55, -2.85))
	_light(over)
	var moon := SpotLight3D.new()
	moon.light_color = Moon
	moon.light_energy = 5.0
	moon.light_specular = 0.25
	moon.spot_range = 7.0
	moon.spot_angle = 30.0
	Shades.wish(moon)
	moon.transform = Transform3D(Basis.IDENTITY, Vector3(-5.2, 3.1, -3.5)).looking_at(Vector3(-1.6, 0.3, -3.9))
	add_child(moon)

## On the walls, where the chandelier does not reach: [place, which way it looks].
const SCONCES := [[Vector3(-4.5, 2.25, -1.75), PI * 0.5], [Vector3(-4.5, 2.25, -5.75), PI * 0.5], [Vector3(4.5, 2.25, -4.92), -PI * 0.5], [Vector3(4.5, 2.25, -7.35), -PI * 0.5]]

## A brass arm with a candle bulb in a glass cup.
func _sconce(at: Vector3, turn: float) -> void:
	var brass := StationKit.surface("brass")
	var k := MeshKit.new()
	k.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	k.lathe(brass, PackedVector2Array([Vector2(0.075, 0.0), Vector2(0.075, 0.012), Vector2(0.052, 0.024), Vector2(0.020, 0.034), Vector2(0.0, 0.036)]), 24)
	k.pop()
	k.tube(brass, PackedVector3Array([Vector3(0, 0, 0.02), Vector3(0, -0.05, 0.08), Vector3(0, -0.045, 0.15), Vector3(0, 0.03, 0.17)]), 0.009, 8, 0.03)
	k.lathe_at(brass, Vector3(0, 0.03, 0.17), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.040, 0.004), Vector2(0.046, 0.014), Vector2(0.014, 0.018), Vector2(0.014, 0.040)]), 20)
	k.lathe_at(LevelMats.neon(Color("#FFC98A"), 2.6), Vector3(0, 0.05, 0.17), PackedVector2Array([Vector2(0.040, 0.0), Vector2(0.062, 0.050), Vector2(0.066, 0.100), Vector2(0.052, 0.150), Vector2(0.0, 0.152)]), 24)
	var arm := k.instance("Sconce")
	arm.transform = Transform3D(Basis(Vector3.UP, turn), at)
	add_child(arm)
	_omni(arm.transform * Vector3(0, 0.16, 0.34), Warm, 3.0, 5.0, false)

func _omni(at: Vector3, color: Color, energy: float, reach: float, shadow: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.2
	if shadow:
		Shades.wish(l, 1)
	_light(l)
	return l

func _light(l: Light3D) -> void:
	l.distance_fade_enabled = true
	l.distance_fade_begin = 16.0
	l.distance_fade_length = 4.0
	_lamps[l] = l.light_energy
	add_child(l)

func _collide() -> void:
	_solids.append([Vector3(0, 1.2, -Shell.DEPTH + 0.24), Vector3(3.1, 2.4, 0.50), 0.0])
	_solids.append([Vector3(-3.0, 1.3, -Shell.DEPTH + 0.22), Vector3(1.9, 2.6, 0.44), 0.0])
	_solids.append([Vector3(-2.35, 0.55, -3.55), Vector3(0.98, 1.1, 0.98), 0.0])
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	add_child(body)
	for s: Array in _solids:
		KeepParts.collide_box(body, s[0], s[1], Basis(Vector3.UP, s[2]))
	Contact.spread(self, _solids)

## What stands in the way, in the world, for the navigation of the ground floor: [centre, size, basis].
func obstacles() -> Array:
	var out := []
	for s: Array in _solids:
		if (s[0] as Vector3).y - (s[1] as Vector3).y * 0.5 < 1.0:
			out.append([transform * (s[0] as Vector3), Vector2(s[1].x, s[1].z), transform.basis * Basis(Vector3.UP, s[2])])
	# The workstation: the desk, and the chair with room to roll.
	for q: Array in [[Vector3(0, 0, -0.42), Vector2(1.9, 0.86)], [Vector3(0.05, 0, 0.42), Vector2(0.62, 0.62)]]:
		var t := transform * desk.transform
		out.append([t * (q[0] as Vector3), q[1], t.basis])
	return out
