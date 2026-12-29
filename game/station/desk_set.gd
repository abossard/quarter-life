class_name DeskSet
extends RefCounted
## Furnishes a workstation: which desk, chair, tube, telephone and lamp, and what lies about.
## Everything follows from the window's hash, so a station looks the same after every rebuild.

const TOP := 0.78                    ## height of every desk
const DEPTH := 0.90
const CASTLE: Array[String] = ["oak", "barrels", "crates", "oak"]
const LAB: Array[String] = ["steel", "bench", "drums", "office"]
const SHELLS: Array[String] = ["#C9BFA2", "#A9AAA0", "#6F7A5E", "#C6B48C", "#7E9096", "#D3CEBF"]
const PHOSPHOR: Array[String] = ["#D4DCE2", "#D4DCE2", "#8CF0A8", "#FFC061", "#D4DCE2", "#B8E4FF"]
const CLOTH: Array[String] = ["#27333F", "#5A2A1E", "#2F3D2C", "#3A3440", "#6A4A1E"]
static var _papers := {}
static var _cup: ArrayMesh

const HARNESS := {"claude-code": "#D97757", "codex": "#E9EDF0", "gemini-cli": "#4796E4", "opencode": "#F2C14E", "crush": "#E05CB0", "cursor": "#B9C0C8", "aider": "#5FCF80", "goose": "#D8D8D8", "amp": "#F0603A"}

var rng := RandomNumberGenerator.new()
var seed := 0
var style := "steel"
var items: Array[Node3D] = []        ## small things, in the order in which they appear when a station unfolds
var bulbs: Array[Light3D] = []
var spots := {}                      ## name of a place on the desk -> what lies there. See DeskThings.PLACES
var _strength: Array[float] = []     ## of each bulb at full light
var _glass: Array[MeshInstance3D] = []
var _flames: Array[MeshInstance3D] = []

func _init(window_seed: int, hint := "") -> void:
	seed = window_seed
	rng.seed = window_seed
	var pool := CASTLE + LAB
	if hint == "castle": pool = CASTLE
	elif hint == "lab": pool = LAB
	style = pool[seed / 7 % pool.size()]

func shell_material() -> Material:
	var c := Color(SHELLS[seed / 11 % SHELLS.size()])
	return StationKit.aged("shell", c, c.lightened(0.35))

func screen_style() -> int:
	match style:
		"oak", "barrels", "crates": return [2, 1, 2][seed / 5 % 3]
		"bench", "drums": return [1, 0][seed / 5 % 2]
	return [0, 1, 0][seed / 5 % 3]

func phosphor() -> Color:
	return Color(PHOSPHOR[seed / 13 % PHOSPHOR.size()])

func desk() -> Node3D:
	var root := Node3D.new()
	match style:
		"oak": root.add_child(StationKit.make("desk_oak"))
		"bench", "steel":
			var paint := [["#6B7276", "#3E4A46"], ["#5C6B58", "#5A3A26"], ["#8A8672", "#2E3438"], ["#4E6070", "#4A4A44"]][seed / 3 % 4] as Array
			root.add_child(StationKit.make("desk_" + style, {"bench_frame": StationKit.aged("bench_frame", Color(paint[0]), Color(paint[0]).lightened(0.4)),
				"bench_top": StationKit.aged("bench_top", Color(paint[1]), Color(paint[1]).lightened(0.3))}))
		"office": _put(root, "metal_office_desk", Vector3(0, 0, -0.478), 0.0, Vector3(1, 0.99, 0.95))
		"barrels":
			root.add_child(StationKit.make("desk_planks"))
			for s: float in [-1.0, 1.0]:
				_put(root, "wine_barrel_01", Vector3(0.62 * s, 0, -0.45), rng.randf() * TAU, Vector3(0.88, 0.808, 0.88))
		"drums":
			root.add_child(StationKit.make("desk_planks"))
			_put(root, "barrel_01", Vector3(-0.66, 0.005, -0.45), rng.randf_range(-0.6, 0.6) + PI, Vector3(1.0, 0.803, 1.0))
			_put(root, "barrel_03", Vector3(0.66, 0, -0.45), rng.randf() * TAU, Vector3(0.92, 0.757, 0.92))
		"crates":
			root.add_child(StationKit.make("desk_planks"))
			for s: float in [-1.0, 1.0]:
				for k in 2:
					_put(root, "wooden_crate_02", Vector3((0.66 + 0.015 * k) * s, 0.352 * k + 0.008, -0.46), rng.randf_range(-0.05, 0.05), Vector3(0.80, 0.775, 0.72))
	return root

func chair() -> Node3D:
	var root := Node3D.new()
	var pick := seed / 17 % 3
	var castle := style in CASTLE
	if castle and pick < 2:
		root.add_child(StationKit.make("chair_oak"))
	elif castle:
		_put(root, "greenchair_01", Vector3(0, 0, 0.02), PI)
	elif pick == 0 and style != "steel":
		_put(root, "schoolchair_01", Vector3(0, 0, 0.09), PI, Vector3.ONE * 0.92)
	else:
		var c := Color(CLOTH[seed / 19 % CLOTH.size()])
		root.add_child(StationKit.make("chair_office", {"cloth": StationKit.aged("cloth", c, c.lightened(0.18))}))
	return root

## A lamp on the desk with its light. set_light says how bright it is.
func lamp(at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = at
	var side := -1.0 if at.x > 0.0 else 1.0
	# No candles among them: a candle on a desk says how much of its memory an agent has used.
	var kinds: Array = ["lantern", "bankers", "lantern", "pipe"] if style in CASTLE else ["pipe", "arm", "bankers", "arm"]
	match kinds[seed / 23 % kinds.size()]:
		"arm":
			# Its clamp grips the end of the desk, clear of the wall behind; the shade leans over the papers.
			var a := _put(root, "desk_lamp_arm_01", Vector3(-0.982 * side - at.x, 0, -0.50 - at.z), -(PI / 2 + 0.45) * side)
			_bulb(a, Vector3(-0.014, 0.66, -0.19), 0.026)
			_spot(root, a.transform * Vector3(-0.02, 0.638, -0.2), a.basis * Basis.looking_at(Vector3(-0.24, -0.88, -0.41)), Color("#FFC98A"), 2.6)
		"pipe":
			var p := Props.make("industrial_pipe_lamp")        # its bulb has to stay a part
			p.transform = Transform3D(Basis(Vector3.UP, 0.6 * side).scaled(Vector3.ONE * 1.15), Vector3.ZERO)
			root.add_child(p)
			_glass.append(p.find_child("industrial_pipe_lamp_bulb", true, false))
			_spot(root, p.transform * Vector3(0, 0.29, 0.07), _down(p.rotation.y, 50), Color("#FFB566"), 2.6)
		"bankers":
			var b := StationKit.make("bankers_lamp")
			b.rotation.y = 0.35 * side
			root.add_child(b)
			_glass.append(b.get_node("Bulb"))
			_spot(root, b.transform * Vector3(0, 0.30, 0.06), _down(b.rotation.y, 84), Color("#FFCB90"), 2.2, 66.0)
		"lantern":
			# The model's panes are painted black: the flame would not be seen.
			var l := StationKit.prop("wooden_lantern_01", false, "wooden_lantern_01_glass")
			l.position.y = 0.012
			l.rotation.y = 0.3 * side + rng.randf_range(-0.2, 0.2)
			root.add_child(l)
			_put(root, "wooden_candlestick", Vector3(0, 0.03, 0), 0.0, Vector3(0.7, 0.75, 0.7))
			_flame(root, Vector3(0, 0.225, 0), 1.0)
			_omni(root, Vector3(0, 0.27, 0.04), 1.5)
	for g in _glass:
		g.set_meta("moves", true)
	return root

## 0 dark, 1 as bright as the lamp gets; about 0.15 is a night light.
func set_light(level: float) -> void:
	for i in bulbs.size():
		bulbs[i].visible = level > 0.0
		bulbs[i].light_energy = _strength[i] * level
	for g in _glass:
		g.material_override = Mats.glow(Color("#FFC98A"), 9.0 if level > 0.5 else 1.6) if level > 0.0 else Mats.plain(Color("#C8C4B4"), 0.3)
	for f in _flames:
		f.visible = level > 0.0
		f.scale = Vector3.ONE * lerpf(0.55, 1.0, level)

## Personal things. free says which places there are: "left" (front left), "back_left", "back_right", "top".
func clutter(parent: Node3D, free: Array[String], crt: Vector3, busy: bool) -> void:
	var y := TOP + 0.001
	if "left" in free:
		match seed / 29 % 3:
			0: _drop(parent, listing(), Vector3(-0.66, y, -0.26), 0.16, "left")
			1:
				_drop(parent, memo(0), Vector3(-0.575, y, -0.23), 0.12, "left")
				_drop(parent, _prop("clipboard"), Vector3(-0.835, y, -0.25), 0.10, "left")
			2:
				_drop(parent, _prop("book_encyclopedia_set_01", 0.8), Vector3(-0.92, y, -0.405), 0.03, "left")
				_drop(parent, memo(1), Vector3(-0.63, y, -0.165), -0.06, "left")
	if busy:
		var mug := StationKit.make("mug", {"mug": StationKit.aged("mug", Color(["#E3DDD0", "#C4602A", "#2E4A5E", "#E3DDD0", "#6E8A4A"][seed / 31 % 5]))})
		_drop(parent, mug, Vector3(-0.455, y, -0.085), rng.randf_range(-1.0, 1.0), "mug")
		_decal_mark(mug)
	if busy or seed % 3 == 0:
		_drop(parent, memo(2), Vector3(0.40, y + 0.0005, -0.14), rng.randf_range(-0.3, 0.3), "memo", 0.62)
	if "back_right" in free:
		var keepsakes: Array = [["rubber_duck_toy", 0.55, 0.5], ["concrete_cat_statue", 0.95, -0.6], ["marble_bust_01", 0.6, -0.4], ["vintage_microscope", 1.0, 0.3], ["potted_plant_04", 1.0, 0.0],
			["alarm_clock_01", 1.0, -0.5], ["garden_gnome", 0.5, -0.3], ["vintage_electric_kettle", 0.8, 2.6], ["retro_multimeter", 0.9, -0.3], ["bull_head", 0.65, -0.4], ["vintage_spacecraft_instrument", 0.72, -0.2], ["modified_thermos", 1.0, 0.8]]
		var k: Array = keepsakes[seed / 37 % keepsakes.size()]
		_drop(parent, _prop(k[0], k[1]), Vector3(0.53, y, -0.68), k[2], "back_right")
		if seed / 41 % 2 == 0:
			_drop(parent, StationKit.make("binders"), Vector3(0.80, y, -0.71), 0.0, "binders")
	if "back_left" in free and busy:
		var small: Array = [["modified_thermos", 1.0, 0.4], ["vintage_binocular", 1.0, 0.7], ["circuit_board", 0.5, 0.3], ["chess_set", 0.42, 0.2]]
		var s: Array = small[seed / 43 % small.size()]
		_drop(parent, _prop(s[0], s[1]), Vector3(-0.495, y, -0.62), s[2], "back_left")
	if busy:
		_drop(parent, _pencils(), Vector3(-0.41, y, -0.335), 0.0, "pencils")
	if "top" in free and seed / 47 % 3 == 0:
		if seed % 2:
			_drop(parent, _prop("street_rat"), crt + Vector3(-0.27, 0, -0.12), 2.2, "top")
		else:
			_drop(parent, _prop("rubber_duck_toy", 0.22), crt + Vector3(0.300, 0, -0.10), -0.5, "top")

## Things of TUIOS need these places: what lies there is put away, and comes back later.
func make_room(taken: Dictionary) -> void:
	for spot: String in spots:
		for n: Node3D in spots[spot]:
			n.visible = not taken.has(spot)

func _drop(parent: Node3D, thing: Node3D, at: Vector3, yaw: float, spot: String, scale := 1.0) -> Node3D:
	if not spots.has(spot):
		spots[spot] = []
	(spots[spot] as Array).append(thing)
	thing.position = at
	thing.rotation.y = yaw
	if scale != 1.0:
		thing.scale *= scale
	parent.add_child(thing)
	items.append(thing)
	StationKit.detail(thing, 18.0)
	return thing

func _prop(id: String, scale := 1.0) -> Node3D:
	var p := Node3D.new()
	p.name = id
	p.add_child(StationKit.prop(id))
	p.scale = Vector3.ONE * scale
	return p

func _put(root: Node3D, id: String, at: Vector3, yaw := 0.0, scale := Vector3.ONE) -> Node3D:
	var p := StationKit.prop(id, false)
	root.add_child(p)
	p.transform = Transform3D(Basis(Vector3.UP, yaw).scaled_local(scale), at)
	return p

## The set lies in a row; here it stands in its cup.
func _pencils() -> Node3D:
	if _cup == null:
		var pack := StationPack.new()
		var all := Props.make("stationery_supplies")
		for part: Array in [["pencilcup", Vector3.ZERO], ["pencil_new_a", Vector3(0.1, 0, 1.36)], ["pencil_old", Vector3(-0.15, 0.6, 1.75)], ["pen_blue", Vector3(0.12, 2.0, 1.42)]]:
			var m := all.find_child("stationery_supplies_" + part[0], true, false) as MeshInstance3D
			var b := m.mesh.get_aabb()
			var turn := Basis.from_euler(part[1])
			var rise := b.size.y * 0.5 if part[0] == "pencilcup" else 0.012 + b.size.x * 0.5
			for i in m.mesh.get_surface_count():
				pack.add(m.mesh, i, m.get_active_material(i), Transform3D(turn, Vector3(0, rise, 0) - turn * b.get_center()))
		all.free()
		_cup = pack.commit()
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _cup
	root.add_child(mi)
	return root

## A sheet of a memo that someone left. which only changes how it curls.
func memo(which: int) -> Node3D:
	return _sheet("memo", Vector2(0.21, 0.297), 0.004 + 0.003 * (which % 3))

## A stack of green-bar paper, folded, with the last page hanging over the edge of the desk.
func listing() -> Node3D:
	var root := _sheet("listing", Vector2(0.30, 0.28), 0.0)
	root.get_child(0).position.y = 0.036
	var pile := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.30, 0.034, 0.28)
	pile.mesh = box
	pile.position.y = 0.0172
	pile.material_override = StationKit.surface("paper")
	root.add_child(pile)
	return root

static func _sheet(id: String, size: Vector2, curl: float) -> Node3D:
	var key := "%s|%.4f" % [id, curl]
	if not _papers.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const N := 6
		for j in N + 1:
			for i in N + 1:
				var u := Vector2(i, j) / N
				var d := maxf(0.0, u.x + (1.0 - u.y) - 1.25) + maxf(0.0, 0.35 - u.x - (1.0 - u.y)) * 0.6
				st.set_uv(u)
				st.add_vertex(Vector3((u.x - 0.5) * size.x, 0.0008 + curl * d * d * 9.0, (u.y - 0.5) * size.y))
		for j in N:
			for i in N:
				var a := j * (N + 1) + i
				for k: int in [a, a + 1, a + N + 1, a + 1, a + N + 2, a + N + 1]:
					st.add_index(k)
		st.generate_normals()
		_papers[key] = st.commit()
	if not _papers.has(id):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://station/textures/%s.png" % id)
		m.albedo_color = Color(0.74, 0.72, 0.68)
		m.roughness = 0.95
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_papers[id] = m
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _papers[key]
	mi.material_override = _papers[id]
	root.add_child(mi)
	return root

func _decal_mark(mug: Node3D) -> void:
	var l := Label3D.new()
	l.text = "\u00bc"
	l.font = preload("res://assets/fonts/Cinzel.ttf")
	l.font_size = 72
	l.pixel_size = 0.0006
	l.outline_size = 0
	l.modulate = Color("#D8640E") if seed / 31 % 5 in [0, 3] else Color("#EFE6D4")
	l.shaded = true
	l.double_sided = false
	l.position = Vector3(0, 0.05, 0.0405)
	l.visibility_range_end = 5.0
	mug.add_child(l)

# --- lights ---

func _bulb(parent: Node3D, at: Vector3, r: float) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 14
	s.rings = 7
	m.mesh = s
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	_glass.append(m)

## Looks to +Z of a lamp that is turned by yaw, and so many degrees down.
static func _down(yaw: float, degrees: float) -> Basis:
	return Basis(Vector3.UP, yaw + PI) * Basis(Vector3.RIGHT, deg_to_rad(-degrees))

func _spot(root: Node3D, at: Vector3, turn: Basis, colour: Color, energy: float, angle := 52.0) -> void:
	var s := SpotLight3D.new()
	s.light_color = colour
	s.light_energy = energy
	s.light_size = 0.03
	s.spot_range = 2.4
	s.spot_angle = angle
	s.spot_attenuation = 1.1
	s.spot_angle_attenuation = 0.7
	s.light_volumetric_fog_energy = 1.6
	s.transform = Transform3D(turn.orthonormalized(), at)
	_fade(s)
	root.add_child(s)
	bulbs.append(s)
	_strength.append(energy)

func _omni(root: Node3D, at: Vector3, energy: float) -> void:
	var o := OmniLight3D.new()
	o.light_color = Palette.TORCH
	o.light_energy = energy
	o.omni_range = 2.3
	o.omni_attenuation = 1.3
	o.light_size = 0.04
	o.position = at
	_fade(o)
	root.add_child(o)
	bulbs.append(o)
	_strength.append(energy)

static func _fade(l: Light3D) -> void:
	l.distance_fade_enabled = true
	l.distance_fade_begin = 12.0
	l.distance_fade_length = 4.0

func _flame(root: Node3D, at: Vector3, size: float) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.030, 0.062)
	q.center_offset = Vector3(0, 0.026, 0)
	m.mesh = q
	m.scale = Vector3.ONE * size
	m.position = at
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://station/flame.gdshader")
	mat.set_shader_parameter("seed", rng.randf() * 20.0)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)
	_flames.append(m)
